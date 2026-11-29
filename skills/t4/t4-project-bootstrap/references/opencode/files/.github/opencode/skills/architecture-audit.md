---
name: architecture-audit
description: Weekly architecture audit of main (the weekly audit job only). Finds deepening opportunities, duplication across skills and hooks, and docs/ledger drift from the code. Findings only.
---

# architecture-audit

Use this skill only in the weekly audit, never in a PR review.

## Check

- **Deepening opportunities:** hooks or scripts whose interface is about as large as their implementation; pass-through layers; one concept split across several hooks or skills that would be simpler behind one. Name the seam you would put in place.
- **Duplication:** the same rule stated in several skills, or the same logic in several hooks, where one copy has already drifted from the other.
- **Docs drift:**
  - `docs/OPEN-WORK-LEDGER.md` rows marked done with no backing code or tests, and open rows the code has already finished;
  - a rule the repo documents (`CLAUDE.md`, `docs/agents/`) that no test, hook or CI check enforces ("documented is not enforced");
  - ADRs or plans that the code contradicts;
  - stale TODO items.

Cite each finding as path:line on both sides, for example the doc claim and the code that contradicts it.

## Output section

```
### architecture-audit: deepening / duplication / drift
- [severity] path:line — finding — suggested action
```

If there are no findings, write `- no findings`.
