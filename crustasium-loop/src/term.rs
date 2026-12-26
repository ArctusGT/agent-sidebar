//! The sidebar pane's terminal: raw mode with the alternate screen and SGR
//! mouse reports, the keys and clicks read from it, and its size.

use std::fs::File;
use std::io::{self, Read, Write};
use std::process::{Command, Stdio};

/// what the sidebar's keys and mouse ask for
#[derive(Debug, PartialEq)]
pub enum Input {
    /// the cursor up an item: `Up`, `k`, the wheel up
    Up,
    /// the cursor down an item: `Down`, `j`, the wheel down
    Down,
    Enter,
    Esc,
    /// a left click at screen line `row`, from 1
    Click { row: usize },
}

/// the escape byte, which starts a key sequence or stands alone as Esc
const ESC: u8 = 0x1b;

/// the bytes that end a control sequence, after its parameter bytes
const CSI_FINAL: std::ops::RangeInclusive<u8> = 0x40..=0x7e;

/// the SGR mouse button codes the wheel and a left press report as
const WHEEL_UP: usize = 64;
const WHEEL_DOWN: usize = 65;
const LEFT_PRESS: usize = 0;

/// the inputs in `bytes`, one read of the terminal: keys, and mouse reports
/// as SGR gives them, `CSI < button ; column ; row M`. Other letters, and any
/// other byte, are dropped. An escape ending the read is Esc, and one with
/// a byte after it is Alt and that key, which does nothing; a sequence this
/// does not know is skipped whole, and one cut short by the end of the read
/// ends the parse
pub fn parse(bytes: &[u8]) -> Vec<Input> {
    let mut inputs = Vec::new();
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'k' => inputs.push(Input::Up),
            b'j' => inputs.push(Input::Down),
            b'\r' | b'\n' => inputs.push(Input::Enter),
            ESC if i + 1 == bytes.len() => inputs.push(Input::Esc),
            ESC if bytes[i + 1] == b'[' => {
                let Some(n) = bytes[i + 2..].iter().position(|b| CSI_FINAL.contains(b)) else {
                    break;
                };
                let end = i + 2 + n;
                inputs.extend(csi(&bytes[i + 2..end], bytes[end]));
                i = end;
            }
            // Alt and a key, as a terminal sends them: dropped with its key
            ESC => i += 1,
            _ => {}
        }
        i += 1;
    }
    inputs
}

/// the input of a control sequence with parameter bytes `params` and final
/// byte `last`
fn csi(params: &[u8], last: u8) -> Option<Input> {
    match (params, last) {
        ([], b'A') => Some(Input::Up),
        ([], b'B') => Some(Input::Down),
        ([b'<', report @ ..], b'M') => {
            let mut numbers = std::str::from_utf8(report)
                .ok()?
                .split(';')
                .map(|n| n.parse::<usize>().ok());
            match (numbers.next()??, numbers.next()??, numbers.next()??) {
                (WHEEL_UP, _, _) => Some(Input::Up),
                (WHEEL_DOWN, _, _) => Some(Input::Down),
                (LEFT_PRESS, _, row) => Some(Input::Click { row }),
                _ => None,
            }
        }
        _ => None,
    }
}

/// the pane's terminal while this lives: raw, on the alternate screen with
/// no cursor, no line wrap, and reporting the mouse. Put back as it was when
/// dropped
pub struct Terminal {
    saved: String,
}

/// the modes `Terminal::take` sets: the alternate screen, the cursor hidden,
/// autowrap off, and the mouse reports, in SGR form
const ENTER_MODES: &str = "\x1b[?1049h\x1b[?25l\x1b[?7l\x1b[?1000h\x1b[?1006h";
/// the modes `Terminal::drop` clears, in reverse
const LEAVE_MODES: &str = "\x1b[?1006l\x1b[?1000l\x1b[?7h\x1b[?25h\x1b[?1049l";

impl Terminal {
    /// takes the controlling terminal. Raw mode is `stty`'s, as the layout
    /// of a termios differs by system and stty's does not
    pub fn take() -> io::Result<Terminal> {
        let stty = |args: &[&str]| -> io::Result<String> {
            let out = Command::new("stty")
                .args(args)
                .stdin(File::open("/dev/tty")?)
                .stderr(Stdio::inherit())
                .output()?;
            if out.status.success() {
                Ok(String::from_utf8_lossy(&out.stdout).trim().to_string())
            } else {
                Err(io::Error::other(format!("stty {args:?} failed")))
            }
        };
        let saved = stty(&["-g"])?;
        // from here Drop puts the terminal back
        let terminal = Terminal { saved };
        stty(&["raw", "-echo"])?;
        let mut out = io::stdout();
        out.write_all(ENTER_MODES.as_bytes())?;
        out.flush()?;
        Ok(terminal)
    }
}

impl Drop for Terminal {
    fn drop(&mut self) {
        let mut out = io::stdout();
        let _ = out.write_all(LEAVE_MODES.as_bytes());
        let _ = out.flush();
        if let Ok(tty) = File::open("/dev/tty") {
            let _ = Command::new("stty").arg(&self.saved).stdin(tty).status();
        }
    }
}

/// the rows and columns of the controlling terminal, as its pane has them
pub fn size() -> Option<(usize, usize)> {
    #[repr(C)]
    #[derive(Default)]
    struct Winsize {
        rows: u16,
        cols: u16,
        x_pixels: u16,
        y_pixels: u16,
    }
    unsafe extern "C" {
        fn ioctl(fd: std::ffi::c_int, request: std::ffi::c_ulong, ...) -> std::ffi::c_int;
    }
    #[cfg(target_os = "macos")]
    const TIOCGWINSZ: std::ffi::c_ulong = 0x40087468;
    #[cfg(target_os = "linux")]
    const TIOCGWINSZ: std::ffi::c_ulong = 0x5413;
    use std::os::fd::AsRawFd;
    let tty = File::open("/dev/tty").ok()?;
    let mut size = Winsize::default();
    // SAFETY: TIOCGWINSZ writes one winsize, which `size` is, to a live fd
    let ok = unsafe { ioctl(tty.as_raw_fd(), TIOCGWINSZ, &mut size as *mut Winsize) } == 0;
    (ok && size.cols > 0 && size.rows > 0).then_some((size.rows as usize, size.cols as usize))
}

/// reads the terminal, handing `each` the inputs of every read, until it ends
pub fn read_inputs(mut each: impl FnMut(Input)) {
    let Ok(mut tty) = File::open("/dev/tty") else {
        return;
    };
    let mut buf = [0; 256];
    loop {
        match tty.read(&mut buf) {
            Ok(0) => return,
            Ok(n) => parse(&buf[..n]).into_iter().for_each(&mut each),
            Err(err) if err.kind() == io::ErrorKind::Interrupted => {}
            Err(_) => return,
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use Input::*;

    #[test]
    fn keys_move_the_cursor_and_enter_and_escape_are_themselves() {
        assert_eq!(parse(b"\x1b[A\x1b[Bkj\r"), [Up, Down, Up, Down, Enter]);
        assert_eq!(parse(b"\x1b"), [Esc]);
    }

    #[test]
    fn alt_and_a_key_is_not_esc_and_the_key() {
        assert!(parse(b"\x1bn\x1bj").is_empty());
        assert_eq!(parse(b"\x1bn\x1b"), [Esc]);
    }

    #[test]
    fn other_letters_and_sequences_change_nothing() {
        assert!(parse(b"qxz/ \x03\x1b[5~\x1bj\x1b[1;5C").is_empty());
    }

    #[test]
    fn the_wheel_moves_the_cursor_and_a_left_press_clicks() {
        assert_eq!(parse(b"\x1b[<64;5;3M\x1b[<65;5;3M"), [Up, Down]);
        assert_eq!(parse(b"\x1b[<0;10;7M"), [Click { row: 7 }]);
    }

    #[test]
    fn a_release_a_drag_and_another_button_do_nothing() {
        assert!(parse(b"\x1b[<0;10;7m\x1b[<32;10;7M\x1b[<2;10;7M\x1b[<0;10;7").is_empty());
    }

    #[test]
    fn a_read_holding_several_inputs_gives_each() {
        assert_eq!(parse(b"j\x1b[<0;1;2Mk"), [Down, Click { row: 2 }, Up]);
    }
}
