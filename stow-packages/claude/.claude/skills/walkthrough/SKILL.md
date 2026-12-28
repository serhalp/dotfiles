---
name: walkthrough
description: Annotate the diff open in Hunk so the user can understand it and review it themselves. Use when asked to explain, narrate or walk through a diff, branch or PR. Not for finding bugs.
argument-hint: "[what to focus on]"
context: fork
model: sonnet
allowed-tools: Bash(hunk session *) Bash(hunk skill show *) Bash(git diff *) Bash(git log *) Bash(git show *) Read Grep Glob
---

The user is the reviewer. Help them understand this change; don't review it for them.

Focus, if given: $ARGUMENTS

Run `hunk skill show` for the commands, and use the live Hunk session for this repo. If there isn't one, stop and ask
the user to open the diff in Hunk. Annotate the diff that's loaded; don't load another.

1. Read the whole diff, its commit messages, and enough of the surrounding code to know why the change is shaped this
   way.
2. Pick the order that tells the story best: usually the core change, then what follows from it, then tests.
3. Remove notes left by an earlier walkthrough, but never the user's. Then add yours in one `comment apply --focus`
   batch, with `walkthrough` as the author. Number the summaries in reading order ("1/6 ..."), since Hunk shows them in
   file order.
   - The first note gives the overview: the problem, the approach, and where to go next.
   - The others say what a hunk is for, how it connects to the rest, how things worked before, or what alternative was
     passed over.
   - Skip hunks that explain themselves. End the last note with the files that are safe to skim.
4. Keep each note to a few plain sentences. No verdicts, suggestions, severities or praise. If the reason for something
   isn't in the code or commits, say you're guessing.

Reply with one line saying how many notes there are and where to start. If something looked like a bug, say so there, not
in the notes.
