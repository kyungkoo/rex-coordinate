# rex-coordinate

[English](README.md) | 한국어

[Rex](https://www.superlogical.com/rex) 터미널에서 쓰는 [Claude Code](https://code.claude.com) 스킬입니다. 사용자는 메인 세션(lead) 하나하고만 대화합니다. lead는 별도의 Claude Code나 Codex 세션(worker)을 Rex 탭으로 띄워 작업을 맡기고, 진행을 살피고, 결과를 직접 확인한 뒤 보고합니다.

개인이 만든 비공식 프로젝트이며 Superlogical, Anthropic, OpenAI와 관련이 없습니다.

## 하는 일

- **필요할 때 작업을 나눕니다.** lead가 직접 할지, 서브에이전트를 쓸지, worker를 띄울지 고릅니다. 사용자가 방법을 지정하면 그대로 따릅니다.
- **worker마다 model과 effort를 정하고** 이유를 알려 줍니다.
- **worker가 끝나면 lead가 다시 깨어납니다.** Claude worker가 승인이나 답을 기다릴 때도 알려 줍니다.
- **결과를 직접 확인합니다.** diff를 읽거나, 테스트를 실행하거나, worker가 지목한 줄을 열어 봅니다.
- **보던 화면을 바꾸지 않습니다.** worker는 뒤에서 탭으로 열립니다. 요청하면 pane으로 나란히 보여 주고, 다시 탭으로 되돌립니다.

## 필요한 것

- Rex. Rex 밖에서는 동작하지 않습니다.
- 백그라운드 세션(`claude --bg`)을 지원하는 Claude Code
- `jq`
- Codex CLI. Codex worker를 쓸 때만 필요합니다.

macOS에서 Rex 1.0.1, Claude Code 2.1.354, Codex CLI 0.179.0으로 시험했습니다. 다른 운영체제에서는 시험하지 않았습니다.

## 설치

```sh
git clone https://github.com/kyungkoo/rex-coordinate.git
cd rex-coordinate
mkdir -p ~/.claude/skills
ln -s "$PWD/skills/rex-coordinate" ~/.claude/skills/rex-coordinate
```

설치한 뒤 Rex 안에서 Claude Code 세션을 새로 시작합니다. 스킬은 클론한 폴더를 가리키는 링크이므로 그 폴더를 지우지 않습니다.

업데이트하려면 클론한 폴더에서 `git pull`을 실행합니다. 제거는 `rm ~/.claude/skills/rex-coordinate`로 하며, 이 명령은 링크만 지웁니다.

## 사용법

평소 말하듯 요청하면 됩니다.

- "하위 세션 두 개로 나눠서, 하나는 로그인 버그를 고치고 하나는 토큰 코드를 리뷰해 줘."
- "이 diff를 Codex에 맡겨서 리뷰해 줘."
- "worker를 나란히 보여 줘.", "다시 탭으로 돌려 줘."
- "worker 정리해 줘."

`/rex-coordinate`로 직접 부를 수도 있습니다.

## 알아 둘 점

- Claude worker는 탭을 닫아도 계속 실행됩니다. Codex worker는 탭을 닫으면 끝납니다.
- Claude worker는 평소의 권한 설정을 그대로 씁니다. 승인과 답변은 그 worker의 탭에서 합니다.
- Codex worker는 읽기 전용이 기본이고, lead가 수정할 워크트리를 만들어 줄 때만 파일을 고칩니다. 추가 지시는 같은 탭에서 이어지고, 작업 중에 보내면 하던 답변을 마친 뒤 처리합니다. 탭에 직접 입력해도 됩니다.
- Claude Code와 Codex는 처음 쓰는 폴더를 신뢰할지 묻습니다. 승인하기 전에는 worker가 그 폴더에서 작업을 시작하지 않습니다.
- worker는 사용자의 Claude와 Codex 요금제 사용량을 씁니다.

## 동작 방식

Claude worker는 Claude Code의 백그라운드 세션이고, 탭은 그 세션에 연결한 화면입니다. 부족한 부분만 작은 bash 스크립트 네 개로 채웁니다.

| 스크립트 | 하는 일 |
|---|---|
| `wait-claude` | Claude worker가 끝나거나 답을 기다릴 때까지 기다립니다 |
| `codex-worker` | 탭에서 대화형 Codex를 띄우고, 추가 지시를 보내고, 답변을 기다려 돌려줍니다 |
| `layout` | worker를 탭과 pane 사이에서 옮긴 뒤 보던 포커스를 되돌립니다 |
| `workers` | lead 세션이 띄운 worker와 워크트리 경로를 기록하고 조회합니다 |

## 라이선스

[MIT](LICENSE)
