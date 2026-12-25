---
name: strata
description: Hand a question about a file to the Strata model, which reads the file on this host and returns only its answer. Use for data you must not read yourself.
---

`strata PATH QUESTION` has the Strata model, run by pi on this host, read the file at PATH and answer QUESTION. Only the answer reaches you. Never read the file, and never run `cat`, `grep` or the like on it: the point is that its contents stay out of this conversation.

1. **Choose the path and the question.** The path comes from the Maintainer or from a listing of names, never from reading the file. Word the question as a sentence that does not start with `-` (the command refuses one that does), and ask for what you need quoted or summarised, since you cannot look at the file to check.
2. **Run it as a background Bash command**: `strata PATH "QUESTION"` with `run_in_background`. Carry on with other work; you are told when it ends. While it runs, the sidebar shows one subagent more on this session.
3. **Read the result file.** The command printed its path, `.../strata.XXXXXX/answer.txt`. Exit 0 means the file holds Strata's answer. Any other exit means it holds the reason (a question starting with `-`, pi missing, Strata not answering, a wrong API key), with pi's stderr as pi printed it after the first line, which may quote the file; it is not an answer: report the failure, and never treat what is there as a partial answer.

`strata --help` lists the arguments and exit statuses. The command reads and sets no API key, proxy or endpoint: those are pi's own settings on this host. The provider and model are fixed in the command; nothing in the environment changes them. If it fails for one of them, tell the Maintainer.
