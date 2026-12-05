#!/bin/bash

set -euo pipefail

# Always run from the repository root (where this script lives).
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$REPO_ROOT"

SUBMODULE_DIR="submodules"

# Do not include unrelated staged changes in the update commit.
if ! git diff --cached --quiet; then
  echo "Please commit or unstage existing staged changes before updating submodules." >&2
  exit 1
fi

# Checkout updates must not displace local changes or local-only commits.
# A different HEAD also includes an intentionally checked-out development version.
git submodule foreach --recursive '
  if test -n "$(git status --porcelain --untracked-files=all)"; then
    echo "Local changes in $displaypath; commit or stash them before updating." >&2
    exit 1
  fi
  if test "$(git rev-parse HEAD)" != "$sha1"; then
    echo "Checkout in $displaypath differs from its recorded commit; resolve it before updating." >&2
    exit 1
  fi
  if test -n "$(git rev-list HEAD --not --remotes)"; then
    echo "Local-only commits in $displaypath; push or preserve them before updating." >&2
    exit 1
  fi
'

# CLI follows main, regardless of the branch checked out in mgmt or CLI.
# Checkout avoids merging a local development branch into the selected revision.
git -c submodule.submodules/cli.branch=main submodule update --init --remote --checkout -- "$SUBMODULE_DIR"

# Recursive update reads the index: stage the new CLI pointer first, otherwise
# it would restore the previous CLI revision recorded by mgmt.
git add -- "$SUBMODULE_DIR"

# Nested dependencies follow CLI's recorded commits, never their remote tips.
# No --force: Git must refuse to overwrite any conflicting local work.
git submodule update --init --recursive --checkout -- "$SUBMODULE_DIR"

if git diff --cached --quiet; then
  echo "No submodule updates to commit."
  exit 0
fi

git commit -m "Update submodules"
