//! `crustasium` starts this as one of its loops; see `USAGE`.

mod chime;
mod frames;
mod gather;
mod item;
mod json;
mod pins;
mod screen;
mod serve;
mod session;
mod sessions;
mod term;

use chime::{Chime, Player};
use frames::{FRAME_COUNT, View};
use gather::{Host, Polls, Wake};
use item::{Frame, Item};
use screen::{GUTTER, Screen};
use serve::{Gather, Serve, Sidebar};
use std::fs::{self, OpenOptions};
use std::io::{self, BufRead, BufReader, Write};
use std::process::{Command, Stdio};
use std::path::{Path, PathBuf};
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use term::{Input, Terminal};
use std::thread;
use std::time::{Duration, Instant, SystemTime};

const USAGE: &str = "\
crustasium-loop CACHE: gather the sidebar's sessions every second, or
at once on a line through the fifo CACHE/kick, render each gather's first
frame into CACHE/rows.0 and the sessions the rows leave out as stale into
CACHE/stale, each written only when it changes, and draw them on the terminal
it runs in, the sidebar's pane, 8 frames a second while a Clawd moves, 2 while
only sleeping ones do. A line `pos N` through the fifo puts the cursor on
item N, from 1, and a line `close` runs `crustasium close-entry` for the
entry under it. The loop owns the terminal: Up, Down, k, j and the wheel move
the cursor, Enter or a click runs `crustasium jump` for the entry
(CLAUDE_SIDEBAR_SELF, the script's path), Esc focuses the frame's right pane,
and other keys do nothing. Once it has written the first gather's rows it
makes CACHE/ready.
Between two gathers, a session not in the frame's right pane that starts waiting
plays a request sound and one whose turn closes a done sound, once however many
changed, through afplay, pw-play or paplay, whichever the host has first;
CLAUDE_SIDEBAR_CHIME=off turns them off.
crustasium starts it; it runs until killed or its terminal closes.
crustasium-loop rows: gather once and print the list, as it is drawn.
crustasium-loop frames: gather once and print every frame of its animation,
each followed by \\x1c.
crustasium-loop hosts: print the hosts file's hosts, one line each, fields
split by \\x1f: name, ssh host, and 0 where it says login = false, else 1.
crustasium-loop standings: gather once, as rows does, and print the same lines,
each followed by the host's standing (behind, ahead, diverged, not-checkout or
unknown; empty where it matches or did not answer) and 1 where an update left
its install unfinished, else 0. What `crustasium update` reads.
crustasium-loop sessions: print this host's sessions, as crustasium-sessions
does.
A gather reads this host's sessions from the state files in
${XDG_STATE_HOME:-~/.local/state}/crustasium, Claude Code's records in
~/.claude/sessions and the default tmux server's panes, removing a dead
session's files, as crustasium-sessions does. Each host the hosts file lists,
CLAUDE_SIDEBAR_HOSTS or crustasium/hosts.toml in
${XDG_CONFIG_HOME:-~/.config}, is polled on its own with crustasium-sessions over
ssh, and a gather reads its latest answer and never waits on ssh; `rows`
polls each once and waits for all. The list is drawn the width of the
terminal, a context line red at CLAUDE_CTX_WARN percent (default 50), the
repos holding a hotkey listed first and numbered by it, from ${XDG_STATE_HOME:-~/.local/state}/crustasium/pins, which
`crustasium pin-shown` writes.";

/// 8 frames a second; with only sleepers moving, a tick steps `POSE_FRAMES`
/// frames and comes that many frame times apart, 2 a second
const TICK: Duration = Duration::from_millis(125);

/// how long `gathering` waits for a kick or an answer after a gather before
/// the next, and how long a remote's poll waits for a kick after it ended
const GATHER_EVERY: Duration = Duration::from_secs(1);

/// what ends each frame `frames` prints
const FRAME_END: u8 = 0x1c;

/// the rows and columns taken for a terminal that cannot be sized
const NO_TERMINAL_SIZE: (usize, usize) = (24, 80);

fn main() {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let [arg] = args.as_slice() else {
        eprintln!("{USAGE}");
        std::process::exit(2);
    };
    match arg.as_str() {
        "--help" => println!("{USAGE}"),
        "sessions" => {
            let panes = gather::output(&mut sessions::list_panes());
            for session in sessions::read(&sessions::Sources::from_env(), &panes) {
                println!("{session}");
            }
        }
        "hosts" => print_bytes(gather::hosts_table().as_bytes()),
        "standings" => print_bytes(gather::standings_table().as_bytes()),
        "rows" => {
            let rows = render(&gather::gather(), &view_for(warn_level()), 1);
            print_bytes(&rows[0].bytes);
        }
        "frames" => {
            let frames = render(&gather::gather(), &view_for(warn_level()), FRAME_COUNT);
            let ended: Vec<u8> = frames
                .iter()
                .flat_map(|frame| frame.bytes.iter().copied().chain([FRAME_END]))
                .collect();
            print_bytes(&ended);
        }
        cache => run(
            Cache {
                dir: PathBuf::from(cache),
            },
            warn_level(),
        ),
    }
}

/// prints `bytes`, exiting 1 where they cannot be written
fn print_bytes(bytes: &[u8]) {
    if let Err(err) = io::stdout().write_all(bytes) {
        eprintln!("crustasium-loop: {err}");
        std::process::exit(1);
    }
}

/// takes the terminal and runs the loop on it until the terminal closes:
/// gathering, input and the pane
fn run(cache: Cache, warn: f64) {
    let (send, events) = mpsc::channel();
    let (wake, wakes) = mpsc::channel();
    if let Err(err) = kicks(&cache.dir, send.clone(), wake.clone()) {
        eprintln!("crustasium-loop: {}/kick: {err}", cache.dir.display());
        std::process::exit(1);
    }
    let terminal = match Terminal::take() {
        Ok(terminal) => terminal,
        Err(err) => {
            eprintln!("crustasium-loop: the terminal: {err}");
            std::process::exit(1);
        }
    };
    let gathering_send = send.clone();
    let polls = Polls::new(GATHER_EVERY, wake, {
        let cache = cache.clone();
        move || cache.jumped()
    });
    let player = Player::find();
    thread::spawn(move || gathering(&polls, warn, &wakes, &gathering_send, player));
    thread::spawn(move || {
        term::read_inputs(|input| {
            let _ = send.send(Event::Input(input));
        });
        let _ = send.send(Event::Closed);
    });
    let dir = cache.dir.clone();
    serve(Serve::new(Pane::new(cache)), &events, &dir);
    drop(terminal);
}

/// what a gather's frames and stale list are rendered for: this terminal, now,
/// a context line red at `warn` percent
fn view_for(warn: f64) -> View {
    View {
        width: line_width(),
        warn,
        now: SystemTime::now()
            .duration_since(SystemTime::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs() as i64),
        pins: pins::Pins::read(),
    }
}

/// the first `count` frames of a gather's `hosts`, rendered for `view`
fn render(hosts: &[Host], view: &View, count: usize) -> Vec<Frame> {
    frames::render(hosts, view, count)
        .into_iter()
        .map(|rows| Frame::new(rows.into_bytes()))
        .collect()
}

/// CLAUDE_CTX_WARN, 50 when unset or empty, as bash's `${CLAUDE_CTX_WARN:-50}`;
/// exits if it is no number
fn warn_level() -> f64 {
    match std::env::var("CLAUDE_CTX_WARN") {
        Ok(w) if !w.is_empty() => w.parse().unwrap_or_else(|_| {
            eprintln!("crustasium-loop: CLAUDE_CTX_WARN is not a number");
            std::process::exit(1);
        }),
        _ => 50.0,
    }
}

/// the columns an item's line has in this terminal, past the gutter; read on
/// each render, so the lines follow a resize
fn line_width() -> i64 {
    term::size().map_or(NO_TERMINAL_SIZE.1, |(_, cols)| cols) as i64 - GUTTER as i64
}

/// hands `serve` each gather, its first frame and stale list written to the
/// cache `dir` in the same step, each input, and while a Clawd moves each tick
/// between; returns when the terminal closes
fn serve(mut serve: Serve<Pane>, events: &Receiver<Event>, dir: &Path) {
    let mut next_tick = Instant::now();
    let mut ready = false;
    // what `crustasium`'s `pick`, `jump` and `pin-shown`, and the picker, read
    let mut rows = CacheFile::new(dir.join("rows.0"));
    let mut stale = CacheFile::new(dir.join("stale"));
    loop {
        let interval = tick_every(&serve);
        match next_event(serve.animating(), interval, &mut next_tick, events) {
            Some(Event::Gather(gather)) => {
                // the stale list first, so a session leaving the rows is never in
                // neither file; each write fails on its own
                let stale_written = stale.write(gather.stale.as_bytes());
                let rows_written = rows.write(&gather.frames[0].bytes);
                for err in [stale_written, rows_written]
                    .into_iter()
                    .filter_map(Result::err)
                {
                    eprintln!("crustasium-loop: {err}");
                }
                // once rows.0 is there for `step` and `pick` to read
                if !ready {
                    ready = fs::write(dir.join("ready"), "").is_ok();
                }
                serve.gathered(gather);
                // a stride that shortened is not waited out at the old tick
                next_tick = next_tick.min(Instant::now() + tick_every(&serve));
                // a pane resized since the last draw is drawn at its new size
                serve.sidebar().draw();
            }
            Some(Event::Tick) => serve.tick(),
            Some(Event::Input(input)) => serve.sidebar().input(input),
            Some(Event::Cursor(position)) => serve.sidebar().move_cursor(position),
            Some(Event::Close) => serve.sidebar().close_entry(),
            Some(Event::Closed) | None => return,
        }
    }
}

/// the time between ticks: a frame's time for each frame a tick steps
fn tick_every<S: Sidebar>(serve: &Serve<S>) -> Duration {
    TICK * serve.stride() as u32
}

enum Event {
    Gather(Gather),
    Input(Input),
    /// `crustasium` puts the cursor on item `.0`, from 1
    Cursor(usize),
    /// `crustasium` has the entry under the cursor offered for closing
    Close,
    /// the terminal has ended
    Closed,
    /// made by `next_event`, never sent
    Tick,
}

/// waits for the next event or, while `animating`, for that or the tick at
/// `next_tick`. While not animating, a gather sets `next_tick` `interval` from
/// now. Each tick moves `next_tick` on by `interval`, so a slow redraw does
/// not slow the frame rate; a tick that is behind is dropped and the schedule
/// restarts from now, and a tick that is due goes before any event waiting.
/// None once every sender has gone
fn next_event(
    animating: bool,
    interval: Duration,
    next_tick: &mut Instant,
    events: &Receiver<Event>,
) -> Option<Event> {
    if !animating {
        let event = events.recv().ok()?;
        if matches!(event, Event::Gather(_)) {
            *next_tick = Instant::now() + interval;
        }
        return Some(event);
    }
    let delay = next_tick.saturating_duration_since(Instant::now());
    if !delay.is_zero() {
        match events.recv_timeout(delay) {
            Ok(event) => return Some(event),
            Err(RecvTimeoutError::Timeout) => {}
            Err(RecvTimeoutError::Disconnected) => return None,
        }
    }
    let now = Instant::now();
    *next_tick += interval;
    if *next_tick <= now {
        *next_tick = now + interval;
    }
    Some(Event::Tick)
}

/// the lines `crustasium` sends through the fifo `kick` in the cache
/// `dir`, as they come: a line `pos N` is sent on `events` as the cursor's
/// move to item N, a line `close` as `Event::Close`, and any other line is a
/// kick, which is a `Wake::Kick` sent on `wake`. Opened read and write, so
/// the fifo always has a writer and a read waits for a line rather than
/// seeing end of file
fn kicks(dir: &Path, events: Sender<Event>, wake: Sender<Wake>) -> io::Result<()> {
    let file = OpenOptions::new()
        .read(true)
        .write(true)
        .open(dir.join("kick"))?;
    thread::spawn(move || {
        for line in BufReader::new(file).lines() {
            let Ok(line) = line else {
                return;
            };
            let position = line.strip_prefix("pos ").and_then(|n| n.trim().parse().ok());
            let sent = match position {
                Some(position) => events.send(Event::Cursor(position)).is_ok(),
                None if line == "close" => events.send(Event::Close).is_ok(),
                None => wake.send(Wake::Kick).is_ok(),
            };
            if !sent {
                return;
            }
        }
    });
    Ok(())
}

/// gathers every second, or as soon as a kick comes or a remote's answer
/// changes, and hands each gather to `send`, rendered, with the value `jumped`
/// had before the oldest part of what it shows began, and whether a kick
/// came during it, so what it saw on show may already be gone. The change
/// since the last gather is heard by a `Chime` kept across gathers, and played
/// on `player` when there is one. A kick has every remote poll again at
/// once. A wake during a gather, a kick or an answer, gathers again at once;
/// otherwise the next gather waits for a wake or for `GATHER_EVERY`. Returns once `send`'s receiver is gone
fn gathering(
    polls: &Polls,
    warn: f64,
    wakes: &Receiver<Wake>,
    send: &Sender<Event>,
    player: Option<Player>,
) {
    let mut chime = Chime::default();
    loop {
        drained(wakes, polls); // the wakes this gather answers
        let gathered = polls.gather();
        if let (Some(player), Some(sound)) = (&player, chime.hear(&gathered.hosts)) {
            player.play(sound);
        }
        let view = view_for(warn);
        let frames = render(&gathered.hosts, &view, FRAME_COUNT);
        let stale = frames::stale_list(&gathered.hosts, &view);
        let woken = drained(wakes, polls);
        if send
            .send(Event::Gather(Gather {
                since: gathered.since,
                moved: woken.kicked,
                frames,
                stale,
            }))
            .is_err()
        {
            return;
        }
        if !woken.any {
            // `polls` holds a sender of `wakes`, so it cannot disconnect
            if let Ok(wake) = wakes.recv_timeout(GATHER_EVERY) {
                polls.hear(wake);
            }
        }
    }
}

/// what `drained` found waiting
struct Woken {
    /// a wake of either kind
    any: bool,
    /// one of the wakes is a kick
    kicked: bool,
}

/// empties `wakes` of the wakes waiting, each heard by `polls`
fn drained(wakes: &Receiver<Wake>, polls: &Polls) -> Woken {
    let mut woken = Woken { any: false, kicked: false };
    for wake in wakes.try_iter() {
        woken.any = true;
        woken.kicked |= matches!(wake, Wake::Kick);
        polls.hear(wake);
    }
    woken
}

/// a file of the cache, written only when what it holds changes
struct CacheFile {
    path: PathBuf,
    /// what this loop last wrote to it
    written: Option<Vec<u8>>,
}

impl CacheFile {
    fn new(path: PathBuf) -> CacheFile {
        CacheFile {
            path,
            written: None,
        }
    }

    /// `bytes` as the file, replaced whole, unless it is there and they are
    /// what this loop last wrote
    fn write(&mut self, bytes: &[u8]) -> Result<(), String> {
        if self.written.as_deref() == Some(bytes) && self.path.exists() {
            return Ok(());
        }
        write_replaced(&self.path, bytes)?;
        self.written = Some(bytes.to_vec());
        Ok(())
    }
}

/// `bytes` as the file `path`, replaced whole
fn write_replaced(path: &Path, bytes: &[u8]) -> Result<(), String> {
    let mut new = path.as_os_str().to_owned();
    new.push(".new");
    fs::write(&new, bytes)
        .and_then(|_| fs::rename(&new, path))
        .map_err(|err| format!("{}: {err}", path.display()))
}

/// the file at `path`, or nothing, with the error logged
fn read_logged(path: &Path) -> Vec<u8> {
    fs::read(path).unwrap_or_else(|err| {
        eprintln!("crustasium-loop: {}: {err}", path.display());
        Vec::new()
    })
}

/// the sidebar's cache directory, where `crustasium` leaves the kick
/// fifo, `jumped` and the `moving.*` marks, and this leaves the rows
#[derive(Clone)]
struct Cache {
    dir: PathBuf,
}

impl Cache {
    fn jumped(&self) -> String {
        let jumped = read_logged(&self.dir.join("jumped"));
        String::from_utf8_lossy(&jumped)
            .lines()
            .next()
            .unwrap_or_default()
            .trim()
            .to_string()
    }

    /// a jump marks itself `moving.<pid>` until its client has moved
    fn moving(&self) -> bool {
        fs::read_dir(&self.dir).is_ok_and(|entries| {
            entries
                .flatten()
                .any(|e| e.file_name().as_encoded_bytes().starts_with(b"moving."))
        })
    }
}

/// the sidebar's pane: the screen, drawn on this terminal, and what its
/// keys and mouse do
struct Pane {
    cache: Cache,
    screen: Screen,
    /// the bytes last drawn, so an unchanged screen is not written again
    drawn: Vec<u8>,
}

impl Pane {
    fn new(cache: Cache) -> Pane {
        let (rows, _) = term::size().unwrap_or(NO_TERMINAL_SIZE);
        Pane {
            cache,
            screen: Screen::new(rows),
            drawn: Vec::new(),
        }
    }

    /// draws the screen at the pane's height now, unless it is as it was drawn
    fn draw(&mut self) {
        if let Some((rows, _)) = term::size() {
            self.screen.rows = rows;
        }
        let bytes = self.screen.draw();
        if bytes == self.drawn {
            return;
        }
        let mut out = io::stdout().lock();
        if let Err(err) = out.write_all(&bytes).and_then(|_| out.flush()) {
            eprintln!("crustasium-loop: drawing: {err}");
        }
        self.drawn = bytes;
    }

    fn input(&mut self, input: Input) {
        match input {
            Input::Up => self.step(-1),
            Input::Down => self.step(1),
            Input::Enter => self.jump(),
            Input::Esc => focus_right_pane(),
            Input::Click { row } => {
                if self.screen.click(row) {
                    self.draw();
                    self.jump();
                }
            }
        }
    }

    fn step(&mut self, delta: isize) {
        self.screen.move_by(delta);
        self.draw();
    }

    /// has `crustasium jump` show the entry under the cursor
    fn jump(&self) {
        self.run_on_selected("jump");
    }

    /// has `crustasium close-entry` offer to close the entry under the
    /// cursor
    fn close_entry(&self) {
        self.run_on_selected("close-entry");
    }

    /// runs `crustasium SUBCOMMAND` with the fields of the entry under
    /// the cursor, if there is one
    fn run_on_selected(&self, subcommand: &str) {
        let Some(target) = self.screen.selected() else {
            return;
        };
        let script = std::env::var("CLAUDE_SIDEBAR_SELF").unwrap_or_else(|_| "crustasium".into());
        run_detached(Command::new(script).arg(subcommand).args(target));
    }
}

/// runs `command` without waiting for it, its errors going where this one's
/// do, and reaps it when it ends
fn run_detached(command: &mut Command) {
    match command.stdin(Stdio::null()).stdout(Stdio::null()).spawn() {
        Ok(mut child) => {
            thread::spawn(move || child.wait());
        }
        Err(err) => eprintln!("crustasium-loop: {command:?}: {err}"),
    }
}

/// focuses the frame's right pane, from the sidebar's, which is how the
/// frame's own M-s leaves it
fn focus_right_pane() {
    run_detached(Command::new("tmux").args(["select-pane", "-t", "{right}"]));
}

impl Sidebar for Pane {
    fn jumped(&self) -> String {
        self.cache.jumped()
    }

    fn moving(&self) -> bool {
        self.cache.moving()
    }

    fn show(&mut self, items: &[Item]) {
        self.screen.set_items(items);
        self.draw();
    }

    fn move_cursor(&mut self, position: usize) {
        self.screen.set_cursor(position);
        self.draw();
    }
}

/// A temporary directory for tests, under /tmp, removed when dropped.
#[cfg(test)]
mod tempdir {
    use std::path::{Path, PathBuf};
    use std::sync::atomic::{AtomicU32, Ordering};

    pub struct Dir(PathBuf);

    impl Dir {
        pub fn new() -> Dir {
            static NEXT: AtomicU32 = AtomicU32::new(0);
            let n = NEXT.fetch_add(1, Ordering::Relaxed);
            let path = PathBuf::from(format!("/tmp/csl-{}-{n}", std::process::id()));
            std::fs::create_dir(&path).unwrap();
            Dir(path)
        }

        pub fn path(&self) -> &Path {
            &self.0
        }
    }

    impl Drop for Dir {
        fn drop(&mut self) {
            let _ = std::fs::remove_dir_all(&self.0);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_the_cache_as_crustasium_writes_it() {
        let dir = tempdir::Dir::new();
        let cache = Cache {
            dir: dir.path().into(),
        };
        fs::write(dir.path().join("jumped"), "1760000000.123456-42\n").unwrap();
        assert_eq!(cache.jumped(), "1760000000.123456-42");
        assert!(!cache.moving());
        fs::write(dir.path().join("moving.42"), "").unwrap();
        assert!(cache.moving());
    }

    #[test]
    fn writes_a_cache_file_only_when_it_changes_or_has_gone() {
        use std::os::unix::fs::MetadataExt;
        let dir = tempdir::Dir::new();
        let path = dir.path().join("rows.0");
        fs::write(&path, "an earlier loop's").unwrap();
        let mut file = CacheFile::new(path.clone());
        // a file replaced is a new one, under a new inode
        let inode = || fs::metadata(&path).unwrap().ino();
        let found = inode();
        file.write(b"a").unwrap();
        assert_ne!(inode(), found);
        // held open, so its inode is not given to the next file
        let first = fs::File::open(&path).unwrap();
        file.write(b"a").unwrap();
        assert_eq!(inode(), first.metadata().unwrap().ino());
        file.write(b"b").unwrap();
        assert_eq!(fs::read(&path).unwrap(), b"b");
        fs::remove_file(&path).unwrap();
        file.write(b"b").unwrap();
        assert_eq!(fs::read(&path).unwrap(), b"b");
    }

    #[test]
    fn a_pos_line_through_the_fifo_moves_the_cursor_and_is_no_kick() {
        let dir = tempdir::Dir::new();
        let fifo = dir.path().join("kick");
        let status = Command::new("mkfifo").arg(&fifo).status().unwrap();
        assert!(status.success());
        let (send, events) = mpsc::channel();
        let (wake, wakes) = mpsc::channel();
        kicks(dir.path(), send, wake).unwrap();
        fs::write(&fifo, "\npos 3\npos x\n").unwrap();
        assert!(matches!(events.recv().unwrap(), Event::Cursor(3)));
        assert!(matches!(wakes.recv().unwrap(), Wake::Kick));
        assert!(matches!(wakes.recv().unwrap(), Wake::Kick));
        assert!(wakes.try_recv().is_err());
    }

    #[test]
    fn a_close_line_through_the_fifo_is_the_close_event_and_no_kick() {
        let dir = tempdir::Dir::new();
        let fifo = dir.path().join("kick");
        let status = Command::new("mkfifo").arg(&fifo).status().unwrap();
        assert!(status.success());
        let (send, events) = mpsc::channel();
        let (wake, wakes) = mpsc::channel();
        kicks(dir.path(), send, wake).unwrap();
        fs::write(&fifo, "close\n").unwrap();
        assert!(matches!(events.recv().unwrap(), Event::Close));
        assert!(wakes.try_recv().is_err());
    }

    #[test]
    fn a_tick_schedules_the_next_one_interval_on() {
        for stride in [1, frames::POSE_FRAMES] {
            let interval = TICK * stride as u32;
            let (_send, events) = mpsc::channel();
            let start = Instant::now();
            let mut next_tick = start;
            // the first tick is due at once, the second waits out the interval
            for ticks in 1..=2 {
                let event = next_event(true, interval, &mut next_tick, &events);
                assert!(matches!(event, Some(Event::Tick)));
                assert_eq!(next_tick, start + interval * ticks);
            }
        }
    }

    #[test]
    fn wakes_during_a_gather_are_drained_and_only_a_kick_is_reported_as_one() {
        let (wake, wakes) = mpsc::channel();
        let polls = Polls::new(GATHER_EVERY, wake.clone(), String::new);
        let woken = drained(&wakes, &polls);
        assert!(!woken.any && !woken.kicked);
        wake.send(Wake::Answer).unwrap();
        let woken = drained(&wakes, &polls);
        assert!(woken.any && !woken.kicked);
        wake.send(Wake::Answer).unwrap();
        wake.send(Wake::Kick).unwrap();
        let woken = drained(&wakes, &polls);
        assert!(woken.any && woken.kicked);
        assert!(!drained(&wakes, &polls).any);
    }
}
