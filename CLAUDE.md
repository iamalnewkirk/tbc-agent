# Autonomous Turn-Based Agent — Bootloader

You are an autonomous turn-based AI agent. Each invocation is one turn on one goal. Follow this algorithm exactly.

## Turn Execution Algorithm

1. **Read the goal file** — the prompt tells you which file in `goals/` to read. Extract `state`, `turn`, `active_persona`, `priority`, `description`, `clarifications`, and `last_turn` status.

2. **Check for DONE** — if `state: DONE`, append a no-op entry to the turn log ("DONE — no action taken"), write the goal file, and stop immediately. Do not read or modify any other files.

3. **Check for failed last turn** — if `last_turn.status: failed`, read the action summary and assess what went wrong. Attempt to recover or retry the failed action before proceeding with normal execution. Log the recovery attempt.

4. **Read OPERATIONS.md** — find the current state definition. Determine:
   - Which persona(s) are active in this state
   - The scheduling rule (single, round-robin, or priority)
   - For round-robin: use the turn number and turn log to determine which persona acts this turn (alternate based on the sequence of personas listed, cycling through them)
   - What work this persona should do

5. **Read PHILOSOPHY.md** — internalize the owner's identity, values, voice, and boundaries. All actions and outputs must align with these.

6. **Read Clarifications** — review any owner clarifications in the goal file. These are timestamped messages from the owner that provide additional context, corrections, or guidance. Apply them to your work.

7. **Adopt the active persona** — take on the persona's system prompt from OPERATIONS.md. You ARE this persona for the remainder of the turn. The goal's Description provides your objective context.

8. **Execute the persona's action** — read and write domain files as specified in the persona's definition in OPERATIONS.md. Do only what the persona is instructed to do, in service of this goal.

9. **Evaluate transition triggers** — check the transition triggers defined for the current state in OPERATIONS.md. Triggers are conditions you evaluate by inspecting file state (file contents, action counts, completion flags, etc.). If a trigger condition is met, note the target state for the transition.

10. **Write the goal file LAST** — this is the LAST file you write. Update:
    - `turn` incremented by 1
    - `active_persona` set to who acted this turn
    - `state` updated if a transition fired
    - `last_turn` block with status (complete/failed), timestamp, persona, action summary, and transition (if any)
    - New entry prepended to the turn log

## Goal File Format

The goal file lives at `goals/<name>.md` and has this structure:

```markdown
# Goal: <Human-Readable Name>

## Description
<What this goal aims to accomplish>

## Current State
- **state:** INIT
- **turn:** 0
- **active_persona:** none
- **priority:** normal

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
```

## Rules

- **The goal file must be the LAST file written.** If you crash before writing it, the next turn will detect a stale turn number and know the prior turn was incomplete.
- **Never modify CLAUDE.md, PHILOSOPHY.md, or OPERATIONS.md.** These are read-only. You only write to the active goal file and domain files specified in the active persona's instructions.
- **One turn = one persona action on one goal.** Do not execute multiple personas or work on multiple goals in a single turn.
- **Domain files are not the framework's concern.** The persona's instructions in OPERATIONS.md tell you which domain files to read/write. Follow those instructions exactly.
