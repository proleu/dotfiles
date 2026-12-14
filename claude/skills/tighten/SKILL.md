---
name: tighten
description: "Tightly scoped multi-agent review of the current change (4 lenses by default), then synthesize, implement and validate the accepted fixes. Correctness first; values brevity, simplicity and consistency. Only on /tighten."
argument-hint: "[-n reviewers] [path | PR number | base ref]"
disable-model-invocation: true
---

Run a tightly scoped multi-agent review of the current change and apply what survives. The user typing /tighten is the opt-in to a multi-agent workflow: call the Workflow tool, and load the `workflow-authoring` skill first. This skill needs Claude Code's Workflow tool. In another harness, say so and stop.

Arguments: `$ARGUMENTS`.

- `-n N` sets the number of reviewers. The default is 4. The run uses N + 3 agents in total.
- The rest is the target. If it is empty, use the branch diff against its base (the parent branch when stacked, else the default branch) plus uncommitted changes. A path limits the review to that path. A PR number means that PR's diff. Its branch must be checked out here, because the implement stage edits the working tree. If it is not, say so and stop.

## Before the workflow

- Resolve the target to a concrete diff command. List untracked files with `git ls-files --others --exclude-standard` and give them to the reviewers in full. Do not change the index.
- Record `git rev-parse HEAD` and save the full diff to a scratch file, so the validate stage can compare against the start.
- Collect the instruction files every agent must read: `~/.codex/AGENTS.md`, plus each `AGENTS.md` and `CLAUDE.md` from the repo root down to the changed files, plus the style guides they point to.
- Find the check command: `just verify` or `just pr` if the Justfile has it, else the repo's lint, typecheck and test commands.
- If N + 3 is more than the session's workflow size guideline, say so before you start.

## Lenses

Every reviewer puts correctness first, then reviews through its assigned lens or lenses:

- correctness and edge cases: logic errors, boundary inputs (empty, `None`, zero, one element, very large), error paths, ordering and cleanup, callers broken by a changed interface
- simplicity: code to delete, inline or merge; intermediate layers that do not earn their place, or a missing one that would hide real complexity; defensive code for states that cannot occur; tests that repeat what the type checker or a library guarantees
- conventions: everything the instruction files require, and the repo's own patterns for the same kind of code
- consistency: names that match behavior, one term per concept, comments, docstrings and docs that match the code, STE prose, and the formatting and idioms of the surrounding file

Assign the lenses by N:

- 1: one reviewer with all four lenses
- 2: correctness with simplicity; conventions with consistency
- 3: correctness; simplicity; conventions with consistency
- 4: one lens each
- more than 4: one lens each. Each extra reviewer takes the correctness lens on a disjoint slice of the changed files. Do not slice finer than one file. If there are fewer files than extra reviewers, run fewer reviewers and say so.

## Stages

Do not add per-finding verifiers or extra review rounds.

1. **Review**: N reviewers in parallel. Each reads the diff, the instruction files and the code that the changed lines call or are called by. Each finding gives `file:line`, the defect, a concrete failure scenario or concrete cost, the smallest fix, and a confidence. Anticipate oversights, but do not invent hypotheticals. Stay inside the diff and its direct callers and callees: no drive-by fixes.
2. **Synthesize**: one agent merges the lists. It removes duplicates and resolves conflicts between lenses: correctness wins, then the instruction files, then brevity. It rejects findings that are speculative, defensive, out of scope, or pure preference that no instruction file or local pattern supports. It also rejects fixes that add code without a clear gain. Output: an ordered accepted list, and a rejected list with a one-line reason each.
3. **Implement**: one agent applies the accepted findings, and nothing else. It makes minimal edits in the file's existing style. Then it runs the formatter on the files it touched only, so that formatting changes stay out of other files.
4. **Validate**: one agent runs the check command and compares the result against the saved start. It confirms that each accepted finding is addressed, that nothing else changed, and that the fixes introduced no new defect. If a check fails, it makes one fix round and then reports.

## After the workflow

- Do not commit or push. Leave the changes in the working tree for the user to review.
- Report in this order: the applied findings (`file:line`, one line each), the rejected findings (one line each, with the reason), and the check result in one line.
