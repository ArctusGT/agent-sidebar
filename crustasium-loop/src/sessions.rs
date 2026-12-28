//! This host's live Claude sessions, read as `crustasium-sessions` reads them,
//! which stays the reference and the remote hosts' source: the same
//! sessions, the same left out, the same pane for each, and the same JSON
//! for each, field for field. Change one, change both.
//!
//! They part only over files the hooks never write, where `crustasium-sessions`'
//! jq fails and this reads on: an unparsable context file, a state with no
//! `session_id`, or a state that is no object, where the jq prints nothing
//! or stops checking the files after it, are each passed over here. A state
//! file holding several JSON values is listed once per value here, and
//! more often by the jq. State files are taken in byte order, where bash
//! collates: the two agree on the UUIDs they are named for.

use crate::gather;
use crate::json::{self, Value};
use crate::session::Agent;
use std::collections::HashMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

/// Where this host's sessions are kept.
pub struct Sources {
    /// the state files `crustasium-state` and `crustasium-statusline` keep:
    /// `<id>.json`, `<id>.context.json` and `<id>.agents/`
    pub state: PathBuf,
    /// Claude Code's own records, `<pid>.json`
    pub records: PathBuf,
    /// HOME, which a session's `repo` names `~`
    pub home: PathBuf,
}

impl Sources {
    /// as `crustasium-sessions` finds them, from HOME and XDG_STATE_HOME
    pub fn from_env() -> Sources {
        let home = PathBuf::from(std::env::var_os("HOME").unwrap_or_default());
        let state_home = std::env::var_os("XDG_STATE_HOME")
            .filter(|v| !v.is_empty())
            .map_or_else(|| home.join(".local/state"), PathBuf::from);
        Sources {
            state: state_home.join("crustasium"),
            records: home.join(".claude/sessions"),
            home,
        }
    }
}

/// Claude Code's own record of a session.
struct Record {
    name: Value,
    /// a pre-warmed spare, which a `claude daemon` keeps idle for its next
    /// background job and which has nothing to attach to
    spare: bool,
    /// an interactive session, rather than a background job
    interactive: bool,
    /// a background job's id, which Claude Code also gives it as its name
    job_id: Value,
    /// an interactive session's: the id of the background job it parked its
    /// conversation as
    parked_job_id: Value,
    pid: Value,
    /// the directory the session started in; its live cwd moves on from it
    cwd: Value,
}

/// Claude Code's records, by session id. Empty where it keeps none, and then
/// a session's liveness is its state file's pid.
type Records = HashMap<String, Record>;

/// {pane id: what it holds}, as `crustasium-sessions` keys its jq objects
type ByPane = HashMap<String, Value>;

/// A pane on the default tmux server.
struct Pane {
    id: String,
    /// its @claude_attach, the session `crustasium attach` opened in it;
    /// null where tmux printed no field for it
    tag: Value,
    runs_claude: bool,
    /// its window carries @claude_wait: news nobody has looked at
    waiting: bool,
    /// its window is the active one of its tmux session
    active: bool,
    /// with Claude Code's status glyph taken off
    title: Value,
    /// the glyph Claude Code puts first in the title, if it does: idle ✳,
    /// working ◐ ◑
    glyph: Option<char>,
    /// its foreground process is `sudo`
    runs_sudo: bool,
    /// its tty, on which the `sudo` in its foreground is looked for
    tty: String,
    /// sudo's argument list, where the pane's foreground process is `sudo`;
    /// filled by `panes`, from `processes`
    sudo_args: Option<String>,
}

/// every live session, in the order of their state files, each its state
/// file plus `name`, `subagents`, `context`, `repo`, `shells`, `tmux_pane`,
/// `unseen` and `active`, as `crustasium-sessions` prints them; removes a dead
/// session's files. Then each session another account runs, read from its
/// pane (see `other_account_sessions`). `listed_panes` is what `list_panes`
/// printed
pub fn read(sources: &Sources, listed_panes: &str) -> Vec<Value> {
    let records = records(&sources.records);
    let processes = processes();
    let shells_by_parent = shells_by_parent(&processes);
    let sessions = live_sessions(&sources.state, &records, &shells_by_parent, &sources.home);
    let panes = panes(listed_panes, &processes);
    let shows = shows(&panes, &sessions, &records);
    let other_accounts = other_account_sessions(&panes, &sources.home);
    sessions
        .into_iter()
        .filter(|session| !client_of_another(session, &shows, &records))
        .map(|mut session| {
            let pane = first_pane_showing(&session, &panes, &shows);
            session.set(
                "tmux_pane",
                pane.map_or(Value::Null, |p| Value::String(p.id.clone())),
            );
            // the window of its pane carries @claude_wait
            session.set("unseen", Value::Bool(pane.is_some_and(|p| p.waiting)));
            // and is the active one of its tmux session
            session.set("active", Value::Bool(pane.is_some_and(|p| p.active)));
            session
        })
        .chain(other_accounts)
        .collect()
}

/// a session run as another account, as `claude-agent DIR` starts it: its
/// pane's foreground process is `sudo OPTIONS -- bash -c SCRIPT bash DIR`
/// with claude in SCRIPT. Read from outside, so only what the pane shows is
/// known: `state` from its title's glyph (a pane with none is left out),
/// `name` its title, `repo` the DIR (null for none), `account` sudo's --user
/// (`root` for none); what only the session knows is null
fn other_account_sessions(panes: &[Pane], home: &Path) -> Vec<Value> {
    panes
        .iter()
        .filter_map(|pane| {
            let (account, dir) = agent_run(pane.sudo_args.as_deref()?)?;
            let state = match pane.glyph? {
                '✳' => "idle",
                _ => "working",
            };
            let text = |s: &str| Value::String(s.to_string());
            let title = pane.title.as_str().unwrap_or_default();
            let repo = dir.map_or(Value::Null, |dir| text(&under_home(dir, home)));
            Some(Value::Object(vec![
                ("session_id".into(), text(&format!("sudo:{}", pane.id))),
                ("tmux_pane".into(), text(&pane.id)),
                ("cwd".into(), Value::Null),
                ("repo".into(), repo),
                (
                    "name".into(),
                    if title.is_empty() { Value::Null } else { text(title) },
                ),
                ("state".into(), text(state)),
                ("since".into(), Value::Null),
                ("subagents".into(), Value::Null),
                ("shells".into(), Value::Null),
                ("context".into(), Value::Null),
                ("account".into(), text(account)),
                ("unseen".into(), Value::Bool(false)),
                ("active".into(), Value::Bool(pane.active)),
            ]))
        })
        .collect()
}

/// the account and the directory named in sudo's argument list `args`, if
/// it runs claude: `sudo OPTIONS -- bash -c SCRIPT bash DIR`, where DIR is an
/// absolute path; `crustasium-sessions` reads the same shape
fn agent_run(args: &str) -> Option<(&str, Option<&str>)> {
    let (sudo, rest) = args.split_once(' ')?;
    if sudo != "sudo" && !sudo.ends_with("/sudo") {
        return None;
    }
    let (options, command) = rest.split_once(" -- ")?;
    let (run, dir) = match command.find(" bash /") {
        Some(at) => (&command[..at], Some(&command[at + " bash ".len()..])),
        None => (command, None),
    };
    // claude is the command word, or what the script of a `bash -c` execs
    let is_claude = |word: &str| word == "claude" || word.ends_with("/claude");
    let words: Vec<&str> = run.split(' ').collect();
    let execs_claude = words.starts_with(&["bash", "-c"])
        && words.windows(2).any(|pair| pair[0] == "exec" && is_claude(pair[1]));
    if !words.first().is_some_and(|word| is_claude(word)) && !execs_claude {
        return None;
    }
    let words: Vec<&str> = options.split(' ').collect();
    let account = words
        .iter()
        .enumerate()
        .find_map(|(i, word)| match word.strip_prefix("--user=") {
            Some(user) => Some(user),
            None if *word == "--user" || *word == "-u" => words.get(i + 1).copied(),
            None => word.strip_prefix("-u").filter(|user| !user.is_empty()),
        })
        .unwrap_or("root");
    Some((account, dir))
}

/// `dir` with `home` written as `~`
fn under_home(dir: &str, home: &Path) -> String {
    match Path::new(dir).strip_prefix(home) {
        Ok(rest) if rest.as_os_str().is_empty() => "~".into(),
        Ok(rest) => format!("~/{}", rest.display()),
        Err(_) => dir.to_string(),
    }
}

/// whether `session` is an interactive client whose pane shows another
/// session, which is left out: the pane is the other entry now
fn client_of_another(session: &Value, shows: &ByPane, records: &Records) -> bool {
    let id = session.get("session_id");
    let shown = or(at(shows, session.get("tmux_pane")).clone(), id.clone());
    record(records, id).is_some_and(|r| r.interactive) && &shown != id
}

/// the first pane showing `session`: its recorded one, then one tagged with
/// it, then any other, which shows it by title; None for none. The tag
/// before the title, since after /clear in an attached job the old pane
/// keeps the title and only the pane the sidebar attached since carries
/// the tag
fn first_pane_showing<'a>(session: &Value, panes: &'a [Pane], shows: &ByPane) -> Option<&'a Pane> {
    let id = session.get("session_id");
    let recorded = session
        .get("tmux_pane")
        .as_str()
        .and_then(|recorded| panes.iter().find(|p| p.id == recorded));
    let tagged = panes.iter().filter(|p| &p.tag == id);
    recorded
        .into_iter()
        .chain(tagged)
        .chain(panes)
        .find(|p| at(shows, &Value::String(p.id.clone())) == id)
}

/// what `by_pane` holds for `pane`, null for none or no pane
fn at<'a>(by_pane: &'a ByPane, pane: &Value) -> &'a Value {
    pane.as_str()
        .and_then(|pane| by_pane.get(pane))
        .unwrap_or(&Value::Null)
}

/// session `id`'s record, if it has one
fn record<'a>(records: &'a Records, id: &Value) -> Option<&'a Record> {
    records.get(id.as_str()?)
}

/// `a // b`: `a` unless it is null or false
fn or(a: Value, b: Value) -> Value {
    if a.truthy() { a } else { b }
}

/// the command listing every pane on the default server, even from inside
/// the sidebar's frame, for `read`. The fields of the format are read by
/// position in `Pane::parse` and in `crustasium-sessions`, and stubbed by
/// `checks/compare-sessions.sh`: change all of them together
pub fn list_panes() -> Command {
    let mut command = Command::new("tmux");
    command
        .args([
            "-u",
            "list-panes",
            "-a",
            "-F",
            "#{pane_id}\t#{@claude_attach}\t#{pane_current_command}\t#{@claude_wait}\t#{window_active}\t#{pane_tty}\t#{pane_title}",
        ])
        .env_remove("TMUX")
        .env_remove("TMUX_PANE");
    command
}

/// the panes `list_panes` printed, those running sudo with its argument list
/// from `processes`
fn panes(listed: &str, processes: &str) -> Vec<Pane> {
    input_lines(listed)
        .map(|line| {
            let mut pane = Pane::parse(line);
            if pane.runs_sudo {
                pane.sudo_args = sudo_args(processes, &pane.tty);
            }
            pane
        })
        .collect()
}

/// every process, a line of its parent's pid, its tty and its argument list:
/// what the shells and the sudo panes are both read from
fn processes() -> String {
    gather::output(Command::new("ps").args(["-A", "-o", "ppid=", "-o", "tty=", "-o", "args="]))
}

/// a line of `processes` apart: its parent's pid, its tty and its argument
/// list, the list's own spacing kept
fn process(line: &str) -> Option<(&str, &str, &str)> {
    let (ppid, rest) = line.trim_start().split_once(' ')?;
    let (tty, args) = rest.trim_start().split_once(' ')?;
    Some((ppid, tty, args.trim_start()))
}

/// sudo's argument list among the lines of `processes` on `tty`
fn sudo_args(processes: &str, tty: &str) -> Option<String> {
    let tty = tty.strip_prefix("/dev/").unwrap_or(tty);
    processes
        .lines()
        .filter_map(process)
        .filter_map(|(_, on, args)| (on == tty).then_some(args))
        .find(|args| {
            let command = args.split(' ').next().unwrap_or_default();
            command == "sudo" || command.ends_with("/sudo")
        })
        .map(String::from)
}

impl Pane {
    /// a line of the list above, its title with Claude Code's status glyph
    /// (idle ✳, working ◐ ◑) taken off and kept
    fn parse(line: &str) -> Pane {
        let fields: Vec<&str> = line.split('\t').collect();
        let title = fields
            .get(6..)
            .map(|rest| rest.join("\t"))
            .unwrap_or_default();
        let glyph = ['✳', '◐', '◑']
            .into_iter()
            .find(|glyph| title.starts_with(&format!("{glyph} ")));
        let title = glyph
            .and_then(|glyph| title.strip_prefix(glyph))
            .and_then(|rest| rest.strip_prefix(' '))
            .unwrap_or(&title)
            .to_string();
        Pane {
            id: fields[0].to_string(),
            tag: fields
                .get(1)
                .map_or(Value::Null, |t| Value::String(t.to_string())),
            runs_claude: fields.get(2) == Some(&"claude"),
            waiting: fields.get(3).is_some_and(|wait| !wait.is_empty()),
            active: fields.get(4) == Some(&"1"),
            title: Value::String(title),
            glyph,
            runs_sudo: fields.get(2) == Some(&"sudo"),
            tty: fields.get(5).copied().unwrap_or_default().to_string(),
            sudo_args: None,
        }
    }
}

/// the lines of `text` as jq's `-R` reads them: a last line with no newline
/// is one, and nothing after a final newline is
fn input_lines(text: &str) -> impl Iterator<Item = &str> {
    text.strip_suffix('\n')
        .unwrap_or(text)
        .split('\n')
        .filter(move |_| !text.is_empty())
}

/// Claude Code's own records (`<pid>.json`), keyed by session id, since
/// their pid need not be the one the hooks record; a later record of an id
/// over an earlier one. None at all if one cannot be parsed or is no object
/// naming its session id in a string, as `crustasium-sessions`' jq then fails;
/// a file that cannot be read is passed over
fn records(dir: &Path) -> Records {
    let mut text = String::new();
    for path in json_files(dir) {
        // cat skips a file it cannot read
        if let Ok(record) = fs::read_to_string(path) {
            text.push_str(&record);
        }
    }
    let Ok(values) = json::parse_stream(&text) else {
        return Records::new();
    };
    values
        .iter()
        .map(|record| match (record, record.get("sessionId")) {
            (Value::Object(_), Value::String(id)) => Some((id.clone(), Record::from(record))),
            // where `crustasium-sessions`' map({(.sessionId): ...}) fails
            _ => None,
        })
        .collect::<Option<Records>>()
        .unwrap_or_default()
}

impl From<&Value> for Record {
    fn from(record: &Value) -> Record {
        Record {
            name: record.get("name").clone(),
            spare: record.get("spare") == &Value::Bool(true),
            interactive: record.get("kind").as_str() == Some("interactive"),
            job_id: record.get("jobId").clone(),
            parked_job_id: record.get("parkedJobId").clone(),
            pid: record.get("pid").clone(),
            cwd: record.get("cwd").clone(),
        }
    }
}

/// the `*.json` files in `dir`, as bash globs them, in byte order: the
/// order bash's collation gives the session ids and pids they are named for
fn json_files(dir: &Path) -> Vec<PathBuf> {
    let Ok(entries) = fs::read_dir(dir) else {
        return Vec::new();
    };
    let mut names: Vec<String> = entries
        .flatten()
        .filter_map(|e| e.file_name().into_string().ok())
        .filter(|name| name.ends_with(".json") && !name.starts_with('.'))
        .collect();
    names.sort();
    names.into_iter().map(|name| dir.join(name)).collect()
}

/// the live sessions' state files, each with `name`, `subagents`,
/// `context`, `repo` and `shells` added, less the spares; a dead session's
/// files are removed. A session is live while its pid is: the record's
/// where there are records, since a background job's hooks run under the
/// `claude daemon`, so its state file can hold the daemon's pid, which
/// outlives the job; a session missing from the records has ended. Its
/// shells are the ones `shells_by_parent` counts under that pid. A session
/// whose own transcript ends in an interrupt has its turn closed: Claude Code
/// fires no Stop for a turn the user interrupts
fn live_sessions(
    dir: &Path,
    records: &Records,
    shells_by_parent: &HashMap<String, usize>,
    home: &Path,
) -> Vec<Value> {
    let mut sessions = Vec::new();
    for path in json_files(dir) {
        let name = path.file_name().unwrap_or_default().to_string_lossy();
        let Some(id) = name
            .strip_suffix(".json")
            .filter(|id| !id.ends_with(".context"))
        else {
            continue;
        };
        let id = id.to_string();
        let text = fs::read_to_string(&path).unwrap_or_default();
        // jq reads no further than a file it cannot parse
        let Ok(states) = json::parse_stream(&text) else {
            break;
        };
        // jq passes over a state that is no object
        for mut state in states.into_iter().filter(|s| matches!(s, Value::Object(_))) {
            let pid = liveness_pid(&state, &id, records);
            if !alive(pid) {
                remove_session(dir, &id);
                continue;
            }
            let shells = shells_by_parent.get(&pid.text()).copied().unwrap_or(0);
            let own = record(records, state.get("session_id"));
            if own.is_some_and(|r| r.spare) {
                continue;
            }
            add_fields(&mut state, dir, &id, own, home);
            if turn_interrupted(&state, &id, home) {
                close_turn(&mut state);
            }
            state.set("shells", Value::Number(shells.to_string()));
            sessions.push(state);
        }
    }
    sessions
}

/// the pid session `id` lives by: its record's where there are records,
/// else its state file's. A pi session has no record, so lives by its state
/// file's
fn liveness_pid<'a>(state: &'a Value, id: &str, records: &'a Records) -> &'a Value {
    if records.is_empty() || Agent::of(state).lives_by_own_pid() {
        state.get("pid")
    } else {
        records.get(id).map_or(&Value::Null, |r| &r.pid)
    }
}

/// removes session `id`'s state file, context file and subagents
fn remove_session(dir: &Path, id: &str) {
    for name in [
        format!("{id}.json"),
        format!("{id}.context.json"),
        format!("{id}.agents"),
    ] {
        remove(&dir.join(name));
    }
}

/// adds `name` (its record's, else its status line's), `subagents`,
/// `context` and `repo` to session `id`'s `state`. The repo is of the
/// directory the session started in, its record's cwd, else of the state's
/// cwd, where it is now; null for neither
fn add_fields(state: &mut Value, dir: &Path, id: &str, record: Option<&Record>, home: &Path) {
    let context = context(dir, id);
    let own_name = record.map_or(Value::Null, |r| r.name.clone());
    let started_in = record.and_then(|r| r.cwd.as_str());
    let repo = match started_in.or(state.get("cwd").as_str()) {
        Some(cwd) if !cwd.is_empty() => Value::String(repo(cwd, home)),
        _ => Value::Null,
    };
    state.set("name", or(own_name, context.get("name").clone()));
    state.set(
        "subagents",
        Value::Number(subagents(dir, id, home).to_string()),
    );
    state.set("context", context);
    state.set("repo", repo);
}

/// the repo root directory `cwd` is in, as `crustasium` names tmux
/// sessions: a linked worktree's main checkout, a subdirectory's top level,
/// and `cwd` itself outside a repo; `home` as `~`. Read from the .git files
/// rather than asked of git, which this would run for every session every
/// second
fn repo(cwd: &str, home: &Path) -> String {
    let mut dir = Path::new(cwd);
    let root = loop {
        let git = dir.join(".git");
        if git.is_dir() {
            break dir.to_path_buf();
        }
        if git.is_file() {
            // a worktree's .git names its gitdir in its main checkout's .git;
            // a submodule's, one under its superproject's, which is no
            // checkout
            let text = fs::read_to_string(&git).unwrap_or_default();
            let gitdir = text.split_whitespace().nth(1).unwrap_or_default();
            break match gitdir.split_once("/.git/worktrees/") {
                Some((main, _)) if main.starts_with('/') => PathBuf::from(main),
                _ => dir.to_path_buf(),
            };
        }
        match dir.parent() {
            Some(parent) => dir = parent,
            None => break PathBuf::from(cwd),
        }
    };
    match root.strip_prefix(home) {
        Ok(rest) if rest.as_os_str().is_empty() => "~".into(),
        Ok(rest) => format!("~/{}", rest.display()),
        Err(_) => root.display().to_string(),
    }
}

/// whether process `pid` is running, as `kill -0` tells; false for no pid
pub fn alive(pid: &Value) -> bool {
    unsafe extern "C" {
        fn kill(pid: i32, signal: i32) -> i32;
    }
    let pid = match pid {
        Value::Number(n) | Value::String(n) => n.parse::<i32>().ok(),
        _ => None,
    };
    // SAFETY: signal 0 only checks that the process exists and may be
    // signalled
    pid.is_some_and(|pid| unsafe { kill(pid, 0) } == 0)
}

/// removes the file or directory at `path`, as `rm -rf`
fn remove(path: &Path) {
    if path.is_dir() && !path.is_symlink() {
        let _ = fs::remove_dir_all(path);
    } else {
        let _ = fs::remove_file(path);
    }
}

/// session `id`'s status line record, or null
fn context(dir: &Path, id: &str) -> Value {
    fs::read_to_string(dir.join(format!("{id}.context.json")))
        .ok()
        .and_then(|text| json::parse_stream(&text).ok())
        .and_then(|mut values| values.pop())
        .unwrap_or(Value::Null)
}

/// {parent pid: its Bash tool commands} over this host: each runs as a
/// direct child of its session's Claude Code process, as `<shell> -c source
/// <claude config dir>/shell-snapshots/…`, which nothing else it starts does.
/// Keyed by the pid's text, as `crustasium-sessions` compares them
fn shells_by_parent(processes: &str) -> HashMap<String, usize> {
    let mut counts = HashMap::new();
    for parent in processes.lines().filter_map(shell_parent) {
        *counts.entry(parent).or_insert(0) += 1;
    }
    counts
}

/// the parent pid on a line of `processes`, where the line is a
/// Bash tool command's. The shell's name is not matched, since a Mac's Claude
/// Code may run zsh; `bin/crustasium-sessions` matches the same shape
fn shell_parent(line: &str) -> Option<String> {
    let (ppid, _, args) = process(line)?;
    let words: Vec<&str> = args.split_whitespace().collect();
    match words[..] {
        [_, "-c", "source", snapshot, ..] if snapshot.contains("/shell-snapshots/") => {
            Some(ppid.to_string())
        }
        _ => None,
    }
}

/// session `id`'s running subagents: the files in its `.agents`, less
/// dotfiles, less the stopped ones and less those whose recorded pid is gone,
/// which are removed. A marker with no pid is Claude Code's own
fn subagents(dir: &Path, id: &str, home: &Path) -> usize {
    fs::read_dir(dir.join(format!("{id}.agents"))).map_or(0, |entries| {
        entries
            .flatten()
            .filter(|e| !e.file_name().as_encoded_bytes().starts_with(b"."))
            .filter(|e| {
                let pid = fs::read_to_string(e.path()).unwrap_or_default();
                let gone = !pid.trim().is_empty() && !alive(&Value::String(pid.trim().to_string()));
                if gone {
                    remove(&e.path());
                }
                !gone
            })
            .filter(|e| !stopped(home, id, &e.file_name().to_string_lossy()))
            .count()
    })
}

/// whether subagent `marker` of session `id` was stopped rather than
/// finished: Claude Code fires no SubagentStop for one stopped by TaskStop
/// or from the /tasks panel, but its transcript ends in an interrupt. A
/// marker with no transcript is running
fn stopped(home: &Path, id: &str, marker: &str) -> bool {
    transcript(home, id, marker).is_some_and(|t| ends_in_interrupt(&t))
}

/// the transcript of subagent `marker` of session `id`,
/// `~/.claude/projects/*/<id>/subagents/agent-<marker>.jsonl`
fn transcript(home: &Path, id: &str, marker: &str) -> Option<PathBuf> {
    in_projects(home, |project| {
        project
            .join(id)
            .join("subagents")
            .join(format!("agent-{marker}.jsonl"))
    })
}

/// the transcript of session `id` itself, `~/.claude/projects/*/<id>.jsonl`
fn main_transcript(home: &Path, id: &str) -> Option<PathBuf> {
    in_projects(home, |project| project.join(format!("{id}.jsonl")))
}

/// the first file `at` names in a project directory under `~/.claude/projects`
fn in_projects(home: &Path, at: impl Fn(&Path) -> PathBuf) -> Option<PathBuf> {
    fs::read_dir(home.join(".claude/projects"))
        .ok()?
        .flatten()
        .map(|project| at(&project.path()))
        .find(|t| t.is_file())
}

/// whether session `id`, whose `state` holds its main turn open, was
/// interrupted: its own transcript ends in an interrupt. No transcript found
/// is no interrupt
fn turn_interrupted(state: &Value, id: &str, home: &Path) -> bool {
    state.get("turn").truthy() && main_transcript(home, id).is_some_and(|t| ends_in_interrupt(&t))
}

/// closes `state`'s main turn, which leaves it waiting where a wait stands
/// and idle otherwise, as `crustasium-state` derives `state`
fn close_turn(state: &mut Value) {
    let waiting = matches!(state.get("waits"), Value::Array(waits) if !waits.is_empty());
    state.set("turn", Value::Bool(false));
    state.set(
        "state",
        Value::String(if waiting { "waiting" } else { "idle" }.into()),
    );
}

/// whether the transcript at `path` ends in an interrupt: its last user or
/// assistant entry is one
fn ends_in_interrupt(path: &Path) -> bool {
    tail(path)
        .and_then(|text| last_conversation_entry(&text))
        .is_some_and(|entry| is_interrupt(&entry))
}

/// the last user or assistant entry among the lines of `text`: Claude Code
/// appends other entries (`last-prompt`, `cost-state`, `system`) after a
/// turn's last one. A line that is not JSON, as the first of a tail is when
/// the tail starts inside it, is passed over
fn last_conversation_entry(text: &str) -> Option<Value> {
    text.lines()
        .filter_map(|line| json::parse_stream(line).ok()?.into_iter().next())
        .filter(|entry| matches!(entry.get("type").as_str(), Some("user" | "assistant")))
        .last()
}

/// the last bytes of the file at `path`, since transcripts reach tens of MB;
/// none for a file that cannot be read
fn tail(path: &Path) -> Option<String> {
    use std::io::{Read, Seek, SeekFrom};
    // 8 KiB holds the last conversation entry and the entries that follow it
    // (`last-prompt`, `cost-state`)
    const TAIL: u64 = 8192;
    let mut file = fs::File::open(path).ok()?;
    let len = file.metadata().ok()?.len();
    file.seek(SeekFrom::Start(len.saturating_sub(TAIL))).ok()?;
    let mut tail = Vec::new();
    file.read_to_end(&mut tail).ok()?;
    Some(String::from_utf8_lossy(&tail).into_owned())
}

/// whether transcript `entry` is a user entry whose first content text
/// starts with `[Request interrupted by user`; content that is not an array
/// is not one
fn is_interrupt(entry: &Value) -> bool {
    let first_part = match entry.get("message").get("content") {
        Value::Array(parts) => parts.first(),
        _ => None,
    };
    entry.get("type").as_str() == Some("user")
        && first_part
            .and_then(|part| part.get("text").as_str())
            .is_some_and(|text| text.starts_with("[Request interrupted by user"))
}

/// {pane id: the session it shows}. A tagged pane shows its tag, unless that
/// session has a name and the title of the pane names another one: an attach
/// client titles its pane with the title of the conversation, which a
/// resumed job shares with the session it came from, so for a job with no
/// name of its own the title cannot tell the two apart. An untagged Claude
/// pane shows the session its title names, else the one the hooks recorded
/// in it, or the job either parked. The tag before the record, since a
/// `claude attach` client runs its own hooks and records its interactive
/// session in the tagged pane too. A
/// tag naming no live session counts as none: /clear in an attached job
/// gives its conversation a new id, and the pane goes on showing it
fn shows(panes: &[Pane], sessions: &[Value], records: &Records) -> ByPane {
    // the session the hooks recorded in each pane, the last of several
    let recorded: ByPane = sessions
        .iter()
        .filter_map(|s| {
            Some((
                s.get("tmux_pane").as_str()?.to_string(),
                s.get("session_id").clone(),
            ))
        })
        .collect();
    // the one session a title names, by either of its names
    let titled = |pane: &Pane| -> Value {
        let named: Vec<&Value> = sessions
            .iter()
            .filter(|s| s.get("name") == &pane.title || s.get("context").get("name") == &pane.title)
            .map(|s| s.get("session_id"))
            .collect();
        match named.as_slice() {
            [id] if pane.runs_claude => (*id).clone(),
            _ => Value::Null,
        }
    };
    let shown = |pane: &Pane| -> Value {
        let tag_live = sessions.iter().any(|s| s.get("session_id") == &pane.tag);
        let own = names(sessions, &pane.tag, records);
        if !tag_live {
            unparked(
                or(
                    titled(pane),
                    at(&recorded, &Value::String(pane.id.clone())).clone(),
                ),
                sessions,
                records,
            )
        } else if own.is_empty() || own.contains(&&pane.title) {
            pane.tag.clone()
        } else {
            or(titled(pane), pane.tag.clone())
        }
    };
    panes.iter().map(|p| (p.id.clone(), shown(p))).collect()
}

/// the live background job session `id` parked its conversation as, else
/// `id`: starting a new chat while one works parks the working one, and the
/// pane goes on showing it. A parked job since gone counts as none
fn unparked(id: Value, sessions: &[Value], records: &Records) -> Value {
    let Some(job) = record(records, &id)
        .map(|r| &r.parked_job_id)
        .filter(|job| **job != Value::Null)
    else {
        return id;
    };
    sessions
        .iter()
        .map(|s| s.get("session_id"))
        .find(|s| record(records, s).is_some_and(|r| &r.job_id == job))
        .cloned()
        .unwrap_or(id)
}

/// the names session `id` goes by, less the default Claude Code gives a
/// background job (its job id), which is no name at all
fn names<'a>(sessions: &'a [Value], id: &Value, records: &Records) -> Vec<&'a Value> {
    let job = record(records, id).map_or(&Value::Null, |r| &r.job_id);
    sessions
        .iter()
        .filter(|s| s.get("session_id") == id)
        .flat_map(|s| [s.get("name"), s.get("context").get("name")])
        .filter(|name| *name != &Value::Null && *name != job)
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    /// the pane `first_pane_showing` gives session `id` among `panes`, lines as
    /// tmux lists them, where `live` holds the live sessions' JSON and there
    /// are no records
    fn pane_of(id: &str, live: &str, panes: &[&str]) -> Option<String> {
        let sessions = json::parse_stream(live).unwrap();
        let panes: Vec<Pane> = panes.iter().map(|line| Pane::parse(line)).collect();
        let shows = shows(&panes, &sessions, &Records::new());
        let session = sessions
            .iter()
            .find(|s| s.get("session_id").as_str() == Some(id))
            .unwrap();
        first_pane_showing(session, &panes, &shows).map(|p| p.id.clone())
    }

    #[test]
    fn a_session_shown_in_several_panes_has_the_one_tagged_with_it() {
        // /clear in an attached job left %1 tagged with the old id, showing
        // the session by its title, and the sidebar then attached it in %2
        let sessions = r#"{"session_id": "new", "name": "push", "tmux_pane": null}"#;
        let panes = ["%1\told\tclaude\t\t0\t\t✳ push", "%2\tnew\tclaude\t\t1\t\t✳ push"];
        assert_eq!(pane_of("new", sessions, &panes).as_deref(), Some("%2"));
    }

    #[test]
    fn a_session_keeps_its_recorded_pane_before_one_tagged_with_it() {
        let sessions = r#"{"session_id": "s", "name": "push", "tmux_pane": "%2"}"#;
        let panes = ["%1\ts\tclaude\t\t0\t\t✳ push", "%2\t\tclaude\t\t1\t\t✳ push"];
        assert_eq!(pane_of("s", sessions, &panes).as_deref(), Some("%2"));
    }

    fn entry(json: &str) -> Value {
        json::parse_stream(json).unwrap().remove(0)
    }

    #[test]
    fn a_user_entry_reading_interrupted_is_an_interrupt() {
        let interrupt = r#"{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user for tool use]"}]}}"#;
        assert!(is_interrupt(&entry(interrupt)));
    }

    #[test]
    fn an_ordinary_user_entry_is_no_interrupt() {
        let ordinary = r#"{"type":"user","message":{"content":[{"type":"text","text":"carry on"}]}}"#;
        assert!(!is_interrupt(&entry(ordinary)));
    }

    #[test]
    fn content_that_is_a_string_is_no_interrupt() {
        let string = r#"{"type":"user","message":{"content":"[Request interrupted by user]"}}"#;
        assert!(!is_interrupt(&entry(string)));
    }

    #[test]
    fn a_last_entry_longer_than_the_window_is_no_interrupt() {
        let path = std::env::temp_dir().join(format!("long-last-line-{}.jsonl", std::process::id()));
        let padding = "x".repeat(16384);
        let line = format!(
            r#"{{"type":"user","message":{{"content":[{{"type":"text","text":"[Request interrupted by user]{padding}"}}]}}}}"#
        );
        fs::write(&path, format!("{line}\n")).unwrap();
        let counted = ends_in_interrupt(&path);
        fs::remove_file(&path).unwrap();
        assert!(!counted);
    }

    #[test]
    fn entries_after_the_last_conversation_entry_are_passed_over() {
        let text = concat!(
            r#"{"type":"user","message":{"content":"go"}}"#, "\n",
            r#"{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#, "\n",
            r#"{"type":"last-prompt","lastPrompt":"go"}"#, "\n",
            r#"{"type":"cost-state"}"#, "\n",
        );
        assert!(is_interrupt(&last_conversation_entry(text).unwrap()));
    }

    #[test]
    fn a_prompt_after_an_interrupt_is_the_last_conversation_entry() {
        let text = concat!(
            r#"{"type":"user","message":{"content":[{"type":"text","text":"[Request interrupted by user]"}]}}"#, "\n",
            r#"{"type":"user","message":{"content":"again"}}"#, "\n",
            r#"{"type":"last-prompt","lastPrompt":"again"}"#, "\n",
        );
        assert!(!is_interrupt(&last_conversation_entry(text).unwrap()));
    }

    #[test]
    fn closing_a_turn_leaves_idle_or_the_wait_that_stands() {
        let mut idle = entry(r#"{"state":"working","turn":true,"waits":[]}"#);
        close_turn(&mut idle);
        assert_eq!(idle.to_string(), r#"{"state":"idle","turn":false,"waits":[]}"#);
        let mut waiting = entry(r#"{"state":"waiting","turn":true,"waits":["main"]}"#);
        close_turn(&mut waiting);
        assert_eq!(waiting.to_string(), r#"{"state":"waiting","turn":false,"waits":["main"]}"#);
    }

    const LAUNCH: &str = "sudo --set-home --user=agent -- bash -c cd \"$1\" && shift && exec /usr/local/bin/claude \"$@\" bash";

    #[test]
    fn sudo_running_claude_names_its_account_and_directory() {
        let args = format!("{LAUNCH} /home/agent/platform infra");
        assert_eq!(agent_run(&args), Some(("agent", Some("/home/agent/platform infra"))));
        assert_eq!(agent_run("/usr/bin/sudo -u bob -- claude"), Some(("bob", None)));
    }

    #[test]
    fn sudo_running_anything_but_claude_is_not_an_agent_session() {
        assert_eq!(agent_run("sudo --user=agent -- sleep 600"), None);
        assert_eq!(agent_run("sudo -u agent -- tail -f /var/log/claude"), None);
        assert_eq!(agent_run("sudo -u agent -- cat /home/agent/claude"), None);
        assert_eq!(agent_run("sudo -u agent -- tail -f exec claude"), None);
        assert_eq!(agent_run("sudo -u agent -- "), None);
        assert_eq!(agent_run("sudo -u agent -- bash -c ls bash /home/agent/claude"), None);
        assert_eq!(agent_run("ssh host -- claude"), None);
    }

    #[test]
    fn a_pane_with_no_glyph_or_no_sudo_is_not_listed() {
        let pane = |title: &str, sudo: Option<&str>| Pane {
            sudo_args: sudo.map(String::from),
            ..Pane::parse(&format!("%1\t\tsudo\t\t0\t\t{title}"))
        };
        let home = Path::new("/home/glen");
        let args = format!("{LAUNCH} /home/glen/x");
        let listed = other_account_sessions(
            &[pane("✳ a", Some(&args)), pane("a", Some(&args)), pane("✳ a", None)],
            home,
        );
        assert_eq!(listed.len(), 1);
        assert_eq!(listed[0].get("repo").as_str(), Some("~/x"));
        assert_eq!(listed[0].get("state").as_str(), Some("idle"));
    }
}
