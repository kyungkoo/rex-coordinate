# rex-coordinate

[English](#english) | [한국어](#한국어)

## English

A [Claude Code](https://code.claude.com) skill for the [Rex](https://www.superlogical.com/rex) terminal. You talk to one main session (the lead). It hands work to separate Claude Code or Codex sessions (workers) in their own Rex tabs, follows their progress, and checks their results before reporting back.

This is an unofficial project. It is not affiliated with Superlogical, Anthropic, or OpenAI.

### What it does

- **Splits work when it helps.** The lead chooses between doing the work itself, using a subagent, or starting a worker. If you name a method, it follows you.
- **Sets the model and effort per worker** and tells you why.
- **Wakes up when a worker finishes.** For Claude workers, it also tells you when one is waiting for an approval or an answer.
- **Checks the result itself** by reading the diff, running the tests, or opening the cited lines.
- **Keeps your screen yours.** Workers open as background tabs. Ask to see them side by side and they become panes; ask again and they go back to tabs.

### Requirements

- Rex. The skill does nothing outside Rex.
- Claude Code with background sessions (`claude --bg`)
- `jq`
- Codex CLI, only for Codex workers

Tested on macOS with Rex 1.0.1, Claude Code 2.1.354, and Codex CLI 0.179.0. Other platforms are untested.

### Install

```sh
git clone https://github.com/kyungkoo/rex-coordinate.git ~/github/rex-coordinate
mkdir -p ~/.claude/skills
ln -s ~/github/rex-coordinate/skills/rex-coordinate ~/.claude/skills/rex-coordinate
```

You can clone it anywhere; use the same path in the `ln` command. Then start a new Claude Code session inside Rex.

Update with `git -C ~/github/rex-coordinate pull`. Uninstall with `rm ~/.claude/skills/rex-coordinate`, which removes only the link.

### Use

Ask in your own words, in any language:

- "Split this into two worker sessions: one fixes the login bug, the other reviews the token code."
- "Have Codex review this diff."
- "Show the workers side by side." / "Move them back to tabs."
- "Clean up the workers."

You can also call it directly with `/rex-coordinate`.

### Good to know

- Closing a Claude worker's tab does not stop it. Closing a Codex worker's tab does.
- Claude workers use your normal permission settings. Approve or answer in the worker's own tab.
- Codex workers are read-only unless the lead gives them a worktree to edit. They take follow-ups only after they finish.
- Claude Code asks you to trust a folder the first time. Workers cannot start there until you do.
- Each worker uses your own Claude or Codex plan.

### How it works

Claude workers are Claude Code background sessions, and the tabs are views attached to them. Three small bash scripts fill the gaps:

| Script | Job |
|---|---|
| `wait-claude` | Waits until a Claude worker finishes or needs an answer |
| `codex-worker` | Runs `codex exec` in a tab, reports its state to Rex, and returns the result |
| `layout` | Moves workers between tabs and panes, then restores your focus |

## 한국어

[Rex](https://www.superlogical.com/rex) 터미널에서 쓰는 [Claude Code](https://code.claude.com) 스킬입니다. 사용자는 메인 세션(lead) 하나하고만 대화합니다. lead는 별도의 Claude Code나 Codex 세션(worker)을 Rex 탭으로 띄워 작업을 맡기고, 진행을 살피고, 결과를 직접 확인한 뒤 보고합니다.

개인이 만든 비공식 프로젝트이며 Superlogical, Anthropic, OpenAI와 관련이 없습니다.

### 하는 일

- **필요할 때 작업을 나눕니다.** lead가 직접 할지, 서브에이전트를 쓸지, worker를 띄울지 고릅니다. 사용자가 방법을 지정하면 그대로 따릅니다.
- **worker마다 model과 effort를 정하고** 이유를 알려 줍니다.
- **worker가 끝나면 lead가 다시 깨어납니다.** Claude worker가 승인이나 답을 기다릴 때도 알려 줍니다.
- **결과를 직접 확인합니다.** diff를 읽거나, 테스트를 실행하거나, worker가 지목한 줄을 열어 봅니다.
- **보던 화면을 바꾸지 않습니다.** worker는 뒤에서 탭으로 열립니다. 요청하면 pane으로 나란히 보여 주고, 다시 탭으로 되돌립니다.

### 필요한 것

- Rex. Rex 밖에서는 동작하지 않습니다.
- 백그라운드 세션(`claude --bg`)을 지원하는 Claude Code
- `jq`
- Codex CLI. Codex worker를 쓸 때만 필요합니다.

macOS에서 Rex 1.0.1, Claude Code 2.1.354, Codex CLI 0.179.0으로 시험했습니다. 다른 운영체제에서는 시험하지 않았습니다.

### 설치

```sh
git clone https://github.com/kyungkoo/rex-coordinate.git ~/github/rex-coordinate
mkdir -p ~/.claude/skills
ln -s ~/github/rex-coordinate/skills/rex-coordinate ~/.claude/skills/rex-coordinate
```

다른 폴더에 클론해도 됩니다. 그때는 `ln` 명령의 경로도 같이 바꿉니다. 설치한 뒤 Rex 안에서 Claude Code 세션을 새로 시작합니다.

업데이트는 `git -C ~/github/rex-coordinate pull`로 합니다. 제거는 `rm ~/.claude/skills/rex-coordinate`로 하며, 이 명령은 링크만 지웁니다.

### 사용법

평소 말하듯 요청하면 됩니다.

- "하위 세션 두 개로 나눠서, 하나는 로그인 버그를 고치고 하나는 토큰 코드를 리뷰해 줘."
- "이 diff를 Codex에 맡겨서 리뷰해 줘."
- "worker를 나란히 보여 줘.", "다시 탭으로 돌려 줘."
- "worker 정리해 줘."

`/rex-coordinate`로 직접 부를 수도 있습니다.

### 알아 둘 점

- Claude worker는 탭을 닫아도 계속 실행됩니다. Codex worker는 탭을 닫으면 끝납니다.
- Claude worker는 평소의 권한 설정을 그대로 씁니다. 승인과 답변은 그 worker의 탭에서 합니다.
- Codex worker는 읽기 전용이 기본이고, lead가 수정할 워크트리를 만들어 줄 때만 파일을 고칩니다. 추가 지시는 작업이 끝난 뒤에 할 수 있습니다.
- Claude Code는 처음 쓰는 폴더를 신뢰할지 묻습니다. 승인하기 전에는 그 폴더에서 worker를 띄울 수 없습니다.
- worker는 사용자의 Claude와 Codex 요금제 사용량을 씁니다.

### 동작 방식

Claude worker는 Claude Code의 백그라운드 세션이고, 탭은 그 세션에 연결한 화면입니다. 부족한 부분만 작은 bash 스크립트 세 개로 채웁니다.

| 스크립트 | 하는 일 |
|---|---|
| `wait-claude` | Claude worker가 끝나거나 답을 기다릴 때까지 기다립니다 |
| `codex-worker` | 탭에서 `codex exec`를 실행하고, 상태를 Rex에 알리고, 결과를 돌려줍니다 |
| `layout` | worker를 탭과 pane 사이에서 옮긴 뒤 보던 포커스를 되돌립니다 |
