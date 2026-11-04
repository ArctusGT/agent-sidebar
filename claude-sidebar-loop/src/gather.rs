//! One gather: every host's sessions, this host's read in-process
//! (`sessions`), each remote host's from its own `claude-sessions` over ssh,
//! all hosts at once, so an unreachable one costs one ssh ConnectTimeout,
//! not more.

use crate::json::{self, Value};
use crate::session::Session;
use crate::sessions::{self, Sources};
use std::path::PathBuf;
use std::process::{Command, Stdio};
use std::thread;

/// ServerAlive drops a master connection to a host gone quiet within 4s,
/// where ConnectTimeout does not reach a call made over an existing master;
/// as `claude-sidebar`'s `ssh_opts`, so both share one master per host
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
    "ControlPath=/tmp/claude-sidebar-%C",
];

/// run on each remote host: its sessions, then \036 and the pane of the client
/// this workstation's `ssh-tmux` relay holds there (the pid held by the host's
/// `@relay_client_<workstation>`, as `claude-sidebar`'s `relay_client` finds
/// it), so another workstation's relay, or the host's own frame, is not taken
/// for it; with ~/.local/bin first on its PATH, as `claude-sidebar`'s
/// `host_ssh` runs its commands
fn remote_command(workstation: &str) -> String {
    format!(
        "PATH=$HOME/.local/bin:$PATH; claude-sessions; printf '\\036'; \
         tmux list-clients -f \"#{{==:#{{client_pid}},$(tmux show -gqv @relay_client_{workstation})}}\" \
         -F '#{{pane_id}}' | head -1"
    )
}

/// this workstation's name as `ssh-tmux` and `claude-sidebar` take it:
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

/// A host's part of a gather, as the sidebar lists it.
pub struct Host {
    /// its heading: `local`, or its name in the hosts file
    pub label: String,
    /// its ssh host; empty for this one
    pub ssh_host: String,
    /// the workstation's tmux session relaying it, named for its heading;
    /// empty for this one
    pub relay: String,
    /// whether it did not answer
    pub down: bool,
    /// its pane the frame's right pane shows, if any
    pub on_show: Option<String>,
    /// its sessions, grouped by repo as `listed` orders them
    pub sessions: Vec<Session>,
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
        Host {
            label: "local".into(),
            ssh_host: String::new(),
            relay: String::new(),
            down: false,
            sessions: listed(sessions, on_show.as_deref()),
            on_show,
        }
    }
}

/// A host the hosts file lists.
#[derive(Default)]
struct Remote {
    /// the host's heading and the name of its relay session
    name: String,
    ssh_host: String,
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

/// every host, this one first
pub fn gather() -> Vec<Host> {
    let on_show = on_show();
    let remotes = remotes();
    let command = remote_command(&workstation());
    thread::scope(|scope| {
        let polls: Vec<_> = remotes
            .iter()
            .map(|remote| (remote, scope.spawn(|| poll(remote, &on_show, &command))))
            .collect();
        let mut hosts = vec![Host::local(
            &on_show,
            sessions::read(&Sources::from_env()),
        )];
        for (remote, poll) in polls {
            hosts.push(poll.join().unwrap_or_else(|_| remote.host(true)));
        }
        hosts
    })
}

/// what the frame's right pane shows, from its pane on the usual tmux and
/// the ssh host its window relays, if it does
fn on_show() -> OnShow {
    let Some(tty) = frame_main_tty() else {
        return OnShow::Nothing;
    };
    let shown = output(
        Command::new("tmux")
            .args(["display", "-p", "-c", &tty, "#{pane_id} #{@ssh_tmux}"])
            .env_remove("TMUX")
            .env_remove("TMUX_PANE"),
    );
    let line = shown.lines().next().unwrap_or_default().trim();
    let (pane, host) = line.split_once([' ', '\t']).unwrap_or((line, ""));
    match (pane, host.trim()) {
        ("", _) => OnShow::Nothing,
        (pane, "") => OnShow::Local {
            shown: pane.to_string(),
            beside: beside(pane),
        },
        (_, host) => OnShow::Relay(host.to_string()),
    }
}

/// the other panes of pane `pane`'s window in the usual tmux, the one last
/// active there first
fn beside(pane: &str) -> Vec<String> {
    let panes = output(
        Command::new("tmux")
            .args(["list-panes", "-t", pane, "-F", "#{pane_last} #{pane_id}"])
            .env_remove("TMUX")
            .env_remove("TMUX_PANE"),
    );
    let mut others: Vec<(&str, &str)> = panes
        .lines()
        .filter_map(|line| line.split_once(' '))
        .filter(|&(_, p)| p != pane)
        .collect();
    // pane_last is 1 for the pane last active in the window; the sort is
    // stable, so the rest keep tmux's order
    others.sort_by_key(|&(last, _)| last != "1");
    others.into_iter().map(|(_, p)| p.to_string()).collect()
}

/// the tty of the frame's right pane, as `claude-sidebar`'s `frame_main`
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

/// the hosts file's path: CLAUDE_SIDEBAR_HOSTS, or claude-sidebar/hosts.toml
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
            .join("claude-sidebar/hosts.toml")
    })
}

/// each `[[host]]` table's `name` and `ssh`, read line by line, indented or
/// not, a quoted string per key
fn parse_remotes(hosts: &str) -> Vec<Remote> {
    let mut remotes = Vec::new();
    for line in hosts.lines().map(str::trim_start) {
        if line.starts_with("[[host]]") {
            remotes.push(Remote::default());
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
    /// the host, with no sessions
    fn host(&self, down: bool) -> Host {
        Host {
            label: self.name.clone(),
            ssh_host: self.ssh_host.clone(),
            relay: self.name.clone(),
            down,
            on_show: None,
            sessions: Vec::new(),
        }
    }
}

/// `remote` as it answers: its sessions, and its pane on show where the
/// frame's right pane shows its relay window; down if ssh failed. One master
/// connection per host, so a poll is not a login
fn poll(remote: &Remote, on_show: &OnShow, command: &str) -> Host {
    let answer = Command::new("ssh")
        .args(SSH_OPTS)
        .args(["-o", "ControlMaster=auto", "-o", "ControlPersist=60"])
        .args([&remote.ssh_host, command])
        .stdin(Stdio::null())
        .stderr(Stdio::null())
        .output();
    let out = match answer {
        Ok(out) if out.status.success() => String::from_utf8_lossy(&out.stdout).into_owned(),
        _ => return remote.host(true),
    };
    // with no \036, both halves are the whole answer, as bash's
    // ${out%%$'\036'*} and ${out#*$'\036'} take it
    let (sessions, client_pane) = out.split_once('\u{1e}').unwrap_or((&out, &out));
    let mut host = remote.host(false);
    if matches!(on_show, OnShow::Relay(h) if *h == remote.ssh_host) {
        host.on_show = Some(client_pane.replace('\n', "")).filter(|p| !p.is_empty());
    }
    // an answer that is not all JSON shows as a host with no sessions
    if let Ok(sessions) = json::parse_stream(sessions) {
        host.sessions = listed(sessions, host.on_show.as_deref());
    }
    host
}

/// a host's `sessions` (the objects `claude-sessions` prints) as the sidebar
/// lists them, desktop app sessions left out unless one has a pane: grouped
/// by repo, `~` first, then the rest of HOME, then the rest, each group in
/// order of its path, case aside. In a group, the one on show in pane
/// `on_show` first, then those whose pane is in the active window of its tmux
/// session, then the others with a pane, then those with none, each
/// in the order `claude-sessions` printed them. One that does not parse is
/// logged and left out
fn listed(sessions: Vec<Value>, on_show: Option<&str>) -> Vec<Session> {
    let mut listed: Vec<Session> = sessions
        .iter()
        .filter_map(|s| {
            Session::parse(s)
                .map_err(|err| eprintln!("claude-sidebar-loop: a session left out: {err}"))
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
        let place = match s.pane.as_deref() {
            Some(pane) if Some(pane) == on_show => 0,
            Some(_) if s.active => 1,
            Some(_) => 2,
            None => 3,
        };
        (group, repo.unwrap_or_default().to_lowercase(), place)
    });
    listed
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_remote_command_finds_the_client_this_workstations_relay_recorded() {
        let command = remote_command("linux-ws");
        assert!(command.contains(
            "-f \"#{==:#{client_pid},$(tmux show -gqv @relay_client_linux-ws)}\""
        ));
        assert!(!command.contains("tmux*"));
    }

    #[test]
    fn a_workstation_name_is_its_first_label_made_safe_for_an_option_name() {
        assert_eq!(sanitized("linux-ws.lan"), "linux-ws");
        assert_eq!(sanitized("glen's mac-1"), "glen_s_mac_1");
        assert_eq!(sanitized(""), "");
        assert_eq!(sanitized("café"), "caf__");
    }

    #[test]
    fn reads_each_host_table_of_the_hosts_file_in_order() {
        let remotes = parse_remotes(
            "# the hosts\n[[host]]\nname = \"remote-1\"\nssh = \"remote-1\"\n\n\
             [[host]]\n  ssh=\"lab-2\"  # the lab\n  name=\"lab\"\n",
        );
        let found: Vec<(&str, &str)> = remotes
            .iter()
            .map(|r| (r.name.as_str(), r.ssh_host.as_str()))
            .collect();
        assert_eq!(found, [("remote-1", "remote-1"), ("lab", "lab-2")]);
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
