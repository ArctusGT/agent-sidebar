//! One gather: every host's sessions, this host's read in-process
//! (`sessions`), each remote host's from its own `crustasium-sessions` over ssh.
//! `gather` asks every remote at once and waits, so an unreachable one costs
//! one ssh ConnectTimeout, not more. `Polls` asks each remote on its own and
//! keeps its latest answer, so its `gather` never waits on ssh.

use crate::json::{self, Value};
use crate::session::Session;
use crate::sessions::{self, Sources};
use std::collections::HashMap;
use std::ffi::OsString;
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::Sender;
use std::sync::{Arc, Condvar, Mutex, MutexGuard, OnceLock, PoisonError};
use std::thread;
use std::time::{Duration, Instant, SystemTime};

/// how long `Polls` keeps the workstation's HEAD before reading it again
const HEAD_EVERY: Duration = Duration::from_secs(10);

/// ServerAlive drops a master connection to a host gone quiet within 4s,
/// where ConnectTimeout does not reach a call made over an existing master;
/// as `crustasium`'s `ssh_opts`, so both share one master per host
const SSH_OPTS: [&str; 10] = [
    "-o",
    "BatchMode=yes",
    "-o",
    "ConnectTimeout=3",
    "-o",
    "ServerAliveInterval=2",
    "-o",
    "ServerAliveCountMax=2",
    "-o",
    "ControlPath=/tmp/crustasium-%C",
];

/// where every master connection's socket is, and how its name begins, as
/// the `ControlPath`s of `SSH_OPTS`, `crustasium` and `ssh-tmux` put it
const MASTER_DIR: &str = "/tmp";
const MASTER_PREFIX: &str = "crustasium-";

/// run on each remote host, one ssh call, in three parts split by \036: its
/// sessions; the pane of the client this workstation's `ssh-tmux` relay holds
/// there (the pid held by the host's `@relay_client_<workstation>`, as
/// `crustasium`'s `relay_client` finds it), so another workstation's relay, or
/// the host's own frame, is not taken for it; and what `--host` says of the
/// host. Runs with ~/.local/bin first on its PATH, as `crustasium`'s
/// `host_ssh` does, and runs `crustasium-sessions` on the host, or its old
/// name where the host has only that, through `$cs`
fn remote_command(workstation: &str) -> String {
    format!(
        "PATH=$HOME/.local/bin:$PATH; \
         cs=crustasium-sessions; command -v $cs >/dev/null 2>&1 || cs=claude-sessions; \
         $cs; printf '\\036'; \
         tmux list-clients -f \"#{{==:#{{client_pid}},$(tmux show -gqv @relay_client_{workstation})}}\" \
         -F '#{{pane_id}}' | head -1; \
         printf '\\036'; $cs --host"
    )
}

/// this workstation's name as `ssh-tmux` and `crustasium` take it:
/// CLAUDE_SIDEBAR_WORKSTATION, else `uname -n`, as `sanitized`
fn workstation() -> String {
    match std::env::var("CLAUDE_SIDEBAR_WORKSTATION") {
        Ok(name) if !name.is_empty() => sanitized(&name),
        _ => sanitized(output(Command::new("uname").arg("-n")).trim_end()),
    }
}

/// `name` cut at its first `.`, each byte but an ASCII letter, digit or `_`
/// made `_`, so it can end a tmux option's name; per byte, as the scripts' `tr`
/// does in the C locale, so a non-ASCII name gives the same tag on both sides
fn sanitized(name: &str) -> String {
    name.split('.')
        .next()
        .unwrap_or_default()
        .bytes()
        .map(|b| if b.is_ascii_alphanumeric() || b == b'_' { b as char } else { '_' })
        .collect()
}

/// Whether a host has answered, and why not.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Reach {
    /// it answered, or its first poll has not ended
    Answered,
    /// its poll failed
    Unreachable,
    /// it may not be logged in to, and has no master to be polled through
    NotConnected,
}

/// A host's part of a gather, as the sidebar lists it.
pub struct Host {
    /// its heading: `local`, or its name in the hosts file
    pub label: String,
    /// its ssh host; empty for this one
    pub ssh_host: String,
    /// the workstation's tmux session relaying it, named for its heading;
    /// empty for this one
    pub relay: String,
    /// whether it answered, and if not, why
    pub reach: Reach,
    /// its pane the frame's right pane shows, if any
    pub on_show: Option<String>,
    /// its sessions, grouped by repo as `listed` orders them
    pub sessions: Vec<Session>,
    /// how its checkout stands and what it lacks
    pub health: Health,
}

/// How a host's checkout stands against the workstation's HEAD, where it
/// differs.
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Standing {
    Behind,
    Ahead,
    /// the host's commit is not an ancestor or a descendant of HEAD, or the
    /// workstation has not fetched it
    Diverged,
    /// the host's scripts link into no checkout
    NotCheckout,
    /// the host answered without its facts: its script predates `--host`
    Unknown,
}

impl Standing {
    /// what `standings` prints for it, which `crustasium update` reads, so a
    /// heading's words can change without changing which hosts update
    fn key(self) -> &'static str {
        match self {
            Standing::Behind => "behind",
            Standing::Ahead => "ahead",
            Standing::Diverged => "diverged",
            Standing::NotCheckout => "not-checkout",
            Standing::Unknown => "unknown",
        }
    }

    /// the word a heading shows
    pub fn word(self) -> &'static str {
        match self {
            Standing::Behind => "behind",
            Standing::Ahead => "ahead",
            Standing::Diverged => "diverged",
            Standing::NotCheckout => "not a checkout",
            Standing::Unknown => "unknown",
        }
    }
}

/// What a heading says of a host beyond its name: none of it for a host that
/// matches the workstation and lacks nothing, or that has not answered. A host
/// that answered without its facts stands as `Standing::Unknown`.
#[derive(Clone, Default, PartialEq, Debug)]
pub struct Health {
    pub standing: Option<Standing>,
    /// the tools the host side needs that the host lacks
    pub missing: Vec<String>,
    /// the update of this host under way, or the last one, which failed
    pub update: Option<Update>,
}

/// What `crustasium update` says of a host in its files, as `update_marked`
/// writes them; change both.
#[derive(Clone, PartialEq, Debug)]
pub enum Update {
    Running,
    /// why it failed
    Failed(String),
    /// the last failure of a host whose `install.sh` failed, after its
    /// checkout had moved, and has had no install succeed since: its commit
    /// may match, but it is not installed
    Unfinished(String),
}

impl Update {
    /// this workstation's update. Its file is apart from the hosts', so no
    /// host's name can reach it, and its failure stands until an update or
    /// `install.sh` clears it
    fn local() -> Option<Update> {
        Update::read(&updates_dir().join("local"), None, None)
    }

    /// the update of the hosts file's host `name`
    fn of_host(name: &str, matched_at: Option<SystemTime>) -> Option<Update> {
        let dir = updates_dir();
        let unfinished = dir.join("unfinished").join(name);
        Update::read(&dir.join("hosts").join(name), Some(&unfinished), matched_at)
    }

    /// the update `file` and the marker `unfinished` record, if any. A run
    /// under way comes first; one that has gone without saying how it ended
    /// counts as none. The marker holds the last failure's reason, and stands
    /// whatever the host's commit is. Any other failure of a host matching
    /// the workstation is over, and its file removed: `matched_at` is when the
    /// HEAD it was found to match was read, and a failure recorded since then
    /// stands, as that HEAD may have moved
    fn read(file: &Path, unfinished: Option<&Path>, matched_at: Option<SystemTime>) -> Option<Update> {
        let text = std::fs::read_to_string(file).unwrap_or_default();
        let (state, reason) = text.split_once('\n').unwrap_or((&text, ""));
        if let Some(pid) = state.strip_prefix("updating ")
            && sessions::alive(&Value::Number(pid.trim().into()))
        {
            return Some(Update::Running);
        }
        // a host's words are drawn, so none of them may move the cursor
        let drawable = |reason: &str| reason.trim_end().replace(char::is_control, " ");
        if let Some(why) = unfinished.and_then(|marker| std::fs::read_to_string(marker).ok()) {
            return Some(Update::Unfinished(drawable(&why)));
        }
        match state {
            "failed" if matched_at.is_some_and(|read_at| written_before(file, read_at)) => {
                let _ = std::fs::remove_file(file);
                None
            }
            "failed" => Some(Update::Failed(drawable(reason))),
            _ => None,
        }
    }
}

/// whether `file` was last written before `time`; not, where that is not known
fn written_before(file: &Path, time: SystemTime) -> bool {
    std::fs::metadata(file)
        .and_then(|meta| meta.modified())
        .is_ok_and(|written| written < time)
}

/// where `crustasium update` keeps its files
fn updates_dir() -> PathBuf {
    Sources::from_env().state.join("update")
}

impl Health {
    /// what a heading says of a host that answered with `facts`, as compared
    /// with the workstation's `head`; with none, its script predating
    /// `--host`, the host stands as `Unknown`
    fn of(facts: Option<&Facts>, head: Option<&Head>) -> Health {
        let Some(facts) = facts else {
            return Health { standing: Some(Standing::Unknown), ..Health::default() };
        };
        let standing = match (&facts.commit, head) {
            (None, _) => Some(Standing::NotCheckout),
            (Some(commit), Some(head)) => head.standing(commit),
            // nothing to compare with
            (Some(_), None) => None,
        };
        Health { standing, missing: facts.missing.clone(), update: None }
    }
}

/// whether `session` is the one on show in pane `on_show`
pub fn is_shown(session: &Session, on_show: Option<&str>) -> bool {
    session.pane.is_some() && session.pane.as_deref() == on_show
}

impl Host {
    /// this host, with `sessions`; on show, the session in the pane shown,
    /// else the first of the panes beside it that is a session's, so a shell
    /// beside a session puts it on show
    fn local(on_show: &OnShow, sessions: Vec<Value>) -> Host {
        let candidates: Vec<&String> = match on_show {
            OnShow::Local { shown, beside } => std::iter::once(shown).chain(beside).collect(),
            _ => Vec::new(),
        };
        let on_show = candidates
            .into_iter()
            .find(|&pane| {
                sessions
                    .iter()
                    .any(|s| s.get("tmux_pane").as_str() == Some(pane))
            })
            .cloned();
        let health = Health {
            update: Update::local(),
            ..Health::default()
        };
        Host {
            label: "local".into(),
            ssh_host: String::new(),
            relay: String::new(),
            reach: Reach::Answered,
            sessions: listed(sessions, on_show.as_deref()),
            on_show,
            health,
        }
    }
}

/// A host the hosts file lists.
#[derive(Clone, Default, PartialEq)]
struct Remote {
    /// the host's heading and the name of its relay session
    name: String,
    ssh_host: String,
    /// whether its polls may log in. Where not (`login = false`), they ride
    /// only the master its `ssh-tmux` relay opens, and it shows not connected
    /// while there is none: for a host whose key asks for approval at each
    /// signature, which a poll nobody sees would only leave waiting
    login: bool,
}

/// What the frame's right pane shows.
#[derive(Default)]
enum OnShow {
    /// nothing: no frame, or tmux did not say
    #[default]
    Nothing,
    /// a pane of the usual tmux on this host, and the other panes of its
    /// window, the one last active there first
    Local { shown: String, beside: Vec<String> },
    /// a host's relay window, by its ssh host
    Relay(String),
}

impl OnShow {
    /// whether the frame's right pane shows the relay window of ssh host `ssh_host`
    fn relays(&self, ssh_host: &str) -> bool {
        matches!(self, OnShow::Relay(h) if h == ssh_host)
    }
}

/// every host, this one first, once every remote has answered or failed to
pub fn gather() -> Vec<Host> {
    gather_from(&remotes())
}

/// the hosts file's hosts, one line each, in its order: name, ssh host, and 0
/// where it says `login = false`, else 1, joined by \x1f
pub fn hosts_table() -> String {
    remotes().iter().map(|remote| remote.table_line() + "\n").collect()
}

/// `hosts_table` from a gather: each line followed by the host's standing
/// (`Standing::key`, empty where it matches or did not answer) and 1 where its
/// last update left its install unfinished, else 0
pub fn standings_table() -> String {
    let remotes = remotes();
    // this host, listed first, is none of the hosts file's
    remotes
        .iter()
        .zip(gather_from(&remotes).into_iter().skip(1))
        .map(|(remote, host)| remote.standing_line(&host.health) + "\n")
        .collect()
}

/// `gather`, of `remotes`
fn gather_from(remotes: &[Remote]) -> Vec<Host> {
    let (on_show, panes) = on_show_and_panes();
    let command = remote_command(&workstation());
    let head = Head::read();
    thread::scope(|scope| {
        let polls: Vec<_> = remotes
            .iter()
            .map(|remote| (remote, scope.spawn(|| remote.poll(&command, &mut Master::default()))))
            .collect();
        let mut hosts = vec![Host::local(
            &on_show,
            sessions::read(&Sources::from_env(), &panes),
        )];
        for (remote, poll) in polls {
            let answer = poll.join().unwrap_or(Answer::Down);
            hosts.push(remote.host(&answer, &on_show, head.as_ref()));
        }
        hosts
    })
}

/// What stirs the loop that gathers.
pub enum Wake {
    /// a line through the kick fifo that asks for a gather
    Kick,
    /// a remote's poll ended with another answer than the one kept
    Answer,
}

/// The remote hosts' polls, each running on its own for as long as the hosts
/// file lists its host, and the latest answer of each.
pub struct Polls {
    /// started polls, in the hosts file's order
    polled: Mutex<Vec<Polled>>,
    command: Arc<String>,
    every: Duration,
    /// rung by a kick; each poll waits on it between polls
    kicks: Arc<Kicks>,
    /// the workstation's HEAD, read on a thread of its own, so no gather
    /// starts git to read it
    head: Arc<Mutex<Option<Head>>>,
    /// where each changed answer is reported to the loop
    wake: Sender<Wake>,
    /// the value of the cache's `jumped`, read as `crustasium-loop` reads it
    jumped: Arc<dyn Fn() -> String + Send + Sync>,
}

/// A remote's poll, running.
struct Polled {
    remote: Remote,
    kept: Arc<Mutex<Kept>>,
    /// set once the hosts file stops listing the remote
    stopped: Arc<AtomicBool>,
}

/// The latest answer of a remote's poll, and when its poll began.
struct Kept {
    answer: Answer,
    since: Since,
}

/// What one poll of a remote found.
#[derive(Clone, PartialEq)]
enum Answer {
    /// no poll has ended yet
    Unanswered,
    /// ssh failed
    Down,
    /// a host that may not be logged in to has no master to poll it through
    NotConnected,
    /// the sessions it printed, and the pane of the client this workstation's
    /// relay holds there, if any
    Up {
        sessions: Vec<Value>,
        client_pane: Option<String>,
        /// what `crustasium-sessions --host` said; none from a host whose
        /// script predates it
        facts: Option<Facts>,
    },
}

/// What a host says of itself in `crustasium-sessions --host`.
#[derive(Clone, PartialEq, Debug)]
struct Facts {
    /// the commit of the checkout its scripts link into; none for no checkout
    commit: Option<String>,
    missing: Vec<String>,
}

impl Facts {
    /// the facts in `text`, the last part of a host's answer: the first
    /// object holding `host`. A host whose script ignores `--host` prints its
    /// sessions again, none of which does
    fn parse(text: &str) -> Option<Facts> {
        let objects = json::parse_stream(text).ok()?;
        let host = objects.iter().map(|o| o.get("host")).find(|h| h.truthy())?;
        let Value::Array(missing) = host.get("missing") else {
            return None;
        };
        Some(Facts {
            commit: host.get("commit").as_str().map(String::from),
            missing: missing.iter().filter_map(|t| t.as_str().map(String::from)).collect(),
        })
    }
}

/// the length of a full hex commit SHA
const SHA_HEX_LEN: usize = 40;

/// The workstation's checkout and the commit it is at: the one its
/// `crustasium-sessions` links into, as on a host.
struct Head {
    checkout: PathBuf,
    commit: String,
    /// taken before the commit was read
    read_at: SystemTime,
}

impl Head {
    /// none where that script links into no checkout. `host_facts` in
    /// `crustasium-sessions` finds a host's checkout the same way; change both
    fn read() -> Option<Head> {
        let home = std::env::var_os("HOME")?;
        let script = PathBuf::from(home).join(".local/bin/crustasium-sessions");
        let checkout = std::fs::canonicalize(script).ok()?.parent()?.parent()?.to_path_buf();
        let read_at = SystemTime::now();
        let commit = output(Command::new("git").arg("-C").arg(&checkout).args(["rev-parse", "HEAD"]));
        let commit = commit.trim().to_string();
        (!commit.is_empty()).then_some(Head { checkout, commit, read_at })
    }

    /// how a host at `commit` stands against this HEAD; none where they match.
    /// A commit this checkout does not hold counts as diverged, until
    /// `retry_unresolved` finds it. What git said is kept per pair of commits,
    /// as a gather asks every second
    fn standing(&self, commit: &str) -> Option<Standing> {
        let key = (self.commit.clone(), commit.to_string());
        let kept = Head::kept().get_mut(&key).map(|kept| {
            kept.asked = true;
            kept.compared
        });
        match kept.unwrap_or_else(|| self.compare_and_keep(commit)) {
            Compared::Same => None,
            Compared::Differs(standing) => Some(standing),
            Compared::Unresolved => Some(Standing::Diverged),
        }
    }

    /// asks git how `commit` stands against this HEAD, and keeps what it says
    fn compare_and_keep(&self, commit: &str) -> Compared {
        let compared = self.compare(commit);
        let key = (self.commit.clone(), commit.to_string());
        Head::kept().insert(key, Comparison { compared, asked: false });
        compared
    }

    /// asks git again about each commit it could not resolve, since a fetch
    /// can bring it, and forgets those no gather has asked about since the
    /// last time
    fn retry_unresolved(&self) {
        let unresolved: Vec<String> = {
            let mut kept = Head::kept();
            kept.retain(|_, k| k.compared != Compared::Unresolved || k.asked);
            kept.iter()
                .filter(|((head, _), k)| *head == self.commit && k.compared == Compared::Unresolved)
                .map(|((_, commit), _)| commit.clone())
                .collect()
        };
        for commit in unresolved {
            self.compare_and_keep(&commit);
        }
    }

    /// what git has said, by (HEAD, a host's commit)
    fn kept() -> MutexGuard<'static, HashMap<(String, String), Comparison>> {
        static KEPT: OnceLock<Mutex<HashMap<(String, String), Comparison>>> = OnceLock::new();
        lock(KEPT.get_or_init(Default::default))
    }

    fn compare(&self, commit: &str) -> Compared {
        if commit == self.commit {
            return Compared::Same;
        }
        // a commit is hex; anything else is no commit of ours, and must
        // not read as an option
        if commit.len() != SHA_HEX_LEN || !commit.bytes().all(|b| b.is_ascii_hexdigit()) {
            return Compared::Unresolved;
        }
        let counts = output(
            Command::new("git")
                .arg("-C")
                .arg(&self.checkout)
                .args(["rev-list", "--left-right", "--count", &format!("HEAD...{commit}")]),
        );
        // commits only HEAD holds, then commits only the host's
        let parsed = counts.trim().split_once('\t').and_then(|(here, there)| {
            Some((here.parse::<u32>().ok()?, there.parse::<u32>().ok()?))
        });
        match parsed {
            None => Compared::Unresolved,
            Some((0, 0)) => Compared::Same,
            Some((_, 0)) => Compared::Differs(Standing::Behind),
            Some((0, _)) => Compared::Differs(Standing::Ahead),
            Some(_) => Compared::Differs(Standing::Diverged),
        }
    }
}

/// What git has said of a pair of commits.
struct Comparison {
    compared: Compared,
    /// a gather has asked for it since it was compared
    asked: bool,
}

/// What git made of a host's commit against HEAD.
#[derive(Clone, Copy, PartialEq)]
enum Compared {
    Same,
    Differs(Standing),
    /// git could not say: a commit this checkout does not hold, or one that is
    /// not a hex SHA
    Unresolved,
}

/// When a part of a gather began, and the value `jumped` held then.
#[derive(Clone)]
struct Since {
    began: Instant,
    jumped: String,
}

impl Since {
    /// whichever began first, this or a part that began at `began`
    fn older(self, other: &Since) -> Since {
        if other.began < self.began { other.clone() } else { self }
    }
}

/// A gather by `Polls`.
pub struct Gathered {
    pub hosts: Vec<Host>,
    /// the value `jumped` held before the oldest part of what the frame's
    /// right pane shows began: the gather's own start, or the answer of the
    /// host whose relay it shows, if that began before
    pub since: String,
}

/// A count of kicks the polls wait on.
#[derive(Default)]
struct Kicks {
    count: Mutex<u64>,
    rung: Condvar,
}

impl Kicks {
    fn count(&self) -> u64 {
        *lock(&self.count)
    }

    fn ring(&self) {
        *lock(&self.count) += 1;
        self.rung.notify_all();
    }

    /// returns once the count is past `seen`, or `timeout` has passed
    fn wait_past(&self, seen: u64, timeout: Duration) {
        let count = lock(&self.count);
        let _ = self
            .rung
            .wait_timeout_while(count, timeout, |count| *count <= seen);
    }
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

/// the workstation's HEAD, read now, and again every `HEAD_EVERY` on a thread
/// of its own
fn kept_head() -> Arc<Mutex<Option<Head>>> {
    let head = Arc::new(Mutex::new(Head::read()));
    let kept = head.clone();
    thread::spawn(move || {
        loop {
            thread::sleep(HEAD_EVERY);
            let read = Head::read();
            if let Some(read) = &read {
                read.retry_unresolved();
            }
            *lock(&kept) = read;
        }
    });
    head
}

impl Polls {
    /// polls of the hosts file's hosts, each again `every` after it ended;
    /// each answer that differs from its host's last sends `wake` a
    /// `Wake::Answer`. `jumped` reads the cache's `jumped`
    pub fn new(
        every: Duration,
        wake: Sender<Wake>,
        jumped: impl Fn() -> String + Send + Sync + 'static,
    ) -> Polls {
        Polls {
            head: kept_head(),
            polled: Mutex::new(Vec::new()),
            command: Arc::new(remote_command(&workstation())),
            every,
            kicks: Arc::default(),
            wake,
            jumped: Arc::new(jumped),
        }
    }

    /// takes in a wake the loop heard: a kick has each poll start again as
    /// soon as its current one ends, without waiting out its interval
    pub fn hear(&self, wake: Wake) {
        if matches!(wake, Wake::Kick) {
            self.kicks.ring();
        }
    }

    /// every host, this one first, from this host's sessions now and each
    /// remote's latest answer; a remote that has not answered yet has none
    /// of its sessions and is not down. The hosts file is read again, so a
    /// host added or removed there starts or ends its poll
    pub fn gather(&self) -> Gathered {
        let began = Instant::now();
        let mut since = Since { began, jumped: (self.jumped)() };
        let (on_show, panes) = on_show_and_panes();
        let mut hosts = vec![Host::local(
            &on_show,
            sessions::read(&Sources::from_env(), &panes),
        )];
        let head = lock(&self.head);
        let mut started = lock(&self.polled);
        self.sync(&mut started);
        for polled in started.iter() {
            let kept = lock(&polled.kept);
            let shows_this = on_show.relays(&polled.remote.ssh_host);
            if shows_this && !matches!(kept.answer, Answer::Unanswered) {
                since = since.older(&kept.since);
            }
            hosts.push(polled.remote.host(&kept.answer, &on_show, head.as_ref()));
        }
        Gathered { hosts, since: since.jumped }
    }

    /// makes `polled` match the hosts file: starts a poll for each newly
    /// listed host, and tells the poll of each unlisted host to stop
    fn sync(&self, polled: &mut Vec<Polled>) {
        let listed = remotes();
        for p in polled.iter().filter(|p| !listed.contains(&p.remote)) {
            p.stopped.store(true, Ordering::Relaxed);
        }
        polled.retain(|p| listed.contains(&p.remote));
        // the file's order, each host keeping the poll it has
        let mut ordered = Vec::new();
        for remote in listed {
            match polled.iter().position(|p| p.remote == remote) {
                Some(at) => ordered.push(polled.remove(at)),
                None => ordered.push(self.start(remote)),
            }
        }
        *polled = ordered;
    }

    /// `remote`'s poll, running: after each poll ends it waits `every` before
    /// the next, or less if a kick comes, and sends `Wake::Answer` when the
    /// answer differs from the one kept. Ends once the host is no longer
    /// listed, or the loop has gone
    fn start(&self, remote: Remote) -> Polled {
        let polled = Polled {
            remote: remote.clone(),
            kept: Arc::new(Mutex::new(Kept {
                answer: Answer::Unanswered,
                since: Since { began: Instant::now(), jumped: String::new() },
            })),
            stopped: Arc::default(),
        };
        let kept = polled.kept.clone();
        let stopped = polled.stopped.clone();
        let (command, every) = (self.command.clone(), self.every);
        let (kicks, wake, jumped) = (self.kicks.clone(), self.wake.clone(), self.jumped.clone());
        thread::spawn(move || {
            let mut master = Master::default();
            while !stopped.load(Ordering::Relaxed) {
                // a kick during a poll is one the answer may not have seen
                let seen = kicks.count();
                let (began, jumped) = (Instant::now(), jumped());
                let answer = remote.poll(&command, &mut master);
                let new = Kept { answer, since: Since { began, jumped } };
                let changed = {
                    let mut kept = lock(&kept);
                    let changed = kept.answer != new.answer;
                    *kept = new;
                    changed
                };
                if changed && wake.send(Wake::Answer).is_err() {
                    return;
                }
                kicks.wait_past(seen, every);
            }
        });
        polled
    }
}

/// what the frame's right pane shows, from its pane on the usual tmux and
/// the ssh host its window relays, if it does, and that tmux's panes as
/// `sessions::read` takes them: asked of it in one command
fn on_show_and_panes() -> (OnShow, String) {
    let mut command = sessions::list_panes();
    if let Some(tty) = frame_main_tty() {
        // the display last: a command that fails ends the ones after it
        command.args([";", "list-panes", "-a", "-F", "near\t#{window_id}\t#{pane_last}\t#{pane_id}"]);
        command.args([";", "display", "-p", "-c", &tty, "shown\t#{pane_id}\t#{@ssh_tmux}"]);
    }
    let listed = output(&mut command);
    let (panes, near, shown) = split_listing(&listed);
    let (pane, host) = shown.split_once('\t').unwrap_or((shown, ""));
    let on_show = match (pane, host.trim()) {
        ("", _) => OnShow::Nothing,
        (pane, "") => OnShow::Local {
            shown: pane.to_string(),
            beside: beside(pane, &near),
        },
        (_, host) => OnShow::Relay(host.to_string()),
    };
    (on_show, panes)
}

/// what `on_show_and_panes`'s command printed, apart: the panes' lines, and,
/// less their tags, the `near` lines and the `shown` one, empty if there is none
fn split_listing(listed: &str) -> (String, Vec<&str>, &str) {
    let (mut panes, mut near, mut shown) = (String::new(), Vec::new(), "");
    for line in listed.lines() {
        if let Some(line) = line.strip_prefix("near\t") {
            near.push(line);
        } else if let Some(line) = line.strip_prefix("shown\t") {
            shown = line;
        } else {
            panes.push_str(line);
            panes.push('\n');
        }
    }
    (panes, near, shown)
}

/// the other panes of pane `pane`'s window, the one last active there first,
/// from `near`, a line a pane of its window, its `pane_last` and its id, split
/// by tabs
fn beside(pane: &str, near: &[&str]) -> Vec<String> {
    let near: Vec<(&str, &str, &str)> = near
        .iter()
        .filter_map(|line| {
            let mut fields = line.split('\t');
            Some((fields.next()?, fields.next()?, fields.next()?))
        })
        .collect();
    let Some(&(window, ..)) = near.iter().find(|&&(.., id)| id == pane) else {
        return Vec::new();
    };
    let mut others: Vec<(&str, &str)> = Vec::new();
    for &(_, last, id) in near.iter().filter(|&&(w, _, id)| w == window && id != pane) {
        // a window linked into two sessions is listed in each
        if !others.iter().any(|&(_, other)| other == id) {
            others.push((last, id));
        }
    }
    // pane_last is 1 for the pane last active in the window; the sort is
    // stable, so the rest keep tmux's order
    others.sort_by_key(|&(last, _)| last != "1");
    others.into_iter().map(|(_, p)| p.to_string()).collect()
}

/// the tty of the frame's right pane, as `crustasium`'s `frame_main`
/// finds it, in the tmux this runs in
fn frame_main_tty() -> Option<String> {
    let panes = output(Command::new("tmux").args([
        "list-panes",
        "-s",
        "-F",
        "#{@frame_main} #{pane_id} #{pane_tty}",
    ]));
    panes.lines().find_map(|line| {
        let mut words = line.split_whitespace();
        words.next().filter(|&word| word == "1")?;
        words.nth(1).map(str::to_string)
    })
}

/// `command`'s standard output, empty if it could not run
pub fn output(command: &mut Command) -> String {
    command
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output()
        .map(|out| String::from_utf8_lossy(&out.stdout).into_owned())
        .unwrap_or_default()
}

/// the hosts the hosts file lists, in its order; none without one
fn remotes() -> Vec<Remote> {
    std::fs::read_to_string(hosts_file())
        .map(|text| parse_remotes(&text))
        .unwrap_or_default()
}

/// the hosts file's path: CLAUDE_SIDEBAR_HOSTS, or crustasium/hosts.toml
/// in ${XDG_CONFIG_HOME:-~/.config}
fn hosts_file() -> PathBuf {
    let path_from_env = |name| {
        std::env::var_os(name)
            .filter(|v| !v.is_empty())
            .map(PathBuf::from)
    };
    path_from_env("CLAUDE_SIDEBAR_HOSTS").unwrap_or_else(|| {
        path_from_env("XDG_CONFIG_HOME")
            .unwrap_or_else(|| {
                PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".config")
            })
            .join("crustasium/hosts.toml")
    })
}

/// each `[[host]]` table's `name` and `ssh`, read line by line, indented or
/// not, a quoted string per key
fn parse_remotes(hosts: &str) -> Vec<Remote> {
    let mut remotes = Vec::new();
    for line in hosts.lines().map(str::trim_start) {
        if line.starts_with("[[host]]") {
            remotes.push(Remote { login: true, ..Remote::default() });
        }
        let Some(remote) = remotes.last_mut() else {
            continue;
        };
        if let Some(value) = assignment(line, "name") {
            remote.name = quoted(value);
        }
        if let Some(value) = assignment(line, "ssh") {
            remote.ssh_host = quoted(value);
        }
        if let Some(value) = assignment(line, "login") {
            remote.login = !value.starts_with("false");
        }
    }
    remotes
}

/// the string a value's quotes hold, ignoring what follows
fn quoted(value: &str) -> String {
    let value = value.strip_prefix('"').unwrap_or(value);
    value.split_once('"').map_or(value, |(inside, _)| inside).to_string()
}

/// the value of a `key = value` line, from just past the `=` and its spaces
fn assignment<'a>(line: &'a str, key: &str) -> Option<&'a str> {
    let rest = line.strip_prefix(key)?.trim_start_matches(' ');
    Some(rest.strip_prefix('=')?.trim_start_matches(' '))
}

impl Remote {
    /// its line of `hosts_table`
    fn table_line(&self) -> String {
        [&*self.name, &*self.ssh_host, if self.login { "1" } else { "0" }].join("\x1f")
    }

    /// its line of `standings_table`, as `health` stands
    fn standing_line(&self, health: &Health) -> String {
        let unfinished = matches!(health.update, Some(Update::Unfinished(_)));
        [
            &*self.table_line(),
            health.standing.map_or("", Standing::key),
            if unfinished { "1" } else { "0" },
        ]
        .join("\x1f")
    }

    /// the host as `answer` has it: unreachable if ssh failed, not connected
    /// if there was no master to ride, with its sessions if it answered, and
    /// none if it has not yet. Its pane on show is set only where the frame's
    /// right pane shows its relay window
    fn host(&self, answer: &Answer, on_show: &OnShow, head: Option<&Head>) -> Host {
        let mut host = Host {
            label: self.name.clone(),
            ssh_host: self.ssh_host.clone(),
            relay: self.name.clone(),
            reach: match answer {
                Answer::Down => Reach::Unreachable,
                Answer::NotConnected => Reach::NotConnected,
                Answer::Unanswered | Answer::Up { .. } => Reach::Answered,
            },
            on_show: None,
            sessions: Vec::new(),
            health: Health::default(),
        };
        if let Answer::Up { sessions, client_pane, facts } = answer {
            if on_show.relays(&self.ssh_host) {
                host.on_show = client_pane.clone();
            }
            host.sessions = listed(sessions.clone(), host.on_show.as_deref());
            host.health = Health::of(facts.as_ref(), head);
        }
        // only a host that answered can be found to match
        let answered = matches!(answer, Answer::Up { .. });
        let matched_at = head
            .filter(|_| answered && host.health.standing.is_none())
            .map(|head| head.read_at);
        host.health.update = Update::of_host(&self.name, matched_at);
        host
    }

    /// what the host answers: its sessions, and the pane of its client held
    /// by this workstation's relay; down if ssh failed. One master
    /// connection per host, so a poll is not a login. A host that may not be
    /// logged in to is not connected, with no ssh to poll it, while `master`
    /// finds none
    fn poll(&self, command: &str, master: &mut Master) -> Answer {
        if !self.login && !master.listening(master_sockets, || self.control_path()) {
            return Answer::NotConnected;
        }
        match self.ssh_stdout(command) {
            Some(out) => Answer::from_output(&out),
            None => Answer::Down,
        }
    }

    /// ssh with a poll's options, to name the host and what to run on it
    fn ssh(&self) -> Command {
        let master: [&str; 4] = if self.login {
            ["-o", "ControlMaster=auto", "-o", "ControlPersist=60"]
        } else {
            ["-o", "ControlMaster=no", "-o", "ProxyCommand=false"]
        };
        let mut ssh = Command::new("ssh");
        ssh.args(SSH_OPTS).args(master);
        ssh
    }

    /// the socket of the host's master connection, as ssh names it from its
    /// configuration; `-G` prints that and connects to nothing
    fn control_path(&self) -> Option<PathBuf> {
        let config = output(self.ssh().args(["-G", &self.ssh_host]));
        let path = config.lines().find_map(|line| line.strip_prefix("controlpath "))?;
        Some(PathBuf::from(path))
    }

    /// what `command` prints on the host, if ssh succeeded. A host that may
    /// be logged in to gets a master if it has none; one that may not is
    /// reached only through its master, as `ProxyCommand=false` fails any
    /// connection of ssh's own before it is made
    fn ssh_stdout(&self, command: &str) -> Option<String> {
        let output = self
            .ssh()
            .args([&self.ssh_host, command])
            .stdin(Stdio::null())
            .stderr(Stdio::null())
            .output()
            .ok()?;
        output
            .status
            .success()
            .then(|| String::from_utf8_lossy(&output.stdout).into_owned())
    }
}

/// The master connection of a host that may not be logged in to, as its poll
/// last found it.
#[derive(Default)]
struct Master {
    /// the master sockets there were when ssh last said where `socket` is
    seen: Vec<OsString>,
    socket: Option<PathBuf>,
}

impl Master {
    /// whether a master listens for the host. Its socket's name is asked of
    /// ssh, through `control_path`, only once a socket has come or gone since
    /// ssh last gave it, and while there is any among `sockets`, so with no
    /// master anywhere ssh is not started at all, and a name that has
    /// changed, as with this host's own name, is found when the master under
    /// it appears. Where ssh gives none, it is asked again the next time
    fn listening(
        &mut self,
        sockets: impl FnOnce() -> Vec<OsString>,
        control_path: impl FnOnce() -> Option<PathBuf>,
    ) -> bool {
        let up = |socket: &Option<PathBuf>| {
            socket.as_ref().is_some_and(|path| UnixStream::connect(path).is_ok())
        };
        if up(&self.socket) {
            return true;
        }
        let sockets = sockets();
        if sockets.is_empty() || sockets == self.seen {
            return false;
        }
        let Some(path) = control_path() else {
            return false;
        };
        self.seen = sockets;
        self.socket = Some(path);
        up(&self.socket)
    }
}

/// the names of the master sockets there are, in order
fn master_sockets() -> Vec<OsString> {
    let Ok(entries) = std::fs::read_dir(MASTER_DIR) else {
        return Vec::new();
    };
    let mut names: Vec<OsString> = entries
        .flatten()
        .map(|entry| entry.file_name())
        .filter(|name| name.as_encoded_bytes().starts_with(MASTER_PREFIX.as_bytes()))
        .collect();
    names.sort();
    names
}

impl Answer {
    /// what `remote_command` printed: the sessions, then \036 and the client's
    /// pane, then \036 and the host's facts. With no \036 the whole of it is
    /// sessions, and there is no client
    fn from_output(out: &str) -> Answer {
        let mut parts = out.splitn(3, '\u{1e}');
        let sessions = parts.next().unwrap_or_default();
        let pane = parts.next().unwrap_or_default().replace('\n', "");
        Answer::Up {
            // an answer that is not all JSON shows as a host with no sessions
            sessions: json::parse_stream(sessions).unwrap_or_default(),
            client_pane: (!pane.is_empty()).then_some(pane),
            facts: parts.next().and_then(Facts::parse),
        }
    }
}

/// a host's `sessions` (the objects `crustasium-sessions` prints) as the sidebar
/// lists them, desktop app sessions left out unless one has a pane: grouped
/// by repo, `~` first, then the rest of HOME, then the rest, each group in
/// order of its path, case aside. In a group, the one on show in pane
/// `on_show` first, then those whose pane is in the active window of its tmux
/// session, then the others with a pane, then those with none, each
/// in the order `crustasium-sessions` printed them. One that does not parse is
/// logged and left out
fn listed(sessions: Vec<Value>, on_show: Option<&str>) -> Vec<Session> {
    let mut listed: Vec<Session> = sessions
        .iter()
        .filter_map(|s| {
            Session::parse(s)
                .map_err(|err| eprintln!("crustasium-loop: a session left out: {err}"))
                .ok()
        })
        .filter(|s| !s.desktop || s.pane.is_some())
        .collect();
    listed.sort_by_cached_key(|s| {
        let repo = s.repo.as_deref();
        let group = match repo {
            Some("~") => 0,
            Some(r) if r.starts_with("~/") => 1,
            Some(_) => 2,
            None => 3,
        };
        let place = if is_shown(s, on_show) {
            0
        } else {
            match s.pane {
                Some(_) if s.active => 1,
                Some(_) => 2,
                None => 3,
            }
        };
        (group, repo.unwrap_or_default().to_lowercase(), place)
    });
    listed
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn splits_the_panes_from_the_lines_tagged_near_and_shown() {
        let listed = "%1\tone\nnear\t@1\t0\t%1\n%2\ttwo\nshown\t%1\thost\n";
        let (panes, near, shown) = split_listing(listed);
        assert_eq!(panes, "%1\tone\n%2\ttwo\n");
        assert_eq!(near, ["@1\t0\t%1"]);
        assert_eq!(shown, "%1\thost");
        assert_eq!(split_listing(""), (String::new(), Vec::new(), ""));
    }

    #[test]
    fn beside_a_pane_are_its_windows_others_the_one_last_active_first() {
        let near = ["@1\t0\t%1", "@1\t0\t%2", "@1\t1\t%3", "@2\t1\t%4", "@1\t1\t%3"];
        assert_eq!(beside("%1", &near), ["%3", "%2"]);
        assert!(beside("%4", &near).is_empty());
        assert!(beside("%9", &near).is_empty());
    }

    #[test]
    fn a_gather_is_no_newer_than_the_oldest_part_the_frame_shows() {
        let now = Instant::now();
        let earlier = now - Duration::from_secs(2);
        let part = |began, jumped: &str| Since { began, jumped: jumped.into() };
        let gather = || part(now, "j2");
        assert_eq!(gather().older(&part(earlier, "j1")).jumped, "j1");
        assert_eq!(gather().older(&part(now + Duration::from_secs(1), "j3")).jumped, "j2");
    }

    #[test]
    fn the_remote_command_finds_the_client_this_workstations_relay_recorded() {
        let command = remote_command("linux_ws");
        assert!(command.contains(
            "-f \"#{==:#{client_pid},$(tmux show -gqv @relay_client_linux_ws)}\""
        ));
        assert!(!command.contains("tmux*"));
    }

    #[test]
    fn the_remote_command_lists_the_sessions_of_a_host_with_only_the_old_name() {
        let dir = std::env::temp_dir().join(format!("old-host-{}", std::process::id()));
        let bin = dir.join(".local/bin");
        std::fs::create_dir_all(&bin).unwrap();
        let old = bin.join("claude-sessions");
        std::fs::write(&old, "#!/bin/sh\necho listed-by-old-name\n").unwrap();
        std::fs::set_permissions(&old, std::os::unix::fs::PermissionsExt::from_mode(0o755)).unwrap();
        let out = Command::new("sh")
            .args(["-c", &remote_command("linux_ws")])
            .env("HOME", &dir)
            .env("PATH", "/usr/bin:/bin")
            .output()
            .unwrap();
        std::fs::remove_dir_all(&dir).unwrap();
        assert!(String::from_utf8_lossy(&out.stdout).starts_with("listed-by-old-name\n"));
    }

    #[test]
    fn the_remote_command_runs_the_new_name_where_a_host_has_both() {
        let dir = std::env::temp_dir().join(format!("both-names-{}", std::process::id()));
        let bin = dir.join(".local/bin");
        std::fs::create_dir_all(&bin).unwrap();
        for (name, says) in [("claude-sessions", "old"), ("crustasium-sessions", "new")] {
            let path = bin.join(name);
            std::fs::write(&path, format!("#!/bin/sh\necho listed-by-{says}-name\n")).unwrap();
            std::fs::set_permissions(&path, std::os::unix::fs::PermissionsExt::from_mode(0o755)).unwrap();
        }
        let out = Command::new("sh")
            .args(["-c", &remote_command("linux_ws")])
            .env("HOME", &dir)
            .env("PATH", "/usr/bin:/bin")
            .output()
            .unwrap();
        std::fs::remove_dir_all(&dir).unwrap();
        assert!(String::from_utf8_lossy(&out.stdout).starts_with("listed-by-new-name\n"));
    }

    #[test]
    fn the_remote_command_asks_for_the_hosts_facts_in_the_same_call() {
        assert!(remote_command("w").ends_with("printf '\\036'; $cs --host"));
    }

    #[test]
    fn reads_a_hosts_facts_and_none_from_a_host_that_ignores_the_flag() {
        let facts = Facts::parse("{\"host\":{\"commit\":\"abc\",\"missing\":[\"jq\",\"bash 5\"]}}\n");
        assert_eq!(facts, Some(Facts { commit: Some("abc".into()), missing: vec!["jq".into(), "bash 5".into()] }));
        let none = Facts::parse("{\"host\":{\"commit\":null,\"missing\":[]}}");
        assert_eq!(none, Some(Facts { commit: None, missing: vec![] }));
        assert_eq!(Facts::parse(&session("a", "null", "cli")), None);
    }

    #[test]
    fn a_workstation_name_is_its_first_label_made_safe_for_an_option_name() {
        assert_eq!(sanitized("linux-ws.lan"), "linux_ws");
        assert_eq!(sanitized("glen's mac-1"), "glen_s_mac_1");
        assert_eq!(sanitized(""), "");
        assert_eq!(sanitized("café"), "caf__");
    }

    #[test]
    fn a_masters_path_is_asked_again_until_ssh_gives_it_and_never_with_no_socket() {
        let dir = crate::tempdir::Dir::new();
        let path = dir.path().join("m");
        let listener = std::os::unix::net::UnixListener::bind(&path).unwrap();
        let sockets = || vec![OsString::from("crustasium-x")];
        let mut master = Master::default();
        assert!(!master.listening(Vec::new, || panic!("asked with no socket")));
        assert!(!master.listening(sockets, || None));
        assert!(master.listening(sockets, || Some(path.clone())));
        // every master gone, the one last found among them
        drop(listener);
        assert!(!master.listening(Vec::new, || panic!("asked with no socket")));
    }

    #[test]
    fn a_masters_path_once_given_is_asked_again_only_when_the_sockets_change() {
        let dir = crate::tempdir::Dir::new();
        let (dead, open) = (dir.path().join("dead"), dir.path().join("open"));
        let _listener = std::os::unix::net::UnixListener::bind(&open).unwrap();
        let sockets = |name: &'static str| move || vec![OsString::from(name)];
        let mut master = Master::default();
        assert!(!master.listening(sockets("crustasium-a"), || Some(dead)));
        assert!(!master.listening(sockets("crustasium-a"), || panic!("asked with the same sockets")));
        assert!(master.listening(sockets("crustasium-b"), || Some(open.clone())));
    }

    #[test]
    fn a_failure_newer_than_the_head_a_host_matches_is_kept() {
        let file = std::env::temp_dir().join(format!("failed-mark-{}", std::process::id()));
        std::fs::write(&file, "failed\nwhy\n").unwrap();
        let written = std::fs::metadata(&file).unwrap().modified().unwrap();
        let second = Duration::from_secs(1);
        let kept = Update::read(&file, None, Some(written - second));
        assert_eq!(kept, Some(Update::Failed("why".into())));
        assert!(file.exists());
        assert_eq!(Update::read(&file, None, Some(written + second)), None);
        assert!(!file.exists());
    }

    #[test]
    fn a_standing_line_names_the_standing_apart_from_the_headings_words() {
        let remote = &parse_remotes("[[host]]\nname = \"a\"\nssh = \"b\"\nlogin = false\n")[0];
        assert_eq!(remote.table_line(), "a\x1fb\x1f0");
        let health = Health {
            standing: Some(Standing::NotCheckout),
            update: Some(Update::Unfinished("why".into())),
            ..Health::default()
        };
        assert_eq!(remote.standing_line(&health), "a\x1fb\x1f0\x1fnot-checkout\x1f1");
    }

    #[test]
    fn reads_each_host_table_of_the_hosts_file_in_order() {
        let remotes = parse_remotes(
            "# the hosts\n[[host]]\nname = \"remote-1\"\nssh = \"remote-1\"\n\n\
             [[host]]\n  ssh=\"lab-2\"  # the lab\n  name=\"lab\"\n  login = false\n",
        );
        let found: Vec<(&str, &str, bool)> = remotes
            .iter()
            .map(|r| (r.name.as_str(), r.ssh_host.as_str(), r.login))
            .collect();
        assert_eq!(found, [("remote-1", "remote-1", true), ("lab", "lab-2", false)]);
    }

    /// a session object of id `id`, pane `pane` (JSON) and entrypoint `entry`
    fn session(id: &str, pane: &str, entry: &str) -> String {
        format!(
            "{{\"session_id\":\"{id}\",\"tmux_pane\":{pane},\"entrypoint\":\"{entry}\",\
             \"state\":\"idle\",\"since\":1,\"subagents\":0}}"
        )
    }

    #[test]
    fn lists_sessions_with_a_pane_first_and_no_paneless_desktop_ones() {
        let sessions = json::parse_stream(
            &[
                session("a", "null", "cli"),
                session("b", "null", "claude-desktop"),
                session("c", "\"%1\"", "claude-desktop"),
                session("d", "\"%2\"", "cli"),
            ]
            .concat(),
        )
        .unwrap();
        let ids: Vec<String> = listed(sessions, None).into_iter().map(|s| s.id).collect();
        assert_eq!(ids, ["c", "d", "a"]);
    }

    #[test]
    fn groups_sessions_by_repo_home_first_with_the_one_on_show_leading() {
        let in_repo = |id: &str, pane: &str, repo: &str| {
            session(id, pane, "cli").replace("}", &format!(",\"repo\":{repo}}}"))
        };
        let sessions = json::parse_stream(
            &[
                in_repo("opt", "\"%1\"", "\"/opt/x\""),
                in_repo("dot-bg", "null", "\"~/dotfiles\""),
                in_repo("dot-a", "\"%2\"", "\"~/dotfiles\""),
                in_repo("dot-b", "\"%3\"", "\"~/dotfiles\""),
                in_repo("none", "\"%4\"", "null"),
                in_repo("home", "\"%5\"", "\"~\""),
                in_repo("work", "\"%6\"", "\"~/Work\""),
            ]
            .concat(),
        )
        .unwrap();
        let ids: Vec<String> = listed(sessions, Some("%3")).into_iter().map(|s| s.id).collect();
        assert_eq!(ids, ["home", "dot-b", "dot-a", "dot-bg", "work", "opt", "none"]);
    }

    #[test]
    fn the_session_in_an_active_window_leads_its_group_unless_another_is_on_show() {
        let in_repo = |id: &str, pane: &str, active: bool| {
            session(id, pane, "cli")
                .replace("}", &format!(",\"repo\":\"~/r\",\"active\":{active}}}"))
        };
        let sessions = || {
            json::parse_stream(
                &[
                    in_repo("bg", "null", false),
                    in_repo("a", "\"%1\"", false),
                    in_repo("b", "\"%2\"", true),
                    in_repo("c", "\"%3\"", true),
                ]
                .concat(),
            )
            .unwrap()
        };
        let ids = |on_show| -> Vec<String> {
            listed(sessions(), on_show).into_iter().map(|s| s.id).collect()
        };
        assert_eq!(ids(None), ["b", "c", "a", "bg"]);
        assert_eq!(ids(Some("%1")), ["a", "b", "c", "bg"]);
        assert_eq!(ids(Some("%9")), ["b", "c", "a", "bg"]);
    }

    #[test]
    fn puts_on_show_the_session_in_the_window_of_the_pane_on_show() {
        let on_show = |shown: &str, beside: &[&str]| {
            let sessions = json::parse_stream(
                &[session("a", "\"%1\"", "cli"), session("b", "\"%2\"", "cli")].concat(),
            )
            .unwrap();
            let shown = shown.to_string();
            let beside = beside.iter().map(|p| p.to_string()).collect();
            Host::local(&OnShow::Local { shown, beside }, sessions).on_show
        };
        assert_eq!(on_show("%2", &["%1"]).as_deref(), Some("%2"));
        // a shell beside a session's pane, and beside two, the last active first
        assert_eq!(on_show("%3", &["%1"]).as_deref(), Some("%1"));
        assert_eq!(on_show("%3", &["%2", "%1"]).as_deref(), Some("%2"));
        assert_eq!(on_show("%3", &["%4"]), None);
    }

    #[test]
    fn leaves_out_a_session_that_does_not_parse() {
        let sessions = json::parse_stream(
            &[session("a", "null", "cli"), "{\"session_id\":\"b\"}".into()].concat(),
        )
        .unwrap();
        let ids: Vec<String> = listed(sessions, None).into_iter().map(|s| s.id).collect();
        assert_eq!(ids, ["a"]);
    }
}
