//! What the sidebar's pane shows: the items of the frame on show, one per
//! host heading or session, and the cursor among them. Pure state and the
//! bytes that draw it; `term` is what writes them to a terminal.
//!
//! An item is as `frames` renders it: tab fields (ssh host, pane, relay
//! session, session id, ...), the last of which holds the display lines. An
//! item stays whole on screen, from its first line, which carries the
//! cursor's pointer, to its last.

/// SGR for the cursor's item: a background on every line of it, held across
/// the resets the item's own colours end with
const CURSOR_BACKGROUND: &str = "\x1b[48;5;236m";

/// the columns before an item's lines, where the pointer goes. `frames`
/// renders lines this much narrower than the pane
pub const GUTTER: usize = 2;

/// the fields `jump` takes of an item: ssh host, pane, relay session, session id
pub type Target = [String; 4];

/// the tab field (from 0) holding an item's display lines, the last one
const LINES_FIELD: usize = 7;

struct Item {
    target: Target,
    lines: Vec<String>,
}

impl Item {
    /// the item of one NUL-terminated record: a record short of its display
    /// lines is one with a single empty line
    fn parse(record: &[u8]) -> Item {
        let text = String::from_utf8_lossy(record);
        let parts: Vec<&str> = text.splitn(LINES_FIELD + 1, '\t').collect();
        let field = |n: usize| parts.get(n).unwrap_or(&"").to_string();
        let lines = parts
            .get(LINES_FIELD)
            .map_or_else(|| vec![String::new()], |lines| lines.split('\n').map(String::from).collect());
        Item {
            target: [field(0), field(1), field(2), field(3)],
            lines,
        }
    }

    fn height(&self) -> usize {
        self.lines.len().max(1)
    }
}

pub struct Screen {
    items: Vec<Item>,
    /// the item under the cursor, from 0
    cursor: usize,
    /// the first item on show, from 0
    top: usize,
    /// the pane's height, in lines
    pub rows: usize,
}

impl Screen {
    pub fn new(rows: usize) -> Screen {
        Screen {
            items: Vec::new(),
            cursor: 0,
            top: 0,
            rows,
        }
    }

    /// shows `records`, NUL-terminated items; the cursor stays on its place in
    /// the list, kept within it
    pub fn set_rows(&mut self, records: &[u8]) {
        self.items = records
            .split(|&b| b == 0)
            .filter(|record| !record.is_empty())
            .map(Item::parse)
            .collect();
        self.cursor = self.cursor.min(self.items.len().saturating_sub(1));
    }

    /// moves the cursor to item `position`, from 1, if the list has it
    pub fn set_cursor(&mut self, position: usize) {
        if (1..=self.items.len()).contains(&position) {
            self.cursor = position - 1;
        }
    }

    /// moves the cursor `delta` items, stopping at either end of the list
    pub fn move_by(&mut self, delta: isize) {
        let last = self.items.len().saturating_sub(1);
        self.cursor = self.cursor.saturating_add_signed(delta).min(last);
    }

    /// the fields `jump` takes of the item under the cursor
    pub fn selected(&self) -> Option<&Target> {
        self.items.get(self.cursor).map(|item| &item.target)
    }

    /// puts the cursor on the item drawn at screen line `row`, from 1, and
    /// says whether one is there
    pub fn click(&mut self, row: usize) -> bool {
        self.fit();
        let mut line = 1;
        for (i, item) in self.items.iter().enumerate().skip(self.top) {
            line += item.height();
            if row < line {
                self.cursor = i;
                return true;
            }
        }
        false
    }

    /// the lines from item `from` to item `to`, inclusive
    fn span(&self, from: usize, to: usize) -> usize {
        self.items[from..=to].iter().map(Item::height).sum()
    }

    /// moves `top` as little as it takes for the cursor's item to be on show,
    /// and back up while the rows below it have room for more
    fn fit(&mut self) {
        if self.items.is_empty() {
            self.top = 0;
            return;
        }
        self.top = self.top.min(self.cursor);
        while self.top < self.cursor && self.span(self.top, self.cursor) > self.rows {
            self.top += 1;
        }
        let last = self.items.len() - 1;
        while self.top > 0 && self.span(self.top - 1, last) <= self.rows {
            self.top -= 1;
        }
    }

    /// the bytes that draw every line of the pane, each ended at the edge
    /// with its own colours closed
    pub fn draw(&mut self) -> Vec<u8> {
        self.fit();
        let mut out = String::new();
        let mut y = 0;
        'items: for (i, item) in self.items.iter().enumerate().skip(self.top) {
            let on_cursor = i == self.cursor;
            for (k, line) in item.lines.iter().enumerate() {
                if y == self.rows {
                    break 'items;
                }
                y += 1;
                out += &format!("\x1b[{y};1H");
                let pointer = if on_cursor && k == 0 { "\x1b[31m>\x1b[39m " } else { "  " };
                if on_cursor {
                    out += CURSOR_BACKGROUND;
                    out += pointer;
                    out += &held_background(line);
                } else {
                    out += pointer;
                    out += line;
                }
                // the erase before the reset, so the cursor's background fills the line
                out += if on_cursor { "\x1b[K\x1b[0m" } else { "\x1b[0m\x1b[K" };
            }
        }
        for line in y + 1..=self.rows {
            out += &format!("\x1b[{line};1H\x1b[K");
        }
        out.into_bytes()
    }
}

/// `line` with the cursor's background put back after each reset in it: the
/// colours `frames` draws end with `RESET`, which clears the background too
fn held_background(line: &str) -> String {
    let mut out = line.to_string();
    for reset in ["\x1b[0m", "\x1b[m", "\x1b[49m"] {
        out = out.replace(reset, &format!("{reset}{CURSOR_BACKGROUND}"));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    /// an item of `n` lines: host `h{k}`, no pane, no relay, id `id{k}`
    fn item(k: usize, lines: usize) -> String {
        let text = (0..lines)
            .map(|l| format!("item {k} line {l}"))
            .collect::<Vec<_>>()
            .join("\n");
        format!("h{k}\t\t\tid{k}\t\t\t\t{text}\0")
    }

    fn screen(items: &[usize], rows: usize) -> Screen {
        let mut screen = Screen::new(rows);
        screen.set_rows(items.iter().enumerate().map(|(k, &n)| item(k, n)).collect::<String>().as_bytes());
        screen
    }

    fn text(screen: &mut Screen) -> String {
        String::from_utf8(screen.draw()).unwrap()
    }

    #[test]
    fn an_item_gives_its_jump_fields_and_lines() {
        let screen = screen(&[2], 10);
        assert_eq!(screen.selected().unwrap(), &["h0", "", "", "id0"].map(String::from));
        assert_eq!(screen.items[0].lines, ["item 0 line 0", "item 0 line 1"]);
    }

    #[test]
    fn the_cursor_stops_at_either_end() {
        let mut screen = screen(&[1, 1, 1], 10);
        screen.move_by(-1);
        assert_eq!(screen.cursor, 0);
        screen.move_by(1);
        screen.move_by(1);
        screen.move_by(1);
        assert_eq!(screen.cursor, 2);
    }

    #[test]
    fn set_cursor_counts_from_one_and_ignores_a_missing_item() {
        let mut screen = screen(&[1, 1, 1], 10);
        screen.set_cursor(3);
        assert_eq!(screen.cursor, 2);
        screen.set_cursor(4);
        screen.set_cursor(0);
        assert_eq!(screen.cursor, 2);
    }

    #[test]
    fn new_rows_keep_the_cursor_in_the_list() {
        let mut screen = screen(&[1, 1, 1], 10);
        screen.set_cursor(3);
        screen.set_rows(item(0, 1).as_bytes());
        assert_eq!(screen.cursor, 0);
    }

    #[test]
    fn only_the_cursors_item_is_pointed_at_and_highlighted() {
        let mut screen = screen(&[2, 2], 10);
        screen.move_by(1);
        let drawn = text(&mut screen);
        assert!(drawn.contains(&format!("\x1b[3;1H{CURSOR_BACKGROUND}\x1b[31m>\x1b[39m item 1 line 0")));
        assert!(drawn.contains(&format!("\x1b[4;1H{CURSOR_BACKGROUND}  item 1 line 1\x1b[K\x1b[0m")));
        assert!(drawn.contains("\x1b[1;1H  item 0 line 0\x1b[0m\x1b[K"));
        assert_eq!(drawn.matches('>').count(), 1);
    }

    #[test]
    fn the_cursors_background_survives_a_reset_in_its_line() {
        assert_eq!(
            held_background("a\x1b[0mb\x1b[49mc"),
            format!("a\x1b[0m{CURSOR_BACKGROUND}b\x1b[49m{CURSOR_BACKGROUND}c")
        );
    }

    #[test]
    fn rows_below_the_list_are_cleared() {
        let mut screen = screen(&[1], 3);
        let drawn = text(&mut screen);
        assert!(drawn.ends_with("\x1b[2;1H\x1b[K\x1b[3;1H\x1b[K"));
    }

    #[test]
    fn the_list_scrolls_to_keep_the_cursors_item_whole_and_on_show() {
        let mut screen = screen(&[2, 2, 2], 4);
        screen.move_by(2);
        let drawn = text(&mut screen);
        assert_eq!(screen.top, 1);
        assert!(!drawn.contains("item 0"));
        assert!(drawn.contains("item 2 line 1"));
        screen.move_by(-2);
        text(&mut screen);
        assert_eq!(screen.top, 0);
    }

    #[test]
    fn a_click_picks_the_item_drawn_at_its_line() {
        let mut screen = screen(&[2, 3, 1], 10);
        assert!(screen.click(4));
        assert_eq!(screen.cursor, 1);
        assert!(screen.click(1));
        assert_eq!(screen.cursor, 0);
        let mut screen = self::screen(&[1], 5);
        assert!(!screen.click(3));
    }

    #[test]
    fn a_click_counts_lines_from_the_first_item_on_show() {
        let mut screen = screen(&[2, 2, 2], 4);
        screen.move_by(2);
        assert!(screen.click(1));
        assert_eq!(screen.cursor, 1);
    }
}
