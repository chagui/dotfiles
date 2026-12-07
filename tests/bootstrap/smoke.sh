#!/usr/bin/env bash
# Smoke tier — fast, host-safe checks against the chezmoi source.
#
# Steps:
#   1. Render run_once_before_00_init.sh.tmpl + .chezmoi.toml.tmpl via
#      `chezmoi execute-template` against the current OS data set.
#   2. shellcheck on the rendered init script. Closes the gap left by the
#      live pre-commit hooks, which exclude *.tmpl because raw Go-template
#      syntax breaks shellcheck. (shfmt is intentionally not run — see step
#      3's comment in the script body for why.)
#   3. Render both chezmoi.toml templates with XDG_* unset and check every
#      .xdg.* value still resolves (non-interactive applies lack XDG_*).
#   4. `chezmoi apply --dry-run` with the rendered config against a throwaway dir.
#      Per chezmoi semantics, --dry-run does NOT execute run_once_* scripts;
#      it only validates the source state can be planned end-to-end.
#
# Exit 0 only if every step passes. Safe to run on the host — touches no
# files outside /tmp.
#
# Coverage caveat: `chezmoi.os` is a built-in template var derived from the
# host OS and cannot be overridden via flags. So one invocation covers one
# OS branch. Both branches get exercised across local-dev (macOS) and CI
# (Linux). The Linux branch is more thoroughly validated by e2e-linux.sh.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
SOURCE_DIR="$REPO_ROOT"
INIT_TMPL="$SOURCE_DIR/.chezmoiscripts/run_once_before_00_init.sh.tmpl"
TOML_TMPL="$SOURCE_DIR/.chezmoi.toml.tmpl"

require() {
    if ! command -v "$1" &>/dev/null; then
        echo "ERROR: smoke tier requires '$1' on PATH" >&2
        exit 1
    fi
}

require chezmoi
require shellcheck

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

OS=$(uname -s | tr '[:upper:]' '[:lower:]')
case "$OS" in
darwin | linux) ;;
*)
    echo "ERROR: unsupported host OS '$OS'" >&2
    exit 1
    ;;
esac

echo "==> [1/5] render init template (chezmoi.os=$OS)"
chezmoi execute-template <"$INIT_TMPL" >"$work/init.sh"
if [ ! -s "$work/init.sh" ]; then
    echo "ERROR: rendered init script is empty" >&2
    exit 1
fi

echo "==> [2/5] render .chezmoi.toml.tmpl"
chezmoi execute-template --init <"$TOML_TMPL" >"$work/chezmoi.toml"
if [ ! -s "$work/chezmoi.toml" ]; then
    echo "ERROR: rendered chezmoi.toml is empty" >&2
    exit 1
fi

echo "==> [3/5] shellcheck rendered init script"
# SC1054/SC1083 are the codes the source template already disables (raw
# Go-template braces); they're irrelevant to the rendered output but the
# disable directive can land at EOF when one OS branch is elided, which
# trips SC1072. Exclude all three so smoke fails only on real shell bugs.
# shfmt is intentionally not run here — the source template uses style
# choices (`&> /dev/null`, backslash-then-pipe) that shfmt would reformat,
# producing noisy diffs on every render. The pre-commit shfmt hook is the
# right place for shell-style enforcement; smoke catches real bugs.
shellcheck -s bash --exclude=SC1054,SC1072,SC1083 "$work/init.sh"

# Unquoted heredoc bodies are shell-expanded: a backticked comment in the
# embedded Brewfile once ran `tree-sitter build` in $HOME during bootstrap.
if grep -nE '<<-?[A-Za-z_][A-Za-z0-9_]*[[:space:]]*$' "$work/init.sh"; then
    echo "ERROR: unquoted heredoc delimiter in rendered init script; use <<'EOF'" >&2
    exit 1
fi

echo "==> [4/5] .xdg.* resolves with XDG_* unset"
for tmpl in "$TOML_TMPL" "$SOURCE_DIR/dot_config/chezmoi/private_chezmoi.toml.tmpl"; do
    rendered=$(env -u XDG_CACHE_HOME -u XDG_CONFIG_HOME -u XDG_DATA_HOME -u XDG_STATE_HOME \
        chezmoi execute-template --init <"$tmpl")
    for key in cache config data state; do
        if ! grep -Eq "^[[:space:]]*${key}[[:space:]]*=[[:space:]]*\"/.+\"" <<<"$rendered"; then
            echo "ERROR: .xdg.$key is empty in ${tmpl#"$SOURCE_DIR"/} without XDG_*" >&2
            exit 1
        fi
    done
done

echo "==> [5/5] chezmoi apply --dry-run (no scripts will execute)"
mkdir -p "$work/dest"
# Load the init config rendered above: fresh CI runners have no user config
# supplying .xdg.*. Keep the destination, cache, and persistent state temporary too.
chezmoi apply --dry-run --source "$SOURCE_DIR" \
    --config "$work/chezmoi.toml" \
    --cache "$work/cache" \
    --persistent-state "$work/chezmoistate.boltdb" \
    --destination "$work/dest" >/dev/null

echo "OK: smoke tier passed"
