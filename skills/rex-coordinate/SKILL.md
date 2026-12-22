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
[ -n "$REX_BLOCK" ] && cd "$dir" && claude --bg --name "Login fix (Claude)" --model opus --effort high -- "$(cat "$brief_file")"
rex window new "Login fix (Claude)" --focus=false --json -- claude attach ID
```

The first command prints `backgrounded · ID`. Use that ID in the second command to open the tab; its `block_ids` is the tab's BLOCK. Then run the command below as a **background Bash** command. When the worker finishes or waits for an answer, it prints the state and the last message, and the lead wakes up.

```sh
S/wait-claude ID
```

| Output | What to do |
|---|---|
| `state=done` | Read the printed report and check the result (section 6) |
| `state=blocked` | Tell the user which tab is waiting and for what. The user approves or answers in that tab. Start `wait-claude ID` in the background again right away |
| `state=failed`, `state=stopped` | Read the tab with `rex capture -b BLOCK --trim` and tell the user |

- `wait-claude` does not report the same state twice. Do not run it again on a finished worker unless you sent something new.
- To follow up, send a `SendMessage` to the worker's name, then start `wait-claude ID` in the background again.
- If it fails with `Workspace not trusted`, do not change the trust setting yourself. Open a tab with `rex window new "Trust folder" -c "$dir" -- claude` and start the worker again after the user approves.
- In a git repository, a Claude worker moves to its own worktree before editing. Check the result at the path it reports. Outside git, write "this is not a git repository, edit in place" in the brief, and do not give the same file to more than one worker.
- Closing the tab does not stop the worker. Reopen it with the second command above.

## 5. Codex worker

Run it as a **background Bash** command. When Codex finishes, it prints the result and the lead wakes up.

```sh
S/codex-worker "Login review (Codex)" "$dir" MODEL EFFORT read-only "$brief_file"
```

- It prints `block=` as soon as it starts, and `exit=`, `session=`, `result=` and the report when it ends. To move the tab while it runs, read `block=` from the background command's output file.
- To continue the same conversation, add the `session=` value as the last argument. This opens a new tab, so close the old one.
- If `exit=` is not 0, read the error left in the tab with `rex capture -b BLOCK --trim`.
- You cannot send follow-ups while it runs. Closing the tab ends the work.
- The default is `read-only`. For edits, create a worktree first, pass its path as `$dir`, and use `workspace-write`. The lead commits.
- If the user wants to continue the conversation directly, open `codex resume SESSION_ID` in a tab.

## 6. Check and report

Do not take a worker's report on trust.

1. For edits, read `git status` and the diff in the worker's worktree yourself.
2. Run the verification commands again, or read the original result files.
3. For research and reviews, open the files and lines it cites and confirm them.
4. Report to the user in three parts: the conclusion, what you checked yourself, and what you could not check.

The lead merges, pushes, and opens PRs, only as far as the user asked.

## 7. Layout

Use tabs by default and do not move the user's view. Rex on other computers shows the same layout, so make panes only when the user asks.

```sh
S/layout side BLOCK [BLOCK...]   # to the right of the lead, top to bottom
S/layout tab BLOCK "NAME"        # back to a tab
```

Plain `rex move` moves the focus to the moved pane. `layout` restores the tab and focus the user was looking at.

## 8. Clean up

After reporting, ask whether to clean up, and clean up only workers this session started.

- Close a tab with `rex block close BLOCK`.
- End a Claude worker with `claude stop ID`. To remove it from the list too, run `claude rm ID`, then delete its notice record with `rm -f ~/.cache/rex-coordinate/ID`.
- `claude rm` also deletes the worker's worktree. If it holds changes that are not committed or not moved elsewhere, do not run it; tell the user first.
