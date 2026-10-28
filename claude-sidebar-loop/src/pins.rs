//! The hotkeys the technician gave to repos, which `claude-sidebar
//! pin-shown` writes: `${XDG_STATE_HOME:-~/.local/state}/claude-sidebar/pins`,
//! a line for each hotkey: its number (0 to 9), the repo's ssh host (empty for
//! this one) and the repo as `claude-sessions` gives it, tab-separated. A
//! repo without a line holds no hotkey.

use std::fs;
use std::path::PathBuf;

/// the hotkeys in the order of the hotkey area: 1 to 9, then 0, as the
/// keyboard's row runs
const AREA_ORDER: [usize; 10] = [1, 2, 3, 4, 5, 6, 7, 8, 9, 0];

/// the (ssh host, repo) holding each hotkey, by number; a number is held by
/// one repo, the last of the file's lines naming it
#[derive(Default)]
pub struct Pins([Option<(String, String)>; 10]);

impl Pins {
    /// the pins file's, none where there is no file; a line that is not a
    /// number 0 to 9 and two fields is passed over
    pub fn read() -> Pins {
        Pins::parse(&fs::read_to_string(path()).unwrap_or_default())
    }

    pub fn parse(text: &str) -> Pins {
        let mut pins = Pins::default();
        for line in text.lines() {
            let mut fields = line.split('\t');
            let parsed = (|| {
                let number: usize = fields.next()?.parse().ok().filter(|&n| n < 10)?;
                Some((
                    number,
                    fields.next()?.to_string(),
                    fields.next()?.to_string(),
                ))
            })();
            if let Some((number, host, repo)) = parsed {
                pins.0[number] = Some((host, repo));
            }
        }
        pins
    }

    /// every pin as (number, ssh host, repo), in the order of the hotkey area
    pub fn slots(&self) -> impl Iterator<Item = (usize, &str, &str)> {
        AREA_ORDER.into_iter().filter_map(|number| {
            let (host, repo) = self.0[number].as_ref()?;
            Some((number, host.as_str(), repo.as_str()))
        })
    }

    /// whether `repo` on ssh host `host` holds a hotkey
    pub fn holds(&self, host: &str, repo: &str) -> bool {
        self.slots().any(|(_, h, r)| h == host && r == repo)
    }
}

fn path() -> PathBuf {
    let state_home = std::env::var_os("XDG_STATE_HOME")
        .filter(|v| !v.is_empty())
        .map_or_else(
            || PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(".local/state"),
            PathBuf::from,
        );
    state_home.join("claude-sidebar/pins")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_pins_and_passes_over_lines_it_cannot() {
        let pins = Pins::parse("3\t\t~/dotfiles\n7\tremote-1\t~\n12\t\t~/x\nnope\n4\t\n0\t\t~/z\n");
        assert!(pins.holds("", "~/dotfiles") && pins.holds("remote-1", "~") && pins.holds("", "~/z"));
        assert!(!pins.holds("", "~") && !pins.holds("", "~/x"));
        assert_eq!(pins.slots().count(), 3);
    }

    #[test]
    fn slots_run_from_1_to_9_and_then_0() {
        let pins = Pins::parse("0\t\t~/z\n7\tremote-1\t~\n1\t\t~/a\n4\t\t~/b\n");
        let numbers: Vec<usize> = pins.slots().map(|s| s.0).collect();
        assert_eq!(numbers, [1, 4, 7, 0]);
    }
}
