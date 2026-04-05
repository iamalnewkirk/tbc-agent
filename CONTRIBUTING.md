## Contributing

The Autonomous Turn-Based Agent Framework is a Bash CLI and set of markdown
conventions for running self-directing AI agents. Contributions to the CLI,
documentation, examples, and test suite are welcome.

## Prerequisites

- **Bash** (4.0+)
- [**Claude Code CLI**](https://docs.anthropic.com/en/docs/claude-code) (`claude` on your `$PATH`) — required at runtime, not for development/testing
- **cron** (optional, for daemon supervision)

## Development

The CLI is a single Bash script at the repository root (`agent`). There is no
build step. Make changes to the script directly and test.

### Running Tests

The test suite stubs out `claude` so no AI agent is invoked:

```bash
./tests/agent_test.sh
```

All tests should pass before submitting a pull request. If you add a new
feature or fix a bug, add corresponding tests to `tests/agent_test.sh`.

### Environment Variables

The CLI uses environment variables for configuration. When developing and
testing, set `AGENT_DIR` to point at a project directory:

```bash
AGENT_DIR=/tmp/test-project ./agent status
```

See `./agent help` for the full list of environment variables and commands.

## Directory Structure

```
.
├── agent                  # CLI script (executable)
├── CLAUDE.md              # Bootloader (agent reads this each turn)
├── OPERATIONS.md          # FSM definition template
├── PHILOSOPHY.md          # Identity and values template
├── goals/                 # Per-goal state files
├── examples/
│   └── book-agent/        # Example project with personas, states, and goals
├── specs/                 # Technical specification
├── tests/
│   └── agent_test.sh      # Test suite
└── README.md
```

## Making Changes

### CLI (`agent`)

The script follows a structured convention:

- Functions are prefixed with `agent_` to avoid collisions
- Command functions: `agent_cmd_<command>()`
- Getter utilities: `agent_get_<name>()`
- Setter/mutator utilities: `agent_set_<name>()`
- Input validators: `agent_get_input_for_<type>()`
- Variables use `AGENT_VARS_*` (runtime state) and `AGENT_PATH_*` (paths)

When adding a new command:

1. Add the command function (`agent_cmd_<name>`)
2. Add a dispatch branch in the `if/elif/else` block at the bottom of the script
3. Add help text to `agent_cmd_get_help`
4. Add tests to `tests/agent_test.sh`

### Framework Files (`CLAUDE.md`, `OPERATIONS.md`, `PHILOSOPHY.md`)

These files define the agent's behavior and are read-only at runtime. Changes
to the turn execution algorithm go in `CLAUDE.md`. Changes to the FSM template
structure go in `OPERATIONS.md`. Changes to the identity template go in
`PHILOSOPHY.md`.

### Examples

The `examples/` directory contains complete agent projects. When adding an
example, include all framework files, at least one goal, and a brief description
in the example's own README.

## Support

Please post any questions, suggestions, issues or bugs to the issue tracker
on GitHub.
