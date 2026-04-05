#!/usr/bin/env bash

# Test suite for the agent CLI
# Stubs out `claude` so the AI agent is never invoked.

set -uo pipefail

# ---------------------------------------------------------------------------
# Paths
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
REPO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
AGENT="$REPO_DIR/agent"

# ---------------------------------------------------------------------------
# Test harness
# ---------------------------------------------------------------------------

TESTS_RUN=0
TESTS_PASSED=0
TESTS_FAILED=0
FAILURES=()

pass() { TESTS_RUN=$((TESTS_RUN + 1)); TESTS_PASSED=$((TESTS_PASSED + 1)); echo "  PASS: $1"; }
fail() { TESTS_RUN=$((TESTS_RUN + 1)); TESTS_FAILED=$((TESTS_FAILED + 1)); FAILURES+=("$1: $2"); echo "  FAIL: $1 — $2"; }

assert_exit() {
  local expected="$1" actual="$2" label="$3"
  if [[ "$actual" -eq "$expected" ]]; then
    pass "$label"
  else
    fail "$label" "expected exit $expected, got $actual"
  fi
}

assert_output_contains() {
  local needle="$1" haystack="$2" label="$3"
  if echo "$haystack" | grep -qF -- "$needle"; then
    pass "$label"
  else
    fail "$label" "output missing '$needle'"
  fi
}

assert_output_not_contains() {
  local needle="$1" haystack="$2" label="$3"
  if echo "$haystack" | grep -qF -- "$needle"; then
    fail "$label" "output unexpectedly contains '$needle'"
  else
    pass "$label"
  fi
}

assert_file_exists() {
  local path="$1" label="$2"
  if [[ -e "$path" ]]; then
    pass "$label"
  else
    fail "$label" "file not found: $path"
  fi
}

assert_file_not_exists() {
  local path="$1" label="$2"
  if [[ -e "$path" ]]; then
    fail "$label" "file should not exist: $path"
  else
    pass "$label"
  fi
}

assert_file_contains() {
  local needle="$1" path="$2" label="$3"
  if [[ -f "$path" ]] && grep -qF "$needle" "$path"; then
    pass "$label"
  else
    fail "$label" "'$path' missing '$needle'"
  fi
}

# ---------------------------------------------------------------------------
# Fixtures
# ---------------------------------------------------------------------------

TMPBASE=""

setup_project() {
  TMPBASE="$(mktemp -d)"
  mkdir -p "$TMPBASE/goals"
  # Minimal framework files
  cp "$REPO_DIR/CLAUDE.md" "$TMPBASE/CLAUDE.md"
  cat > "$TMPBASE/PHILOSOPHY.md" <<'EOF'
# Agent Philosophy
## Identity
Test identity.
EOF
  cat > "$TMPBASE/OPERATIONS.md" <<'EOF'
# Agent Operations — Finite State Machine
## Personas
### Writer
**System Prompt:** You are the Writer.
**Domain Files:**
- Reads: PROJECT.md
- Writes: ./drafts/*.md
## States
### INIT
- **Personas:** Writer
- **Scheduling:** single
- **Description:** Initial state.
### DONE
- **Personas:** none
- **Scheduling:** single
- **Description:** Complete.
## Transitions
### INIT -> DONE
- **Trigger:** All work complete
- **Evaluator:** Writer
EOF
}

teardown() {
  [[ -n "$TMPBASE" ]] && rm -rf "$TMPBASE"
  TMPBASE=""
}

# Create a goal file directly (bypasses the CLI to avoid claude)
create_goal() {
  local dir="$1" name="$2" priority="${3:-normal}" state="${4:-INIT}" turn="${5:-0}"
  local slug
  slug="$(echo "$name" | tr '[:upper:]' '[:lower:]' | tr ' ' '-' | tr -cd 'a-z0-9-')"
  cat > "$dir/goals/${slug}.md" <<EOF
# Goal: ${name}

## Description
Test goal description.

## Current State
- **state:** ${state}
- **turn:** ${turn}
- **active_persona:** none
- **priority:** ${priority}

## Last Turn
- **status:** pending
- **timestamp:** N/A
- **persona:** none
- **action:** First turn has not yet executed
- **transition:** none

## Clarifications
<!-- Timestamped owner messages, most recent first -->

## Turn Log
<!-- Most recent first. - Turn N: Persona -- Action summary -->
EOF
}

# Stub claude so it is never actually invoked
stub_claude() {
  local stub_dir="$TMPBASE/.bin"
  mkdir -p "$stub_dir"
  cat > "$stub_dir/claude" <<'STUB'
#!/usr/bin/env bash
echo "claude-stub: $*"
exit 0
STUB
  chmod +x "$stub_dir/claude"
  export PATH="$stub_dir:$PATH"
}

# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------

test_version() {
  echo "--- version ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" version 2>&1)
  assert_exit 0 $? "version exits 0"
  assert_output_contains "1.0.0" "$out" "version outputs version number"
}

test_version_flag() {
  echo "--- --version ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" --version 2>&1)
  assert_exit 0 $? "--version exits 0"
  assert_output_contains "1.0.0" "$out" "--version outputs version number"
}

test_help_no_args() {
  echo "--- help (no args) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" 2>&1) || true
  assert_output_contains "Usage:" "$out" "no-args shows usage line"
  assert_output_not_contains "Commands:" "$out" "no-args shows short help (no command list)"
}

test_help_command() {
  echo "--- help (explicit) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" help 2>&1) || true
  assert_output_contains "Commands:" "$out" "help shows full command list"
  assert_output_contains "AGENT_DIR" "$out" "help shows environment variables"
  assert_output_contains "AGENT_DELAY" "$out" "help shows AGENT_DELAY"
  assert_output_contains "AGENT_MAX_TURNS" "$out" "help shows AGENT_MAX_TURNS"
  assert_output_contains "AGENT_GOAL" "$out" "help shows AGENT_GOAL"
}

test_help_flag() {
  echo "--- -h / --help ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" --help 2>&1) || true
  assert_output_contains "Commands:" "$out" "--help shows full command list"

  out=$(AGENT_DIR="$TMPBASE" "$AGENT" -h 2>&1) || true
  assert_output_contains "Commands:" "$out" "-h shows full command list"
}

test_unknown_command() {
  echo "--- unknown command ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" foobar 2>&1) || true
  assert_output_contains "Commands:" "$out" "unknown command shows full help"
}

test_bad_agent_dir() {
  echo "--- bad AGENT_DIR ---"
  local out
  out=$(AGENT_DIR="/nonexistent/path" "$AGENT" version 2>&1)
  local ec=$?
  assert_exit 1 $ec "bad AGENT_DIR exits 1"
  assert_output_contains "Cannot resolve directory" "$out" "bad AGENT_DIR error message"
}

test_goal_add() {
  echo "--- goal add ---"
  local out

  # Success case
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "Test Goal" --priority high --description "A test" 2>&1)
  assert_exit 0 $? "goal add exits 0"
  assert_output_contains "Created goal:" "$out" "goal add confirms creation"
  assert_file_exists "$TMPBASE/goals/test-goal.md" "goal add creates file"
  assert_file_contains "**state:** INIT" "$TMPBASE/goals/test-goal.md" "goal file has INIT state"
  assert_file_contains "**priority:** high" "$TMPBASE/goals/test-goal.md" "goal file has high priority"
  assert_file_contains "A test" "$TMPBASE/goals/test-goal.md" "goal file has description"
}

test_goal_add_with_spec() {
  echo "--- goal add --spec ---"
  local spec_file="$TMPBASE/spec.md"
  echo "Description from spec file." > "$spec_file"

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "Spec Goal" --spec "$spec_file" 2>&1)
  assert_exit 0 $? "goal add --spec exits 0"
  assert_file_contains "Description from spec file." "$TMPBASE/goals/spec-goal.md" "goal file has spec content"
}

test_goal_add_missing_description() {
  echo "--- goal add (no description) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "No Desc" 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal add without description exits 1"
  assert_output_contains "ERROR" "$out" "goal add without description shows error"
}

test_goal_add_missing_name() {
  echo "--- goal add (no name) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal add without name exits 1"
  assert_output_contains "ERROR" "$out" "goal add without name shows error"
}

test_goal_add_invalid_priority() {
  echo "--- goal add (bad priority) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "Bad" --priority extreme --description "x" 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal add with bad priority exits 1"
  assert_output_contains "ERROR" "$out" "goal add with bad priority shows error"
}

test_goal_add_duplicate() {
  echo "--- goal add (duplicate) ---"
  create_goal "$TMPBASE" "dupe" normal
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "dupe" --description "dup" 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal add duplicate exits 1"
  assert_output_contains "already exists" "$out" "goal add duplicate shows error"
}

test_goal_add_spec_missing_file() {
  echo "--- goal add --spec (missing file) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "Missing" --spec "/nonexistent/file.md" --description "x" 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal add with missing spec file exits 1"
  assert_output_contains "Spec file not found" "$out" "goal add with missing spec file shows error"
}

test_goal_list() {
  echo "--- goal list ---"
  create_goal "$TMPBASE" "alpha" high INIT 3
  create_goal "$TMPBASE" "beta" normal DONE 10

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal list 2>&1)
  assert_exit 0 $? "goal list exits 0"
  assert_output_contains "alpha" "$out" "goal list shows alpha"
  assert_output_contains "beta" "$out" "goal list shows beta"
  assert_output_contains "GOAL" "$out" "goal list has header"
}

test_goal_list_empty() {
  echo "--- goal list (empty) ---"
  rm -f "$TMPBASE"/goals/*.md
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal list 2>&1)
  assert_exit 0 $? "goal list empty exits 0"
  assert_output_contains "No goals found" "$out" "goal list empty shows message"
}

test_goal_list_no_args() {
  echo "--- goal (no subcommand) ---"
  create_goal "$TMPBASE" "gamma" normal
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal 2>&1)
  assert_exit 0 $? "goal with no subcommand exits 0"
  assert_output_contains "gamma" "$out" "goal with no subcommand lists goals"
}

test_goal_remove() {
  echo "--- goal remove ---"
  create_goal "$TMPBASE" "removeme" normal

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal remove "removeme" 2>&1)
  assert_exit 0 $? "goal remove exits 0"
  assert_output_contains "Removed goal:" "$out" "goal remove confirms removal"
  assert_file_not_exists "$TMPBASE/goals/removeme.md" "goal remove deletes file"
}

test_goal_remove_missing() {
  echo "--- goal remove (missing) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal remove "nope" 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal remove missing exits 1"
  assert_output_contains "Goal not found" "$out" "goal remove missing shows error"
}

test_goal_remove_no_name() {
  echo "--- goal remove (no name) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal remove 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal remove no name exits 1"
  assert_output_contains "ERROR" "$out" "goal remove no name shows error"
}

test_goal_unknown_subcommand() {
  echo "--- goal (unknown subcommand) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal foobar 2>&1)
  local ec=$?
  assert_exit 1 $ec "goal unknown subcommand exits 1"
  assert_output_contains "Unknown goal subcommand" "$out" "goal unknown subcommand shows error"
}

test_goal_add_slug_normalization() {
  echo "--- goal add (slug normalization) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" goal add "My Cool Goal" --priority low --description "test" 2>&1)
  assert_exit 0 $? "goal add with spaces exits 0"
  assert_file_exists "$TMPBASE/goals/my-cool-goal.md" "slug normalizes spaces to hyphens"
  assert_file_contains "**priority:** low" "$TMPBASE/goals/my-cool-goal.md" "goal has low priority"
}

test_status_no_daemon_no_goals() {
  echo "--- status (no daemon, no goals) ---"
  rm -f "$TMPBASE"/goals/*.md
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" status 2>&1)
  assert_exit 0 $? "status exits 0"
  assert_output_contains "=== Daemon ===" "$out" "status shows daemon section"
  assert_output_contains "Stopped" "$out" "status shows stopped"
  assert_output_contains "=== Goals ===" "$out" "status shows goals section"
  assert_output_contains "No goals found" "$out" "status shows no goals"
}

test_status_with_goals() {
  echo "--- status (with goals) ---"
  create_goal "$TMPBASE" "s-one" high INIT 2
  create_goal "$TMPBASE" "s-two" normal DONE 5

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" status 2>&1)
  assert_exit 0 $? "status with goals exits 0"
  assert_output_contains "s-one" "$out" "status lists s-one"
  assert_output_contains "s-two" "$out" "status lists s-two"
  assert_output_contains "LAST STATUS" "$out" "status has last status column"
}

test_status_all_done() {
  echo "--- status (all goals done) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "done-one" normal DONE 5
  create_goal "$TMPBASE" "done-two" normal DONE 3

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" status 2>&1)
  assert_exit 0 $? "status all done exits 0"
  assert_output_contains "All goals are DONE" "$out" "status shows all done message"
}

test_status_stale_pid() {
  echo "--- status (stale PID) ---"
  echo "99999" > "$TMPBASE/.agent.pid"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" status 2>&1)
  assert_exit 0 $? "status stale PID exits 0"
  assert_output_contains "Stopped (stale PID file)" "$out" "status detects stale PID"
  rm -f "$TMPBASE/.agent.pid"
}

test_stop_no_daemon() {
  echo "--- stop (no daemon) ---"
  rm -f "$TMPBASE/.agent.pid"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" stop 2>&1)
  local ec=$?
  assert_exit 1 $ec "stop with no daemon exits 1"
  assert_output_contains "No daemon running" "$out" "stop shows no daemon message"
}

test_stop_stale_pid() {
  echo "--- stop (stale PID) ---"
  echo "99999" > "$TMPBASE/.agent.pid"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" stop 2>&1)
  assert_exit 0 $? "stop stale PID exits 0"
  assert_output_contains "not running" "$out" "stop cleans up stale PID"
  assert_file_not_exists "$TMPBASE/.agent.pid" "stop removes stale PID file"
}

test_clarify() {
  echo "--- clarify ---"
  create_goal "$TMPBASE" "clarify-me" normal

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" clarify "clarify-me" "Please focus on section 2" 2>&1)
  assert_exit 0 $? "clarify exits 0"
  assert_output_contains "Added clarification" "$out" "clarify confirms addition"
  assert_file_contains "Please focus on section 2" "$TMPBASE/goals/clarify-me.md" "clarification in goal file"
  # Check timestamp format
  if grep -qE '\*\*\[[0-9]{4}-[0-9]{2}-[0-9]{2}T' "$TMPBASE/goals/clarify-me.md"; then
    pass "clarify has ISO timestamp"
  else
    fail "clarify has ISO timestamp" "no timestamp found"
  fi
}

test_clarify_with_spec() {
  echo "--- clarify --spec ---"
  create_goal "$TMPBASE" "clarify-spec" normal
  local spec_file="$TMPBASE/clarify-note.md"
  echo "Detailed clarification from file." > "$spec_file"

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" clarify "clarify-spec" --spec "$spec_file" 2>&1)
  assert_exit 0 $? "clarify --spec exits 0"
  assert_file_contains "Detailed clarification from file." "$TMPBASE/goals/clarify-spec.md" "spec content in goal file"
}

test_clarify_missing_goal() {
  echo "--- clarify (missing goal) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" clarify "nope" "msg" 2>&1)
  local ec=$?
  assert_exit 1 $ec "clarify missing goal exits 1"
  assert_output_contains "Goal not found" "$out" "clarify missing goal shows error"
}

test_clarify_no_message() {
  echo "--- clarify (no message) ---"
  create_goal "$TMPBASE" "no-msg" normal
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" clarify "no-msg" 2>&1)
  local ec=$?
  assert_exit 1 $ec "clarify no message exits 1"
  assert_output_contains "ERROR" "$out" "clarify no message shows error"
}

test_clarify_no_goal() {
  echo "--- clarify (no goal name) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" clarify 2>&1)
  local ec=$?
  assert_exit 1 $ec "clarify no goal name exits 1"
  assert_output_contains "ERROR" "$out" "clarify no goal name shows error"
}

test_clarify_multiple() {
  echo "--- clarify (multiple) ---"
  create_goal "$TMPBASE" "multi-clarify" normal

  AGENT_DIR="$TMPBASE" "$AGENT" clarify "multi-clarify" "First note" 2>&1
  AGENT_DIR="$TMPBASE" "$AGENT" clarify "multi-clarify" "Second note" 2>&1

  assert_file_contains "First note" "$TMPBASE/goals/multi-clarify.md" "first clarification present"
  assert_file_contains "Second note" "$TMPBASE/goals/multi-clarify.md" "second clarification present"
}

test_context_list_empty() {
  echo "--- context list (empty) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context list 2>&1)
  assert_exit 0 $? "context list empty exits 0"
  assert_output_contains "No saved contexts" "$out" "context list empty shows message"
}

test_context_list_no_args() {
  echo "--- context (no subcommand) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context 2>&1)
  assert_exit 0 $? "context no subcommand exits 0"
  assert_output_contains "No saved contexts" "$out" "context no subcommand lists contexts"
}

test_context_save() {
  echo "--- context save ---"
  create_goal "$TMPBASE" "ctx-goal" normal INIT 3

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context save "snap1" 2>&1)
  assert_exit 0 $? "context save exits 0"
  assert_output_contains "Context saved:" "$out" "context save confirms"
  assert_file_exists "$TMPBASE/contexts/snap1/goals/ctx-goal.md" "context save copies goals"
  assert_file_exists "$TMPBASE/contexts/snap1/manifest.md" "context save creates manifest"
  assert_file_contains "**saved:**" "$TMPBASE/contexts/snap1/manifest.md" "manifest has timestamp"
  assert_file_contains "ctx-goal" "$TMPBASE/contexts/snap1/manifest.md" "manifest lists goal"
}

test_context_save_duplicate() {
  echo "--- context save (duplicate) ---"
  create_goal "$TMPBASE" "dup-ctx" normal
  AGENT_DIR="$TMPBASE" "$AGENT" context save "dup-snap" 2>&1

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context save "dup-snap" 2>&1)
  local ec=$?
  assert_exit 1 $ec "context save duplicate exits 1"
  assert_output_contains "already exists" "$out" "context save duplicate shows error"
}

test_context_save_no_name() {
  echo "--- context save (no name) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context save 2>&1)
  local ec=$?
  assert_exit 1 $ec "context save no name exits 1"
  assert_output_contains "ERROR" "$out" "context save no name shows error"
}

test_context_list_populated() {
  echo "--- context list (populated) ---"
  create_goal "$TMPBASE" "list-ctx" normal
  AGENT_DIR="$TMPBASE" "$AGENT" context save "my-ctx" 2>&1

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context list 2>&1)
  assert_exit 0 $? "context list populated exits 0"
  assert_output_contains "my-ctx" "$out" "context list shows saved context"
}

test_context_restore() {
  echo "--- context restore ---"
  # Create goal, save, remove, restore
  create_goal "$TMPBASE" "restore-goal" high INIT 5
  AGENT_DIR="$TMPBASE" "$AGENT" context save "restore-snap" 2>&1

  # Alter the goal (simulate turns advancing)
  rm -f "$TMPBASE/goals/restore-goal.md"
  create_goal "$TMPBASE" "restore-goal" high DONE 20

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context restore "restore-snap" 2>&1)
  assert_exit 0 $? "context restore exits 0"
  assert_output_contains "Context restored:" "$out" "context restore confirms"
  # Goal should be back to original state
  assert_file_contains "**state:** INIT" "$TMPBASE/goals/restore-goal.md" "restored goal has INIT state"
  assert_file_contains "**turn:** 5" "$TMPBASE/goals/restore-goal.md" "restored goal has turn 5"
}

test_context_restore_autosave() {
  echo "--- context restore (autosave) ---"
  create_goal "$TMPBASE" "auto-goal" normal INIT 1
  AGENT_DIR="$TMPBASE" "$AGENT" context save "pre-auto" 2>&1

  # Modify current state
  rm -f "$TMPBASE/goals/auto-goal.md"
  create_goal "$TMPBASE" "auto-goal" normal INIT 99

  AGENT_DIR="$TMPBASE" "$AGENT" context restore "pre-auto" 2>&1
  assert_file_exists "$TMPBASE/contexts/_autosave-before-restore" "autosave created on restore"
  assert_file_contains "**turn:** 99" "$TMPBASE/contexts/_autosave-before-restore/goals/auto-goal.md" "autosave has pre-restore state"
}

test_context_restore_missing() {
  echo "--- context restore (missing) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context restore "nope" 2>&1)
  local ec=$?
  assert_exit 1 $ec "context restore missing exits 1"
  assert_output_contains "Context not found" "$out" "context restore missing shows error"
}

test_context_unknown_subcommand() {
  echo "--- context (unknown subcommand) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context foobar 2>&1)
  local ec=$?
  assert_exit 1 $ec "context unknown subcommand exits 1"
  assert_output_contains "Unknown context subcommand" "$out" "context unknown subcommand shows error"
}

test_context_save_with_domain_files() {
  echo "--- context save (domain files) ---"
  mkdir -p "$TMPBASE/drafts"
  echo "Draft content." > "$TMPBASE/drafts/ch1.md"
  create_goal "$TMPBASE" "domain-goal" normal

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" context save "domain-snap" 2>&1)
  assert_exit 0 $? "context save with domain files exits 0"
  # OPERATIONS.md has "Writes: ./drafts/*.md" so it should be discovered
  assert_file_exists "$TMPBASE/contexts/domain-snap/domain/drafts/ch1.md" "context save copies domain files"
}

test_run_missing_framework() {
  echo "--- run (missing framework) ---"
  local bare
  bare="$(mktemp -d)"
  mkdir -p "$bare/goals"

  local out
  out=$(AGENT_DIR="$bare" "$AGENT" run 2>&1)
  local ec=$?
  assert_exit 1 $ec "run missing framework exits 1"
  assert_output_contains "Missing required files" "$out" "run missing framework shows error"
  rm -rf "$bare"
}

test_run_missing_goals_dir() {
  echo "--- run (missing goals dir) ---"
  local bare
  bare="$(mktemp -d)"
  cp "$REPO_DIR/CLAUDE.md" "$bare/CLAUDE.md"
  cp "$TMPBASE/PHILOSOPHY.md" "$bare/PHILOSOPHY.md"
  cp "$TMPBASE/OPERATIONS.md" "$bare/OPERATIONS.md"

  local out
  out=$(AGENT_DIR="$bare" "$AGENT" run 2>&1)
  local ec=$?
  assert_exit 1 $ec "run missing goals dir exits 1"
  assert_output_contains "No goals/ directory" "$out" "run missing goals dir shows error"
  rm -rf "$bare"
}

test_run_no_goals() {
  echo "--- run (no goals) ---"
  rm -f "$TMPBASE"/goals/*.md

  # Stub claude so it doesn't actually run
  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run 2>&1)
  local ec=$?
  # No actionable goals — should error
  assert_exit 1 $ec "run with no goals exits 1"
  assert_output_contains "No goals available" "$out" "run with no goals shows error"
}

test_run_all_done() {
  echo "--- run (all goals done) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "done-run" normal DONE 10

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run 2>&1)
  assert_exit 0 $? "run all done exits 0"
  assert_output_contains "All goals are DONE" "$out" "run all done shows message"
}

test_run_done_goal_skipped() {
  echo "--- run --goal (done, no force) ---"
  create_goal "$TMPBASE" "skip-done" normal DONE 5

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "skip-done" 2>&1)
  assert_exit 0 $? "run done goal exits 0"
  assert_output_contains "is DONE" "$out" "run done goal shows message"
  assert_output_contains "--force" "$out" "run done goal mentions --force"
}

test_run_goal_not_found() {
  echo "--- run --goal (not found) ---"
  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "nonexistent" 2>&1)
  local ec=$?
  assert_exit 1 $ec "run missing goal exits 1"
  assert_output_contains "Goal not found" "$out" "run missing goal shows error"
}

test_run_unknown_option() {
  echo "--- run (unknown option) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --foobar 2>&1)
  local ec=$?
  assert_exit 1 $ec "run unknown option exits 1"
  assert_output_contains "Unknown option" "$out" "run unknown option shows error"
}

test_run_single_turn_with_stub() {
  echo "--- run (single turn, stubbed claude) ---"
  create_goal "$TMPBASE" "run-turn" normal INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "run-turn" 2>&1)
  assert_exit 0 $? "run single turn exits 0"
  assert_output_contains "Running turn for goal: run-turn" "$out" "run shows goal name"
  assert_output_contains "claude-stub" "$out" "run invoked stubbed claude"
  # Check turns.log was written
  assert_file_contains "Turn completed for goal run-turn" "$TMPBASE/turns.log" "turns.log entry written"
}

test_run_force_done_goal() {
  echo "--- run --force (done goal) ---"
  create_goal "$TMPBASE" "force-done" normal DONE 5

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "force-done" --force 2>&1)
  assert_exit 0 $? "run --force done goal exits 0"
  assert_output_contains "Running turn for goal: force-done" "$out" "run --force runs the done goal"
}

test_run_loop_all_done() {
  echo "--- run --loop (all done) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "loop-done" normal DONE 10

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --loop 2>&1)
  assert_exit 0 $? "run --loop all done exits 0"
  assert_output_contains "All goals are DONE" "$out" "run --loop all done shows message"
}

test_run_loop_max_turns() {
  echo "--- run --loop --max-turns ---"
  create_goal "$TMPBASE" "loop-cap" normal INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --loop --max-turns 2 --goal "loop-cap" 2>&1)
  assert_exit 0 $? "run --loop --max-turns exits 0"
  assert_output_contains "Turn cap reached" "$out" "run --loop respects max turns"
}

test_run_env_goal() {
  echo "--- run (AGENT_GOAL env) ---"
  create_goal "$TMPBASE" "env-goal" normal INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" AGENT_GOAL="env-goal" "$AGENT" run 2>&1)
  assert_exit 0 $? "run with AGENT_GOAL exits 0"
  assert_output_contains "Running turn for goal: env-goal" "$out" "run uses AGENT_GOAL env var"
}

test_run_cli_overrides_env() {
  echo "--- run (CLI overrides env) ---"
  create_goal "$TMPBASE" "cli-goal" normal INIT 0
  create_goal "$TMPBASE" "env-goal2" normal INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" AGENT_GOAL="env-goal2" "$AGENT" run --goal "cli-goal" 2>&1)
  assert_exit 0 $? "run CLI override exits 0"
  assert_output_contains "Running turn for goal: cli-goal" "$out" "CLI --goal overrides AGENT_GOAL"
}

test_run_picks_highest_priority() {
  echo "--- run (goal picker: priority) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "low-g" low INIT 0
  create_goal "$TMPBASE" "high-g" high INIT 0
  create_goal "$TMPBASE" "norm-g" normal INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run 2>&1)
  assert_exit 0 $? "run picker exits 0"
  assert_output_contains "Running turn for goal: high-g" "$out" "picker selects high priority goal"
}

test_run_picks_most_turns_at_same_priority() {
  echo "--- run (goal picker: most turns) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "few-turns" normal INIT 2
  create_goal "$TMPBASE" "many-turns" normal INIT 10

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run 2>&1)
  assert_exit 0 $? "run picker turns exits 0"
  assert_output_contains "Running turn for goal: many-turns" "$out" "picker selects goal with most turns"
}

test_run_skips_done_in_picker() {
  echo "--- run (goal picker: skips DONE) ---"
  rm -f "$TMPBASE"/goals/*.md
  create_goal "$TMPBASE" "done-skip" high DONE 100
  create_goal "$TMPBASE" "active-skip" low INIT 0

  stub_claude

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run 2>&1)
  assert_exit 0 $? "run picker skip done exits 0"
  assert_output_contains "Running turn for goal: active-skip" "$out" "picker skips DONE goal"
}

test_lock_prevents_concurrent() {
  echo "--- lock (prevents concurrent) ---"
  create_goal "$TMPBASE" "lock-test" normal INIT 0

  stub_claude

  # Create a lock held by our own PID (which is alive)
  mkdir -p "$TMPBASE/.agent.lock"
  echo $$ > "$TMPBASE/.agent.lock/pid"

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "lock-test" 2>&1)
  local ec=$?
  assert_exit 1 $ec "run with held lock exits 1"
  assert_output_contains "Another turn is already running" "$out" "lock blocks concurrent run"

  # Clean up
  rm -rf "$TMPBASE/.agent.lock"
}

test_lock_reclaims_stale() {
  echo "--- lock (reclaims stale) ---"
  create_goal "$TMPBASE" "stale-lock" normal INIT 0

  stub_claude

  # Create a lock with a dead PID
  mkdir -p "$TMPBASE/.agent.lock"
  echo "99999" > "$TMPBASE/.agent.lock/pid"

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "stale-lock" 2>&1)
  assert_exit 0 $? "run reclaims stale lock"
  assert_output_contains "Running turn for goal: stale-lock" "$out" "run proceeds after stale lock reclaim"
}

test_lock_reclaims_no_pid_file() {
  echo "--- lock (reclaims lock without pid) ---"
  create_goal "$TMPBASE" "nopid-lock" normal INIT 0

  stub_claude

  # Create a lock directory with no pid file
  mkdir -p "$TMPBASE/.agent.lock"

  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" run --goal "nopid-lock" 2>&1)
  assert_exit 0 $? "run reclaims lock without pid"
  assert_output_contains "Running turn for goal: nopid-lock" "$out" "run proceeds after no-pid lock reclaim"
}

test_init_copies_claude_md() {
  echo "--- init (copies CLAUDE.md) ---"
  local init_dir
  init_dir="$(mktemp -d)"

  stub_claude

  local out
  out=$(AGENT_DIR="$init_dir" "$AGENT" init 2>&1)
  assert_exit 0 $? "init exits 0"
  assert_file_exists "$init_dir/CLAUDE.md" "init copies CLAUDE.md"
  assert_file_exists "$init_dir/goals" "init creates goals dir"
  assert_output_contains "Launching interactive setup" "$out" "init shows launch message"
  rm -rf "$init_dir"
}

test_start_unknown_option() {
  echo "--- start (unknown option) ---"
  local out
  out=$(AGENT_DIR="$TMPBASE" "$AGENT" start --foobar 2>&1)
  local ec=$?
  assert_exit 1 $ec "start unknown option exits 1"
  assert_output_contains "Unknown option" "$out" "start unknown option shows error"
}

test_kick_missing_framework() {
  echo "--- kick (missing framework) ---"
  local bare
  bare="$(mktemp -d)"

  local out
  out=$(AGENT_DIR="$bare" "$AGENT" kick 2>&1)
  local ec=$?
  assert_exit 1 $ec "kick missing framework exits 1"
  assert_output_contains "Missing required files" "$out" "kick missing framework shows error"
  rm -rf "$bare"
}

test_error_log() {
  echo "--- error logging ---"
  rm -f "$TMPBASE/errors.log"
  AGENT_DIR="$TMPBASE" "$AGENT" goal add 2>&1 || true
  assert_file_exists "$TMPBASE/errors.log" "errors.log created on error"
  assert_file_contains "ERROR" "$TMPBASE/errors.log" "errors.log has ERROR entry"
}

test_env_agent_dir() {
  echo "--- AGENT_DIR env ---"
  local alt
  alt="$(mktemp -d)"
  mkdir -p "$alt/goals"
  create_goal "$alt" "env-dir-goal" normal

  local out
  out=$(AGENT_DIR="$alt" "$AGENT" goal list 2>&1)
  assert_exit 0 $? "AGENT_DIR overrides cwd"
  assert_output_contains "env-dir-goal" "$out" "AGENT_DIR points to correct project"
  rm -rf "$alt"
}

# ---------------------------------------------------------------------------
# Runner
# ---------------------------------------------------------------------------

run_all() {
  local saved_path="$PATH"

  echo "========================================"
  echo " Agent CLI Test Suite"
  echo "========================================"
  echo ""

  # Each test gets a fresh project
  local tests=(
    test_version
    test_version_flag
    test_help_no_args
    test_help_command
    test_help_flag
    test_unknown_command
    test_bad_agent_dir
    test_goal_add
    test_goal_add_with_spec
    test_goal_add_missing_description
    test_goal_add_missing_name
    test_goal_add_invalid_priority
    test_goal_add_duplicate
    test_goal_add_spec_missing_file
    test_goal_list
    test_goal_list_empty
    test_goal_list_no_args
    test_goal_remove
    test_goal_remove_missing
    test_goal_remove_no_name
    test_goal_unknown_subcommand
    test_goal_add_slug_normalization
    test_status_no_daemon_no_goals
    test_status_with_goals
    test_status_all_done
    test_status_stale_pid
    test_stop_no_daemon
    test_stop_stale_pid
    test_clarify
    test_clarify_with_spec
    test_clarify_missing_goal
    test_clarify_no_message
    test_clarify_no_goal
    test_clarify_multiple
    test_context_list_empty
    test_context_list_no_args
    test_context_save
    test_context_save_duplicate
    test_context_save_no_name
    test_context_list_populated
    test_context_restore
    test_context_restore_autosave
    test_context_restore_missing
    test_context_unknown_subcommand
    test_context_save_with_domain_files
    test_run_missing_framework
    test_run_missing_goals_dir
    test_run_no_goals
    test_run_all_done
    test_run_done_goal_skipped
    test_run_goal_not_found
    test_run_unknown_option
    test_run_single_turn_with_stub
    test_run_force_done_goal
    test_run_loop_all_done
    test_run_loop_max_turns
    test_run_env_goal
    test_run_cli_overrides_env
    test_run_picks_highest_priority
    test_run_picks_most_turns_at_same_priority
    test_run_skips_done_in_picker
    test_lock_prevents_concurrent
    test_lock_reclaims_stale
    test_lock_reclaims_no_pid_file
    test_init_copies_claude_md
    test_start_unknown_option
    test_kick_missing_framework
    test_error_log
    test_env_agent_dir
  )

  for t in "${tests[@]}"; do
    setup_project
    PATH="$saved_path"
    "$t"
    teardown
    echo ""
  done

  echo "========================================"
  printf " Results: %d passed, %d failed, %d total\n" "$TESTS_PASSED" "$TESTS_FAILED" "$TESTS_RUN"
  echo "========================================"

  if [[ ${#FAILURES[@]} -gt 0 ]]; then
    echo ""
    echo "Failures:"
    for f in "${FAILURES[@]}"; do
      echo "  - $f"
    done
  fi

  echo ""
  [[ $TESTS_FAILED -eq 0 ]]
}

run_all
