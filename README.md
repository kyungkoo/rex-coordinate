# rex-coordinate

English | [한국어](README.ko.md)

A [Claude Code](https://code.claude.com) skill for the [Rex](https://www.superlogical.com/rex) terminal. You talk to one main session (the lead). It hands work to separate Claude Code or Codex sessions (workers) in their own Rex tabs, follows their progress, and checks their results before reporting back.

This is an unofficial project. It is not affiliated with Superlogical, Anthropic, or OpenAI.

## What it does

- **Splits work when it helps.** The lead chooses between doing the work itself, using a subagent, or starting a worker. If you name a method, it follows you.
- **Sets the model and effort per worker** and tells you why.
- **Wakes up when a worker finishes.** For Claude workers, it also tells you when one is waiting for an approval or an answer.
- **Checks the result itself** by reading the diff, running the tests, or opening the cited lines.
- **Keeps your screen yours.** Workers open as background tabs. Ask to see them side by side and they become panes; ask again and they go back to tabs.

## Requirements

- Rex. The skill does nothing outside Rex.
- Claude Code with background sessions (`claude --bg`)
- `jq`
- Codex CLI, only for Codex workers

Tested on macOS with Rex 1.0.1, Claude Code 2.1.354, and Codex CLI 0.179.0. Other platforms are untested.

## Install

```sh
git clone https://github.com/kyungkoo/rex-coordinate.git
cd rex-coordinate
mkdir -p ~/.claude/skills
ln -s "$PWD/skills/rex-coordinate" ~/.claude/skills/rex-coordinate
```

Then start a new Claude Code session inside Rex. The skill is a link to the cloned folder, so keep that folder.

To update, run `git pull` in the cloned folder. To uninstall, run `rm ~/.claude/skills/rex-coordinate`, which removes only the link.

## Use

Ask in your own words, in any language:

- "Split this into two worker sessions: one fixes the login bug, the other reviews the token code."
- "Have Codex review this diff."
- "Show the workers side by side." / "Move them back to tabs."
- "Clean up the workers."

You can also call it directly with `/rex-coordinate`.

## Good to know

- Closing a Claude worker's tab does not stop it. Closing a Codex worker's tab does.
- Claude workers use your normal permission settings. Approve or answer in the worker's own tab.
- Codex workers are read-only unless the lead gives them a worktree to edit. Follow-ups continue in the same tab. If the worker is busy, it handles them after its current answer. You can also type in the tab yourself.
- Claude Code and Codex ask you to trust a folder the first time. A worker does not start work there until you do.
- Each worker uses your own Claude or Codex plan.

## How it works

Claude workers are Claude Code background sessions, and the tabs are views attached to them. Four small bash scripts fill the gaps:

| Script | Job |
|---|---|
| `wait-claude` | Waits until a Claude worker finishes or needs an answer |
| `codex-worker` | Runs interactive Codex in a tab, sends follow-ups, and waits for each answer |
| `layout` | Moves workers between tabs and panes, then restores your focus |
| `workers` | Tracks workers started by the lead session and their worktrees |

## License

[MIT](LICENSE)
