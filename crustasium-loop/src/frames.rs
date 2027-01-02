//! The sidebar's frames, rendered from a gather's hosts (`gather`): one
//! NUL-terminated item per host heading or session, the same items in
//! every frame but for Clawd's pose.
//!
//! A session's item is its tab fields: ssh host, pane, relay session,
//! session id, entry number, 1 if it is on show (the frame's right pane
//! shows its pane, or on this host a shell in its window), its repo
//! if it leads one (what `crustasium pin-shown` gives a hotkey to), then
//! its display lines. A header's fields are empty but for its host's ssh host
//! and relay session, which `crustasium new` starts a session with, and, in
//! the repo's field, why a host with no answer has none, which the picker
//! reads; `jump` tells one, or a placeholder, by its having neither pane nor
//! session id.
//! A host's sessions come grouped by repo (`gather`'s `listed`). The first
//! of each group leads it, the rest indented under it.
//! An entry is numbered only where its repo holds a hotkey (`Pins`), on the
//! group's leader, and `pick N` finds entry N by its number field in
//! `rows.0`. The repos holding one come first, above the hosts, in the order
//! of their numbers, each labelled with its host as `host:repo`. One with no
//! session is a placeholder item in its slot: the same fields, no pane or
//! session id, so `pick N` starts a session in its repo.
//! A session idle for `STALE_AFTER` leaves the rows, its host's heading staying,
//! and is listed by `stale_list` instead, unless its repo holds a hotkey: that
//! slot keeps it, and `stale_list` lists it too.
//! Times are in whole minutes, so the rows change only when a session does,
//! or with the frame while a Clawd moves.

use crate::gather::{Host, Reach, Update};
use crate::pins::Pins;
use crate::session::{Number, Session, State};

/// the frames a gather renders: every animation (running, squatting,
/// waiting, checking a watch, sleeping) loops within them, as each one's length
/// divides it
pub const FRAME_COUNT: usize = 48;

/// the frames a sleeping Clawd holds each pose, half a second at 8 frames a
/// second. While only sleepers move, the frames change only every
/// `POSE_FRAMES`, so the loop can step by that many, at 2 a second
pub const POSE_FRAMES: usize = 4;

/// how long a session idles before its Clawd is asleep, in seconds
const SLEEP_AFTER: f64 = 3600.0;

/// how long a session idles, with nothing running, before it leaves the
/// sidebar for the picker, in seconds
const STALE_AFTER: f64 = 24.0 * 3600.0;

/// what the frames are rendered for, besides the sessions
pub struct View {
    /// the columns an item's line has, past the pane's gutter
    pub width: i64,
    /// the context percentage a context line turns red at
    pub warn: f64,
    /// the time, in seconds since the epoch, the times are counted to
    pub now: i64,
    /// the hotkeys given to repos
    pub pins: Pins,
}

// TokyoNight Night as SGR foregrounds: the terminal palette where it has the
// shade (palette N is 30+N, or 90+N-8 for 8..15), hex where it does not
const RED: &str = "31";
const GREEN: &str = "32";
const YELLOW: &str = "33";
const BLUE: &str = "34";
const MAGENTA: &str = "35";
/// palette 8, #414868
const TERMINAL_BLACK: &str = "90";
/// #ff9e64
const ORANGE: &str = "38;2;255;158;100";
/// #737aa2, a grey still seen dimmed, where palette 8 is lost
const DARK5: &str = "38;2;115;122;162";
/// purple, #9d7cd8
const PURPLE: &str = "38;2;157;124;216";
/// shades a bandana takes, clear of the state colours: red, green, blue,
/// magenta, cyan, teal, fg, blue1, blue6
const BANDANA_COLOURS: [&str; 9] = [
    RED,
    GREEN,
    BLUE,
    MAGENTA,
    "36",
    "38;2;115;218;202",
    "38;2;192;202;245",
    "38;2;42;195;222",
    "38;2;180;249;248",
];
/// the background, #1a1b26, that `faded` takes a colour halfway to
const BACKGROUND: [u32; 3] = [26, 27, 38];

/// the shades hosts' headings and labels take in turn, in the order the hosts
/// are listed: the workstation's blue, then cyan, purple, teal. Only purple is
/// a state colour too, of an idle Clawd with shells running
const HOST_COLOURS: [&str; 4] = [BLUE, "36", PURPLE, "38;2;115;218;202"];

/// the shade of the host listed `at`th
fn host_colour(at: usize) -> &'static str {
    HOST_COLOURS[at % HOST_COLOURS.len()]
}

/// the cells an entry under its group's first is moved right by: enough to
/// see, little enough to keep the width
const INDENT: &str = "  ";

/// characters of a session id standing in for an entry with no name
const NAME_ID_LEN: usize = 8;
/// characters of a session id on an entry's status line, enough to name the
/// session in `crustasium-sessions`' output
const STATUS_ID_LEN: usize = 6;

const DIM: &str = "\x1b[2m";
const RESET: &str = "\x1b[0m";

/// whether `session` has idled for `STALE_AFTER`, counted to `now`, with no
/// subagents or shells running: the sidebar leaves it out, unless a slot keeps
/// it, and the picker lists it. A session of another account has no age, so is
/// never stale
fn is_stale(session: &Session, now: i64) -> bool {
    session.state == State::Idle
        && !session.subagents_running()
        && !session.shells_running()
        && session
            .since
            .is_some_and(|since| now as f64 - since >= STALE_AFTER)
}

/// whether `session`'s repo on `host` holds a hotkey
fn slotted(session: &Session, host: &Host, view: &View) -> bool {
    session
        .repo
        .as_deref()
        .is_some_and(|repo| view.pins.holds(&host.ssh_host, repo))
}

/// the sessions of `host` the sidebar lists
fn in_sidebar<'a>(host: &'a Host, view: &'a View) -> impl Iterator<Item = &'a Session> {
    // a slot keeps its stale session, so it shows in the slot and a pick or a
    // jump has a row to land on
    host.sessions
        .iter()
        .filter(|s| !is_stale(s, view.now) || slotted(s, host, view))
}

/// the picker's stale list, oldest first, one line each: ssh host, relay
/// session, pane, session id, repo, name, host heading, the SGR parameters of
/// the colour the sidebar draws it in, whole minutes or hours idle, and 1 if
/// the session is unseen, fields joined by tabs, a name's tabs and newlines
/// turned to spaces. Written beside the rows, for `crustasium`'s picker to
/// read. The rows leave these out, except a session in a slot's repo, which is
/// in both
pub fn stale_list(hosts: &[Host], view: &View) -> String {
    let mut found: Vec<(f64, String)> = Vec::new();
    for (at, host) in hosts.iter().enumerate() {
        for session in host.sessions.iter().filter(|s| is_stale(s, view.now)) {
            let since = session.since.unwrap_or_default();
            let name = session
                .name
                .as_deref()
                .unwrap_or_default()
                .replace(['\t', '\n'], " ");
            let line = [
                &*host.ssh_host as &str,
                &*host.relay,
                session.pane.as_deref().unwrap_or_default(),
                &*session.id,
                session.repo.as_deref().unwrap_or_default(),
                &*name,
                &*host.label,
                host_colour(at),
                &ago(view.now as f64 - since),
                if session.unseen { "1" } else { "" },
            ]
            .join("\t");
            found.push((since, line + "\n"));
        }
    }
    found.sort_by(|a, b| a.0.total_cmp(&b.0));
    found.into_iter().map(|(_, line)| line).collect()
}

/// every frame of `hosts`' items, frame 0 to `frames - 1`, each frame's
/// items one after another: the repos holding a hotkey in the order of their
/// numbers, then each host's heading and the sessions of its other repos
pub fn render(hosts: &[Host], view: &View, frames: usize) -> Vec<String> {
    let clawd = Clawd::new();
    let mut out = vec![String::new(); frames];
    for (number, ssh_host, repo) in view.pins.slots() {
        let Some((at, host)) = hosts
            .iter()
            .enumerate()
            .find(|(_, h)| h.ssh_host == ssh_host)
        else {
            // a host the hosts file no longer lists: the slot shows, with a host
            // and no relay, which no listed remote host has
            let tag = format!("{ssh_host}:");
            placeholder(ssh_host, "", number, repo, &tag, "unknown host", &mut out);
            continue;
        };
        let tag = format!("{}:", paint(&host.label, host_colour(at)));
        let mut group: Vec<&Session> = in_sidebar(host, view)
            .filter(|s| s.repo.as_deref() == Some(repo))
            .collect();
        // a stale session, which only a slot keeps, follows the others, so
        // the hotkey shows a session that is not stale where there is one
        group.sort_by_key(|s| is_stale(s, view.now));
        if group.is_empty() {
            let note = no_answer(host.reach).map_or("no session", |(word, _)| word);
            placeholder(
                &*host.ssh_host,
                &*host.relay,
                number,
                repo,
                &tag,
                note,
                &mut out,
            );
        } else {
            render_group(&group, host, Some(number), &tag, view, &clawd, &mut out);
        }
    }
    for (at, host) in hosts.iter().enumerate() {
        let item = header(host, host_colour(at), view.width);
        for frame in &mut out {
            frame.push_str(&item);
        }
        let unhotkeyed: Vec<&Session> = in_sidebar(host, view)
            .filter(|s| !slotted(s, host, view))
            .collect();
        for group in unhotkeyed.chunk_by(|a, b| a.repo == b.repo) {
            render_group(group, host, None, "", view, &clawd, &mut out);
        }
    }
    out
}

/// appends the items of one repo's `group` of sessions, in order: the first
/// leads it, with `number` and `tag` if it has them, and the rest are indented
/// under it. `tag` is what goes before the repo's name
fn render_group(
    group: &[&Session],
    host: &Host,
    number: Option<usize>,
    tag: &str,
    view: &View,
    clawd: &Clawd,
    frames: &mut [String],
) {
    for (k, session) in group.iter().enumerate() {
        let place = Place {
            number: number.filter(|_| k == 0),
            tag: if k == 0 { tag } else { "" },
            indented: k > 0,
        };
        render_session(session, host, &place, view, clawd, frames);
    }
}

/// appends the item of hotkey `number`'s repo `repo`, which has no session, to
/// each of `frames`: its fields as a session's, but for the pane and session
/// id, and its display lines dimmed, the second saying why with `note`
fn placeholder(
    ssh_host: &str,
    relay: &str,
    number: usize,
    repo: &str,
    tag: &str,
    note: &str,
    frames: &mut [String],
) {
    let fields = [ssh_host, "", relay, "", &number.to_string(), "", repo, ""].join("\t");
    // the picture's 8 cells and a space, as an entry's number follows them
    let item = format!(
        "{fields}{DIM}         {number} {tag}{}\n           {note}{RESET}\0",
        last_part(repo)
    );
    for frame in frames {
        frame.push_str(&item);
    }
}

/// where an entry stands in the list
struct Place<'a> {
    /// its hotkey, on the entry leading a repo that holds one
    number: Option<usize>,
    /// before its repo's name: the host, in the hotkey area
    tag: &'a str,
    /// whether it is under its repo's first entry
    indented: bool,
}

/// appends `session`'s item, at `place`, to each of `frames`
fn render_session(
    session: &Session,
    host: &Host,
    place: &Place,
    view: &View,
    clawd: &Clawd,
    frames: &mut [String],
) {
    let entry = Entry::new(session, host, place, view);
    let (animation, phase) = clawd.animation(session, view.now);
    let palette = Palette::new(session);
    let faint = session.pane.is_none() || place.indented;
    // each distinct pose drawn once, as most repeat across the frames
    // or, standing, are the same in all of them
    let mut drawn: Vec<Option<[String; 3]>> = vec![None; clawd.poses.len()];
    for (k, frame) in frames.iter_mut().enumerate() {
        let pose_id = animation[(phase + k) % animation.len()];
        let picture =
            drawn[pose_id].get_or_insert_with(|| picture(&clawd.poses[pose_id], &palette, faint));
        entry.write(frame, picture);
    }
}

/// a host's heading: its ssh host and relay session, then its label in
/// `colour`, why it has no answer where it has none, how its checkout stands
/// against the workstation's where it differs, the tools it lacks, and its
/// update, with why one failed wrapped to `width` columns on the lines below,
/// then a blank line, so the heading stands apart from the entries
fn header(host: &Host, colour: &str, width: i64) -> String {
    let silent = no_answer(host.reach);
    // the seven fields, then an empty one so the join ends in the tab
    // before the label, as `Entry::new` builds `fields`
    let why = silent.map_or("", |(word, _)| word);
    let fields = [&*host.ssh_host, "", &host.relay, "", "", "", why, ""];
    // paint closes only the colour, so the reset ends the bold
    let mut item = format!(
        "{}{}{RESET}",
        fields.join("\t"),
        paint(&host.label, &format!("1;{colour}"))
    );
    if let Some((word, word_colour)) = silent {
        item += &format!("  {}", paint(word, word_colour));
    }
    if let Some(standing) = host.health.standing {
        item += &format!("  {}", paint(standing.word(), YELLOW));
    }
    if !host.health.missing.is_empty() {
        item += &format!("  {}", paint(&format!("missing {}", host.health.missing.join(", ")), RED));
    }
    match &host.health.update {
        None => {}
        Some(Update::Running) => item += &format!("  {}", paint("updating", YELLOW)),
        Some(Update::Failed(reason) | Update::Unfinished(reason)) => {
            item += &format!("  {}", paint("update failed", RED));
            for line in wrapped(reason, width - INDENT.len() as i64) {
                item += &format!("\n{INDENT}{}", paint(&line, RED));
            }
        }
    }
    // a braille blank (U+2800) for the heading's last line
    item + "\n\u{2800}\0"
}

/// what a heading and a hotkey's empty slot say of a host with no answer, and
/// the colour a heading says it in
fn no_answer(reach: Reach) -> Option<(&'static str, &'static str)> {
    match reach {
        Reach::Answered => None,
        Reach::Unreachable => Some(("unreachable", RED)),
        // no outage, so not in the red
        Reach::NotConnected => Some(("not connected", YELLOW)),
    }
}

/// `text` as lines of up to `width` characters, broken at spaces, and inside a
/// word only where it is longer than a line
fn wrapped(text: &str, width: i64) -> Vec<String> {
    let width = width.max(1) as usize;
    let mut lines: Vec<String> = Vec::new();
    for word in text.split_whitespace() {
        let mut word: Vec<char> = word.chars().collect();
        match lines.last_mut() {
            Some(line) if line.chars().count() + 1 + word.len() <= width => {
                line.push(' ');
                line.extend(&word);
            }
            _ => {
                while word.len() > width {
                    lines.push(word.drain(..width).collect());
                }
                lines.push(word.into_iter().collect());
            }
        }
    }
    lines
}

/// a session's item, less the picture: what goes before and right of each
/// of its three lines
struct Entry {
    /// the tab fields, through the tab before the display lines
    fields: String,
    /// before each line: the cells an entry under its group's first is
    /// moved right by
    indent: &'static str,
    /// dims each line of a session with no pane (a --bg one, or a daemon),
    /// and of one indented under its repo's first, which it would take the
    /// place of when selected as a background one does
    dim: &'static str,
    /// right of the picture on each line: number and repo, name, then
    /// status, the last line also carrying the context line below it
    texts: [String; 3],
}

impl Entry {
    fn new(session: &Session, host: &Host, place: &Place, view: &View) -> Entry {
        let Place {
            number,
            tag,
            indented,
        } = *place;
        let has_pane = session.pane.is_some();
        let indent = if indented { INDENT } else { "" };
        let on_show = host.on_show.is_some() && host.on_show == session.pane;
        let number_text = number.map(|n| n.to_string());
        let fields = [
            host.ssh_host.clone(),
            session.pane.clone().unwrap_or_default(),
            host.relay.clone(),
            session.id.clone(),
            number_text.clone().unwrap_or_default(),
            if on_show { "1" } else { "" }.to_string(),
            if indented {
                String::new()
            } else {
                session.repo.clone().unwrap_or_default()
            },
            String::new(),
        ]
        .join("\t");
        let dim = if has_pane && !indented { "" } else { DIM };
        // the repo the entry is grouped by, its cwd from a host whose
        // crustasium-sessions gives no repo
        let repo = session.repo.as_deref().unwrap_or(&session.cwd);
        // dim after the repo, the provider of a session that is not Claude's
        let label = session
            .label()
            .map(|label| format!(" {DIM}{label}\x1b[22m{dim}"))
            .unwrap_or_default();
        let shown_number = number_text.as_deref().unwrap_or(" ");
        let repo_text = format!(" {shown_number} {tag}{}{label}\n", last_part(repo));
        let name_text = format!(
            "   {}\n",
            session
                .name
                .as_deref()
                .unwrap_or_else(|| short_id(&session.id, NAME_ID_LEN))
        );
        // the status bar's dot after the age, in MAGENTA: clear of every
        // colour the status line gives a state
        let unseen_label = if session.unseen {
            format!(" {}", paint("●", MAGENTA))
        } else {
            String::new()
        };
        // the id's first `STATUS_ID_LEN` characters, dimmed, then back to the
        // entry's own brightness (22 clears dim, which a background entry
        // then resumes)
        // a session of another account shows the account in its place, the
        // id being one the sidebar made up
        let who = match &session.account {
            Some(account) => format!("@{account}"),
            None => short_id(&session.id, STATUS_ID_LEN).to_string(),
        };
        let id_label = format!(" {DIM}{who}\x1b[22m{dim}");
        let state = session.state.word();
        // none for a session of another account, whose last change is unknown
        let age = session
            .since
            .map_or(String::new(), |since| format!(" {}", ago(view.now as f64 - since)));
        // running subagents in the working colour, so an idle session whose
        // subagents are still at work stands out
        let subagents_label = match &session.subagents {
            Some(subagents) if session.subagents_running() => {
                format!("  {}", paint(&format!("+{}", subagents.text), ORANGE))
            }
            _ => String::new(),
        };
        // shells still running once its turn is over, as a dev server it
        // started, in the working colour too; while it works its foreground
        // Bash call is one, and expected
        let shells_label = if session.state != State::Working && session.shells_running() {
            format!("  {}", paint(&format!("${}", session.shells), ORANGE))
        } else {
            String::new()
        };
        let background_label = if has_pane {
            String::new()
        } else {
            format!("  {DIM}background{RESET}")
        };
        let width = view.width - indent.chars().count() as i64;
        let context = context_line(session.used_pct.as_ref(), width, view);
        // reset at the end, or the dim of a background entry leaks into the
        // entries drawn after it
        let status_text = format!(
            "   {state}{age}{unseen_label}{id_label}{subagents_label}{shells_label}{background_label}\n{indent}{dim}{context}{RESET}"
        );
        Entry {
            fields,
            indent,
            dim,
            texts: [repo_text, name_text, status_text],
        }
    }

    /// appends the item, with `picture` left of its lines, to `frame`
    fn write(&self, frame: &mut String, picture: &[String; 3]) {
        frame.push_str(&self.fields);
        for (line, text) in picture.iter().zip(&self.texts) {
            frame.push_str(self.indent);
            frame.push_str(self.dim);
            frame.push_str(line);
            frame.push_str(text);
        }
        frame.push('\0');
    }
}

/// the last part of path `cwd`
fn last_part(cwd: &str) -> &str {
    cwd.rsplit('/').next().unwrap_or_default()
}

/// the first `len` characters of `id`
fn short_id(id: &str, len: usize) -> &str {
    id.char_indices().nth(len).map_or(id, |(end, _)| &id[..end])
}

/// `seconds` as whole minutes or hours
fn ago(seconds: f64) -> String {
    if seconds < 60.0 {
        "<1m".into()
    } else if seconds < 3600.0 {
        format!("{}m", (seconds / 60.0).floor() as i64)
    } else {
        format!("{}h", (seconds / 3600.0).floor() as i64)
    }
}

/// `text` in the colour `sgr`, then back to the default foreground (39)
/// rather than a reset, so a background entry stays dimmed
fn paint(text: &str, sgr: &str) -> String {
    format!("\x1b[{sgr}m{text}\x1b[39m")
}

/// `text` in the foreground `fg` on the background `bg`, both given as
/// foregrounds, then back to the default colours
fn paint_on(text: &str, fg: &str, bg: &str) -> String {
    format!("\x1b[{fg};{}m{text}\x1b[39;49m", as_background(bg))
}

/// foreground `sgr` as the same colour for the background: 3x as 4x, 9x as
/// 10x, 38;2 as 48;2
fn as_background(sgr: &str) -> String {
    match sgr.strip_prefix("38;") {
        Some(rest) => format!("48;{rest}"),
        // the palette shades, all numbers
        None => sgr
            .parse::<u32>()
            .map_or(String::new(), |n| (n + 10).to_string()),
    }
}

/// foreground `sgr` halfway to the background, as Ghostty draws a faint
/// (SGR 2) foreground at its faint-opacity of 0.5; the palette shades as
/// TokyoNight Night sets them
fn faded(sgr: &str) -> String {
    let rgb: Vec<u32> = match sgr.strip_prefix("38;2;") {
        Some(rgb) => rgb.split(';').filter_map(|c| c.parse().ok()).collect(),
        None => match sgr {
            "31" => vec![247, 118, 142],
            "32" => vec![158, 206, 106],
            "33" => vec![224, 175, 104],
            "34" => vec![122, 162, 247],
            "35" => vec![187, 154, 247],
            "36" => vec![125, 207, 255],
            // never taken: only the bandana and body colours are faded
            _ => return sgr.into(),
        },
    };
    let halves: Vec<String> = rgb
        .iter()
        .zip(BACKGROUND)
        .map(|(c, bg)| ((c + bg) / 2).to_string())
        .collect();
    format!("38;2;{}", halves.join(";"))
}

/// context use as a line across the entry, `width` columns with the
/// percentage label at its end: the used share a heavy rule, each cell
/// coloured by how far along the bar it sits, green to red as a full context
/// is the bad end. The rest a light dashed rule in terminal_black. All red at
/// `view.warn`. No record (`pct` none): the whole line terminal_black, with
/// no label
fn context_line(pct: Option<&Number>, width: i64, view: &View) -> String {
    let Some(Number { text, value: share }) = pct else {
        return paint(&"┈".repeat(width.max(0) as usize), TERMINAL_BLACK);
    };
    let share = *share;
    // padded to 4 columns, so bars up to 99% end in the same column
    let label = format!("{:>4}", format!(" {text}%"));
    let cells = width - label.chars().count() as i64;
    let full = (share * cells as f64 / 100.0).round().min(cells as f64) as i64;
    let warned = share >= view.warn;
    let palette: &[&str] = if warned {
        &[RED]
    } else {
        &[GREEN, YELLOW, ORANGE, RED]
    };
    let colours: Vec<&str> = (0..full)
        .map(|cell| palette[(cell as f64 * palette.len() as f64 / cells as f64).floor() as usize])
        .collect();
    // painted a run of one colour at a time
    let used: String = colours
        .chunk_by(|a, b| a == b)
        .map(|run| paint(&"━".repeat(run.len()), run[0]))
        .collect();
    let rest = paint(&"┈".repeat((cells - full).max(0) as usize), TERMINAL_BLACK);
    let label = if warned { paint(&label, RED) } else { label };
    used + &rest + &label
}

/// djb2 of a string, kept under 2^31 as jq, counting in doubles, kept it
fn djb2(s: &str) -> u64 {
    s.chars()
        .fold(5381, |h, c| (h * 33 + c as u64) % 2147483647)
}

/// the colours Clawd is drawn in for a session, by the letters of a pose:
/// B his body, in the colour for its state (working orange, waiting yellow,
/// idle grey, or purple with only shells running), m its bandana, 1 2 3 the
/// bandana's stripes
struct Palette {
    body: &'static str,
    /// main then stripes: four different colours from a stable hash of the
    /// session id, so a session wears the same bandana on every refresh and
    /// from either host. Each pick takes the hash modulo the colours left
    /// and passes the quotient on to the next
    bandana: [&'static str; 4],
}

impl Palette {
    fn new(session: &Session) -> Palette {
        let body = match session.state {
            State::Working => ORANGE,
            State::Waiting => YELLOW,
            State::Idle if session.shells_running() && !session.subagents_running() => PURPLE,
            State::Idle => DARK5,
        };
        let mut hash = djb2(&session.id);
        let mut left = BANDANA_COLOURS.to_vec();
        let bandana = std::array::from_fn(|_| {
            let n = left.len() as u64;
            let pick = left.remove((hash % n) as usize);
            hash /= n;
            pick
        });
        Palette { body, bandana }
    }

    fn colour(&self, letter: u8) -> Option<&'static str> {
        match letter {
            b'B' => Some(self.body),
            b'm' => Some(self.bandana[0]),
            b'1' => Some(self.bandana[1]),
            b'2' => Some(self.bandana[2]),
            b'3' => Some(self.bandana[3]),
            _ => None,
        }
    }
}

/// Clawd in `pose` as three lines of octant cells, 2 pixels wide and 4 tall
fn picture(pose: &Pose, palette: &Palette, faint: bool) -> [String; 3] {
    std::array::from_fn(|line| {
        (0..8)
            .map(|cell| {
                octant(
                    cell_pixels(pose, line, cell).map(|p| palette.colour(p)),
                    faint,
                )
            })
            .collect()
    })
}

/// the 8 pixels of octant cell `cell` on picture line `line`, left to right,
/// top to bottom
fn cell_pixels(pose: &Pose, line: usize, cell: usize) -> [u8; 8] {
    std::array::from_fn(|k| pose[4 * line + k / 2][2 * cell + k % 2])
}

/// the octant for each set of lit pixels in a cell, bit n-1 for pixel n:
/// 1 2 / 3 4 / 5 6 / 7 8. Written out from Unicode names by Python 3.15
/// unicodedata: BLOCK OCTANT-n at U+1CD00 lights the pixels its digits name,
/// and the 26 sets Unicode encodes elsewhere are the quadrants, U+1FB82,
/// U+2582, U+1FB85, U+2586, U+1CEA8, U+1CEAB, U+1CEA3, U+1CEA0, U+1FBE6 and
/// U+1FBE7
const OCTANTS: &str = concat!(
    " 𜺨𜺫🮂𜴀▘𜴁𜴂𜴃𜴄▝𜴅𜴆𜴇𜴈▀",
    "𜴉𜴊𜴋𜴌🯦𜴍𜴎𜴏𜴐𜴑𜴒𜴓𜴔𜴕𜴖𜴗",
    "𜴘𜴙𜴚𜴛𜴜𜴝𜴞𜴟🯧𜴠𜴡𜴢𜴣𜴤𜴥𜴦",
    "𜴧𜴨𜴩𜴪𜴫𜴬𜴭𜴮𜴯𜴰𜴱𜴲𜴳𜴴𜴵🮅",
    "𜺣𜴶𜴷𜴸𜴹𜴺𜴻𜴼𜴽𜴾𜴿𜵀𜵁𜵂𜵃𜵄",
    "▖𜵅𜵆𜵇𜵈▌𜵉𜵊𜵋𜵌▞𜵍𜵎𜵏𜵐▛",
    "𜵑𜵒𜵓𜵔𜵕𜵖𜵗𜵘𜵙𜵚𜵛𜵜𜵝𜵞𜵟𜵠",
    "𜵡𜵢𜵣𜵤𜵥𜵦𜵧𜵨𜵩𜵪𜵫𜵬𜵭𜵮𜵯𜵰",
    "𜺠𜵱𜵲𜵳𜵴𜵵𜵶𜵷𜵸𜵹𜵺𜵻𜵼𜵽𜵾𜵿",
    "𜶀𜶁𜶂𜶃𜶄𜶅𜶆𜶇𜶈𜶉𜶊𜶋𜶌𜶍𜶎𜶏",
    "▗𜶐𜶑𜶒𜶓▚𜶔𜶕𜶖𜶗▐𜶘𜶙𜶚𜶛▜",
    "𜶜𜶝𜶞𜶟𜶠𜶡𜶢𜶣𜶤𜶥𜶦𜶧𜶨𜶩𜶪𜶫",
    "▂𜶬𜶭𜶮𜶯𜶰𜶱𜶲𜶳𜶴𜶵𜶶𜶷𜶸𜶹𜶺",
    "𜶻𜶼𜶽𜶾𜶿𜷀𜷁𜷂𜷃𜷄𜷅𜷆𜷇𜷈𜷉𜷊",
    "𜷋𜷌𜷍𜷎𜷏𜷐𜷑𜷒𜷓𜷔𜷕𜷖𜷗𜷘𜷙𜷚",
    "▄𜷛𜷜𜷝𜷞▙𜷟𜷠𜷡𜷢▟𜷣▆𜷤𜷥█",
);

/// a cell of 8 pixels (colours or none, left to right, top to bottom) as its
/// octant: the first lit pixel is the ink and lights the glyph, and a second
/// colour filling the rest of the cell is its background, closed again (49)
/// so it stops at the cell. A second colour in a cell that is not full is
/// not drawn. Where `faint`, a cell turns faint off (22), draws its colours
/// faded by hand, and turns faint back on, rather than leaving the dimming
/// to SGR 2, which dims only a foreground
fn octant(pixels: [Option<&str>; 8], faint: bool) -> String {
    let lit: Vec<&str> = pixels.iter().flatten().copied().collect();
    let Some(&ink) = lit.first() else {
        return " ".into();
    };
    let background = if lit.len() == 8 {
        lit.iter().copied().find(|&c| c != ink)
    } else {
        None
    };
    let bits = (0..8)
        .filter(|&k| pixels[k] == Some(ink))
        .fold(0, |bits, k| bits | 1 << k);
    let glyph = OCTANTS.chars().nth(bits).unwrap_or(' ').to_string();
    match (background, faint) {
        (None, false) => paint(&glyph, ink),
        (None, true) => format!("\x1b[22m{}{DIM}", paint(&glyph, &faded(ink))),
        (Some(bg), false) => paint_on(&glyph, ink, bg),
        (Some(bg), true) => {
            format!("\x1b[22m{}{DIM}", paint_on(&glyph, &faded(ink), &faded(bg)))
        }
    }
}

/// a picture of Clawd 16 pixels wide and 12 tall, a row of letters each: B
/// body, m bandana, 1 2 3 its stripes, . empty. Drawn as octant cells 2
/// pixels wide and 4 tall, from rows 0, 4 and 8, so each cell keeps to two
/// colours, the empty background counting as one: `octant` draws a cell as
/// one colour and empty, or as two colours and full
type Pose = [[u8; 16]; 12];

fn pose(rows: [&str; 12]) -> Pose {
    rows.map(|row| row.as_bytes().try_into().expect("a pose row is 16 pixels"))
}

/// Clawd standing, as Claude Code 2.1.292 draws him in its banner, open eyes
/// and arms down, with a bandana below his head-top: the ribbon a tail at its
/// end and a drop beside the eyes. Two rows each for head-top, bandana, arms,
/// body and feet; the eyes slits one row tall, under the bandana
const STAND: [&str; 12] = [
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..112233mmmmmm3.",
    "..112233mmmmmm3.",
    "..BB..BBBB..BB22",
    "..BBBBBBBBBBBB22",
    "BBBBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBBBB",
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..B.B......B.B..",
    "..B.B......B.B..",
];

/// Clawd running: body two columns right, slit eyes, both arms swept left,
/// the stripes at the far end of the bandana. Columns 0 to 3 of rows 0 to 3,
/// two octant cells, hold the ribbon streaming left, `RIBBONS[k]` in frame k
/// of 4, each cell in one stripe colour that changes each frame. The eyes
/// glance a pixel with each step, `RUN_EYES[k]`: centre, a pixel right,
/// centre, a pixel right. The feet step left pair down, all up, right pair
/// down, all up
const RUN_BODY: [&str; 10] = [
    "....BBBBBBBBBBBB",
    "....BBBBBBBBBBBB",
    "....mmmmmm332211",
    "....mmmmmm332211",
    "....BB..BBBB..BB",
    ".BB.BBBBBBBBBBBB",
    ".BB.BBBBBBBBBBBB",
    "....BBBBBBBBBBBB",
    ".BBBBBBBBBBBBBBB",
    ".BBBBBBBBBBBBBBB",
];
const RIBBONS: [[&str; 4]; 4] = [
    ["....", "1...", ".133", ".13."],
    [".2..", "2.1.", "2.11", "...."],
    ["....", ".3..", "3322", "...2"],
    ["2..3", ".23.", ".233", "2..."],
];
const RUN_FEET: [[&str; 2]; 4] = [
    [".....B.B....B.B.", ".....B......B..."],
    [".....B.B....B.B.", "................"],
    [".....B.B....B.B.", ".......B......B."],
    [".....B.B....B.B.", "................"],
];
const RUN_EYES: [&str; 4] = [
    "....BBB..BBBB..B",
    "....BBBB..BBBB..",
    "....BBB..BBBB..B",
    "....BBBB..BBBB..",
];

fn run(k: usize) -> Pose {
    let rows: Vec<String> = (0..4)
        .map(|y| format!("{}{}", RIBBONS[k][y], &RUN_BODY[y][4..]))
        .chain([RUN_EYES[k].into()])
        .chain(RUN_BODY[5..].iter().map(|r| r.to_string()))
        .chain(RUN_FEET[k].map(String::from))
        .collect();
    pose(std::array::from_fn(|y| rows[y].as_str()))
}

/// Clawd squatting, down: the head drops a whole cell row, the eyes below
/// the bandana, the arms below the eyes and the feet squashed to one row,
/// while the ribbon is left floating above in one stripe colour. A drop of
/// one or two rows would put the bandana in the eyes cell row, a cell there
/// holding the bandana, the body and the empty eye
const SQUAT: [&str; 12] = [
    "................",
    "...............2",
    "...............2",
    "..............2.",
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..112233mmmmmm..",
    "..112233mmmmmm..",
    "..BB..BBBB..BB..",
    "BBBBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBBBB",
    "..B.B......B.B..",
];

/// halfway down: the head as he stands, as no drop short of a cell row fits
/// the rule, the arms a row lower, the ribbon drop a row longer to fill the
/// cell beside them, and the feet squashed to one row
const CROUCH: [&str; 12] = [
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..112233mmmmmm3.",
    "..112233mmmmmm3.",
    "..BB..BBBB..BB22",
    "..BBBBBBBBBBBB22",
    "..BBBBBBBBBBBB22",
    "BBBBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBBBB",
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..B.B......B.B..",
];

#[derive(Clone, Copy)]
enum Side {
    Centre,
    Left,
    Right,
}

/// a step of Clawd waiting, held `frames` frames: standing, with his eyes, the
/// slits centre or a pixel left or right; his feet, down (`Centre`) or the
/// left or right pair lifted a row; and his left arm, 0 down, 1 half up, 2
/// up beside the eyes, 3 high beside the bandana. Each moves within cells of
/// body and empty alone; the right arm stays down, as above it the ribbon
/// shares its cells
#[derive(Clone, Copy)]
struct Wait {
    frames: usize,
    eyes: Side,
    feet: Side,
    arm: usize,
}

const STILL: Wait = Wait {
    frames: 1,
    eyes: Side::Centre,
    feet: Side::Centre,
    arm: 0,
};

impl Wait {
    fn pose(self) -> Pose {
        let mut rows = STAND.map(String::from);
        rows[4] = match self.eyes {
            Side::Centre => "..BB..BBBB..BB22",
            Side::Left => "..B..BBBB..BBB22",
            Side::Right => "..BBB..BBBB..B22",
        }
        .into();
        match self.feet {
            Side::Centre => {}
            Side::Left => rows[11] = "...........B.B..".into(),
            Side::Right => rows[11] = "..B.B...........".into(),
        }
        // the left arm, at rows 6 and 7 as he stands, moved; last, as the
        // eyes above set all of row 4
        for row in [6, 7] {
            rows[row].replace_range(..2, "..");
        }
        for row in [[6, 7], [5, 6], [4, 5], [2, 3]][self.arm] {
            rows[row].replace_range(..2, "BB");
        }
        pose(rows.each_ref().map(String::as_str))
    }
}

/// a wait, 6 s at 8 frames a second: looking left and right, a stamp, a
/// wave, then standing. The steps add up to 48
fn waiting() -> Vec<Pose> {
    let held = |frames| Wait { frames, ..STILL };
    let eyes = |frames, eyes| Wait {
        frames,
        eyes,
        ..STILL
    };
    let feet = |feet| Wait { feet, ..STILL };
    let arm = |arm| Wait { arm, ..STILL };
    [
        held(4),
        eyes(6, Side::Left),
        held(2),
        eyes(6, Side::Right),
        held(2),
        feet(Side::Left),
        held(2),
        feet(Side::Right),
        held(6),
        arm(1),
        arm(2),
        arm(3),
        arm(2),
        arm(3),
        arm(2),
        arm(3),
        arm(2),
        arm(1),
        held(9),
    ]
    .iter()
    .flat_map(|step| std::iter::repeat_n(step.pose(), step.frames))
    .collect()
}

/// a session's turn over with shells still running, 6 s at 8 frames a
/// second: standing, his left arm up beside his eyes checking a watch,
/// standing, two glances right at what runs, then standing. The steps add up
/// to 48
fn checking_shells() -> Vec<Pose> {
    let held = |frames| Wait { frames, ..STILL };
    let watch = Wait {
        frames: 12,
        eyes: Side::Left,
        arm: 2,
        ..STILL
    };
    let glance = |frames| Wait {
        frames,
        eyes: Side::Right,
        ..STILL
    };
    [
        held(12),
        watch,
        held(4),
        glance(4),
        held(3),
        glance(4),
        held(9),
    ]
    .iter()
    .flat_map(|step| std::iter::repeat_n(step.pose(), step.frames))
    .collect()
}

/// Clawd asleep: a squat with no floating ribbon, slumped, his eyes a pixel
/// each, shut
const SLUMP: [&str; 12] = [
    "................",
    "................",
    "................",
    "................",
    "..BBBBBBBBBBBB..",
    "..BBBBBBBBBBBB..",
    "..112233mmmmmm3.",
    "..112233mmmmmm3.",
    "..BBB.BBBBB.BB..",
    "BBBBBBBBBBBBBBBB",
    "BBBBBBBBBBBBBBBB",
    "..B.B......B.B..",
];

/// the feet row of `SLUMP` as he breathes in, his belly filling the ground
/// between his outer feet
const BREATH_IN: &str = "..B.BBBBBBBB.B..";

/// a `z` three pixels square in the body's colour, its top left at column
/// `x`, row `y`
const Z: [&str; 3] = ["BBB", ".B.", "BBB"];

/// `SLUMP`, breathing in if `breathing_in`, with a `z` whose top left is at
/// column `x`, row `y`, if `z` is `Some((x, y))`
fn slumped(breathing_in: bool, z: Option<(usize, usize)>) -> Pose {
    let mut rows = SLUMP.map(String::from);
    if breathing_in {
        rows[SLUMP.len() - 1] = BREATH_IN.into();
    }
    if let Some((x, y)) = z {
        for (dy, line) in Z.iter().enumerate() {
            for (dx, _) in line.char_indices().filter(|&(_, c)| c == 'B') {
                rows[y + dy].replace_range(x + dx..x + dx + 1, "B");
            }
        }
    }
    pose(rows.each_ref().map(String::as_str))
}

/// sleep, 6 s at 8 frames a second: 12 poses of `POSE_FRAMES` frames, as the
/// slice lists them. Two slumped, then a `z` rises up and off to the right:
/// alone in its first place, then three poses of breathing in as it goes; the
/// `z` gone, one more breathing in; then he breathes out for two slumped
/// poses and rests slumped for three more before the next breath
fn sleeping() -> Vec<Pose> {
    let slump = slumped(false, None);
    [
        slump,                             // 0.0 s
        slump,                             // 0.5
        slumped(false, Some((9, 1))),      // 1.0
        slumped(true, Some((9, 1))),       // 1.5
        slumped(true, Some((11, 0))),      // 2.0
        slumped(true, Some((13, 0))),      // 2.5
        slumped(true, None),               // 3.0, the `z` gone
        slump,                             // 3.5, breathing out
        slump,                             // 4.0, breathing out
        slump,                             // 4.5, at rest from here
        slump,                             // 5.0
        slump,                             // 5.5
    ]
    .into_iter()
    .flat_map(|pose| std::iter::repeat_n(pose, POSE_FRAMES))
    .collect()
}

/// a squat: down and back
fn squat_down() -> [Pose; 4] {
    [pose(CROUCH), pose(SQUAT), pose(SQUAT), pose(CROUCH)]
}

/// every pose Clawd takes, each once, and the animations as indices into
/// them, a pose a frame
struct Clawd {
    poses: Vec<Pose>,
    running: Vec<usize>,
    squatting: Vec<usize>,
    waiting: Vec<usize>,
    waiting_on_subagents: Vec<usize>,
    checking_shells: Vec<usize>,
    sleeping: Vec<usize>,
    standing: Vec<usize>,
}

impl Clawd {
    fn new() -> Clawd {
        let mut poses = Vec::new();
        // an animation's poses as ids into `poses`, adding the new ones
        let mut pose_ids = |animation: Vec<Pose>| -> Vec<usize> {
            animation
                .into_iter()
                .map(|p| {
                    poses.iter().position(|q| *q == p).unwrap_or_else(|| {
                        poses.push(p);
                        poses.len() - 1
                    })
                })
                .collect()
        };
        let running = pose_ids((0..4).map(run).collect());
        // standing a while, then down and back
        let squatting = pose_ids(
            std::iter::repeat_n(pose(STAND), 8)
                .chain(squat_down())
                .collect(),
        );
        let waiting_poses = waiting();
        // a wait with a squat in each of its three longest rests, before the
        // look, between the stamp and the wave, and after the wave, about one
        // every 2 s: for a session waiting while its subagents work
        let mut on_subagents_poses = waiting_poses.clone();
        for at in [0, 25, 40] {
            on_subagents_poses[at..at + 4].copy_from_slice(&squat_down());
        }
        let waiting = pose_ids(waiting_poses);
        let waiting_on_subagents = pose_ids(on_subagents_poses);
        let checking_shells_poses = checking_shells();
        let checking_shells = pose_ids(checking_shells_poses);
        let sleeping = pose_ids(sleeping());
        let standing = pose_ids(vec![pose(STAND)]);
        Clawd {
            poses,
            running,
            squatting,
            waiting,
            waiting_on_subagents,
            checking_shells,
            sleeping,
            standing,
        }
    }

    /// the poses `session` cycles through, as ids into `poses`, a pose a
    /// frame, and its phase into them. Working, he runs, every runner in
    /// step; idle with subagents running, he squats, and with only shells
    /// running, he checks his watch; waiting, he looks about, stamps and
    /// waves, and squats too while subagents run; each squat, check and wait
    /// at its own phase from the session id; idle with nothing running for
    /// over `SLEEP_AFTER` seconds, counted to `now`, he sleeps, at a phase
    /// of whole poses so the sleepers' poses change together on a frame
    /// that is a multiple of `POSE_FRAMES`; otherwise he stands
    fn animation(&self, session: &Session, now: i64) -> (&[usize], usize) {
        let subagents_running = session.subagents_running();
        let phase = || djb2(&session.id) as usize;
        match session.state {
            State::Working => (&self.running, 0),
            State::Idle if subagents_running => (&self.squatting, phase()),
            State::Idle if session.shells_running() => (&self.checking_shells, phase()),
            State::Waiting if subagents_running => (&self.waiting_on_subagents, phase()),
            State::Waiting => (&self.waiting, phase()),
            // a session of another account has no age, so it never sleeps
            State::Idle if session.since.is_some_and(|since| now as f64 - since > SLEEP_AFTER) => {
                // whole poses, so sleepers change pose on the same frames
                (&self.sleeping, phase() / POSE_FRAMES * POSE_FRAMES)
            }
            State::Idle => (&self.standing, 0),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// a host named `label`, whose ssh host and relay are `label` but empty
    /// for the workstation's `local`, with a session in each of `repos`
    fn host_of(label: &str, repos: &[&str]) -> Host {
        let ssh = if label == "local" { "" } else { label };
        let sessions = repos
            .iter()
            .enumerate()
            .map(|(n, repo)| {
                let text = format!(
                    "{{\"session_id\":\"{label}-{n}\",\"tmux_pane\":\"%{n}\",\"repo\":\"{repo}\",\
                     \"state\":\"idle\",\"since\":1,\"subagents\":0}}"
                );
                Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap()
            })
            .collect();
        Host {
            label: label.into(),
            ssh_host: ssh.into(),
            relay: ssh.into(),
            reach: Reach::Answered,
            on_show: None,
            sessions,
            health: Default::default(),
        }
    }

    /// a workstation host with one session, id `id`, named `name` if given
    fn host_with_session(id: &str, name: Option<&str>) -> Host {
        let name = name.map_or(String::new(), |n| format!(",\"name\":\"{n}\""));
        let text = format!(
            "{{\"session_id\":\"{id}\",\"tmux_pane\":\"%1\",\"repo\":\"~/a\",\
             \"state\":\"idle\",\"since\":1,\"subagents\":0{name}}}"
        );
        let mut host = host_of("local", &[]);
        host.sessions =
            vec![Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap()];
        host
    }

    /// the items of frame 0 of `hosts`, rendered with the pins file text
    /// `pins`, each split into its tab fields, with its display lines (field
    /// 7) stripped of their colour codes
    fn items(hosts: &[Host], pins: &str) -> Vec<Vec<String>> {
        let view = View {
            width: 20,
            warn: 50.0,
            now: 0,
            pins: Pins::parse(pins),
        };
        render(hosts, &view, 1)[0]
            .split('\0')
            .filter(|item| !item.is_empty())
            .map(|item| {
                let mut fields: Vec<String> = item.splitn(8, '\t').map(String::from).collect();
                let mut plain = String::new();
                let mut chars = fields[7].chars();
                while let Some(c) = chars.next() {
                    if c == '\x1b' {
                        chars.by_ref().find(|&c| c == 'm');
                    } else {
                        plain.push(c);
                    }
                }
                fields[7] = plain;
                fields
            })
            .collect()
    }

    /// an item's number, repo and the last word of its first display line
    fn summary(item: &[String]) -> String {
        let word = item[7].lines().next().unwrap().split_whitespace().last();
        format!("{}|{}|{}", item[4], item[6], word.unwrap_or_default())
    }

    #[test]
    fn no_entry_is_numbered_without_a_hotkey() {
        let hosts = [host_of("local", &["~", "~/a"]), host_of("remote-1", &["~/b"])];
        assert!(items(&hosts, "").iter().all(|item| item[4].is_empty()));
    }

    #[test]
    fn repos_holding_a_hotkey_are_listed_first_in_number_order_labelled_by_host() {
        let hosts = [
            host_of("local", &["~", "~/a"]),
            host_of("remote-1", &["~/b", "~/c"]),
        ];
        // 4 on the workstation, 1 on remote-1, 0 a repo of remote-1 with no session
        let found = items(&hosts, "4\t\t~/a\n1\tremote-1\t~/c\n0\tremote-1\t~/gone\n");
        let lines: Vec<String> = found.iter().map(|item| summary(item)).collect();
        assert_eq!(
            lines,
            [
                "1|~/c|remote-1:c",
                "4|~/a|local:a",
                "0|~/gone|remote-1:gone",
                "||local",
                "|~|~",
                "||remote-1",
                "|~/b|b",
            ]
        );
        // the placeholder is a session's item without its pane and id, for
        // `pick N` to start a session from
        assert_eq!(
            found[2][..7],
            ["remote-1", "", "remote-1", "", "0", "", "~/gone"]
        );
    }

    #[test]
    fn only_the_leader_of_a_hotkeyed_group_carries_the_host_label() {
        let hosts = [host_of("local", &["~/a", "~/a"])];
        let lines: Vec<String> = items(&hosts, "1\t\t~/a\n")
            .iter()
            .map(|item| summary(item))
            .collect();
        assert_eq!(lines[..2], ["1|~/a|local:a", "||a"]);
    }

    #[test]
    fn a_slot_without_a_session_says_why() {
        let mut down = host_of("remote-1", &[]);
        down.reach = Reach::Unreachable;
        let hosts = [host_of("local", &[]), down];
        let found = items(&hosts, "1\tremote-1\t~/x\n2\t\t~/y\n3\tgone\t~/z\n");
        let notes: Vec<(String, &str)> = found[..3]
            .iter()
            .map(|item| (summary(item), item[7].lines().nth(1).unwrap().trim()))
            .collect();
        assert_eq!(
            notes,
            [
                ("1|~/x|remote-1:x".to_string(), "unreachable"),
                ("2|~/y|local:y".to_string(), "no session"),
                ("3|~/z|gone:z".to_string(), "unknown host"),
            ]
        );
        // an unknown host has no relay, which is how `pick` tells it
        assert_eq!(found[2][..7], ["gone", "", "", "", "3", "", "~/z"]);
    }

    #[test]
    fn a_heading_carries_its_hosts_ssh_host_and_relay_session() {
        let host = Host {
            label: "remote-1".into(),
            ssh_host: "remote-1".into(),
            relay: "remote-1".into(),
            reach: Reach::Answered,
            on_show: None,
            sessions: vec![],
            health: Default::default(),
        };
        let f: Vec<String> = header(&host, BLUE, 40).split('\t').map(String::from).collect();
        assert_eq!(f[..7], ["remote-1", "", "remote-1", "", "", "", ""]);
    }

    #[test]
    fn a_heading_names_how_its_host_stands_and_what_it_lacks() {
        use crate::gather::{Health, Standing};
        let mut host = host_of("remote-1", &[]);
        let plain = |host: &Host| header(host, BLUE, 40).split_once('\n').unwrap().0.split('\t').last().unwrap().replace(RESET, "");
        assert!(!plain(&host).contains("  "));
        host.health = Health { standing: Some(Standing::Behind), missing: vec!["jq".into(), "tmux".into()], ..Health::default() };
        let line = plain(&host);
        assert!(line.contains("behind") && line.contains("missing jq, tmux"));
    }

    #[test]
    fn a_heading_wraps_why_an_update_failed_to_the_width() {
        assert_eq!(wrapped("not on the remote: push", 10), ["not on the", "remote:", "push"]);
        assert_eq!(wrapped("in /a/very/long/path", 8), ["in", "/a/very/", "long/pat", "h"]);
    }

    #[test]
    fn a_slot_without_a_session_and_a_heading_carry_no_id() {
        let hosts = [host_with_session("zq9x7k1234567", None)];
        // the heading, a slot holding no session, then the session's own entry
        let found = items(&hosts, "1\t\t~/gone\n");
        let shown: Vec<bool> = found.iter().map(|item| item[7].contains("zq9x7k")).collect();
        assert_eq!(shown, [false, false, true]);
    }

    #[test]
    fn an_entry_without_a_name_falls_back_to_its_shortened_id() {
        let named = items(&[host_with_session("zq9x7k1234567", Some("build"))], "");
        assert!(named[1][7].lines().nth(1).unwrap().ends_with("   build"));
        let unnamed = items(&[host_with_session("zq9x7k1234567", None)], "");
        assert!(
            unnamed[1][7]
                .lines()
                .nth(1)
                .unwrap()
                .ends_with("   zq9x7k12")
        );
    }

    #[test]
    fn an_entry_shows_its_session_ids_first_six_characters_dimmed_after_its_age() {
        let id = "abcdef0123456789";
        let text = format!(
            "{{\"session_id\":\"{id}\",\"tmux_pane\":\"%1\",\"state\":\"idle\",\
             \"since\":1,\"subagents\":0,\"unseen\":true}}"
        );
        let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
        let view = View {
            width: 20,
            warn: 50.0,
            now: 120,
            pins: Pins::parse(""),
        };
        // the workstation's own session, and a remote host's
        for ssh_host in ["", "remote-1"] {
            let host = Host {
                label: ssh_host.into(),
                ssh_host: ssh_host.into(),
                relay: ssh_host.into(),
                reach: Reach::Answered,
                on_show: None,
                sessions: vec![],
                health: Default::default(),
            };
            let place = Place {
                number: None,
                tag: "",
                indented: false,
            };
            let entry = Entry::new(&session, &host, &place, &view);
            assert!(
                entry.texts[2].starts_with("   idle 1m \x1b[35m●\x1b[39m \x1b[2mabcdef\x1b[22m\n"),
                "{:?}",
                entry.texts[2]
            );
        }
    }

    #[test]
    fn an_unseen_session_carries_the_status_bars_dot_after_its_age() {
        let status_line = |extra: &str| {
            let text = format!(
                "{{\"session_id\":\"1\",\"tmux_pane\":\"%1\",\"state\":\"idle\",\
                 \"since\":1,\"subagents\":0{extra}}}"
            );
            let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
            let view = View {
                width: 20,
                warn: 50.0,
                now: 120,
                pins: Pins::parse(""),
            };
            let host = Host {
                label: "local".into(),
                ssh_host: String::new(),
                relay: String::new(),
                reach: Reach::Answered,
                on_show: None,
                sessions: vec![],
                health: Default::default(),
            };
            let entry = Entry::new(
                &session,
                &host,
                &Place {
                    number: None,
                    tag: "",
                    indented: false,
                },
                &view,
            );
            entry.texts[2].clone()
        };
        let id = " \x1b[2m1\x1b[22m\n";
        assert!(status_line("").starts_with(&format!("   idle 1m{id}")));
        assert!(status_line(",\"unseen\":false").starts_with(&format!("   idle 1m{id}")));
        assert!(
            status_line(",\"unseen\":true")
                .starts_with(&format!("   idle 1m \x1b[35m●\x1b[39m{id}"))
        );
    }

    #[test]
    fn clawd_is_purple_only_while_idle_with_only_shells_running() {
        let body = |state: &str, subagents: u64, shells: u64| {
            let text = format!(
                "{{\"session_id\":\"s1\",\"tmux_pane\":\"%1\",\"state\":\"{state}\",\
                 \"since\":1,\"subagents\":{subagents},\"shells\":{shells}}}"
            );
            let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
            Palette::new(&session).body
        };
        assert_eq!(body("idle", 0, 1), PURPLE);
        assert_eq!(body("idle", 0, 0), DARK5);
        assert_eq!(body("idle", 1, 1), DARK5);
        assert_eq!(body("working", 0, 1), ORANGE);
        assert_eq!(body("waiting", 0, 1), YELLOW);
        assert!(!BANDANA_COLOURS.contains(&PURPLE));
    }

    #[test]
    fn a_session_not_working_shows_its_running_shells() {
        let status_line = |state: &str, extra: &str| {
            let text = format!(
                "{{\"session_id\":\"1\",\"tmux_pane\":\"%1\",\"state\":\"{state}\",\
                 \"since\":1,\"subagents\":0{extra}}}"
            );
            let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
            let view = View {
                width: 20,
                warn: 50.0,
                now: 120,
                pins: Pins::parse(""),
            };
            let host = Host {
                label: "local".into(),
                ssh_host: String::new(),
                relay: String::new(),
                reach: Reach::Answered,
                on_show: None,
                sessions: vec![],
                health: Default::default(),
            };
            let entry = Entry::new(
                &session,
                &host,
                &Place {
                    number: None,
                    tag: "",
                    indented: false,
                },
                &view,
            );
            entry.texts[2].lines().next().unwrap().to_string()
        };
        let id = " \x1b[2m1\x1b[22m";
        let shells = format!("  {}", paint("$2", ORANGE));
        assert_eq!(
            status_line("idle", ",\"shells\":2"),
            format!("   idle 1m{id}{shells}")
        );
        assert_eq!(
            status_line("waiting", ",\"shells\":2"),
            format!("   waiting 1m{id}{shells}")
        );
        assert_eq!(
            status_line("working", ",\"shells\":2"),
            format!("   working 1m{id}")
        );
        assert_eq!(
            status_line("idle", ",\"shells\":0"),
            format!("   idle 1m{id}")
        );
        // a remote host whose crustasium-sessions predates the field
        assert_eq!(status_line("idle", ""), format!("   idle 1m{id}"));
    }

    #[test]
    fn every_pose_keeps_each_cell_to_two_colours() {
        let clawd = Clawd::new();
        for (i, pose) in clawd.poses.iter().enumerate() {
            for line in 0..3 {
                for cell in 0..8 {
                    let mut colours = cell_pixels(pose, line, cell).to_vec();
                    colours.sort();
                    colours.dedup();
                    assert!(
                        colours.len() <= 2,
                        "pose {i}, line {line}, cell {cell}: {:?}",
                        String::from_utf8_lossy(&colours)
                    );
                }
            }
        }
    }

    #[test]
    fn every_animation_loops_within_the_frames() {
        let clawd = Clawd::new();
        for animation in [
            &clawd.running,
            &clawd.squatting,
            &clawd.waiting,
            &clawd.waiting_on_subagents,
            &clawd.checking_shells,
            &clawd.sleeping,
            &clawd.standing,
        ] {
            assert_eq!(FRAME_COUNT % animation.len(), 0);
        }
        assert_eq!(clawd.waiting.len(), 48);
    }

    /// the animation `Clawd::animation` picks for a session in `state`, with
    /// `subagents` and `shells` running, and its phase
    fn animation_of(state: &str, subagents: u64, shells: u64) -> (Vec<usize>, usize) {
        // 99 s idle, well under the hour that puts a session to sleep
        animation_after(state, subagents, shells, 99)
    }

    /// as `animation_of`, for a session that entered `state` `idle_for`
    /// seconds ago, counted from `since` 1 as the JSON below sets it
    fn animation_after(
        state: &str,
        subagents: u64,
        shells: u64,
        idle_for: i64,
    ) -> (Vec<usize>, usize) {
        let text = format!(
            "{{\"session_id\":\"s1\",\"tmux_pane\":\"%1\",\"state\":\"{state}\",\
             \"since\":1,\"subagents\":{subagents},\"shells\":{shells}}}"
        );
        let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
        let clawd = Clawd::new();
        let (animation, phase) = clawd.animation(&session, 1 + idle_for);
        (animation.to_vec(), phase)
    }

    /// a host with a session idle for each of `idle_for` seconds, as `now` 1_000_000
    /// counts it, session `s{n}` in pane `%{n}`, each with `subagents` and
    /// `shells` running
    fn host_idle_for(idle_for: &[i64], subagents: u64, shells: u64) -> Host {
        let mut host = host_of("local", &[]);
        host.sessions = idle_for
            .iter()
            .enumerate()
            .map(|(n, idle)| {
                let text = format!(
                    "{{\"session_id\":\"s{n}\",\"tmux_pane\":\"%{n}\",\"repo\":\"~/a\",\
                     \"state\":\"idle\",\"since\":{},\"subagents\":{subagents},\"shells\":{shells}}}",
                    1_000_000 - idle
                );
                Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap()
            })
            .collect();
        host
    }

    fn view_at_1_000_000() -> View {
        View {
            width: 20,
            warn: 50.0,
            now: 1_000_000,
            pins: Pins::parse(""),
        }
    }

    /// the session ids of the items of `hosts` that are sessions, and the
    /// number of headings
    fn listed_ids(hosts: &[Host]) -> (Vec<String>, usize) {
        listed_ids_in(hosts, &view_at_1_000_000())
    }

    /// as `listed_ids`, under `view`
    fn listed_ids_in(hosts: &[Host], view: &View) -> (Vec<String>, usize) {
        let rows = render(hosts, view, 1).remove(0);
        let fields: Vec<Vec<&str>> = rows
            .split('\0')
            .filter(|i| !i.is_empty())
            .map(|i| i.split('\t').collect())
            .collect();
        let ids = fields
            .iter()
            .filter(|f| !f[3].is_empty())
            .map(|f| f[3].to_string());
        (
            ids.collect(),
            fields.iter().filter(|f| f[3].is_empty()).count(),
        )
    }

    const STALE: i64 = STALE_AFTER as i64;

    #[test]
    fn a_session_idle_for_the_cutoff_leaves_the_rows_and_its_hosts_heading_stays() {
        let hosts = [host_idle_for(
            &[60, STALE - 3600, STALE, STALE + 3600],
            0,
            0,
        )];
        assert_eq!(listed_ids(&hosts), (vec!["s0".into(), "s1".into()], 1));
        let all_stale = [host_idle_for(&[STALE + 1], 0, 0)];
        assert_eq!(listed_ids(&all_stale), (vec![], 1));
    }

    #[test]
    fn a_stale_session_in_a_slot_stays_in_it_and_in_the_stale_list() {
        let hosts = [host_idle_for(&[STALE + 1], 0, 0)];
        let mut view = view_at_1_000_000();
        view.pins = Pins::parse("1\t\t~/a\n");
        let rows = render(&hosts, &view, 1).remove(0);
        let first: Vec<&str> = rows.split('\0').next().unwrap().split('\t').collect();
        assert_eq!((first[3], first[4]), ("s0", "1"));
        assert_eq!(stale_list(&hosts, &view).lines().count(), 1);
        // a slot on another repo does not keep this one
        view.pins = Pins::parse("1\t\t~/b\n");
        assert_eq!(listed_ids_in(&hosts, &view), (vec![], 2));
    }

    #[test]
    fn a_slot_shows_a_fresh_session_ahead_of_a_stale_one() {
        // gathered stale first, as a stale one in the active window is
        let hosts = [host_idle_for(&[STALE + 1, 60], 0, 0)];
        let mut view = view_at_1_000_000();
        view.pins = Pins::parse("1\t\t~/a\n");
        let rows = render(&hosts, &view, 1).remove(0);
        let items: Vec<&str> = rows.split('\0').collect();
        let first: Vec<&str> = items[0].split('\t').collect();
        assert_eq!((first[3], first[4]), ("s1", "1"));
        assert_eq!(items[1].split('\t').nth(3), Some("s0"));
    }

    #[test]
    fn a_stale_session_with_subagents_or_shells_running_stays() {
        for (subagents, shells) in [(0, 1), (2, 0)] {
            let host = host_idle_for(&[STALE + 1], subagents, shells);
            assert_eq!(listed_ids(&[host]).0, ["s0"], "{subagents} {shells}");
        }
    }

    #[test]
    fn a_session_not_idle_or_with_no_age_is_never_stale() {
        let long_ago = r#""since":1,"subagents":0"#;
        for (state, recorded) in [
            ("working", long_ago),
            ("waiting", long_ago),
            ("idle", r#""since":null,"subagents":null,"account":"agent""#),
        ] {
            let text = format!(r#"{{"session_id":"s0","state":"{state}",{recorded}}}"#);
            let session = Session::parse(&crate::json::parse_stream(&text).unwrap()[0]).unwrap();
            assert!(!is_stale(&session, 1_000_000), "{state} {recorded}");
        }
    }

    #[test]
    fn the_stale_list_is_oldest_first_with_host_age_and_unseen() {
        let mut here = host_idle_for(&[STALE + 3600, 60], 0, 0);
        here.sessions[0].unseen = true;
        let mut there = host_idle_for(&[STALE + 7200], 0, 0);
        there.label = "remote-1".into();
        there.ssh_host = "remote-1".into();
        there.relay = "remote-1".into();
        let list = stale_list(&[here, there], &view_at_1_000_000());
        let lines: Vec<Vec<&str>> = list.lines().map(|l| l.split('\t').collect()).collect();
        assert_eq!(lines.len(), 2);
        // ssh host, relay, pane, id, repo, name, heading, colour, age, unseen
        assert_eq!(
            lines[0],
            [
                "remote-1", "remote-1", "%0", "s0", "~/a", "", "remote-1", "36", "26h", ""
            ]
        );
        assert_eq!(
            lines[1],
            ["", "", "%0", "s0", "~/a", "", "local", BLUE, "25h", "1"]
        );
    }

    #[test]
    fn an_idle_session_over_an_hour_with_nothing_running_sleeps() {
        let clawd = Clawd::new();
        let (animation, phase) = animation_after("idle", 0, 0, 3601);
        assert_eq!(animation, clawd.sleeping);
        // whole poses, so every sleeper changes pose on a multiple of 4
        assert_eq!(phase % POSE_FRAMES, 0);
        assert_eq!(phase, djb2("s1") as usize / POSE_FRAMES * POSE_FRAMES);
        assert_eq!(animation.len(), 12 * POSE_FRAMES);
        // each pose holds its 4 frames
        let shown: Vec<&Pose> = animation.iter().map(|&id| &clawd.poses[id]).collect();
        for pose in shown.chunks(POSE_FRAMES) {
            assert!(pose.iter().all(|p| *p == pose[0]));
        }
        assert!(shown.contains(&&slumped(true, None)));
        assert!(shown.contains(&&slumped(false, Some((9, 1)))));
        assert!(shown.contains(&&slumped(true, Some((13, 0)))));
    }

    #[test]
    fn under_an_hour_or_with_anything_running_a_session_does_not_sleep() {
        let clawd = Clawd::new();
        assert_eq!(animation_after("idle", 0, 0, 3600).0, clawd.standing);
        assert_eq!(animation_after("idle", 0, 0, 3599).0, clawd.standing);
        assert_eq!(animation_after("idle", 1, 0, 9999).0, clawd.squatting);
        assert_eq!(animation_after("idle", 0, 1, 9999).0, clawd.checking_shells);
        assert_eq!(animation_after("working", 0, 0, 9999).0, clawd.running);
        assert_eq!(animation_after("waiting", 0, 0, 9999).0, clawd.waiting);
    }

    #[test]
    fn an_idle_session_with_shells_checks_its_watch_at_a_phase_from_its_id() {
        let clawd = Clawd::new();
        let (animation, phase) = animation_of("idle", 0, 2);
        assert_eq!(animation, clawd.checking_shells);
        assert_eq!(phase, djb2("s1") as usize);
        // the watch is a pose the wait never takes; the glance is one it shares
        let watch = Wait {
            eyes: Side::Left,
            arm: 2,
            ..STILL
        }
        .pose();
        let glance = Wait {
            eyes: Side::Right,
            ..STILL
        }
        .pose();
        let shown: Vec<&Pose> = animation.iter().map(|&id| &clawd.poses[id]).collect();
        assert!(shown.contains(&&watch) && shown.contains(&&glance));
        let waits: Vec<&Pose> = clawd.waiting.iter().map(|&id| &clawd.poses[id]).collect();
        assert!(!waits.contains(&&watch));
        assert_eq!(animation.len(), 48);
    }

    #[test]
    fn subagents_take_precedence_over_shells_and_other_states_are_unchanged() {
        let clawd = Clawd::new();
        assert_eq!(animation_of("idle", 1, 2).0, clawd.squatting);
        assert_eq!(animation_of("idle", 0, 0).0, clawd.standing);
        assert_eq!(animation_of("working", 0, 2).0, clawd.running);
        assert_eq!(animation_of("waiting", 0, 2).0, clawd.waiting);
        assert_eq!(animation_of("waiting", 1, 2).0, clawd.waiting_on_subagents);
    }

    #[test]
    fn the_octant_table_has_a_glyph_for_every_cell() {
        assert_eq!(OCTANTS.chars().count(), 256);
    }

    #[test]
    fn times_are_whole_minutes_or_hours() {
        let times: Vec<String> = [59.0, 60.0, 3599.0, 3600.0, 7300.0, -5.0]
            .into_iter()
            .map(ago)
            .collect();
        assert_eq!(times, ["<1m", "1m", "59m", "1h", "2h", "<1m"]);
    }

    #[test]
    fn colours_fade_and_turn_background_as_jq_does() {
        assert_eq!(faded(ORANGE), "38;2;140;92;69");
        assert_eq!(faded(YELLOW), "38;2;125;101;71");
        assert_eq!(as_background(YELLOW), "43");
        assert_eq!(as_background(DARK5), "48;2;115;122;162");
    }
}
