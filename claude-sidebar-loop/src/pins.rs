//! The hotkeys the technician gave to repos, which `claude-sidebar
//! pin-shown` writes: `${XDG_STATE_HOME:-~/.local/state}/claude-sidebar/pins`,
//! a line a hotkey of its number (0 to 9), the repo's ssh host (empty for
//! this one) and the repo as `claude-sessions` gives it, tab-separated. A
//! repo without a line holds no hotkey.

use std::collections::HashMap;
use std::fs;
use std::path::PathBuf;

/// {(ssh host, repo): number}
#[derive(Default)]
pub struct Pins(HashMap<(String, String), usize>);

impl Pins {
    /// the pins file's, none where there is no file; a line that is not a
    /// number 0 to 9 and two fields is passed over
    pub fn read() -> Pins {
        Pins::parse(&fs::read_to_string(path()).unwrap_or_default())
    }

    pub fn parse(text: &str) -> Pins {
        let pins = text.lines().filter_map(|line| {
            let mut fields = line.split('\t');
            let number = fields
                .next()?
                .parse()
                .ok()
                .filter(|n| (0..=9).contains(n))?;
            let host = fields.next()?.to_string();
            let repo = fields.next()?.to_string();
            Some(((host, repo), number))
        });
        Pins(pins.collect())
    }

    /// every pin as (number, ssh host, repo), in the order of the hotkey
    /// area: 1 to 9, then 0, as the keyboard's row runs
    pub fn slots(&self) -> Vec<(usize, &str, &str)> {
        let mut slots: Vec<_> = self
            .0
            .iter()
            .map(|((host, repo), &number)| (number, host.as_str(), repo.as_str()))
            .collect();
        slots.sort_by_key(|&(number, host, repo)| ((number + 9) % 10, host, repo));
        slots
    }

    /// whether `repo` on ssh host `host` holds a hotkey
    pub fn holds(&self, host: &str, repo: &str) -> bool {
        self.0.contains_key(&(host.to_string(), repo.to_string()))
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
        assert_eq!(pins.slots().len(), 3);
    }

    #[test]
    fn slots_run_from_1_to_9_and_then_0() {
        let pins = Pins::parse("0\t\t~/z\n7\tremote-1\t~\n1\t\t~/a\n4\t\t~/b\n");
        let numbers: Vec<usize> = pins.slots().iter().map(|s| s.0).collect();
        assert_eq!(numbers, [1, 4, 7, 0]);
    }
}
