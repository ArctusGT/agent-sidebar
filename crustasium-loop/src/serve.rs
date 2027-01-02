//! What the sidebar's pane shows of the frames each gather renders: after
//! each gather the same frame of the new rows, and at every tick the next
//! frame while one differs from another, so a Clawd moves. The pane takes
//! rows only when the rows on show change: with none moving, when the rows
//! do; with one, at a tick, unless the frame repeats the one before it and
//! the pane already has this gather's rows. Its cursor moves only when the
//! right pane's session did, or that session's place in the list, so it is
//! not taken from an entry being browsed to. While the frames change only
//! every `POSE_FRAMES`, as sleepers' do, a tick steps that many.

use crate::frames::POSE_FRAMES;
use crate::item::{Frame, Item};

/// The sidebar's cache, as `Serve` reads it, and its pane.
pub trait Sidebar {
    /// the value `jumped` holds, which each jump in the frame replaces
    fn jumped(&self) -> String;
    /// whether a jump is moving the right pane's client now
    fn moving(&self) -> bool;
    /// shows `items`, those of one frame, with the cursor where it was
    fn show(&mut self, items: &[Item]);
    /// moves the cursor to item `position`, from 1
    fn move_cursor(&mut self, position: usize);
}

/// A gather, rendered.
pub struct Gather {
    /// the value `jumped` had when the gather began
    pub since: String,
    /// whether a kick came during it, so what it saw on show may already be
    /// gone
    pub moved: bool,
    /// the frames, each the rows as bytes and as items
    pub frames: Vec<Frame>,
    /// the stale sessions the frames leave out, as `frames::stale_list` lists them
    pub stale: String,
}

/// `POSE_FRAMES` if every frame that differs from the one before starts a
/// pose, else 1; `repeats` says which frames repeat the one before. Frames
/// that all repeat, nothing moving, count as starting poses.
///
/// A stride of `POSE_FRAMES` is safe only because no animation but sleeping
/// changes only on multiples of it. A future animation that holds its poses
/// that long would tick at 2 a second too
fn stride_of(repeats: &[bool]) -> usize {
    let only_pose_starts_change = repeats.len() % POSE_FRAMES == 0
        && repeats
            .iter()
            .enumerate()
            .all(|(k, &repeat)| repeat || k % POSE_FRAMES == 0);
    if only_pose_starts_change { POSE_FRAMES } else { 1 }
}

/// the session on show in the frame's right pane: its item's position in
/// the list, from 1, and its session id
#[derive(PartialEq)]
struct Shown {
    position: usize,
    id: String,
}

pub struct Serve<S> {
    sidebar: S,
    frame: usize,
    /// the latest gather's frames
    frames: Vec<Frame>,
    /// for each frame, whether it is the same as the frame before it
    /// (frame 0 as the last)
    repeats: Vec<bool>,
    /// whether the pane has rows of the latest gather
    pane_has_rows: bool,
    /// whether the cursor still has to follow the latest gather
    follow_pending: bool,
    /// the value `jumped` had when the latest gather began
    since: String,
    /// the rows the pane shows, less the session on show, while none moves
    last_rows: Option<Vec<Item>>,
    /// the session on show the cursor was last moved to, and its position:
    /// a session taking the place of the one before it, as one selected
    /// from under its repo's first entry does, is a move all the same
    last_shown: Option<Shown>,
}

impl<S: Sidebar> Serve<S> {
    pub fn new(sidebar: S) -> Serve<S> {
        Serve {
            sidebar,
            frame: 0,
            frames: Vec::new(),
            repeats: Vec::new(),
            pane_has_rows: false,
            follow_pending: false,
            since: String::new(),
            last_rows: None,
            last_shown: None,
        }
    }

    /// whether a Clawd moves: a frame not repeating the one before it
    pub fn animating(&self) -> bool {
        self.repeats.contains(&false)
    }

    /// the frames a tick steps: `POSE_FRAMES` while only frames starting a
    /// pose differ from the one before, as only sleeping Clawds' do, else 1.
    /// The loop ticks that many frame times apart
    pub fn stride(&self) -> usize {
        stride_of(&self.repeats)
    }

    /// shows what `gather` rendered
    pub fn gathered(&mut self, gather: Gather) {
        let count = gather.frames.len();
        self.repeats = (0..count)
            .map(|k| gather.frames[k].items == gather.frames[(k + count - 1) % count].items)
            .collect();
        self.frames = gather.frames;
        // a multiple of the stride, so ticks land on the first frame of a pose;
        // the frames snapped over repeat the pose on show
        self.frame -= self.frame % self.stride();
        self.since = gather.since;
        self.follow_pending = !gather.moved;
        // with one moving, the next tick shows the new rows, so the frames
        // stay evenly spaced; with none, the frame on show reloads if its
        // rows changed other than in the session on show
        self.pane_has_rows = !self.animating();
        let target = self.follow_target();
        let rows = without_shown(&self.frames[self.frame].items);
        let reload = self.pane_has_rows && self.last_rows.as_ref() != Some(&rows);
        self.update(reload.then_some(self.frame), target);
        if reload {
            self.last_rows = Some(rows);
        }
    }

    /// shows the next frame, if it changes what the pane shows
    pub fn tick(&mut self) {
        self.frame = (self.frame + self.stride()) % self.repeats.len();
        let reload = !self.pane_has_rows || !self.repeats[self.frame];
        self.pane_has_rows = true;
        let target = self.follow_target();
        self.update(reload.then_some(self.frame), target);
        self.last_rows = None;
    }

    /// the session on show to move the cursor to, and its position, once the
    /// pane has the rows its position is counted in, and not for a gather a
    /// jump came after, or while one moves: a gather that began before a jump
    /// saw the session on show before it, and would take the cursor back from
    /// where the jump put it. `jumped` and `moving` are read last, just
    /// before the post, so a pick has the least room to land between the
    /// check and the move
    fn follow_target(&mut self) -> Option<Shown> {
        if !self.follow_pending || !self.pane_has_rows {
            return None;
        }
        self.follow_pending = false;
        let shown = shown(&self.frames[0].items)?;
        (Some(&shown) != self.last_shown.as_ref()
            && self.sidebar.jumped() == self.since
            && !self.sidebar.moving())
        .then_some(shown)
    }

    /// shows frame `reload_frame`, if any, and moves the cursor to `target`,
    /// if any, after the rows when both
    fn update(&mut self, reload_frame: Option<usize>, target: Option<Shown>) {
        if let Some(frame) = reload_frame {
            self.sidebar.show(&self.frames[frame].items);
        }
        if let Some(shown) = target {
            self.sidebar.move_cursor(shown.position);
            self.last_shown = Some(shown);
        }
    }

    /// the sidebar, for the input it takes
    pub fn sidebar(&mut self) -> &mut S {
        &mut self.sidebar
    }
}

/// `items` with none marked as on show, so that a move of the session on show
/// is not a change to the rows
fn without_shown(items: &[Item]) -> Vec<Item> {
    items
        .iter()
        .map(|item| Item {
            shown: false,
            ..item.clone()
        })
        .collect()
}

/// the session on show in `items`, if one is
fn shown(items: &[Item]) -> Option<Shown> {
    let index = items.iter().position(|item| item.shown)?;
    Some(Shown {
        position: index + 1,
        id: items[index].target[3].clone(),
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    /// a sidebar recording what the pane is sent: `show` with the text of
    /// the item on show, which tells one frame's rows from another's, and
    /// `pos` with the position
    #[derive(Default)]
    struct Fake {
        jumped: String,
        moving: bool,
        sent: Vec<String>,
    }

    impl Sidebar for Fake {
        fn jumped(&self) -> String {
            self.jumped.clone()
        }
        fn moving(&self) -> bool {
            self.moving
        }
        fn show(&mut self, items: &[Item]) {
            let on_show = items
                .iter()
                .find(|item| item.shown)
                .map(|item| item.lines.join("\n"))
                .unwrap_or_default();
            self.sent.push(format!("show {on_show}"));
        }
        fn move_cursor(&mut self, position: usize) {
            self.sent.push(format!("pos {position}"));
        }
    }

    /// an item: host, pane, relay, id, number, shown, then its text
    fn item(n: u32, shown: bool, text: &str) -> String {
        format!(
            "\t%{n}\t\tid{n}\t{n}\t{}\t\t{text}\0",
            if shown { "1" } else { "" }
        )
    }

    /// three items with the second on show, its text `text`
    fn rows(text: &str) -> Vec<u8> {
        [
            item(1, false, "a"),
            item(2, true, text),
            item(3, false, "c"),
        ]
        .concat()
        .into_bytes()
    }

    /// `count` frames; `moves` gives frame k its own text, else every
    /// frame is the same
    fn frames(count: usize, moves: bool) -> Vec<Vec<u8>> {
        (0..count)
            .map(|k| {
                rows(&if moves {
                    format!("frame {k}")
                } else {
                    "still".into()
                })
            })
            .collect()
    }

    fn sidebar() -> Serve<Fake> {
        Serve::new(Fake {
            jumped: "j1".into(),
            ..Fake::default()
        })
    }

    fn gather(since: &str, frames: Vec<Vec<u8>>) -> Gather {
        Gather {
            since: since.into(),
            moved: false,
            frames: frames.into_iter().map(Frame::new).collect(),
            stale: String::new(),
        }
    }

    fn sent(serve: &mut Serve<Fake>) -> Vec<String> {
        std::mem::take(&mut serve.sidebar.sent)
    }

    #[test]
    fn still_rows_show_only_when_they_change() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(4, false)));
        assert_eq!(sent(&mut serve), ["show still", "pos 2"]);
        assert!(!serve.animating());
        serve.gathered(gather("j1", frames(4, false)));
        assert!(sent(&mut serve).is_empty());
        serve.gathered(gather("j1", vec![rows("new"); 4]));
        assert_eq!(sent(&mut serve), ["show new"]);
    }

    #[test]
    fn the_session_on_show_moves_the_cursor_not_the_rows() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(1, false)));
        sent(&mut serve);
        let moved = [
            item(1, true, "a"),
            item(2, false, "still"),
            item(3, false, "c"),
        ]
        .concat()
        .into_bytes();
        serve.gathered(gather("j1", vec![moved]));
        assert_eq!(sent(&mut serve), ["pos 1"]);
    }

    #[test]
    fn a_moving_clawd_shows_at_each_tick_not_at_the_gather() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(4, true)));
        assert!(serve.animating());
        assert!(sent(&mut serve).is_empty());
        for _ in 0..5 {
            serve.tick();
        }
        assert_eq!(
            sent(&mut serve),
            [
                "show frame 1",
                "pos 2",
                "show frame 2",
                "show frame 3",
                "show frame 0",
                "show frame 1"
            ]
        );
    }

    #[test]
    fn frames_changing_only_every_pose_are_stepped_a_pose_at_a_tick() {
        let mut serve = sidebar();
        // 8 frames in 2 poses of 4: the sleepers' shape
        let poses = || {
            (0..8)
                .map(|k| rows(&format!("pose {}", k / POSE_FRAMES)))
                .collect::<Vec<_>>()
        };
        serve.gathered(gather("j1", poses()));
        assert_eq!(serve.stride(), POSE_FRAMES);
        assert!(serve.animating());
        serve.tick();
        serve.tick();
        serve.tick();
        assert_eq!(
            sent(&mut serve),
            ["show pose 1", "pos 2", "show pose 0", "show pose 1"]
        );
        // one frame changing off a pose boundary is a clawd that is not asleep
        let mut moving = poses();
        moving[5] = rows("other");
        serve.gathered(gather("j1", moving));
        assert_eq!(serve.stride(), 1);
    }

    /// the stride, and whether anything moves, of a serve fed the real frames
    /// of one session in each of `states`, since two hours before `NOW`: idle
    /// over an hour, and under the day that takes a session from the rows
    fn stride_of_sessions(states: &[&str]) -> (usize, bool) {
        use crate::frames::{FRAME_COUNT, View, render};
        const NOW: i64 = 1_760_000_000;
        let sessions = states
            .iter()
            .enumerate()
            .map(|(n, state)| {
                let text = format!(
                    "{{\"session_id\":\"s{n}\",\"tmux_pane\":\"%{n}\",\"state\":\"{state}\",\
                     \"since\":{},\"subagents\":0}}",
                    NOW - 7200
                );
                crate::session::Session::parse(&crate::json::parse_stream(&text).unwrap()[0])
                    .unwrap()
            })
            .collect();
        let host = crate::gather::Host {
            label: "local".into(),
            ssh_host: String::new(),
            relay: String::new(),
            reach: crate::gather::Reach::Answered,
            on_show: None,
            sessions,
            health: Default::default(),
        };
        let view = View {
            width: 20,
            warn: 50.0,
            now: NOW,
            pins: crate::pins::Pins::parse(""),
        };
        let frames = render(&[host], &view, FRAME_COUNT);
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames.into_iter().map(String::into_bytes).collect()));
        (serve.stride(), serve.animating())
    }

    #[test]
    fn only_sleepers_moving_ticks_a_pose_and_any_other_clawd_ticks_a_frame() {
        assert_eq!(stride_of_sessions(&["idle", "idle"]), (POSE_FRAMES, true));
        assert_eq!(stride_of_sessions(&["idle", "working"]), (1, true));
        assert_eq!(stride_of_sessions(&["idle", "waiting"]), (1, true));
    }

    #[test]
    fn a_gather_lands_the_frame_on_a_pose_boundary() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(8, true)));
        for _ in 0..6 {
            serve.tick();
        }
        assert_eq!(serve.frame, 6);
        let poses: Vec<Vec<u8>> = (0..8)
            .map(|k| rows(&format!("pose {}", k / POSE_FRAMES)))
            .collect();
        serve.gathered(gather("j1", poses));
        assert_eq!(serve.frame, 4);
    }

    #[test]
    fn a_repeated_frame_shows_only_for_a_new_gather() {
        let mut serve = sidebar();
        // frames 1 and 3 repeat the frame before them
        let pairs = || vec![rows("a"), rows("a"), rows("b"), rows("b")];
        serve.gathered(gather("j1", pairs()));
        serve.tick();
        serve.tick();
        serve.tick();
        assert_eq!(sent(&mut serve), ["show a", "pos 2", "show b"]);
        serve.gathered(gather("j1", pairs()));
        serve.tick();
        assert_eq!(sent(&mut serve), ["show a"]);
    }

    #[test]
    fn the_cursor_stays_for_a_gather_a_jump_overtook() {
        let mut serve = sidebar();
        serve.sidebar.jumped = "j2".into();
        serve.gathered(gather("j1", frames(1, false)));
        assert_eq!(sent(&mut serve), ["show still"]);
        serve.sidebar.jumped = "j1".into();
        serve.gathered(Gather {
            moved: true,
            ..gather("j1", frames(1, false))
        });
        assert!(sent(&mut serve).is_empty());
        serve.sidebar.moving = true;
        serve.gathered(gather("j1", frames(1, false)));
        assert!(sent(&mut serve).is_empty());
        serve.sidebar.moving = false;
        serve.gathered(gather("j1", frames(1, false)));
        assert_eq!(sent(&mut serve), ["pos 2"]);
    }

    #[test]
    fn a_session_taking_the_place_of_the_one_on_show_moves_the_cursor() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(1, false)));
        sent(&mut serve);
        // item 3, selected from under item 2, now leads in item 2's place
        let swapped = [
            item(1, false, "a"),
            item(3, true, "c"),
            item(2, false, "still"),
        ]
        .concat()
        .into_bytes();
        serve.gathered(gather("j1", vec![swapped]));
        assert_eq!(sent(&mut serve), ["show c", "pos 2"]);
    }

    #[test]
    fn the_cursor_is_left_alone_while_the_session_on_show_stays() {
        let mut serve = sidebar();
        serve.gathered(gather("j1", frames(1, false)));
        sent(&mut serve);
        serve.gathered(gather("j1", frames(1, false)));
        assert!(sent(&mut serve).is_empty());
    }

    #[test]
    fn shown_counts_items_from_one() {
        let rows = [item(1, false, "a"), item(2, false, "b"), item(3, true, "c")].concat();
        let on_show = shown(&Frame::new(rows.into_bytes()).items).unwrap();
        assert_eq!((on_show.position, on_show.id), (3, "id3".to_string()));
        assert!(shown(&Frame::new(item(1, false, "a").into_bytes()).items).is_none());
    }

    #[test]
    fn without_shown_unmarks_only_the_session_on_show() {
        let on_show = Frame::new(rows("x")).items;
        let none = [item(1, false, "a"), item(2, false, "x"), item(3, false, "c")].concat();
        assert_eq!(without_shown(&on_show), Frame::new(none.into_bytes()).items);
    }
}
