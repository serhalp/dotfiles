---
name: dispatch
description: Hand tasks to new agents, each in its own git worktree and Rex session on the dev VM, using rwt. Use when the user asks to dispatch, spawn or fire off a task, session or worktree in this setup. Not for workmux.
argument-hint: "<task>[, and separately <task>...]"
---

Tasks: $ARGUMENTS

You only dispatch. Don't explore the code or start on the tasks; the new agents do that. If you can't tell what a task is
or which repo it's for, ask.

1. For each task, pick a short kebab-case branch name and write a prompt to a new temp file. The agent can't see this
   conversation, so include everything it needs, quoting any decisions made here. Use paths relative to the repo. If the
   user names a skill, tell the agent to use it instead of spelling out steps. Say not to commit or push, unless the user
   asked for that.
2. Start them, always naming the repo (its folder in `~/Projects` on the VM). Add `claude`, `opencode`, `codex`, `pi` or `agy`
   at the end only if the user asked for one.

   ```bash
   rwt -P <prompt file> <repo> <branch>                              # on the VM
   ssh devbox 'bash -lc "rwt -P - <repo> <branch>"' < <prompt file>  # on the Mac
   ```

   New branches start from the remote's default branch. If a task needs work that isn't merged, stop and say so.
3. Reply with each session's name and its task, then stop. `cmd+k` or `ctrl+b n` gets the user there.

If the user later asks how a task is going, or to pass something on, use the rex skill.
