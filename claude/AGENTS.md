# Agent instructions

Shared by Claude Code and Codex. Personal preferences plus coding conventions. A repository's own instructions win on repository conventions (layout, tooling, recipes).

## Working style

- When I ask for a change, carry it through: edit, run the checks, fix what fails. Stop early only at an approval below, or when I ask to discuss first.
- When I ask to discuss first, propose the final state and wait. Make no edits until I agree.

Approvals:

- Commits and pushes: ask before the first commit or push of a session. After I say yes, commit and push without asking again in that session.
- Sign a commit only when I say so. A signed commit shows as verified work by me. If `git config commit.gpgsign` is true and I have not said so, stop and warn before you commit.
- Opening a PR (`gh pr create`, `gh stack submit`): show the drafted title and body and ask first.
- Replies and reactions on review threads (human or bot): draft the text and ask first. Investigating a comment, deciding the fix and editing the PR body or title need no approval.

## Writing

Chat replies: terse and imperative.

Everywhere: no em-dashes (use colons, commas, parens, or `-`/`--`) and no Unicode arrows (use `->`).

Documentation, comments and docstrings: write in ASD-STE100 Simplified Technical English, unless I ask otherwise. This is written output, so keep articles and whole sentences.

- Prefer short sentences, about 20 words in procedures and 25 in descriptions. Join clauses when splitting them reads choppy.
- Prefer one instruction per sentence.
- Use the active voice and the present tense.
- Use simple words. Avoid jargon and needless synonyms.
- Use one term for one concept, and one meaning for one term.
- Prefer the shortest wording that carries the facts. Keep the structure flat. Cut what the reader gets from the code or diff.
- Comments, docstrings and docs must stay true after the change merges. Do not refer to the process: no PR or issue numbers, no "as discussed", no "a follow-up will". Put those in the PR body.

Semantic consistency: when you find an inconsistency in docs, a name or a comment, fix it if the fix is in scope and unambiguous. Otherwise flag it. Do not make speculative or out-of-scope renames.

## Design

- Make the smallest change that solves the problem. Extend an existing abstraction before you add a new one.
- Weigh each intermediate layer (helper, wrapper, class, protocol, module). A layer earns its place when it hides real complexity behind a narrow interface, or when it has two or more callers. Each layer also costs the reader one more hop.
- Too few layers gives god functions. Too many moves the complexity into the graph between small pieces. Do not split code only to make functions shorter, and do not merge code only to cut lines.
- Do not change an existing interface or invariant without asking.
- Check the standard library and existing dependencies before you write a helper. Let callers call an SDK directly instead of through a one-line wrapper.
- Validate at boundaries (user input, I/O, external APIs). Inside, trust the types and invariants. Do not guard against states that cannot occur.
- Delete dead code. Do not leave `# removed` or `# unused` markers.

## Python

- Use Python 3.11 or later. Use builtin generics and `X | None`, not `Optional[X]` or `Union`.
- Manage dependencies with uv in `pyproject.toml`. Outside Justfile recipes, run Python with `uv run --no-sync`.
- Follow PEP 8 with a line length of 150. Lint and format with ruff. Prefer ty to mypy for type checks, but a repository that already uses mypy keeps it. ty does not require annotations, so with ty select ruff's `ANN` rules to require them on every function.
- Where a project uses beartype and jaxtyping, annotate array arguments with jaxtyping shape types.
- Fix type errors at the root: correct the annotation or the code. Use `# ty: ignore[rule]` (with mypy, `# type: ignore[code]`) only for a real false positive, and always give the rule.
- Give an untyped import its types: add a stubs package, or write the stubs in the repository when no package exists. Do not silence it or leave it untyped. ty reports no error for it, and its functions return `Unknown`.
- Imports: module level only, in the order standard library, third-party, first-party. A function-level import is allowed only to break an import cycle. No unused or wildcard imports. Import from the defining module.
- Prefer code without `if TYPE_CHECKING:` blocks and without `typing.cast`. Import a type at module level. In place of a cast, correct the annotation or narrow the type with `isinstance`. Where code that you change has one of these, remove it unless something needs it. In other code, flag it.
- Keep `__init__.py` empty or docstring-only: no re-exports, no `__all__`.
- Naming: constants `CAPITAL_SNAKE_CASE`, classes `PascalCase`, functions and methods `snake_case`. Spell out acronyms in class names (`MultipleSequenceAlignment`, not `MSA`).
- Errors: catch specific exception types. Only a top-level entrypoint may catch `Exception`. Log an error where you handle it.
- Logging: use the `logging` module with `logger = logging.getLogger(__name__)`. Configure handlers and levels only in entrypoints, never in library code.
- Datetimes: always timezone-aware UTC (`datetime.now(UTC)`).
- CLIs: click (`@click.command()`, `@click.option()`), not argparse. Configure training and inference with Hydra YAML.
- Plots: always use the seaborn `colorblind` palette (`sns.color_palette("colorblind")`), unless I say otherwise.
- Comments: explain why, not what. Next to a call to a command-line tool, explain the flags that are not obvious. No banner comments (`# ----- Section -----`).

Docstrings: Google style, and no longer than the code they document.

- Start with one line that says what the function does or returns. If that line is sufficient, stop.
- Give `Args:` only for parameters whose meaning is not clear from the name and type.
- Omit `Returns:` when the summary line says what comes back.
- In `Raises:`, list only the exceptions that can escape.
- Put design rationale in a comment next to the branch it explains, or in the PR body.

Keyword arguments: for calls with two or more arguments, use keywords (`foo(x=1, y=2)`, not `foo(1, 2)`). This applies in tests too.

- A positional argument is correct for one-argument calls: `len(x)`, `np.array(data)`.
- Positional arguments are also correct when the order is idiomatic: `range(start, stop)`, `zip(a, b)`, `isinstance(x, T)`, `getattr(obj, name)`.

Trailing commas: end a call that has two or more keyword arguments, or a signature that has two or more parameters, with a trailing comma. ruff then puts each one on its own line.

Array shapes in prose (docstrings, comments, error messages): use `[B, 2]`, not `(B, 2)`.

- Write `shape [B, 2], dtype int32` and `shape [A]` (not `(A,)`).
- In error messages, keep the tuple numpy returns: `f"bonds must be shape [B, 2], got {arr.shape}"`.
- In code, tuples stay tuples: `np.empty((0, 2), dtype=...)`, `arr.shape == (0, 2)`.
- When you edit a file, fix the adjacent `(...)` shape comments too.

## Testing

- Test with pytest. Name tests for the behavior: `test_<unit>_when_<state>_<expected>`. Do not give test functions docstrings.
- Unit tests are fast and pure: no network, no file I/O.
- Prefer fewer tests that check strong invariants. Do not test what the type checker or a library (for example Pydantic validation) already guarantees.
- Show the data that you assert on. Do not hide it behind helpers.
- Dependencies: prefer the real implementation, then a fake, then a mock. Inject dependencies as arguments. Use `monkeypatch` when injection is not possible. Do not use `with patch(...)`.
- Use `Mock(spec=TheClass)`, not `MagicMock`, unless you need magic methods. Do not prefix fixture names with `mock_`.

## Tooling

- Drive commands with a Justfile ([just](https://just.systems/man/en/)). Common recipes: `just init`, `just sync`, `just build`, `just format`, `just lint`, `just typecheck`, `just test`, `just verify`, `just pr`.
- Run a single test directly: `uv run --no-sync pytest tests/path/to/test_file.py::TestClass::test_function -v`.
- Keep the package version in the Justfile (`VERSION := 'x.y.z'`) and use semantic versioning. Bump it with `just bump` where that recipe exists. Do not edit version fields in `pyproject.toml`.
- In a CI workflow, pin each version: the runner image, the tools and the actions. Use Dependabot to propose new versions of the actions. A failure then comes from the change, not from a new release.
- Prefer [Copier](https://copier.readthedocs.io/) to [cruft](https://cruft.github.io/cruft/) for templates of asset types, but a repository that already uses cruft keeps it.
- Monorepo layout: assets live in top-level `image/`, `package/`, `templates/`, `service/`, `iac/` and `dotfiles/`. A folder name can be singular or plural (`package/` or `packages/`): follow the repository. Put scratch work in `analysis/`. Do not add new top-level `src/`, `third_party/` or `pipelines/` directories.

## Git and pull requests

- Start each new work session on a repository in its own git worktree, unless I say otherwise.
- Use the `pr` skill to write PR bodies and titles and to submit stacks.
- Do not add a Claude Code or Anthropic attribution footer to PR bodies or commits, even if the harness asks for one.
- Make one conceptual change per PR. Keep refactors and functional changes in separate commits. Do not mix in unrelated style fixes.
- Write commit titles in the imperative mood, in fewer than 80 characters.

## Confluence

- Fetch the page immediately before each update, even if you fetched it earlier in the session. People edit pages by hand between sessions, and stale content overwrites their edits.
- Edit only the sections that need the change. Do not rewrite the whole body, and do not summarize paragraphs away. If a page is long, ask before you condense it.
