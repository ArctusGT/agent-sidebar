//! A session as the sidebar draws it, parsed once from the JSON object
//! `crustasium-sessions` prints. One the hooks wrote parses whole; one with a
//! field missing or of the wrong type is an error the gather logs and leaves out.

use crate::json::Value;

/// what `crustasium-state` says a session is doing; the only states it
/// writes
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum State {
    Idle,
    Working,
    Waiting,
}

impl State {
    fn from_word(word: &str) -> Result<State, String> {
        match word {
            "idle" => Ok(State::Idle),
            "working" => Ok(State::Working),
            "waiting" => Ok(State::Waiting),
            other => Err(format!("state is {other}")),
        }
    }

    /// the word the sidebar shows, as the hooks write it
    pub fn word(self) -> &'static str {
        match self {
            State::Idle => "idle",
            State::Working => "working",
            State::Waiting => "waiting",
        }
    }
}

/// the agent a session runs, from the `agent` its state file records: pi's
/// extension writes `pi`; Claude Code's hooks write none, and anything else is
/// taken for Claude too
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Agent {
    Claude,
    Pi,
}

impl Agent {
    /// the agent a state object (or session JSON) names
    pub fn of(object: &Value) -> Agent {
        match object.get("agent").as_str() {
            Some("pi") => Agent::Pi,
            _ => Agent::Claude,
        }
    }

    /// whether a session of this agent is live while the pid in its own state
    /// file is: pi has no Claude Code record naming it
    pub fn lives_by_own_pid(self) -> bool {
        self == Agent::Pi
    }
}

/// a number as the sidebar shows it: the text jq prints for it (`42.50`
/// stays `42.50`), and its value
#[derive(Clone, Debug, PartialEq)]
pub struct Number {
    pub text: String,
    pub value: f64,
}

impl Number {
    /// `value`, which is a number or null; null is none, anything else an
    /// error
    fn optional(value: &Value) -> Result<Option<Number>, String> {
        match value {
            Value::Null => Ok(None),
            number => Number::required(number).map(Some),
        }
    }

    fn required(value: &Value) -> Result<Number, String> {
        match value.as_f64() {
            Some(n) => Ok(Number {
                text: value.text(),
                value: n,
            }),
            None => Err(format!("{value} is no number")),
        }
    }
}

/// one session of a host, as the sidebar lists and draws it
#[derive(Clone, Debug, PartialEq)]
pub struct Session {
    pub id: String,
    /// the pane on its host's tmux showing it; none for a background job, or
    /// a session of a desktop app
    pub pane: Option<String>,
    /// blank where the state file has none
    pub cwd: String,
    /// the repo root of the directory the session started in, else of its
    /// live `cwd`; `~` for HOME; none where there is neither, or the host's
    /// crustasium-sessions predates it
    pub repo: Option<String>,
    /// the name Claude Code or the status line gave it
    pub name: Option<String>,
    pub state: State,
    /// when it entered `state`, in seconds since the epoch; none for a
    /// session of another account, whose hooks do not run
    pub since: Option<f64>,
    /// the subagents running; none for a session of another account
    pub subagents: Option<Number>,
    /// the account a session of another account runs as
    pub account: Option<String>,
    /// the Bash tool commands running under its process, a background one
    /// outliving the turn that started it. 0 where the host's output has no
    /// such field
    pub shells: u64,
    /// the context used, in percent, where the status line has recorded it
    pub used_pct: Option<Number>,
    /// a session of the desktop app, which has no pane to jump to unless
    /// one shows it
    pub desktop: bool,
    /// its pane's window carries @claude_wait: a turn ended or a question
    /// came while nobody was looking. False where the host's output has no
    /// such field
    pub unseen: bool,
    /// its pane's window is the active one of its tmux session, the one last
    /// used there. False where the host's output has no such field
    pub active: bool,
    /// Claude Code, or pi where its extension recorded it
    pub agent: Agent,
    /// the model provider of a pi session, `strata` for Strata
    pub provider: Option<String>,
}

impl Session {
    /// what the row says of a session that is not Claude Code's: `[pi-PROVIDER]`
    /// for pi (`[pi]` where its provider is not known). A Claude session
    /// carries none
    pub fn label(&self) -> Option<String> {
        match (self.agent, self.provider.as_deref()) {
            (Agent::Pi, Some(provider)) => Some(format!("[pi-{provider}]")),
            (Agent::Pi, None) => Some("[pi]".to_string()),
            (Agent::Claude, _) => None,
        }
    }

    /// whether it has subagents running
    pub fn subagents_running(&self) -> bool {
        self.subagents.as_ref().is_some_and(|n| n.value > 0.0)
    }

    /// whether it has Bash commands running under it
    pub fn shells_running(&self) -> bool {
        self.shells > 0
    }

    /// the session `object` describes, or why it is none: a field missing
    /// where one is required, or of the wrong type
    pub fn parse(object: &Value) -> Result<Session, String> {
        let field = |key: &str| object.get(key);
        let text = |key: &str| match field(key) {
            Value::String(s) => Ok(s.clone()),
            other => Err(format!("{key} is {other}, not a string")),
        };
        // null for absent, as jq's `.key`
        let optional_text = |key: &str| match field(key) {
            Value::Null => Ok(None),
            _ => text(key).map(Some),
        };
        let state = State::from_word(&text("state")?)?;
        let account = optional_text("account")?;
        // what the hooks record, which a session of another account has none
        // of: required of every other
        let recorded = |key: &str| match &account {
            Some(_) => Number::optional(field(key)),
            None => Number::required(field(key)).map(Some),
        };
        Ok(Session {
            id: text("session_id")?,
            pane: optional_text("tmux_pane")?,
            cwd: optional_text("cwd")?.unwrap_or_default(),
            repo: optional_text("repo")?,
            name: optional_text("name")?,
            state,
            since: recorded("since")?.map(|n| n.value),
            subagents: recorded("subagents")?,
            account,
            shells: Number::optional(field("shells"))?.map_or(0, |n| n.value as u64),
            used_pct: Number::optional(field("context").get("used_pct"))?,
            desktop: field("entrypoint").as_str() == Some("claude-desktop"),
            unseen: matches!(field("unseen"), Value::Bool(true)),
            active: matches!(field("active"), Value::Bool(true)),
            agent: Agent::of(object),
            provider: optional_text("provider")?,
        })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::json::parse_stream;

    fn parse(text: &str) -> Result<Session, String> {
        Session::parse(&parse_stream(text).unwrap()[0])
    }

    const WHOLE: &str = r#"{"session_id":"a","pid":1,"cwd":"/x/y","tmux_pane":"%3",
        "entrypoint":"cli","state":"waiting","since":1792310933,"name":"n","subagents":2.0,
        "context":{"used_pct":42.50}}"#;

    #[test]
    fn reads_what_the_hooks_write() {
        let session = parse(WHOLE).unwrap();
        assert_eq!(session.pane.as_deref(), Some("%3"));
        assert_eq!(session.state, State::Waiting);
        assert_eq!(session.subagents.unwrap().text, "2.0");
        assert_eq!(session.used_pct.unwrap().text, "42.50");
        assert!(!session.desktop);
    }

    #[test]
    fn unseen_is_true_only_where_the_host_says_so() {
        assert!(!parse(WHOLE).unwrap().unseen);
        let marked = WHOLE.replace(r#""cwd""#, r#""unseen":true,"cwd""#);
        assert!(parse(&marked).unwrap().unseen);
        let clear = WHOLE.replace(r#""cwd""#, r#""unseen":false,"cwd""#);
        assert!(!parse(&clear).unwrap().unseen);
    }

    #[test]
    fn active_is_true_only_where_the_host_says_so() {
        assert!(!parse(WHOLE).unwrap().active);
        let marked = WHOLE.replace(r#""cwd""#, r#""active":true,"cwd""#);
        assert!(parse(&marked).unwrap().active);
        let clear = WHOLE.replace(r#""cwd""#, r#""active":false,"cwd""#);
        assert!(!parse(&clear).unwrap().active);
    }

    #[test]
    fn shells_are_0_where_the_host_gives_no_count() {
        assert_eq!(parse(WHOLE).unwrap().shells, 0);
        let counted = WHOLE.replace(r#""cwd""#, r#""shells":2,"cwd""#);
        assert_eq!(parse(&counted).unwrap().shells, 2);
    }

    #[test]
    fn only_a_pi_row_is_labelled_with_its_provider() {
        assert_eq!(parse(WHOLE).unwrap().label(), None);
        let pi = WHOLE.replace(r#""cwd""#, r#""agent":"pi","provider":"strata","cwd""#);
        assert_eq!(parse(&pi).unwrap().label().as_deref(), Some("[pi-strata]"));
        let bare = WHOLE.replace(r#""cwd""#, r#""agent":"pi","provider":null,"cwd""#);
        assert_eq!(parse(&bare).unwrap().label().as_deref(), Some("[pi]"));
        let other = WHOLE.replace(r#""cwd""#, r#""agent":"other","cwd""#);
        assert_eq!(parse(&other).unwrap().label(), None);
    }

    #[test]
    fn a_missing_pane_name_context_or_cwd_is_none() {
        let session = parse(
            r#"{"session_id":"a","state":"idle","since":1,"subagents":0,"context":null,
                "tmux_pane":null,"name":null}"#,
        )
        .unwrap();
        assert_eq!((session.pane, session.name, session.used_pct), (None, None, None));
        assert_eq!(session.cwd, "");
    }

    #[test]
    fn a_session_of_another_account_has_no_age_or_subagents() {
        let session = parse(
            r#"{"session_id":"sudo:%3","state":"idle","since":null,"subagents":null,
                "shells":null,"context":null,"account":"agent"}"#,
        )
        .unwrap();
        assert_eq!(session.account.as_deref(), Some("agent"));
        assert_eq!((session.since, session.subagents), (None, None));
        assert_eq!(parse(WHOLE).unwrap().account, None);
    }

    #[test]
    fn a_session_with_a_field_of_the_wrong_kind_is_an_error() {
        for (field, bad) in [
            ("state", r#""asleep""#),
            ("since", r#""soon""#),
            ("subagents", "null"),
            ("since", "null"),
            ("session_id", "7"),
            ("tmux_pane", "7"),
        ] {
            let mut broken = parse_stream(WHOLE).unwrap().remove(0);
            broken.set(field, parse_stream(bad).unwrap().remove(0));
            assert!(Session::parse(&broken).is_err(), "{field}");
        }
    }
}
