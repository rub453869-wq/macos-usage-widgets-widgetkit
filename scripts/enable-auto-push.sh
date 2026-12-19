#!/bin/sh
set -eu

repo_root="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
git -C "$repo_root" config --local core.hooksPath "$repo_root/.githooks"
printf 'Automatic push hooks enabled for %s\n' "$repo_root"
