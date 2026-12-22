---
name: wrapup
description: Checks whether this session can be closed without losing anything. Use when the user asks "are we done", "can we close", "can I quit", "what else is needed", or runs /wrapup.
---

# Wrapup

Answer from what this session did. Other Claude sessions may share this repo, and unrelated uncommitted files are normal: ignore anything this session did not touch.

Check, only for this session's work:
1. Uncommitted changes to files this session edited (`git status` on those paths, or the whole worktree if the session entered one).
2. Commits on this session's branch that are not on the remote.
3. This session's PR/MR: description matches the diff, CI not failing.
4. Background work that stops on quit: background shells, Monitor, running agents, /loop, crons, /ship or /steward.
5. Scratchpad files worth keeping (the scratchpad does not survive the container).
6. Open questions, drafts not yet sent, follow-ups or decisions that live only in this conversation.

Keep the reply short, but list every open item, one line each:
- First line: `Safe to quit.` or `Not yet:` followed by the items.
- If there are items, end with one offer that fixes all of them ("Commit, push and update the PR?"). Do not ask about each item separately.
- If something is better left open, give the branch/PR and the next step in one line, so a resume is quick.

Do no extra work: no new reviews, tests or cleanup the session didn't already owe.
