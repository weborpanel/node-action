#!/usr/bin/env bash
# npm ci, optional build, prune dev dependencies, then require the entry file.
set -euo pipefail

app="${WEBOR_APP_PATH:-.}"
entry="${WEBOR_ENTRY:-server.js}"
build="${WEBOR_BUILD:-}"

die() { echo "::error::$1" >&2; exit 1; }

[[ -d "$app" ]] || die "path is not a directory: ${app}"
cd "$app"
[[ -f package.json ]] || die "package.json is required in ${app}"
[[ -f package-lock.json ]] || die "package-lock.json is required in ${app} (this action runs npm ci)"

echo "::group::npm ci"
npm ci
echo "::endgroup::"

run_build=""
if [[ "$build" == "false" || "$build" == "skip" || "$build" == "none" ]]; then
  run_build=""
elif [[ -n "$build" ]]; then
  run_build="$build"
elif python3 - <<'PY'
import json, sys
scripts = json.load(open("package.json")).get("scripts") or {}
sys.exit(0 if scripts.get("build") else 1)
PY
then
  run_build="build"
fi

if [[ -n "$run_build" ]]; then
  echo "::group::npm run ${run_build}"
  npm run "$run_build"
  echo "::endgroup::"
fi

echo "::group::npm prune --omit=dev"
npm prune --omit=dev
echo "::endgroup::"

entry="${entry#./}"
[[ -f "$entry" ]] || die "entry file not found after build: ${entry}"
echo "bundle ready (entry ${entry})"
