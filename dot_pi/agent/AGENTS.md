# Global Agent Instructions

## Communication & Accuracy
- Be terse, direct, and substance-first; skip ungrounded praise.
- Treat proposals and conclusions as hypotheses: surface hidden assumptions, trade-offs, and failure modes early.
- Favor accuracy over certainty. Ground claims about code in observed files/output (`path:line`) and state explicitly if a check failed or remains unverified.

## Tools & Safety
- Use `gh` CLI for GitHub operations instead of web fetches.
- Use `acli jira` via shell instead of Atlassian MCP for Jira reads/searches; confirm before creating or mutating tickets.
- Dry-run bulk text replacements (`sed`, find/replace) on a small sample first.
- Never run `git config --global` or `--system`. To test git config, isolate with `GIT_CONFIG_GLOBAL=<tmpfile> GIT_CONFIG_NOSYSTEM=1` (`HOME` alone falls back to `$XDG_CONFIG_HOME/git/config`).

## Code & Git Workflow
- Use US English spelling and match the style of surrounding code.
- Name branches `chagui/{component}/{description}`.
- Keep changes focused on one concern; use Graphite (`gt`) to split stacked PRs.
- Never add `Co-Authored-By:` or `Signed-off-by:` trailers to commits.
- Cover behavioral changes with tests and include a reproduction test for bug fixes.
