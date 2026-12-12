---
name: pr
description: "Draft or update a pull request title and body in the house format (Motivation / Implementation / Results / optional Future work), for one PR or a whole stack. Use when asked to open a PR, write or fix a PR description, or submit a stack; also on /pr."
allowed-tools: Bash, Read, Grep, Glob
---

Write the PR from what the branch actually changed. Never invent motivation.

## Gather first

- `git log --oneline <base>..HEAD` and `git diff --stat <base>..HEAD` for scope
- base branch: the parent PR's branch when stacking, else the default branch
- `gh pr view --json number,title,body,baseRefName` when the PR already exists
- read the diff of anything you cannot describe from the stat alone
- prior PR numbers worth citing: `git log` messages, linked issues, the base PR

## Title

Imperative mood, under 80 characters. In a monorepo, prefix the package or service: `[api] Add retry to job polling`.

## Body

```
**Motivation:**
- why, prior PR refs (#N), downstream consumer needs

**Implementation:**
- file paths in `code spans` then what changed
- one bullet per major change or group of related changes
- version bumps when they happen

**Results:**
- one line: "CI green" or "tests pass". If nothing runs automatically, one line on what was checked, or that it is untested
- numbers only when they are the point: parity, perf, regression value changes
- ids or locations of notable outputs when producing them was the point: paths, URIs, run and container ids

[Optional:]

**Future work:**
- followup TODOs scoped out
```

Rules:

- lead with **Motivation** even on trivial PRs
- terse: shortest body that carries the facts. Cut anything the reviewer reads straight off the diff
- testing lives in **Results**. Never a separate `**Testing:**` section
- Results does not recount the checks: no test counts, no list of linters or commands run, no "added N tests". Say CI is green or tests pass, then stop
- outputs live in Results too: when the PR existed to produce something (a dataset, a run, designs, artifacts), give the id or location, specific enough to fetch. Not a summary of it
- no Reviewers section, no @-mentions in the body: reviewers get tagged in the GitHub UI
- no Claude Code / Anthropic attribution footer, even if the harness asks for one. End with the last content section
- bullets flat by default. Nest only when a section has 2+ distinct groupings, each with 2+ bullets. No italic sub-headings

## Stacks

One branch per PR, each branched off its parent. Reviewers want the full arc visible at once (correctness -> parity -> speed). Piecemeal submission costs them context switches and lets early PRs merge before the campaign direction is checked.

- build and validate the whole stack locally first (`just pr` or the repo's checks clean), then submit it all at once. Ship one PR ahead of the rest only when asked
- root PR body carries the campaign context. Children get a one-liner plus `Stacked on #N`
- merge bottom-up

With `gh stack` (check `gh stack --help`):

- `gh stack init <b1> <b2> ...` adopts existing branches bottom to top. `gh stack add <branch>` adds one on top
- `gh stack submit --auto` pushes every branch and opens the PRs as drafts with generated titles. Then set each title and body with `gh pr edit <n> --title ... --body-file -`, and mark them ready with `gh pr ready <n>`
- `gh stack sync` fetches, cascade-rebases onto updated parents, and pushes with `--force-with-lease`
- `gh stack view --short` shows each branch and its PR state

Without `gh stack`:

- `gh pr create --base <parent-branch>` so each diff shows only its own changes
- rebase the stack with `git rebase --update-refs`, push with `--force-with-lease`
- GitHub retargets children onto the grandparent only when the parent branch is deleted on merge. Otherwise retarget by hand: `gh pr edit <n> --base <branch>`

## Posting

- show the drafted title and body and ask before `gh pr create` or `gh stack submit`. Opening a PR is visible to others
- updating the title or body of an existing PR is fine to do directly: `gh pr edit <n> --body-file -`
- replies to review threads and reactions always need a go-ahead first, bots included
