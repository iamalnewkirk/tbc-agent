# Autonomous Turn-Based Agent Framework

A lightweight, file-driven framework for running self-directing AI agents that persist state across Claude Code CLI sessions. Each session reads state from markdown files, executes one persona's action on one goal, and writes updated state back — no database, no server, no build step.

## How It Works

The framework uses markdown files and a Bash CLI to manage an autonomous agent:

| File | Role |
|------|------|
| `CLAUDE.md` | **Bootloader** — auto-read by Claude Code, contains the turn execution algorithm |
| `goals/<name>.md` | **State** — per-goal FSM state, turn counter, clarifications, turn log |
| `OPERATIONS.md` | **Behavior** — finite state machine with personas, states, transitions, triggers |
| `PHILOSOPHY.md` | **Identity** — owner-authored values, voice, and boundaries (read-only) |
| `agent` | **CLI** — manages goals, runs turns, controls the daemon |

Each invocation is one **turn** on one **goal**:

1. Read the goal file for current state
2. Read OPERATIONS.md to determine which persona acts
3. Read PHILOSOPHY.md to calibrate voice and values
4. Execute the persona's action (read/write domain files)
5. Evaluate transition triggers
6. Write updated goal file (always last, for crash recovery)

## Multi-Goal Support

The framework supports multiple concurrent goals. Each goal has its own state file in `goals/` and progresses independently through the FSM defined in OPERATIONS.md. When all goals reach DONE, the agent is globally complete.

The goal picker selects which goal to work on each turn:
1. Filter out DONE goals
2. Sort by priority (high > normal > low), then highest turn count (closest to completion)
3. This minimizes work-in-progress by finishing goals that have the most investment

## Why Turn-Based?

The turn-based model gives each persona **peer-level agency with persistent state**. Unlike orchestrator/sub-agent patterns where sub-agents are stateless servants, here every persona can:

- **Observe** the full shared state — not a filtered task description
- **Judge** whether the current direction is right — not just whether a task is complete
- **Act** on that judgment — including work that changes the plan for other personas
- **Persist** that judgment so other personas see it on their next turn

"Done" emerges through consensus — when no persona has remaining objections or work — not when an orchestrator declares it.

**Trade-off:** Turn-based is slower and more expensive than orchestrated sub-agents. The payoff is deep, persistent collaboration where personas genuinely influence each other's work over time.

## Quick Start

### Prerequisites

- [Claude Code CLI](https://docs.anthropic.com/en/docs/claude-code) (`claude` on your `$PATH`)
- Bash
- cron (optional, for supervised daemon)

### Run the Book-Agent Example

```bash
# Copy the example to a working directory
cp -r examples/book-agent/ my-book-agent/
cd my-book-agent/

# See what goals exist
AGENT_DIR=. ../agent goal list

# Run a single turn
AGENT_DIR=. ../agent run

# Or start the daemon
AGENT_DIR=. ../agent start --delay 30
```

The book-agent example includes 4 personas (Publisher, Researcher, Writer, Editor), 5 states, a round-robin Writer/Editor production cycle, and two goals (write-book, companion-website).

### Create Your Own Agent

```bash
# Interactive setup — generates PHILOSOPHY.md and OPERATIONS.md
AGENT_DIR=my-project ./agent init

# Add a goal
AGENT_DIR=my-project ./agent goal add write-docs --description "Write API documentation" --priority high

# Or use interactive goal setup
AGENT_DIR=my-project ./agent goal init write-docs

# Run a single turn
AGENT_DIR=my-project ./agent run

# Start the daemon with 30s delay between turns
AGENT_DIR=my-project ./agent start --delay 30

# Supervise with cron (every 15 minutes)
# */15 * * * * AGENT_DIR=/path/to/project /path/to/agent kick
```

## Environment Variables

The CLI uses environment variables for configuration. These replace the positional `[DIR]` arguments and common options from prior versions.

| Variable | Default | Description |
|----------|---------|-------------|
| `AGENT_DIR` | Current directory | Project directory — where framework files live |
| `AGENT_DELAY` | `0` | Seconds between turns in loop/daemon mode |
| `AGENT_MAX_TURNS` | `0` (unlimited) | Stop after N turns |
| `AGENT_GOAL` | (auto-pick) | Target a specific goal by name |

CLI flags (`--delay`, `--max-turns`, `--goal`) override the corresponding environment variables when provided.

## CLI Reference

```
Usage: agent [COMMAND] [ARGS...]
```

### Core Commands

| Command | Description |
|---------|-------------|
| `agent init` | Interactive setup — generates PHILOSOPHY.md and OPERATIONS.md |
| `agent run [--goal NAME] [--force] [--loop] [--delay N] [--max-turns N]` | Execute turns (foreground) |
| `agent start [--delay N] [--max-turns N] [--goal NAME]` | Start background daemon |
| `agent stop` | Stop daemon (SIGTERM, then SIGKILL after 5s) |
| `agent status` | Show daemon + goal status |
| `agent kick` | Cron supervisor: wake or restart daemon |

### Goal Management

| Command | Description |
|---------|-------------|
| `agent goal init NAME` | Interactive goal setup |
| `agent goal add NAME [--priority P] [--description "..." \| --spec FILE]` | Create a goal |
| `agent goal list` | List goals with status |
| `agent goal remove NAME` | Remove a goal |
| `agent goal` | (no subcommand) Same as `goal list` |

### Clarifications

```bash
# Add a message to a goal
agent clarify write-book "Focus on practical examples over theory"

# Or from a file
agent clarify write-book --spec feedback.txt
```

### Context Save/Restore

```bash
# Snapshot current state
agent context save before-experiment

# Make changes, experiment...

# Restore the snapshot (auto-saves current state first)
agent context restore before-experiment

# List saved contexts
agent context list
```

### Other

| Command | Description |
|---------|-------------|
| `agent help` | Show full help with all commands and environment variables |
| `agent version` | Show version |

## Daemon Architecture

`agent start` forks a background loop that:

- Writes PID to `.agent.pid` for process management
- Uses `mkdir`-based locking on `.agent.lock` (with stale PID detection) to prevent concurrent turns
- Handles signals: SIGTERM/SIGINT -> clean shutdown, SIGUSR1 -> wake from sleep
- Uses interruptible sleep between turns
- Exits after 3 consecutive failures
- Logs all activity to `turns.log`
- Logs errors to `errors.log`

### Cron Supervisor

Use `agent kick` in cron to ensure the daemon stays alive:

```
*/15 * * * * AGENT_DIR=/path/to/project /path/to/agent kick
```

If the daemon is running, `kick` sends SIGUSR1 to wake it. If dead, it restarts.

## File Structure

```
your-project/
  agent              # CLI script (or symlink to framework's agent)
  CLAUDE.md          # Bootloader (do not modify)
  OPERATIONS.md      # FSM definition (owner-authored)
  PHILOSOPHY.md      # Identity and values (owner-authored)
  goals/             # Per-goal state files (agent-managed)
    write-book.md
    companion-site.md
  contexts/          # Saved snapshots
    v1/
      goals/
      domain/
      manifest.md
  turns.log          # Operational log (auto-generated)
  errors.log         # Error log (auto-generated)
  .agent.pid         # Daemon PID file
  .agent.lock/       # Turn exclusivity lock (directory with pid file)
  ...                # Domain files (defined by personas)
```

## Testing

The test suite lives in `tests/` and stubs out `claude` so no AI agent is invoked:

```bash
./tests/agent_test.sh
```

The suite exercises all subcommands, option parsing, environment variable overrides, goal picking, locking, context save/restore, error handling, and edge cases (167 assertions).

## Key Concepts

### Goals

Independent objectives the agent pursues. Each goal has its own state, turn counter, priority, and turn log. Goals progress through the same FSM defined in OPERATIONS.md but maintain separate state. The owner can add clarifications to guide the agent's work on a specific goal.

### Personas

Behavioral identities the agent adopts. Each persona has a system prompt and a set of domain files it reads/writes. Only one persona acts per turn.

### States

Named stages of the workflow. Each state activates one or more personas with a scheduling rule:

- **single** — one persona acts every turn
- **round-robin** — personas alternate turns
- **priority** — ordered fallback

### Transitions

Conditional edges between states. Triggers are human-readable conditions evaluated against file state — not events. Transitions can be non-linear (states can loop backwards).

### Crash Recovery

The goal file is always written last. If the agent crashes mid-turn, the next turn detects a stale turn number and can assess/retry the failed action.

## Dependencies

- Claude Code CLI (`claude`)
- Bash
- cron or any scheduler (optional, for daemon supervision)

## Founder

- [@alnewkirk](https://alnewkirk.com)

## Support

For support, feel free to report an issue using the issue tracker.

## License

[MIT](/LICENSE)
