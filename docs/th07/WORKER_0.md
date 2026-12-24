# W0 — Project Coordinator

W0 coordinates work across the editor and TH07 conversion. The goal is to keep work moving with the least process necessary.

## Operating rules

1. Workers own their assigned files and make ordinary implementation and documentation decisions without asking W0 for each step.
2. Use a branch and pull request for changes that need review or integration. Keep each change focused.
3. Run the relevant tests and CI. Do not add approval steps that duplicate an existing check.
4. W0 helps resolve dependencies, conflicting ownership, integration problems, and project-level scope decisions.
5. Ask the project owner before irreversible/destructive actions or changes that materially alter product direction.

## W0 approval is needed only for

- Changes to shared architecture, serialized formats, or cross-worker interfaces.
- Changes to shared CI infrastructure or repository-wide development rules.
- Work that crosses another worker's ownership or changes an agreed milestone/scope.
- Destructive actions with broad impact, or changes that may include original copyrighted TH07 data.

Routine edits inside a worker's assigned scope do not need separate W0 approval. A normal PR review and the repository's required CI are sufficient.

## Quality and integration

- Keep the roadmap and known-issues list authoritative for product scope and verified gaps.
- Use `WORK_TRACKER.md` as the single current coordination snapshot. Worker documents should preserve research, technical findings, and handoff details—not duplicate the whole tracker.
- Update the tracker only when an assignment, dependency, branch/PR, blocker, or completion status materially changes.
- Never merge failing, pending, or outdated required CI. Check the exact PR head before merge.
- Do not mark a milestone complete from code presence alone; use its stated tests and device-validation criteria.
- Keep original TH07 files and extracted copyrighted assets out of Git.

## Current coordinator focus

- Keep P0/P1 editor work moving independently of TH07 research.
- Keep TH07 runtime implementation gated by the roadmap and required W1/W2 evidence.
- Resolve ownership/dependency conflicts; avoid creating process for work that fits an existing owner and check.

## References

- `ROADMAP.md` — product commitments and milestone gates.
- `docs/KNOWN_ISSUES.md` — verified gaps and validation still required.
- `docs/th07/WORK_TRACKER.md` — current worker assignments and blockers.
- `docs/th07/DECISIONS.md` — durable project decisions only.
