---
name: rex-coordinate
description: Rex 터미널에서 메인 세션(lead)이 별도의 Claude Code나 Codex 세션(worker)을 탭으로 띄워 작업을 맡기고, 진행을 살피고, 결과를 확인한다. "하위 세션으로 진행해 줘", "worker로 나눠서 해 줘", "Codex에 맡겨 줘", "병렬로 진행해 줘"라고 할 때, 띄운 worker에 추가 지시를 하거나 "나란히 보여 줘", "다시 탭으로", "worker 정리해 줘"라고 할 때 쓴다. 요청이 없어도 오래 걸리는 독립 작업이 둘 이상이라 나누는 편이 나을 때 쓴다. Rex 밖(REX_BLOCK이 없음)이나 검색처럼 결론만 필요한 짧은 일에는 쓰지 않는다.
---

# rex-coordinate

이 세션이 lead다. 사용자는 lead하고만 대화한다. lead는 작업을 나누고, worker에 맡기고, 결과를 직접 확인해 보고한다.

- worker는 lead가 띄운 별도 세션이다. worker마다 Rex 탭이 하나 생긴다.
- worker는 다른 worker를 띄우지 않는다. 지시문에 이 말을 넣는다.
- 먼저 `echo "$REX_BLOCK"`으로 Rex 안인지 확인한다. 비어 있으면 worker를 하나도 띄우지 말고, Rex 밖이라 이 스킬을 쓸 수 없다고 알린 뒤 직접 처리하거나 서브에이전트를 쓴다. 세션 시작 안내에 Rex가 pane을 알 수 없다고 나오면, 탭을 열 세션을 사용자에게 먼저 묻는다.

아래에서 `S`는 이 파일이 있는 폴더의 `scripts` 절대 경로다.

## 1. 맡길지 정하기

사용자가 방법을 지정하면 그대로 따른다. 지정하지 않으면 다음 기준으로 고르고, 고른 방법과 이유를 한 줄로 알린다.

| 방법 | 쓸 때 |
|---|---|
| 직접 처리(기본) | 작거나 순서대로 해야 하는 일 |
| 서브에이전트 | 검색이나 조사처럼 결론만 받으면 되는 짧은 일 |
| Claude worker | 오래 걸리거나, 파일을 따로 수정하거나, 사용자가 보면서 개입할 일 |
| Codex worker | 다른 모델의 관점이 필요한 코드 리뷰나 원인 분석, 사용자가 Codex를 지정한 일 |

## 2. model과 effort 정하기

worker마다 반드시 둘 다 지정한다. 작업의 난도와 틀렸을 때의 위험으로 판단하고, 띄울 때 고른 값과 이유를 한 줄로 알린다. 저장소의 `AGENTS.md`나 `CLAUDE.md`에 기준이 있으면 그것을 따른다.

- 결과를 쉽게 확인할 수 있는 정형 작업은 가볍고 빠른 model과 낮은 effort로 충분하다.
- Codex의 가벼운 model은 effort를 medium부터 쓴다. `gpt-6-luna`를 low로 썼을 때 파일을 열지 않고 답을 지어냈다(2026-12-22, 두 번 모두).
- 설계 판단이 크거나 회귀 위험이 있으면 상위 model과 높은 effort를 쓴다.
- Claude의 model은 `opus`, `sonnet`, `haiku` 같은 별칭으로 지정한다.
- Codex의 model과 effort는 기억에 의존하지 말고 아래 명령으로 확인한다. 설명을 보고 고르며, Ollama 모델은 사용자가 지정할 때만 쓴다.

```sh
codex debug models | jq -r '.models[] | select(.visibility == "list") | "\(.slug) | \(.description) | \([.supported_reasoning_levels[].effort] | join(","))"'
```

## 3. 지시문 쓰기

worker는 이 대화를 보지 못한다. 임시 폴더에 지시문 파일을 만들고 다음을 적는다.

- 역할: worker이며 다른 worker를 띄우지 않는다는 것
- 목표: 끝났을 때 무엇이 달라져 있어야 하는지
- 배경: 관련 파일 경로, 이미 확인했거나 제외한 것
- 제약: 건드리지 말 것, 커밋 허용 여부. 푸시, PR 생성, 외부 게시는 하지 않는다
- 완료 조건: 실행할 검증 명령, 보고에 넣을 근거, 수정한 파일의 절대 경로

## 4. Claude worker

```sh
[ -n "$REX_BLOCK" ] && cd "$dir" && claude --bg --name "로그인 수정 (Claude)" --model opus --effort high -- "$(cat "$brief_file")"
rex window new "로그인 수정 (Claude)" --focus=false --json -- claude attach ID
```

첫 명령이 출력하는 `backgrounded · ID`의 ID로 둘째 명령을 실행해 탭을 연다. 둘째 명령의 `block_ids`가 탭의 BLOCK이다. 이어서 아래 명령을 **백그라운드 Bash**로 실행한다. worker가 끝나거나 답을 기다리면 상태와 마지막 내용을 출력하고 lead가 다시 깨어난다.

```sh
S/wait-claude ID
```

| 출력 | 할 일 |
|---|---|
| `state=done` | 함께 출력된 보고를 읽고 결과를 확인한다(6절) |
| `state=blocked` | 어느 탭에서 무엇을 기다리는지 사용자에게 알린다. 승인과 질문의 답은 사용자가 그 탭에서 직접 한다. 바로 `wait-claude ID`를 다시 백그라운드로 실행해 둔다 |
| `state=failed`, `state=stopped` | `rex capture -b BLOCK --trim`으로 탭 내용을 확인해 사용자에게 알린다 |

- `wait-claude`는 이미 알린 상태를 다시 알리지 않는다. 새로 지시한 것이 없으면 끝난 worker에 다시 실행하지 않는다.
- 추가 지시는 `SendMessage`로 worker 이름에 보낸 뒤 `wait-claude ID`를 다시 백그라운드로 실행한다.
- `Workspace not trusted`로 실패하면 신뢰 설정을 대신 바꾸지 않는다. `rex window new "폴더 신뢰" -c "$dir" -- claude`로 탭을 열고, 사용자가 승인한 뒤 다시 띄운다.
- git 저장소에서는 Claude worker가 파일을 수정하기 전에 자기 워크트리로 옮긴다. 결과를 확인할 때 worker가 보고한 경로를 본다. git 저장소가 아니면 지시문에 "git 저장소가 아니니 제자리에서 수정한다"고 적고, 같은 파일을 여러 worker에 맡기지 않는다.
- 탭을 닫아도 worker는 계속 실행된다. 위의 둘째 명령으로 다시 연다.

## 5. Codex worker

**백그라운드 Bash**로 실행한다. Codex가 끝나면 결과를 출력하고 lead가 다시 깨어난다.

```sh
S/codex-worker "로그인 리뷰 (Codex)" "$dir" MODEL EFFORT read-only "$brief_file"
```

- 시작하자마자 `block=`을, 끝나면 `exit=`, `session=`, `result=`과 보고를 출력한다. 실행 중에 탭을 옮기려면 백그라운드 작업의 출력 파일에서 `block=`을 읽는다.
- 출력의 `session=` 값을 마지막 인자로 붙이면 같은 대화에 이어서 지시한다. 이때 새 탭이 열리므로 이전 탭은 닫는다.
- `exit=`가 0이 아니면 `rex capture -b BLOCK --trim`으로 탭에 남은 오류를 확인한다.
- 실행 중에는 추가 지시를 할 수 없다. 탭을 닫으면 작업도 끝난다.
- 기본은 `read-only`다. 수정을 맡길 때는 lead가 먼저 워크트리를 만들고 그 경로를 `$dir`로 넘겨 `workspace-write`로 실행한다. 커밋은 lead가 한다.
- 사용자가 직접 이어서 대화하려면 탭에서 `codex resume SESSION_ID`를 연다.

## 6. 결과 확인과 보고

worker의 보고를 그대로 믿지 않는다.

1. 수정 작업은 worker 워크트리의 `git status`와 diff를 직접 읽는다.
2. 검증 명령을 다시 실행하거나 원본 결과 파일을 확인한다.
3. 조사와 리뷰는 지목한 파일과 줄을 열어 맞는지 확인한다.
4. 사용자에게는 결론, 직접 확인한 것, 확인하지 못한 것을 나눠 보고한다.

머지, 푸시, PR 생성은 사용자가 요청한 범위에서 lead가 한다.

## 7. 화면 배치

기본은 탭이고 보던 화면은 옮기지 않는다. 다른 PC의 Rex도 같은 배치를 보므로 pane은 사용자가 요청할 때만 만든다.

```sh
S/layout side BLOCK [BLOCK...]   # lead 오른쪽에 위에서 아래로 나란히
S/layout tab BLOCK "NAME"        # 다시 탭으로
```

`rex move`를 직접 쓰면 포커스가 옮긴 pane으로 넘어간다. `layout`은 배치를 바꾼 뒤 사용자가 보던 탭과 포커스를 되돌린다.

## 8. 정리

결과를 보고한 뒤 정리해도 되는지 묻고, 이 세션에서 띄운 worker만 정리한다.

- 탭은 `rex block close BLOCK`으로 닫는다.
- Claude worker는 `claude stop ID`로 끝낸다. 목록에서도 지우려면 `claude rm ID`를 쓴다. 그다음 `rm -f ~/.cache/rex-coordinate/ID`로 알림 기록을 지운다.
- `claude rm`은 worker의 워크트리도 지운다. 커밋하지 않았거나 옮기지 않은 변경이 있으면 실행하지 않고 먼저 알린다.
