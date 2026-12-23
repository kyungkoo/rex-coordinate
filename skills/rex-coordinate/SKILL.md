---
name: rex-coordinate
description: Inside the Rex terminal, the main session (lead) hands work to separate Claude Code or Codex sessions (workers) in their own tabs, follows their progress, and checks their results. Use when the user asks to split work across sessions or workers, run tasks in parallel, or hand something to Codex ("하위 세션으로 진행해 줘", "worker로 나눠서 해 줘", "Codex에 맡겨 줘", "병렬로 진행해 줘"), and to send follow-ups to a worker, show workers side by side, move them back to tabs, or clean them up ("나란히 보여 줘", "다시 탭으로", "worker 정리해 줘"). Also use without being asked when two or more long, independent tasks are better split. Do not use outside Rex (REX_BLOCK is unset) or for short lookups where only the conclusion matters.
---

# rex-coordinate

This session is the lead. The user talks only to the lead. The lead splits the work, hands it to workers, checks the results itself, and reports back in the user's language.

- A worker is a separate session started by the lead. Each worker gets one Rex tab.
- Workers do not start other workers. Say so in every brief.
- First run `echo "$REX_BLOCK"` to confirm this session is inside Rex. If it is empty, start no workers: tell the user this skill only works inside Rex, then do the work yourself or use subagents. If the session start notice says Rex cannot identify the pane, ask the user which session to open tabs in.

Below, `S` is the absolute path of the `scripts` folder next to this file.

## 1. Decide whether to delegate

If the user names a method, use it. Otherwise choose from this table and state the choice and the reason in one line.

| Method | When |
|---|---|
| Do it yourself (default) | Small work, or steps that must run in order |
| Subagent | Short searches or research where only the conclusion matters |
| Claude worker | Long work, separate file changes, or work the user wants to watch or step into |
| Codex worker | Code review or root-cause analysis that benefits from another model, or when the user asks for Codex |

## 2. Choose model and effort

Always set both for every worker. Judge by how hard the task is and what a wrong result would cost, and state the choice and the reason in one line when starting the worker. If the repository's `AGENTS.md` or `CLAUDE.md` sets a rule, follow it.

- For routine work whose result is easy to check, a light, fast model at low effort is enough.
- For Codex's light models, start at medium effort. `gpt-6-luna` at low effort answered without opening the file, twice out of two runs (2026-12-22).
- For large design decisions or regression risk, use a stronger model at high effort.
- Name Claude models by alias: `opus`, `sonnet`, `haiku`.
- Do not rely on memory for Codex models and efforts. List them with the command below and choose by description. Use Ollama models only when the user asks for one.

```sh
codex debug models | jq -r '.models[] | select(.visibility == "list") | "\(.slug) | \(.description) | \([.supported_reasoning_levels[].effort] | join(","))"'
```

## 3. Write the brief

A worker cannot see this conversation. Write a brief file in a temporary folder with:

- Role: it is a worker and must not start other workers
- Goal: what must be different when it is done
- Background: relevant file paths, and what has already been checked or ruled out
- Constraints: what not to touch and whether it may commit. It never pushes, opens PRs, or posts anywhere
- Done when: the verification commands to run, the evidence to report, and the absolute paths of changed files

## 4. Claude worker

```sh
[ -n "$REX_BLOCK" ] && (cd "$dir" && claude --bg --name "Login fix (Claude)" --model opus --effort high -- "$(cat "$brief_file")")
rex window new "Login fix (Claude)" --focus=false --json -- claude attach ID
```

The first command prints `backgrounded · ID`. Use that ID in the second command to open the tab; its `block_ids` is the tab's BLOCK. Record it with `S/workers add claude ID BLOCK "Login fix (Claude)"` (and re-run with the worktree path once the worker reports one, if needed), then run the command below as a **background Bash** command. When the worker finishes or waits for an answer, it prints the state and the last message, and the lead wakes up.

```sh
S/wait-claude ID
```

| Output | What to do |
|---|---|
| `state=done` | Read the printed report and check the result (section 6) |
| `state=blocked` | Tell the user which tab is waiting and for what. The user approves or answers in that tab. Start `wait-claude ID` in the background again right away |
| `state=failed`, `state=stopped` | Read the tab with `rex capture -b BLOCK --trim` and tell the user |

- If `wait-claude` cannot parse the log or a completed worker has no readable reply after 10 attempts, it exits with an error without marking the answer as reported. Inspect the tab with `rex capture -b BLOCK --trim` and retry once the log is available.
- `wait-claude` does not report the same state twice. Do not run it again on a finished worker unless you sent something new.
- To follow up, send a `SendMessage` to the worker's name, then start `wait-claude ID` in the background again.
- If it fails with `Workspace not trusted`, do not change the trust setting yourself. Open a tab with `rex window new "Trust folder" -c "$dir" -- claude` and start the worker again after the user approves.
- In a git repository, a Claude worker moves to its own worktree before editing. Check the result at the path it reports. Outside git, write "this is not a git repository, edit in place" in the brief, and do not give the same file to more than one worker.
- Closing the tab does not stop the worker. Reopen it with the second command above.

## 5. Codex worker

The worker is an interactive Codex session, so the user can also type in its tab. Run every command below as a **background Bash** command. When Codex answers, it prints the result and the lead wakes up.

```sh
S/codex-worker start "Login review (Codex)" "$dir" MODEL EFFORT read-only "$brief_file"
S/codex-worker send BLOCK SESSION_ID "$message_file"
```

`start` opens the tab and prints `block=` right away, then `session=`. Record the tab once `block=` is printed with `S/workers add codex - BLOCK "Login review (Codex)" "$worktree"` (omit the last argument when not using a dedicated worktree), then re-run with `SESSION_ID` instead of `-` once `session=` is printed. `send` follows up in the same tab and conversation. If the worker is busy, it answers after the current turn. To read `block=` and `session=` while it runs, read the background command's output file.

| Output | What to do |
|---|---|
| `state=done` | Read the printed report and check the result (section 6) |
| `state=interrupted` | The user stopped the turn in the tab. Ask the user how to go on. `send` does not work until the session is reopened |
| `state=not-started` after `send` | Delivery could not be confirmed for about a minute. Check the tab before resending to avoid duplicate work. If interrupted, ask the user how to proceed before reopening the session |
| `state=not-started` after `start` | Codex hit a startup prompt (such as folder trust) or did not start within a minute. The tab's screen is printed. If it asks to trust the folder, do not answer it yourself: tell the user which tab to approve in, and run `S/codex-worker wait BLOCK TAG` in the background with the printed `tag=` |
| `state=closed` | Codex exited or the tab was closed, which also ends the work. If the tab stayed open (`--keep-open`), the captured screen is printed so errors can be inspected |

- To reopen a closed or interrupted session, close its tab if it is still open, then run `start` with the session ID as the last argument and record the new `BLOCK` with `S/workers add codex SESSION_ID NEW_BLOCK ...` (which replaces the old entry). The conversation is kept.
- Only answers to `start` and `send` are reported. If the user talks to the worker in the tab, read the tab with `rex capture -b BLOCK --trim`.
- Codex never asks for approval: commands the sandbox blocks fail. The default is `read-only`. For edits, create a worktree first, pass its path as `$dir`, and use `workspace-write`. The lead commits.
- Do not start or resume a worker with plain `codex`. It uses a server shared by all Codex sessions, so commands see another tab's `REX_BLOCK` and keep running after the tab is closed. The script passes `--no-daemon` to avoid this.

## 6. Check and report

Do not take a worker's report on trust.

1. For edits, read `git status` and the diff in the worker's worktree yourself.
2. Run the verification commands again, or read the original result files.
3. For research and reviews, open the files and lines it cites and confirm them.
4. Report to the user in three parts: the conclusion, what you checked yourself, and what you could not check.

The lead merges, pushes, and opens PRs, only as far as the user asked.

## 7. Layout

Use tabs by default and do not move the user's view. Rex on other computers shows the same layout, so make panes only when the user asks. Run `S/workers list` to recall the workers this session started (especially after long sessions or compaction).

```sh
S/layout side BLOCK [BLOCK...]               # to the right of the lead, top to bottom
S/layout tab BLOCK "NAME" [BLOCK "NAME"...]  # back to tabs
```

Plain `rex move` moves the focus to the moved pane. `layout` restores the tab and focus the user was looking at.

## 8. Clean up

After reporting, ask whether to clean up, run `S/workers list` to confirm which workers and worktrees belong to this session, and clean up only workers this session started.

- Close a tab with `rex block close BLOCK`. This also ends a Codex worker, which stays open until then.
- End a Claude worker with `claude stop ID`. To remove it from the list too, run `claude rm ID`, then delete its notice record with `rm -f ~/.cache/rex-coordinate/ID`.
- `claude rm` also deletes the worker's worktree. If it holds changes that are not committed or not moved elsewhere, do not run it; tell the user first.
- For Codex worktrees created by the lead, check `git status` and confirm any needed changes are merged or saved before running `git worktree remove <path>` and deleting any temporary branch or brief files.
- Remove each cleaned worker from the registry with `S/workers rm BLOCK`.
