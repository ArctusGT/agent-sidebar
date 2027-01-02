//! The sound a workstation plays for a session it is not showing: the request
//! sound when one starts waiting, the done sound when its turn closes. `Chime`
//! reads the change between two gathers and says which sound, if any, and
//! knows nothing of audio; `Player` runs the host's player, and is the only
//! part that touches it.

use crate::gather::{Host, Reach, is_shown};
use crate::session::State;
use std::collections::HashMap;
use std::env;
use std::ffi::OsStr;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::thread;

/// the setting that turns the sounds off, as `CLAUDE_SIDEBAR_CHIME=off`;
/// anything else, or unset, leaves them on
const SETTING: &str = "CLAUDE_SIDEBAR_CHIME";

/// ordered so that the louder need is the greater: a request outranks done
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord)]
pub enum Sound {
    /// a session's turn closed
    Done,
    /// a session started waiting
    Request,
}

/// the states the last gather saw, to read the next one's changes from
#[derive(Default)]
pub struct Chime {
    /// each session's state, by its host's heading and its id. A host that
    /// did not answer holds none, so what it reports on coming back, and a
    /// session that is new, is no change. The host's heading is its identity:
    /// `:connect` numbers a name another host holds
    last: HashMap<(String, String), State>,
}

impl Chime {
    /// the sound for what changed since the last gather `hosts`: the request
    /// sound if any session not on show started waiting, else the done sound
    /// if one's turn closed (working to idle), else none. The first call has
    /// nothing to compare with and gives none
    pub fn hear(&mut self, hosts: &[Host]) -> Option<Sound> {
        let mut heard = None;
        let mut states = HashMap::new();
        for host in hosts.iter().filter(|h| h.reach == Reach::Answered) {
            for session in &host.sessions {
                let key = (host.label.clone(), session.id.clone());
                let sound = sound_for(self.last.get(&key).copied(), session.state);
                if !is_shown(session, host.on_show.as_deref()) {
                    heard = heard.max(sound);
                }
                states.insert(key, session.state);
            }
        }
        self.last = states;
        heard
    }
}

/// the sound for a session going from state `before`, if it had one, to `now`:
/// the request sound for starting to wait, done for a turn closing
fn sound_for(before: Option<State>, now: State) -> Option<Sound> {
    match (before?, now) {
        (was, State::Waiting) if was != State::Waiting => Some(Sound::Request),
        (State::Working, State::Idle) => Some(Sound::Done),
        _ => None,
    }
}

/// the file `name` in a directory of `path`, the first that has it
fn in_path(path: &OsStr, name: &str) -> Option<PathBuf> {
    env::split_paths(path)
        .map(|dir| dir.join(name))
        .find(|file| file.is_file())
}

/// the host's audio player, and the files it plays
pub struct Player {
    program: PathBuf,
    request: PathBuf,
    done: PathBuf,
}

impl Player {
    /// the player this host has, `afplay` with the macOS system sounds or
    /// else PipeWire's `pw-play` or Pulse's `paplay` with freedesktop's; none
    /// where the setting is off or the host has no player
    pub fn find() -> Option<Player> {
        if env::var(SETTING).is_ok_and(|v| v == "off") {
            return None;
        }
        let path = env::var_os("PATH")?;
        let on_path = |name: &str| in_path(&path, name);
        if let Some(program) = on_path("afplay") {
            let dir = Path::new("/System/Library/Sounds");
            return Some(Player {
                program,
                request: dir.join("Ping.aiff"),
                done: dir.join("Glass.aiff"),
            });
        }
        let program = on_path("pw-play").or_else(|| on_path("paplay"))?;
        let dir = Path::new("/usr/share/sounds/freedesktop/stereo");
        Some(Player {
            program,
            request: dir.join("message-new-instant.oga"),
            done: dir.join("complete.oga"),
        })
    }

    /// starts the player on `sound`, without waiting for it and silent
    /// whether or not it works
    pub fn play(&self, sound: Sound) {
        let file = match sound {
            Sound::Request => &self.request,
            Sound::Done => &self.done,
        };
        let child = Command::new(&self.program)
            .arg(file)
            .stdin(Stdio::null())
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn();
        if let Ok(mut child) = child {
            thread::spawn(move || child.wait());
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::session::Session;

    fn session(id: &str, pane: &str, state: State) -> Session {
        Session {
            id: id.into(),
            pane: Some(pane.into()),
            cwd: String::new(),
            repo: None,
            name: None,
            state,
            since: None,
            subagents: None,
            account: None,
            shells: 0,
            used_pct: None,
            desktop: false,
            unseen: false,
            active: false,
            agent: crate::session::Agent::Claude,
            provider: None,
        }
    }

    fn host(label: &str, on_show: Option<&str>, sessions: Vec<Session>) -> Host {
        Host {
            label: label.into(),
            ssh_host: String::new(),
            relay: String::new(),
            reach: Reach::Answered,
            on_show: on_show.map(Into::into),
            sessions,
            health: Default::default(),
        }
    }

    /// `hear` over each of `gathers`, each a list of (id, pane, state) of one host
    fn heard(on_show: Option<&str>, gathers: &[&[(&str, &str, State)]]) -> Vec<Option<Sound>> {
        let mut chime = Chime::default();
        gathers
            .iter()
            .map(|g| {
                let sessions = g.iter().map(|&(i, p, s)| session(i, p, s)).collect();
                chime.hear(&[host("local", on_show, sessions)])
            })
            .collect()
    }

    use State::{Idle, Waiting, Working};

    #[test]
    fn the_first_gather_is_silent_whatever_it_finds() {
        let found = [("a", "%1", Waiting), ("b", "%2", Idle)];
        assert_eq!(heard(None, &[&found]), [None]);
    }

    #[test]
    fn a_session_starting_to_wait_requests_and_a_turn_closing_is_done() {
        let one = |s| [("a", "%1", s)];
        assert_eq!(
            heard(
                None,
                &[
                    &one(Working),
                    &one(Waiting),
                    &one(Working),
                    &one(Idle),
                    &one(Idle),
                ]
            ),
            [None, Some(Sound::Request), None, Some(Sound::Done), None]
        );
        assert_eq!(
            heard(None, &[&one(Idle), &one(Waiting)]),
            [None, Some(Sound::Request)]
        );
        // a wait answered by a turn that ends is not a turn closing
        assert_eq!(heard(None, &[&one(Waiting), &one(Idle)]), [None, None]);
    }

    #[test]
    fn the_session_on_show_is_silent() {
        let both = |s| [("a", "%1", s), ("b", "%2", Working)];
        assert_eq!(
            heard(Some("%1"), &[&both(Working), &both(Waiting), &both(Idle)]),
            [None; 3]
        );
        // and the one beside it is not
        assert_eq!(
            heard(Some("%2"), &[&both(Working), &both(Waiting)]),
            [None, Some(Sound::Request)]
        );
    }

    #[test]
    fn several_changes_in_one_gather_play_one_sound_the_request_where_any_waits() {
        let at = |a, b, c| [("a", "%1", a), ("b", "%2", b), ("c", "%3", c)];
        let sounds = heard(
            None,
            &[
                &at(Working, Working, Working),
                &at(Idle, Waiting, Idle),
                &at(Working, Working, Working),
                &at(Idle, Idle, Working),
            ],
        );
        assert_eq!(sounds[1], Some(Sound::Request));
        assert_eq!(sounds[3], Some(Sound::Done));
    }

    #[test]
    fn a_host_coming_back_after_not_answering_is_silent() {
        let mut chime = Chime::default();
        let up = |s| host("far", None, vec![session("a", "%1", s)]);
        assert_eq!(chime.hear(&[up(Working)]), None);
        // down, whatever it still holds; and not yet answered, with none
        let mut down = up(Idle);
        down.reach = Reach::Unreachable;
        assert_eq!(chime.hear(&[down]), None);
        assert_eq!(chime.hear(&[host("far", None, Vec::new())]), None);
        assert_eq!(chime.hear(&[up(Waiting)]), None);
        assert_eq!(chime.hear(&[up(Working)]), None);
        assert_eq!(chime.hear(&[up(Idle)]), Some(Sound::Done));
    }
}
