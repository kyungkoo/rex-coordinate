#!/bin/bash
# Mock-based automated tests for rex-coordinate scripts.
# Test functions are invoked indirectly by name via run_test.
# shellcheck disable=SC2317,SC2329

set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
scripts_dir=$repo_root/skills/rex-coordinate/scripts

pass=0
fail=0
work=''

setup_env() {
  work=$(mktemp -d)
  mkdir -p "$work/bin" "$work/home/.claude/projects/proj1" "$work/codex/sessions/2026/12/22" "$work/project" "$work/mock"
  export MOCK_DIR=$work/mock
  export HOME=$work/home
  export CLAUDE_CONFIG_DIR=$work/home/.claude
  export CODEX_HOME=$work/codex
  export REX_BLOCK=lead-1
  export PATH="$work/bin:$PATH"

  # Instant sleep so polling loops run quickly.
  cat >"$work/bin/sleep" <<'EOF'
#!/bin/bash
exit 0
EOF
  chmod +x "$work/bin/sleep"

  cat >"$work/bin/claude" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$MOCK_DIR/claude.calls"
if [ -n "${MOCK_CLAUDE_HOOK:-}" ] && [ -x "$MOCK_CLAUDE_HOOK" ]; then
  "$MOCK_CLAUDE_HOOK" "$@"
  exit $?
fi
if [ "${1:-}" = "agents" ]; then
  if [ -f "$MOCK_DIR/claude_agents_seq" ]; then
    idx=0
    [ ! -f "$MOCK_DIR/claude_idx" ] || idx=$(cat "$MOCK_DIR/claude_idx")
    idx=$((idx + 1))
    echo "$idx" >"$MOCK_DIR/claude_idx"
    if [ -f "$MOCK_DIR/claude_agents_${idx}.json" ]; then
      cat "$MOCK_DIR/claude_agents_${idx}.json"
      exit 0
    fi
  fi
  if [ -f "$MOCK_DIR/claude_agents.json" ]; then
    cat "$MOCK_DIR/claude_agents.json"
    exit 0
  fi
  echo '[]'
  exit 0
fi
exit 0
EOF
  chmod +x "$work/bin/claude"

  cat >"$work/bin/codex" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$MOCK_DIR/codex.calls"
if [ -n "${MOCK_CODEX_HOOK:-}" ] && [ -x "$MOCK_CODEX_HOOK" ]; then
  "$MOCK_CODEX_HOOK" "$@"
fi
exit 0
EOF
  chmod +x "$work/bin/codex"

  cat >"$work/bin/rex" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >>"$MOCK_DIR/rex.calls"
{
  printf 'ARGS'
  for a in "$@"; do
    printf '|%s' "$a"
  done
  printf '\n'
} >>"$MOCK_DIR/rex.argv"
cmd=${1:-}
sub=${2:-}
case "$cmd" in
  window)
    case "$sub" in
      new)
        if [ -f "$MOCK_DIR/rex_new_id" ]; then
          id=$(head -1 "$MOCK_DIR/rex_new_id")
          tail -n +2 "$MOCK_DIR/rex_new_id" >"$MOCK_DIR/rex_new_id.tmp" || true
          mv "$MOCK_DIR/rex_new_id.tmp" "$MOCK_DIR/rex_new_id"
        else
          id=blk-new
        fi
        if [ "$id" = "EMPTY" ]; then
          echo '{"block_ids":[]}'
        else
          printf '{"block_ids":["%s"]}\n' "$id"
        fi
        if [ -f "$MOCK_DIR/rex_new_hook" ]; then
          bash "$MOCK_DIR/rex_new_hook" "$id" "$@"
        fi
        exit 0
        ;;
      ls)
        if [ -f "$MOCK_DIR/rex_window_ls.json" ]; then
          cat "$MOCK_DIR/rex_window_ls.json"
        else
          echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"lead-1"}]}'
        fi
        exit 0
        ;;
    esac
    ;;
  block)
    case "$sub" in
      inspect)
        [ ! -f "$MOCK_DIR/rex_inspect_fail" ] || exit 1
        echo '{}'
        exit 0
        ;;
      close)
        [ ! -f "$MOCK_DIR/rex_close_fail" ] || exit 1
        exit 0
        ;;
    esac
    ;;
  move)
    if [ -f "$MOCK_DIR/rex_move_fail_target" ] && [ "${2:-}" = "$(cat "$MOCK_DIR/rex_move_fail_target")" ]; then
      exit 1
    fi
    [ ! -f "$MOCK_DIR/rex_move_fail" ] || exit 1
    exit 0
    ;;
  focus)
    exit 0
    ;;
  wait)
    if [ -n "${MOCK_WAIT_HOOK:-}" ] && [ -x "$MOCK_WAIT_HOOK" ]; then
      "$MOCK_WAIT_HOOK" "$@"
      exit $?
    fi
    if [ -f "$MOCK_DIR/rex_wait_seq" ]; then
      idx=0
      [ ! -f "$MOCK_DIR/rex_wait_idx" ] || idx=$(cat "$MOCK_DIR/rex_wait_idx")
      idx=$((idx + 1))
      echo "$idx" >"$MOCK_DIR/rex_wait_idx"
      line=$(sed -n "${idx}p" "$MOCK_DIR/rex_wait_seq")
      if [ -n "$line" ]; then
        echo "$line"
        if [[ $line == *"timed out"* ]]; then
          exit 124
        fi
        exit 0
      fi
    fi
    echo "timed out"
    exit 124
    ;;
  capture)
    if [ -f "$MOCK_DIR/rex_capture.txt" ]; then
      cat "$MOCK_DIR/rex_capture.txt"
    fi
    exit 0
    ;;
esac
exit 0
EOF
  chmod +x "$work/bin/rex"
}

teardown_env() {
  if [ -n "$work" ] && [ -d "$work" ]; then
    rm -rf "$work"
  fi
  work=''
}

assert_eq() {
  local expected=$1 actual=$2 msg=$3
  if [ "$expected" != "$actual" ]; then
    echo "FAIL: $msg" >&2
    echo "  expected: [$expected]" >&2
    echo "  actual:   [$actual]" >&2
    return 1
  fi
}

assert_contains() {
  local needle=$1 haystack=$2 msg=$3
  if [[ $haystack != *"$needle"* ]]; then
    echo "FAIL: $msg" >&2
    echo "  expected to contain: [$needle]" >&2
    echo "  actual: [$haystack]" >&2
    return 1
  fi
}

assert_not_contains() {
  local needle=$1 haystack=$2 msg=$3
  if [[ $haystack == *"$needle"* ]]; then
    echo "FAIL: $msg" >&2
    echo "  expected NOT to contain: [$needle]" >&2
    echo "  actual: [$haystack]" >&2
    return 1
  fi
}

run_test() {
  local name=$1 rc
  shift
  set +e
  (
    set -euo pipefail
    trap teardown_env EXIT
    setup_env
    "$@"
  )
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    echo "PASS: $name"
    pass=$((pass + 1))
  else
    echo "FAIL: $name" >&2
    fail=$((fail + 1))
  fi
}

# --- wait-claude tests ---

test_wait_claude_requires_rex_block() {
  local rc=0
  env -u REX_BLOCK "$scripts_dir/wait-claude" abc-123 >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ]
}

test_wait_claude_invalid_id() {
  local rc=0
  "$scripts_dir/wait-claude" "../bad" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "invalid worker id exits 2"
}

test_wait_claude_done_and_dedup() {
  local log="$CLAUDE_CONFIG_DIR/projects/proj1/sess-1.jsonl"
  cat >"$log" <<'EOF'
{"type":"assistant","uuid":"a1","message":{"content":[{"type":"text","text":"All done"}]}}
EOF
  echo '[{"id":"w-1","state":"done","sessionId":"sess-1","waitingFor":null},{"id":"w-1","state":"working","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"

  local out
  out=$("$scripts_dir/wait-claude" w-1)
  assert_contains "state=done waiting=-" "$out" "reports first matching done state"
  assert_contains "All done" "$out" "reports assistant text"

  # Running again with same state should skip the duplicate and exit not found once removed.
  echo '[{"id":"w-1","state":"done","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents_1.json"
  echo '[]' >"$MOCK_DIR/claude_agents.json"
  touch "$MOCK_DIR/claude_agents_seq"
  local rc=0
  out=$("$scripts_dir/wait-claude" w-1 2>&1) || rc=$?
  assert_eq 1 "$rc" "duplicate done state is not reported again"
  assert_contains "not found" "$out" "eventual not found after skipping duplicate"
}

test_wait_claude_sendmessage_race() {
  local log="$CLAUDE_CONFIG_DIR/projects/proj1/sess-1.jsonl"
  cat >"$log" <<'EOF'
{"type":"assistant","uuid":"a1","message":{"content":[{"type":"text","text":"First answer"}]}}
EOF
  echo '[{"id":"w-1","state":"done","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"
  "$scripts_dir/wait-claude" w-1 >/dev/null

  # Simulate SendMessage appended a user line before state flips to working.
  echo '{"type":"user","uuid":"u2","message":{"content":"follow up"}}' >>"$log"
  echo '[{"id":"w-1","state":"done","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents_1.json"
  echo '[{"id":"w-1","state":"working","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents_2.json"
  echo '[{"id":"w-1","state":"done","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents_3.json"
  cat >"$work/claude_hook.sh" <<'EOF'
#!/bin/bash
idx=0
[ ! -f "$MOCK_DIR/claude_idx" ] || idx=$(cat "$MOCK_DIR/claude_idx")
idx=$((idx + 1))
echo "$idx" >"$MOCK_DIR/claude_idx"
if [ "$idx" -eq 3 ]; then
  echo '{"type":"assistant","uuid":"a2","message":{"content":[{"type":"text","text":"Second answer"}]}}' >>"$CLAUDE_CONFIG_DIR/projects/proj1/sess-1.jsonl"
fi
cat "$MOCK_DIR/claude_agents_${idx}.json"
EOF
  chmod +x "$work/claude_hook.sh"
  export MOCK_CLAUDE_HOOK=$work/claude_hook.sh

  local out
  out=$("$scripts_dir/wait-claude" w-1)
  assert_contains "state=done waiting=-" "$out" "waits for new assistant reply"
  assert_contains "Second answer" "$out" "prints new answer"
  assert_not_contains "First answer" "$out" "does not re-report stale answer"
}

test_wait_claude_torn_jsonl_retries_without_dropping() {
  local log="$CLAUDE_CONFIG_DIR/projects/proj1/sess-torn.jsonl"
  echo '{"type":"assistant","uuid":"a1","message":{"content":[{"type":"text","text":"OK"}]}' >"$log"
  echo '[{"id":"w-t","state":"done","sessionId":"sess-torn","waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"

  cat >"$work/claude_hook.sh" <<'EOF'
#!/bin/bash
idx=0
[ ! -f "$MOCK_DIR/claude_idx" ] || idx=$(cat "$MOCK_DIR/claude_idx")
idx=$((idx + 1))
echo "$idx" >"$MOCK_DIR/claude_idx"
if [ "$idx" -eq 2 ]; then
  echo '{"type":"assistant","uuid":"a1","message":{"content":[{"type":"text","text":"Recovered reply"}]}}' >"$CLAUDE_CONFIG_DIR/projects/proj1/sess-torn.jsonl"
fi
cat "$MOCK_DIR/claude_agents.json"
EOF
  chmod +x "$work/claude_hook.sh"
  export MOCK_CLAUDE_HOOK=$work/claude_hook.sh

  local out
  out=$("$scripts_dir/wait-claude" w-t)
  assert_contains "Recovered reply" "$out" "retries torn JSONL instead of committing seen"
}

test_wait_claude_bounded_log_errors() {
  local log="$CLAUDE_CONFIG_DIR/projects/proj1/sess.jsonl" seen="$HOME/.cache/rex-coordinate/w"
  local out rc kind
  echo '[{"id":"w","state":"done","sessionId":"sess"}]' >"$MOCK_DIR/claude_agents.json"
  echo '{"type":"assistant","uuid":"a","message":{"content":"first"}}' >"$log"
  "$scripts_dir/wait-claude" w >/dev/null
  cp "$seen" "$work/original"
  # Force a finite test even if the retry limit regresses.
  touch "$MOCK_DIR/claude_agents_seq"
  local i
  for ((i = 1; i <= 10; i++)); do
    cp "$MOCK_DIR/claude_agents.json" "$MOCK_DIR/claude_agents_${i}.json"
  done
  echo '[]' >"$MOCK_DIR/claude_agents.json"
  for kind in missing empty corrupt; do
    case $kind in
      missing) rm -f "$log" ;;
      empty) : >"$log" ;;
      corrupt) echo '{' >"$log" ;;
    esac
    echo 0 >"$MOCK_DIR/claude_idx"
    rc=0
    out=$("$scripts_dir/wait-claude" w 2>&1) || rc=$?
    assert_eq 1 "$rc" "$kind log must fail"
    assert_eq 10 "$(cat "$MOCK_DIR/claude_idx")" "$kind log has bounded retries"
    assert_contains "session log" "$out" "$kind log returns a diagnostic"
    assert_not_contains "state=done" "$out" "no false success"
    cmp "$work/original" "$seen"
  done
  rm -f "$MOCK_DIR/claude_agents_seq"
  cp "$MOCK_DIR/claude_agents_1.json" "$MOCK_DIR/claude_agents.json"
  echo '{"type":"assistant","uuid":"b","message":{"content":"recovered"}}' >"$log"
  out=$("$scripts_dir/wait-claude" w)
  assert_contains "recovered" "$out" "recovered log can still be reported"
}

test_wait_claude_late_log() {
  cat >"$work/late.sh" <<'EOF'
#!/bin/bash
if [ -f "$MOCK_DIR/first" ]; then
  echo '{"type":"assistant","message":{"content":"first line\nsecond line"}}' >"$CLAUDE_CONFIG_DIR/projects/proj1/sess.jsonl"
fi
touch "$MOCK_DIR/first"
echo '[{"id":"w","state":"done","sessionId":"sess"}]'
EOF
  chmod +x "$work/late.sh"
  export MOCK_CLAUDE_HOOK=$work/late.sh
  local out
  out=$("$scripts_dir/wait-claude" w)
  assert_eq $'state=done waiting=-\nfirst line\nsecond line' "$out" "waits for complete response"
}

test_wait_claude_empty_state_and_waiting_newlines() {
  printf '%s\n' '[{"id":"w-e","state":"","sessionId":"sess-e","waitingFor":"line1\nline2\tmore"}]' >"$MOCK_DIR/claude_agents.json"
  local out
  out=$("$scripts_dir/wait-claude" w-e)
  assert_eq "state=unknown waiting=line1 line2 more" "$out" "empty state does not shift columns"
}

test_wait_claude_blocked_to_stopped_without_new_log() {
  local log="$CLAUDE_CONFIG_DIR/projects/proj1/sess-1.jsonl"
  cat >"$log" <<'EOF'
{"type":"assistant","uuid":"a1","message":{"content":[{"type":"tool_use","name":"Bash","input":{"cmd":"ls"}}]}}
EOF
  printf '%s\n' '[{"id":"w-1","state":"blocked","sessionId":"sess-1","waitingFor":"permission prompt\there"}]' >"$MOCK_DIR/claude_agents.json"

  local out
  out=$("$scripts_dir/wait-claude" w-1)
  assert_contains "state=blocked waiting=permission prompt here" "$out" "normalizes waitingFor whitespace"
  assert_contains "Bash" "$out" "renders tool_use message"

  # Transition to stopped with no new JSONL line must still report.
  echo '[{"id":"w-1","state":"stopped","sessionId":"sess-1","waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"
  out=$("$scripts_dir/wait-claude" w-1)
  assert_contains "state=stopped waiting=-" "$out" "reports blocked to stopped transition"
}

test_wait_claude_failed_missing_log_and_null_session() {
  echo '[{"id":"w-1","state":"failed","sessionId":null,"waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"
  local out
  out=$("$scripts_dir/wait-claude" w-1)
  assert_eq "state=failed waiting=-" "$out" "reports failed immediately even with null sessionId"
}

test_wait_claude_content_variants_missing_uuid_and_newest_log() {
  local custom_dir="$work/custom-claude"
  mkdir -p "$custom_dir/projects/p1" "$custom_dir/projects/p2"
  export CLAUDE_CONFIG_DIR=$custom_dir
  local old_log="$custom_dir/projects/p1/sess-v.jsonl"
  local new_log="$custom_dir/projects/p2/sess-v.jsonl"
  echo '{"type":"assistant","message":{"content":"stale log"}}' >"$old_log"
  touch -t 202601010000 "$old_log"
  echo '{"type":"assistant","message":{"content":["ignored",null,{"type":"text","text":"newest log reply"}]}}' >"$new_log"
  touch -t 202612220000 "$new_log"
  echo '[{"id":"w-v","state":"done","sessionId":"sess-v","waitingFor":null}]' >"$MOCK_DIR/claude_agents.json"

  local out
  out=$("$scripts_dir/wait-claude" w-v)
  assert_contains "newest log reply" "$out" "picks newest log and skips non-object content items"

  # Consecutive assistant record lacking uuid/message.id must still advance.
  echo '{"type":"assistant","message":{"content":"second without uuid"}}' >>"$new_log"
  out=$("$scripts_dir/wait-claude" w-v)
  assert_contains "second without uuid" "$out" "advances mark by assistant count without uuid"

  echo '{"type":"assistant","uuid":"a3","message":{"content":null}}' >>"$new_log"
  out=$("$scripts_dir/wait-claude" w-v)
  assert_contains "state=done waiting=-" "$out" "handles null content without jq error"
}

# --- codex-worker tests ---

test_codex_requires_rex_block_and_valid_args() {
  local brief="$work/brief.txt"
  echo "hello" >"$brief"
  local rc=0
  env -u REX_BLOCK "$scripts_dir/codex-worker" start "n" "$work/project" m low read-only "$brief" >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ]

  rc=0
  "$scripts_dir/codex-worker" start "n" "$work/project" m low bad-sandbox "$brief" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects invalid sandbox"

  rc=0
  "$scripts_dir/codex-worker" start "n" "$work/project" m low read-only "$work/project" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects directory as brief"

  rc=0
  "$scripts_dir/codex-worker" start "n" "$work/project" m low read-only "$brief" "bad/id" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects invalid session id"

  rc=0
  "$scripts_dir/codex-worker" start "n" "$work/project" m low read-only "$brief" "s1" "extra" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects too many args"

  rc=0
  "$scripts_dir/codex-worker" send blk-1 "../bad" "$brief" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "send rejects invalid session id"

  echo "EMPTY" >"$MOCK_DIR/rex_new_id"
  rc=0
  "$scripts_dir/codex-worker" start "n" "$work/project" m low read-only "$brief" >/dev/null 2>&1 || rc=$?
  assert_eq 1 "$rc" "fails cleanly when rex window new returns empty block_ids"
}

test_codex_start_happy_path_and_no_daemon() {
  local brief="$work/brief.txt"
  echo "review repo" >"$brief"
  echo "blk-10" >"$MOCK_DIR/rex_new_id"

  cat >"$MOCK_DIR/rex_new_hook" <<'EOF'
last_arg="${!#}"
tag=$(printf '%s\n' "$last_arg" | sed -n 's/.*\[rex-coordinate message \([^]]*\)\].*/\1/p')
cat >"$CODEX_HOME/sessions/2026/12/22/rollout-sess-10.jsonl" <<JSONL
{"type":"session_meta","payload":{"id":"sess-10"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","text":"review [rex-coordinate message $tag]"},"turn_id":"t1"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"t10","last_agent_message":"WRONG TURN"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"t1","last_agent_message":"Looks good"}}
JSONL
EOF

  local out
  out=$("$scripts_dir/codex-worker" start "Review" "$work/project" gpt-x medium read-only "$brief")
  assert_contains "block=blk-10" "$out" "prints block id"
  assert_contains "session=sess-10" "$out" "prints session id"
  assert_contains "state=done" "$out" "prints done state"
  assert_contains "Looks good" "$out" "prints exact turn message"
  assert_not_contains "WRONG TURN" "$out" "does not collide t1 with t10"
  assert_contains "--no-daemon" "$(cat "$MOCK_DIR/rex.calls")" "passes --no-daemon"
}

test_codex_ignores_null_turn_id() {
  local brief="$work/brief.txt"
  echo "check null" >"$brief"
  echo "blk-null" >"$MOCK_DIR/rex_new_id"

  cat >"$MOCK_DIR/rex_new_hook" <<'EOF'
last_arg="${!#}"
tag=$(printf '%s\n' "$last_arg" | sed -n 's/.*\[rex-coordinate message \([^]]*\)\].*/\1/p')
cat >"$CODEX_HOME/sessions/2026/12/22/rollout-null.jsonl" <<JSONL
{"type":"session_meta","payload":{"id":"sess-null"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","text":"[rex-coordinate message $tag]"},"turn_id":null}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":null,"last_agent_message":"BAD NULL"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","text":"[rex-coordinate message $tag]"},"turn_id":"t-real"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"t-real","last_agent_message":"REAL REPLY"}}
JSONL
EOF

  local out
  out=$("$scripts_dir/codex-worker" start "Null" "$work/project" gpt-x medium read-only "$brief")
  assert_contains "REAL REPLY" "$out" "ignores null turn_id"
  assert_not_contains "BAD NULL" "$out" "does not match null completion"
}

test_codex_start_resume_and_missing_sessions_dir() {
  rm -rf "$CODEX_HOME/sessions"
  local brief="$work/brief.txt"
  echo "continue" >"$brief"
  echo "blk-11" >"$MOCK_DIR/rex_new_id"

  cat >"$MOCK_DIR/rex_new_hook" <<'EOF'
mkdir -p "$CODEX_HOME/sessions/2026/12/22"
last_arg="${!#}"
tag=$(printf '%s\n' "$last_arg" | sed -n 's/.*\[rex-coordinate message \([^]]*\)\].*/\1/p')
cat >"$CODEX_HOME/sessions/2026/12/22/rollout-sess-resume.jsonl" <<JSONL
{"type":"session_meta","payload":{"id":"sess-resume"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","text":"[rex-coordinate message $tag]"},"turn_id":"turn-2"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-2","last_agent_message":"Resumed ok"}}
JSONL
EOF

  local out
  out=$("$scripts_dir/codex-worker" start "Resume" "$work/project" gpt-x medium read-only "$brief" "sess-resume")
  assert_contains "session=sess-resume" "$out" "resumed session printed"
  assert_contains "Resumed ok" "$out" "resumed answer printed"
  assert_contains "resume sess-resume" "$(cat "$MOCK_DIR/rex.calls")" "passes resume arg"
}

test_codex_early_trust_detection_no_false_positive_and_wait_leading_dash() {
  local brief="$work/brief.txt"
  echo "review do you trust this directory logic" >"$brief"

  # Brief text echoed on screen without confirmation prompt must NOT trigger early exit.
  echo "blk-12a" >"$MOCK_DIR/rex_new_id"
  echo "User: review do you trust this directory logic" >"$MOCK_DIR/rex_capture.txt"
  local rc=0 out
  out=$("$scripts_dir/codex-worker" start "BriefEcho" "$work/project" gpt-x medium read-only "$brief") || rc=$?
  assert_eq 1 "$rc" "times out after 30 polls without false early trust"
  assert_eq 30 "$(grep -c '^wait ' "$MOCK_DIR/rex.calls")" "ran all 30 polls on brief echo"

  # True trust dialog with confirmation options triggers early exit.
  rm -f "$MOCK_DIR/rex.calls"
  echo "blk-12" >"$MOCK_DIR/rex_new_id"
  printf 'Do you trust the contents of this directory?\n1. Yes, continue\n' >"$MOCK_DIR/rex_capture.txt"
  rc=0
  out=$("$scripts_dir/codex-worker" start "Trust" "$work/project" gpt-x medium read-only "$brief") || rc=$?
  assert_eq 1 "$rc" "trust prompt returns exit 1"
  assert_contains "state=not-started" "$out" "reports not-started"
  assert_contains "Do you trust" "$out" "prints captured screen"
  local wait_count
  wait_count=$(grep -c '^wait ' "$MOCK_DIR/rex.calls")
  [ "$wait_count" -lt 10 ] || { echo "FAIL: expected early exit (<10 polls), got $wait_count" >&2; return 1; }

  # wait mode handles tag starting with '-'.
  local dash_tag="-tag-12"
  cat >"$CODEX_HOME/sessions/2026/12/22/rollout-sess-12.jsonl" <<EOF
{"type":"session_meta","payload":{"id":"sess-12"}}
{"type":"event_msg","payload":{"type":"item_completed","item":{"type":"UserMessage","text":"[rex-coordinate message $dash_tag]"},"turn_id":"turn-1"}}
{"type":"event_msg","payload":{"type":"task_complete","turn_id":"turn-1","last_agent_message":"After trust"}}
EOF
  out=$("$scripts_dir/codex-worker" wait blk-12 "$dash_tag")
  assert_contains "session=sess-12" "$out" "wait recovers session with leading-dash tag"
  assert_contains "After trust" "$out" "wait returns completion"
}

test_codex_send_happy_rejections_and_missing_log() {
  local msg="$work/msg.txt"
  echo "follow up" >"$msg"

  # Closed tab rejection.
  touch "$MOCK_DIR/rex_inspect_fail"
  local rc=0
  "$scripts_dir/codex-worker" send blk-20 sess-20 "$msg" >/dev/null 2>&1 || rc=$?
  assert_eq 1 "$rc" "send rejects closed tab"
  rm -f "$MOCK_DIR/rex_inspect_fail"

  # Prior turn_aborted rejection.
  local log="$CODEX_HOME/sessions/2026/12/22/rollout-sess-20.jsonl"
  cat >"$log" <<'EOF'
{"type":"session_meta","payload":{"id":"sess-20"}}
{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t1"}}
EOF
  rc=0
  "$scripts_dir/codex-worker" send blk-20 sess-20 "$msg" >/dev/null 2>&1 || rc=$?
  assert_eq 1 "$rc" "send rejects interrupted worker"

  # Missing log at send time must NOT false-abort on historical turn_aborted when log appears later.
  rm -f "$log"
  cat >"$work/codex_hook.sh" <<'EOF'
#!/bin/bash
log="$CODEX_HOME/sessions/2026/12/22/rollout-sess-20.jsonl"
for arg in "$@"; do
  if [[ $arg == --message=* ]]; then
    tag=$(printf '%s\n' "$arg" | sed -n 's/.*\[rex-coordinate message \([^]]*\)\].*/\1/p')
    echo '{"type":"session_meta","payload":{"id":"sess-20"}}' >"$log"
    echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t0"}}' >>"$log"
    echo "{\"type\":\"event_msg\",\"payload\":{\"type\":\"item_completed\",\"item\":{\"type\":\"UserMessage\",\"text\":\"[rex-coordinate message $tag]\"},\"turn_id\":\"t2\"}}" >>"$log"
    echo '{"type":"response_item","payload":{"type":"task_complete","turn_id":"t2","last_agent_message":"WRONG"}}' >>"$log"
    echo '{"type":"event_msg","payload":{"type":"task_complete","turn_id":"t2","last_agent_message":"Second reply"}}' >>"$log"
  fi
done
EOF
  chmod +x "$work/codex_hook.sh"
  export MOCK_CODEX_HOOK=$work/codex_hook.sh

  local out
  out=$("$scripts_dir/codex-worker" send blk-20 sess-20 "$msg")
  assert_contains "state=done" "$out" "send reports done even when log appeared after queue"
  assert_contains "Second reply" "$out" "send ignores non-event_msg task_complete"
  assert_not_contains "WRONG" "$out" "does not match wrong record type"
}

test_codex_send_busy_turn_abort_race() {
  local msg="$work/msg.txt"
  echo "queued follow up" >"$msg"
  local log="$CODEX_HOME/sessions/2026/12/22/rollout-sess-21.jsonl"
  cat >"$log" <<'EOF'
{"type":"session_meta","payload":{"id":"sess-21"}}
{"type":"event_msg","payload":{"type":"task_started","turn_id":"t1"}}
EOF
  cat >"$work/wait_hook.sh" <<'EOF'
#!/bin/bash
echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t1"}}' >>"$CODEX_HOME/sessions/2026/12/22/rollout-sess-21.jsonl"
echo "timed out"
exit 124
EOF
  chmod +x "$work/wait_hook.sh"
  export MOCK_WAIT_HOOK=$work/wait_hook.sh

  local out
  out=$("$scripts_dir/codex-worker" send blk-21 sess-21 "$msg")
  assert_contains "state=interrupted" "$out" "exits interrupted when busy turn aborts"
}

test_codex_send_abort_during_snapshot() {
  local out
  export MOCK_LOG="$CODEX_HOME/sessions/rollout-s.jsonl"
  echo 'follow up' >"$work/msg"
  echo '{"type":"event_msg","payload":{"type":"task_started","turn_id":"t1"}}' >"$MOCK_LOG"
  # Append an abort just after the first read, before codex queue runs.
  cat >"$work/bin/grep" <<'EOF'
#!/bin/bash
/usr/bin/grep "$@"
rc=$?
if [ "${!#}" = "$MOCK_LOG" ] && [ ! -f "$MOCK_DIR/codex.calls" ] && [ ! -f "$MOCK_DIR/injected" ]; then
  touch "$MOCK_DIR/injected"
  echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t1"}}' >>"$MOCK_LOG"
fi
exit "$rc"
EOF
  chmod +x "$work/bin/grep"
  printf 'timed out\nclosed\n' >"$MOCK_DIR/rex_wait_seq"
  out=$("$scripts_dir/codex-worker" send blk s "$work/msg")
  assert_contains "state=interrupted" "$out" "abort must not become part of the baseline"
}

test_codex_send_late_busy_log() {
  local out
  echo 'follow up' >"$work/msg"
  cat >"$work/queue.sh" <<'EOF'
#!/bin/bash
echo '{"type":"event_msg","payload":{"type":"task_started","turn_id":"t1"}}' >"$CODEX_HOME/sessions/rollout-s.jsonl"
EOF
  cat >"$work/wait.sh" <<'EOF'
#!/bin/bash
[ ! -f "$MOCK_DIR/aborted" ] || exit 0
touch "$MOCK_DIR/aborted"
echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t1"}}' >>"$CODEX_HOME/sessions/rollout-s.jsonl"
echo "timed out"
exit 124
EOF
  chmod +x "$work/queue.sh" "$work/wait.sh"
  export MOCK_CODEX_HOOK=$work/queue.sh MOCK_WAIT_HOOK=$work/wait.sh
  out=$("$scripts_dir/codex-worker" send blk s "$work/msg")
  assert_contains "state=interrupted" "$out" "late busy log aborts even without the queued tag"
}

test_codex_send_unverifiable_abort() {
  local out rc=0 i
  echo 'follow up' >"$work/msg"
  cat >"$work/queue.sh" <<'EOF'
#!/bin/bash
echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"old"}}' >"$CODEX_HOME/sessions/rollout-s.jsonl"
EOF
  chmod +x "$work/queue.sh"
  export MOCK_CODEX_HOOK=$work/queue.sh
  {
    for ((i = 0; i < 30; i++)); do echo "timed out"; done
    echo "closed"
  } >"$MOCK_DIR/rex_wait_seq"
  out=$("$scripts_dir/codex-worker" send blk s "$work/msg" 2>&1) || rc=$?
  assert_eq 1 "$rc" "reports undelivered message"
  assert_contains "state=not-started" "$out" "bounds wait when abort age is unknown"
  assert_not_contains "state=interrupted" "$out" "does not assume an old abort is new"
}

test_codex_send_long_busy_turn() {
  local out
  echo 'follow up' >"$work/msg"
  echo '{"type":"event_msg","payload":{"type":"task_started","turn_id":"t1"}}' >"$CODEX_HOME/sessions/rollout-s.jsonl"
  cat >"$work/wait.sh" <<'EOF'
#!/bin/bash
n=$(grep -c '^wait ' "$MOCK_DIR/rex.calls")
if [ "$n" -eq 31 ]; then
  echo '{"type":"event_msg","payload":{"type":"turn_aborted","turn_id":"t1"}}' >>"$CODEX_HOME/sessions/rollout-s.jsonl"
fi
[ "$n" -le 31 ] || exit 0
echo "timed out"
exit 124
EOF
  chmod +x "$work/wait.sh"
  export MOCK_WAIT_HOOK=$work/wait.sh
  out=$("$scripts_dir/codex-worker" send blk s "$work/msg")
  assert_contains "state=interrupted" "$out" "do not time out while the previous turn is busy"
}

test_codex_closed_precedence_and_capture() {
  local brief="$work/brief.txt"
  echo "crash" >"$brief"
  echo "blk-30" >"$MOCK_DIR/rex_new_id"
  echo "done" >"$MOCK_DIR/rex_wait_seq"
  echo "ERROR: unknown model" >"$MOCK_DIR/rex_capture.txt"

  local rc=0 out
  out=$("$scripts_dir/codex-worker" start "Crash" "$work/project" bad-model medium read-only "$brief") || rc=$?
  assert_eq 1 "$rc" "closed exits 1"
  assert_contains "state=closed" "$out" "reports closed"
  assert_contains "ERROR: unknown model" "$out" "captures screen when --keep-open tab still exists"

  # Exiting on poll 30 must report state=closed, not state=not-started.
  rm -f "$MOCK_DIR/rex_wait_seq" "$MOCK_DIR/rex_wait_idx" "$MOCK_DIR/rex.calls"
  touch "$MOCK_DIR/rex_inspect_fail"
  echo "blk-31" >"$MOCK_DIR/rex_new_id"
  {
    local i
    for ((i = 0; i < 29; i++)); do echo "timed out"; done
    echo "done"
  } >"$MOCK_DIR/rex_wait_seq"
  rc=0
  out=$("$scripts_dir/codex-worker" start "Poll30" "$work/project" bad-model medium read-only "$brief") || rc=$?
  assert_eq 1 "$rc" "poll 30 closed exits 1"
  assert_contains "state=closed" "$out" "alive check precedes tries timeout"
  assert_not_contains "ERROR: unknown model" "$out" "does not capture closed tab"
  assert_eq "block inspect blk-31" "$(tail -1 "$MOCK_DIR/rex.calls")" "capture not called after block inspect failed"
}

# --- layout tests ---

test_layout_validation_and_side_focus() {
  local rc=0
  env -u REX_BLOCK "$scripts_dir/layout" side b1 >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ]

  rc=0
  "$scripts_dir/layout" bogus >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "invalid mode exits 2"

  rc=0
  "$scripts_dir/layout" side >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "side without block exits 2"
  [ ! -f "$MOCK_DIR/rex.calls" ] || { echo "FAIL: rex called on invalid args" >&2; return 1; }

  rc=0
  "$scripts_dir/layout" side "" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "side rejects empty block"

  rc=0
  "$scripts_dir/layout" tab b1 "One" b2 >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "tab with odd args (4) exits 2"

  rc=0
  "$scripts_dir/layout" tab b1 "" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "tab rejects empty name"

  # Already on lead: focus lead once, never twice.
  "$scripts_dir/layout" side b1 b2
  assert_eq 1 "$(grep -c '^focus ' "$MOCK_DIR/rex.calls")" "single focus when already on lead"
  assert_contains "move b1 right lead-1" "$(cat "$MOCK_DIR/rex.calls")" "moves first right of lead"
  assert_contains "move b2 below b1" "$(cat "$MOCK_DIR/rex.calls")" "moves second below first"

  # Focused on another tab: focus lead then restore other tab.
  rm -f "$MOCK_DIR/rex.calls"
  echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"other-tab"}]}' >"$MOCK_DIR/rex_window_ls.json"
  "$scripts_dir/layout" side b1
  assert_eq $'focus lead-1\nfocus other-tab' "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "restores other tab after lead"

  # Focused on a moved block: keep focus on lead only.
  rm -f "$MOCK_DIR/rex.calls"
  echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"b1"}]}' >"$MOCK_DIR/rex_window_ls.json"
  "$scripts_dir/layout" side b1
  assert_eq "focus lead-1" "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "keeps focus on lead when moved block was focused"

  # Missing active window match or null focused_block_id: focuses lead only.
  rm -f "$MOCK_DIR/rex.calls"
  echo '{"active_window_id":"missing","windows":[{"window_id":"w1","focused_block_id":"x"}]}' >"$MOCK_DIR/rex_window_ls.json"
  "$scripts_dir/layout" side b1
  assert_eq "focus lead-1" "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "handles missing active_window_id"
}

test_layout_tab_multi_quoting_and_partial_failure() {
  printf 'tmp-1\ntmp-2\n' >"$MOCK_DIR/rex_new_id"
  echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"tab"}]}' >"$MOCK_DIR/rex_window_ls.json"
  "$scripts_dir/layout" tab b1 "Worker One" b2 "Worker Two"
  local calls argv
  calls=$(cat "$MOCK_DIR/rex.calls")
  argv=$(cat "$MOCK_DIR/rex.argv")
  assert_contains "ARGS|window|new|Worker One|--focus=false|--json" "$argv" "preserves spaces in tab name"
  assert_contains "move b1 right tmp-1" "$calls" "moves first worker"
  assert_contains "block close tmp-1" "$calls" "closes first temp block"
  assert_contains "move b2 right tmp-2" "$calls" "moves second worker"
  assert_contains "block close tmp-2" "$calls" "closes second temp block"
  assert_eq $'focus lead-1\nfocus tab' "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "subcommand name does not pollute moved set"

  # Partial failure on second worker closes temp tab and restores focus.
  rm -f "$MOCK_DIR/rex.calls" "$MOCK_DIR/rex.argv"
  printf 'tmp-ok\ntmp-fail\n' >"$MOCK_DIR/rex_new_id"
  echo "b2" >"$MOCK_DIR/rex_move_fail_target"
  echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"other"}]}' >"$MOCK_DIR/rex_window_ls.json"
  local rc=0
  "$scripts_dir/layout" tab b1 "OK Tab" b2 "Fail Tab" || rc=$?
  assert_eq 1 "$rc" "tab exits 1 when second move fails"
  assert_contains "block close tmp-fail" "$(cat "$MOCK_DIR/rex.calls")" "closes temp block on move failure"
  assert_eq $'focus lead-1\nfocus other' "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "restores focus on partial failure"
}

test_layout_close_failure() {
  touch "$MOCK_DIR/rex_close_fail"
  echo '{"active_window_id":"w1","windows":[{"window_id":"w1","focused_block_id":"other"}]}' >"$MOCK_DIR/rex_window_ls.json"
  local rc=0
  "$scripts_dir/layout" tab b1 "Worker" || rc=$?
  assert_eq 1 "$rc" "propagates close failure"
  assert_eq $'focus lead-1\nfocus other' "$(grep '^focus ' "$MOCK_DIR/rex.calls")" "restores focus after move"
}

# --- workers registry tests ---

test_workers_registry() {
  local rc=0
  env -u REX_BLOCK "$scripts_dir/workers" list >/dev/null 2>&1 || rc=$?
  [ "$rc" -ne 0 ]

  for bad in ".." "." "../bad" "has space"; do
    rc=0
    REX_BLOCK="$bad" "$scripts_dir/workers" list >/dev/null 2>&1 || rc=$?
    assert_eq 2 "$rc" "rejects invalid REX_BLOCK [$bad]"
  done

  rc=0
  "$scripts_dir/workers" add invalid k1 b1 "Name" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects invalid worker type"

  rc=0
  "$scripts_dir/workers" add claude "" b1 "Name" >/dev/null 2>&1 || rc=$?
  assert_eq 2 "$rc" "rejects empty key"

  assert_eq "[]" "$("$scripts_dir/workers" ls --json)" "empty json list via ls alias"

  # Placeholder '-' entries do not collide with each other.
  "$scripts_dir/workers" add codex - blk-p1 "Pending 1"
  "$scripts_dir/workers" add codex - blk-p2 "Pending 2"
  assert_eq 2 "$("$scripts_dir/workers" list | wc -l | tr -d ' ')" "keeps distinct pending entries"

  "$scripts_dir/workers" add claude c-1 blk-1 "Login Fix"
  "$scripts_dir/workers" add codex s-1 blk-p1 "Codex Session" "/tmp/wt with spaces"
  # Reopening same (type, key) on a new block replaces the old entry.
  "$scripts_dir/workers" add codex s-1 blk-new "Codex Reopened" "/tmp/wt2"

  local list_out
  list_out=$("$scripts_dir/workers" list)
  assert_contains $'claude\tc-1\tblk-1\tLogin Fix\t-' "$list_out" "tsv includes claude worker"
  assert_contains $'codex\ts-1\tblk-new\tCodex Reopened\t/tmp/wt2' "$list_out" "reopen replaced old block"
  assert_not_contains "blk-p1" "$list_out" "old block removed on reopen"
  assert_contains "blk-p2" "$list_out" "unrelated pending entry kept"

  # Isolation across REX_BLOCK.
  assert_eq "[]" "$(REX_BLOCK=other-lead "$scripts_dir/workers" list --json)" "isolated per lead"

  # rm/remove aliases and missing target.
  "$scripts_dir/workers" remove c-1
  "$scripts_dir/workers" rm nonexistent
  list_out=$("$scripts_dir/workers" list)
  assert_not_contains "blk-1" "$list_out" "removed by key via remove alias"

  # Recover stale lock belonging to a dead PID.
  mkdir -p "$HOME/.cache/rex-coordinate/lead-${REX_BLOCK}.lock"
  echo "999999" >"$HOME/.cache/rex-coordinate/lead-${REX_BLOCK}.lock/pid"
  "$scripts_dir/workers" clear
  assert_eq "[]" "$("$scripts_dir/workers" list --json)" "clear recovers stale lock and empties registry"
  [ ! -d "$HOME/.cache/rex-coordinate/lead-${REX_BLOCK}.lock" ] || { echo "FAIL: lock left behind" >&2; return 1; }
}

run_test "wait-claude bounds log errors and preserves seen" test_wait_claude_bounded_log_errors
run_test "wait-claude waits for delayed completion log" test_wait_claude_late_log
run_test "wait-claude requires REX_BLOCK" test_wait_claude_requires_rex_block
run_test "wait-claude invalid id" test_wait_claude_invalid_id
run_test "wait-claude done and dedup" test_wait_claude_done_and_dedup
run_test "wait-claude SendMessage race" test_wait_claude_sendmessage_race
run_test "wait-claude torn JSONL retries without dropping" test_wait_claude_torn_jsonl_retries_without_dropping
run_test "wait-claude empty state and waiting newlines" test_wait_claude_empty_state_and_waiting_newlines
run_test "wait-claude blocked to stopped without new log" test_wait_claude_blocked_to_stopped_without_new_log
run_test "wait-claude failed missing log and null session" test_wait_claude_failed_missing_log_and_null_session
run_test "wait-claude content variants, missing uuid, and newest log" test_wait_claude_content_variants_missing_uuid_and_newest_log
run_test "codex-worker REX_BLOCK and arg validation" test_codex_requires_rex_block_and_valid_args
run_test "codex-worker start happy path and --no-daemon" test_codex_start_happy_path_and_no_daemon
run_test "codex-worker ignores null turn_id" test_codex_ignores_null_turn_id
run_test "codex-worker start resume and missing sessions dir" test_codex_start_resume_and_missing_sessions_dir
run_test "codex-worker trust detection and wait leading-dash tag" test_codex_early_trust_detection_no_false_positive_and_wait_leading_dash
run_test "codex-worker send happy path, rejections, and missing log" test_codex_send_happy_rejections_and_missing_log
run_test "codex-worker send busy-turn abort race" test_codex_send_busy_turn_abort_race
run_test "codex-worker abort during initial read" test_codex_send_abort_during_snapshot
run_test "codex-worker late busy log" test_codex_send_late_busy_log
run_test "codex-worker unknown abort age" test_codex_send_unverifiable_abort
run_test "codex-worker long busy turn" test_codex_send_long_busy_turn
run_test "codex-worker closed precedence and capture" test_codex_closed_precedence_and_capture
run_test "layout validation and side focus" test_layout_validation_and_side_focus
run_test "layout tab multi, quoting, and partial failure" test_layout_tab_multi_quoting_and_partial_failure
run_test "layout restores focus when temporary block close fails" test_layout_close_failure
run_test "workers registry" test_workers_registry

echo "Summary: $pass passed, $fail failed"
[ "$fail" -eq 0 ]
