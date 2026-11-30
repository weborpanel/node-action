#!/usr/bin/env bash
# Read the route's Node version, entry, and CPU arch from the panel. Never creates a site.
set -euo pipefail

panel_url="${WEBOR_PANEL_URL:-}"
token="${WEBOR_TOKEN:-}"
site="${WEBOR_SITE:-}"
target="${WEBOR_TARGET:-}"
insecure="${WEBOR_INSECURE:-false}"

die() { echo "::error::$1" >&2; exit 1; }

[[ -n "$panel_url" ]] || die "panel-url is required"
[[ -n "$token" ]] || die "token is required"
[[ -n "$site" ]] || die "site is required"
[[ -n "$target" ]] || die "target is required"

panel_url="${panel_url%/}"
site="$(printf '%s' "$site" | tr '[:upper:]' '[:lower:]')"
target="$(printf '%s' "$target" | tr '[:upper:]' '[:lower:]')"

if [[ "$insecure" == "true" || "$insecure" == "1" ]]; then
  insecure_flag=(-k)
else
  insecure_flag=()
fi

code="$(curl -sS "${insecure_flag[@]}" \
  -H "Authorization: Bearer ${token}" -H "Accept: application/json" \
  -o /tmp/webor-node-ci.json -w "%{http_code}" \
  "${panel_url}/api/sites/${site}/ci" || echo "000")"

case "$code" in
  401) die "unauthorized — check the deploy token" ;;
  403) die "token not valid for site ${site}" ;;
  404) die "site not found: ${site} (create it in the panel first)" ;;
  200) ;;
  *) die "preflight failed (HTTP ${code})" ;;
esac

TARGET="$target" python3 - <<'PY'
import json, os, sys
want = os.environ["TARGET"]
data = json.load(open("/tmp/webor-node-ci.json"))
arch = (data.get("arch") or "").strip()
if arch not in ("amd64", "arm64"):
    sys.exit("panel did not report arch amd64 or arm64")
route = None
for r in data.get("routes") or []:
    if (r.get("name") or "").lower() == want:
        route = r
        break
runtime = {}
entry = ""
if route is not None:
    runtime = route.get("runtime") or {}
    entry = (route.get("exec") or "").strip()
elif (data.get("type") or "") == "app" and want == "web":
    runtime = data.get("runtime") or {}
    entry = (data.get("exec") or "").strip()
else:
    sys.exit(f"unknown target {want!r} on this site")
kind = (runtime.get("kind") or "").strip()
version = (runtime.get("version") or "").strip().lstrip("v")
if kind != "node":
    sys.exit(f"target {want} has no Node runtime (kind={kind or 'empty'})")
if not version:
    sys.exit("route uses a custom node binary; set runtime.version to the major (20, 22, or 24) so CI can match it")
if not entry:
    entry = "server.js"
open("/tmp/webor-node-probe.txt", "w").write(f"{version}\n{entry}\n{arch}\n")
PY

node_version="$(sed -n '1p' /tmp/webor-node-probe.txt)"
entry="$(sed -n '2p' /tmp/webor-node-probe.txt)"
server_arch="$(sed -n '3p' /tmp/webor-node-probe.txt)"

runner_arch="$(uname -m)"
case "$runner_arch" in
  x86_64) runner_arch=amd64 ;;
  aarch64|arm64) runner_arch=arm64 ;;
esac
if [[ "$runner_arch" != "$server_arch" ]]; then
  die "runner arch ${runner_arch} does not match server arch ${server_arch}; do not cross-compile"
fi

if [[ -r /etc/os-release ]]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  if [[ "${ID:-}" == "ubuntu" && "${VERSION_ID:-}" != "22.04" ]]; then
    echo "::warning::This action expects ubuntu-22.04 so native addons match a typical glibc VPS (this runner is ${VERSION_ID:-unknown})."
  fi
fi

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "node-version=${node_version}"
    echo "entry=${entry}"
    echo "arch=${server_arch}"
  } >> "$GITHUB_OUTPUT"
fi
echo "Node ${node_version} entry ${entry} arch ${server_arch}"
