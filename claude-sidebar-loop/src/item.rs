//! The sidebar's rows, parsed once where a gather is rendered, for `serve` to
//! read what is on show and `screen` to draw. The rows' tab fields, in the
//! order they come, are set out in `frames`; the bytes are what
//! `claude-sidebar` reads from `rows.N`.

/// the fields `jump` takes of an item: ssh host, pane, relay session,
/// session id
pub type Target = [String; 4];

/// the tab field (from 0) holding 1 on the item the frame's right pane shows
const SHOWN_FIELD: usize = 5;

/// the tab field (from 0) holding an item's display lines, the last one
const LINES_FIELD: usize = 7;

/// the part of a host heading or session this loop reads: the fields `jump`
/// takes, whether the session is on show, and its display lines. The rows'
/// other fields, the entry number and the repo, are for `claude-sidebar`
#[derive(Clone, Debug, PartialEq)]
pub struct Item {
    pub target: Target,
    /// whether the frame's right pane shows this session
    pub shown: bool,
    pub lines: Vec<String>,
}

impl Item {
    /// the item of one record: a record short of its display lines is one with
    /// a single empty line
    fn parse(record: &[u8]) -> Item {
        let text = String::from_utf8_lossy(record);
        let parts: Vec<&str> = text.splitn(LINES_FIELD + 1, '\t').collect();
        let field = |n: usize| parts.get(n).unwrap_or(&"").to_string();
        let lines = parts.get(LINES_FIELD).map_or_else(
            || vec![String::new()],
            |lines| lines.split('\n').map(String::from).collect(),
        );
        Item {
            target: [field(0), field(1), field(2), field(3)],
            shown: parts.get(SHOWN_FIELD) == Some(&"1"),
            lines,
        }
    }

    /// the lines the item takes on screen
    pub fn height(&self) -> usize {
        self.lines.len().max(1)
    }
}

/// a frame: the rows as bytes, for the files, and as items
pub struct Frame {
    pub bytes: Vec<u8>,
    pub items: Vec<Item>,
}

impl Frame {
    pub fn new(bytes: Vec<u8>) -> Frame {
        let items = bytes
            .split(|&b| b == 0)
            .filter(|record| !record.is_empty())
            .map(Item::parse)
            .collect();
        Frame { bytes, items }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn an_item_gives_its_jump_fields_its_mark_and_its_lines() {
        let frame = Frame::new(b"h\t%1\tr\tid\t3\t1\t/repo\ta\nb\0".to_vec());
        assert_eq!(frame.items.len(), 1);
        let item = &frame.items[0];
        assert_eq!(item.target, ["h", "%1", "r", "id"].map(String::from));
        assert!(item.shown);
        assert_eq!(item.lines, ["a", "b"]);
        assert_eq!(item.height(), 2);
    }

    #[test]
    fn an_item_not_on_show_is_not_marked() {
        let frame = Frame::new(b"\t\t\t\t\t\t\ta\0\t\t\t\t\t1\t\tb\0".to_vec());
        assert_eq!(
            frame.items.iter().map(|i| i.shown).collect::<Vec<_>>(),
            [false, true]
        );
    }

    #[test]
    fn a_record_short_of_its_lines_has_one_empty_line() {
        let item = &Frame::new(b"h\0".to_vec()).items[0];
        assert_eq!(item.lines, [""]);
        assert_eq!(item.height(), 1);
    }
}
