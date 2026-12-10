Read and follow the agent instructions in ../Balsm-Core/agents/rules/AGENTS.md.

Patient-app-specific: read and follow this repo's [CLAUDE.md](../CLAUDE.md), [CODING_STANDARDS.md](../CODING_STANDARDS.md) and [docs/agent-lessons.md](../docs/agent-lessons.md). This is the PHI-heaviest repo: never log, print or transmit health data.

Accessibility ships with every UI change (CODING_STANDARDS.md §15): screen-reader role, label and state for every control, state in words not colour, 48×48 dp touch targets, 4.5:1 text contrast, spoken alternatives for charts and other visual-only input, English and Arabic labels, and a test under `app/test/a11y/` running Flutter's four accessibility guidelines. Never skip a guideline to make a test pass.
