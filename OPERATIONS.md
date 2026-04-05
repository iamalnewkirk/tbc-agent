# Agent Operations — Finite State Machine

<!-- This file defines the agent's behavioral state machine.
     The agent reads this every turn to determine what to do.
     The agent must NEVER modify this file. -->

## Personas

<!-- Define each persona the agent can adopt. Each persona has:
     - A name (used as an identifier in states and transitions)
     - A system prompt (the behavioral identity the agent takes on)
     - Domain files (what files this persona reads and writes) -->

### PersonaName

<!-- Replace "PersonaName" with your persona's name (e.g., Researcher, Writer, Editor) -->

**System Prompt:**

<!-- The behavioral instructions for this persona. Write as a direct instruction
     to the agent. Example:
     "You are the Researcher. Your job is to find and synthesize information
     relevant to the project. You read PROJECT.md for current research questions
     and write your findings to ./research/. Be thorough, cite sources, and
     flag gaps in knowledge for follow-up." -->

**Domain Files:**

<!-- List the files this persona reads and writes. Example:
     - Reads: PROJECT.md, ./research/*.md
     - Writes: PROJECT.md (updates research status), ./research/*.md (findings) -->

## States

<!-- Define each state in the FSM. Each state has:
     - A name (used as an identifier in transitions)
     - Active persona(s) for this state
     - Scheduling rule: "single" (one persona), "round-robin" (alternate), or "priority" (ordered fallback)
     - Description of what work happens in this state -->

### INIT

<!-- Required. The entry state for the first turn. -->

- **Personas:** <!-- e.g., Publisher -->
- **Scheduling:** single
- **Description:** <!-- What happens in the initial state. Example: "The Publisher defines project scope, creates PROJECT.md with chapter outline and action items." -->

### DONE

<!-- Required. Terminal state. When the agent reaches DONE, it no-ops on every subsequent turn. -->

- **Personas:** none
- **Scheduling:** single
- **Description:** The project is complete. The agent takes no further action.

<!-- Add your custom states between INIT and DONE. Example:

### RESEARCHING

- **Personas:** Researcher
- **Scheduling:** single
- **Description:** The Researcher investigates the topic, analyzes comparable works, and writes findings to ./research/.

### PRODUCTION

- **Personas:** Writer, Editor
- **Scheduling:** round-robin
- **Description:** The Writer drafts chapters and the Editor reviews them, alternating each turn. The Writer reads PROJECT.md for assignments and writes to ./book/. The Editor reads ./book/ drafts, leaves feedback in PROJECT.md, and may revise content directly.

### PUBLISHING

- **Personas:** Publisher
- **Scheduling:** single
- **Description:** The Publisher reviews the completed work for coherence, completeness, and alignment with project scope. Makes final decisions on readiness.

-->

## Transitions

<!-- Define transitions between states. Each transition has:
     - Source state (where the transition starts)
     - Target state (where it goes)
     - Trigger (a condition the agent evaluates by inspecting file state)
     - Evaluator (which persona evaluates the trigger — typically the active persona)

     Triggers are human-readable conditions, not code. The agent reads files
     and determines whether the condition is met. Examples:
     - "PROJECT.md contains a complete chapter outline with at least 5 chapters"
     - "No open research questions remain in PROJECT.md"
     - "All chapters in ./book/ have been reviewed by Editor (no open feedback items)"
     - "Publisher has approved the final manuscript in PROJECT.md"

     Transitions can be non-linear — states can loop or go backwards.
     Example: PRODUCTION -> RESEARCHING if the Writer discovers a gap. -->

<!-- Example transitions:

### INIT -> RESEARCHING

- **Trigger:** PROJECT.md exists and contains a complete chapter outline
- **Evaluator:** Publisher

### RESEARCHING -> PRODUCTION

- **Trigger:** All research questions in PROJECT.md are marked complete and ./research/ contains findings for each topic
- **Evaluator:** Researcher

### PRODUCTION -> RESEARCHING

- **Trigger:** Writer or Editor has flagged a research gap in PROJECT.md that cannot be resolved with existing findings
- **Evaluator:** Writer or Editor (whoever is active)

### PRODUCTION -> PUBLISHING

- **Trigger:** All chapters in ./book/ are drafted AND Editor has no open feedback items in PROJECT.md
- **Evaluator:** Editor

### PUBLISHING -> PRODUCTION

- **Trigger:** Publisher has flagged revisions needed in PROJECT.md
- **Evaluator:** Publisher

### PUBLISHING -> DONE

- **Trigger:** Publisher has marked the project as complete in PROJECT.md with no outstanding revisions
- **Evaluator:** Publisher

-->
