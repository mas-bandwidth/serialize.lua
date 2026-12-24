#!/usr/bin/env bash
# check-ci: static gate on .github/workflows/*.yml (DESIGN.md (i) and the
# serialize-lua-ci card). Reads files only; never goes to the network.
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$repo_root"

CI_FILE="${1:-.github/workflows/ci.yml}"
WORKFLOWS_DIR=".github/workflows"

# THE PIN, from the one place the Makefile names it (DESIGN.md (i)).
LUA_VERSION=$(sed -n 's/^LUA_VERSION[[:space:]]*:= //p' Makefile)
LUA_SHA256=$(sed -n 's/^LUA_SHA256[[:space:]]*:= //p' Makefile)
LUA_URL="https://www.lua.org/ftp/lua-${LUA_VERSION}.tar.gz"
# The corpus pin (DESIGN.md, "The sources"): mas-bandwidth/serialize's commit.
CORPUS_REF=$(grep -oE '[0-9a-f]{40}' DESIGN.md | head -n1)

# Every job runs on this GitHub image.
RUNNER_IMAGE="ubuntu-24.04"

# Workflows intentionally exempt from the runner rule. None at present. Exemption is by basename so the same
# rule holds for a scratch copy. Exempt workflows still obey the commit-SHA
# action-pin rule.
EXEMPT_WORKFLOWS=" "

is_exempt() {
  local name
  name=$(basename "$1")
  case " $EXEMPT_WORKFLOWS " in
    *" $name "*) return 0 ;;
  esac
  return 1
}

# check_ci runs the ci.yml-specific checks on one file. It names the offending
# line of the file when it can, and returns nonzero if anything is wrong.
check_ci() {
  local ci="$1"
  local f=0
  local ln

  if grep -nF "$LUA_SHA256" "$ci" >/dev/null 2>&1; then
    ln=$(grep -nF "$LUA_SHA256" "$ci" | head -n1 | cut -d: -f1)
    echo "check-ci FAIL: ci.yml spells the interpreter sha256 (line $ln)"
    f=1
  fi
  if grep -nF "$LUA_URL" "$ci" >/dev/null 2>&1; then
    ln=$(grep -nF "$LUA_URL" "$ci" | head -n1 | cut -d: -f1)
    echo "check-ci FAIL: ci.yml spells the interpreter URL (line $ln)"
    f=1
  fi
  if ! grep -qF "make dist-lua" "$ci"; then
    echo "check-ci FAIL: ci.yml does not run \"make dist-lua\""
    f=1
  fi
  if ! grep -qF "make test" "$ci"; then
    echo "check-ci FAIL: ci.yml does not run \"make test\""
    f=1
  fi
  if [ -z "$CORPUS_REF" ] || ! grep -qE "^[[:space:]]*SERIALIZE_REF:[[:space:]]*$CORPUS_REF([[:space:]]|$)" "$ci"; then
    echo "check-ci FAIL: ci.yml does not pin the corpus commit ${CORPUS_REF:-(none)} from DESIGN.md"
    f=1
  fi
  return "$f"
}

# check_runner_rule: the repository is public, and self-hosted runners take no
# job from a public repository, so a job that names one waits until GitHub
# cancels it. Every job runs on the one pinned GitHub image, never a floating one.
check_runner_rule() {
  local wf="$1"
  local f=0
  local wrong
  if ! grep -qE '^[[:space:]]+runs-on:' "$wf"; then
    echo "check-ci FAIL: $wf: no job declares runs-on"
    f=1
  fi
  wrong=$(grep -nE '^[[:space:]]+runs-on:' "$wf" \
    | grep -vE "^[0-9]+:[[:space:]]+runs-on:[[:space:]]*${RUNNER_IMAGE}[[:space:]]*$" \
    | cut -d: -f1 || true)
  if [ -n "$wrong" ]; then
    echo "check-ci FAIL: $wf: a job does not run on $RUNNER_IMAGE (line $(echo $wrong | tr ' ' ','))"
    f=1
  fi
  return "$f"
}

# check_action_pins: every "uses:" of a remote action names a 40-hex commit SHA,
# never a mutable tag or branch. Local action paths carry no "@" and are left
# alone.
check_action_pins() {
  local wf="$1"
  local f=0
  local line
  local unpinned
  unpinned=$(grep -nE '^[[:space:]]*-?[[:space:]]*uses:[[:space:]]*[^[:space:]]+@' "$wf" \
    | grep -vE '@[0-9a-f]{40}([[:space:]]*(#.*)?)?$' \
    | cut -d: -f1 || true)
  if [ -n "$unpinned" ]; then
    for line in $unpinned; do
      echo "check-ci FAIL: $wf: an action uses a mutable ref, not a commit SHA (line $line)"
    done
    f=1
  fi
  return "$f"
}

# check_workflows applies the runner rule and the action-pin rule to every
# workflow in the directory, not just to ci.yml.
check_workflows() {
  local dir="$1"
  local f=0
  local wf
  for wf in "$dir"/*.yml; do
    [ -e "$wf" ] || continue
    if ! is_exempt "$wf"; then
      check_runner_rule "$wf" || f=1
    fi
    check_action_pins "$wf" || f=1
  done
  return "$f"
}

echo "RUN TestCheckCI"
if ! check_ci "$CI_FILE"; then
  echo "--- FAIL TestCheckCI"
  exit 1
fi
if ! check_workflows "$WORKFLOWS_DIR"; then
  echo "--- FAIL TestCheckCI"
  exit 1
fi
echo "--- PASS TestCheckCI"

# Self-control: the same checks against a scratch copy of ci.yml with the
# interpreter sha256 pasted in must FAIL, by name.
scratch=$(mktemp)
scratch_dir=$(mktemp -d)
trap 'rm -f "$scratch"; rm -rf "$scratch_dir"' EXIT
cp "$CI_FILE" "$scratch"
printf '\n# control: pasted %s\n' "$LUA_SHA256" >> "$scratch"
if check_ci "$scratch"; then
  echo "check-ci CONTROL FAIL: expected the pasted sha256 to be refused"
  exit 1
fi
echo "check-ci control: the pasted sha256 was refused, as required"

# Self-control: a copy whose jobs run on a floating image must FAIL.
sed 's|^\([[:space:]]*runs-on:\).*|\1 ubuntu-latest|' "$CI_FILE" > "$scratch"
if check_runner_rule "$scratch"; then
  echo "check-ci CONTROL FAIL: expected a floating image to be refused"
  exit 1
fi
echo "check-ci control: the floating image was refused, as required"

# Self-control: a corpus pin that is not DESIGN.md's must FAIL.
sed 's|^\([[:space:]]*SERIALIZE_REF:\).*|\1 v2.3.0|' "$CI_FILE" > "$scratch"
if check_ci "$scratch"; then
  echo "check-ci CONTROL FAIL: expected a different corpus pin to be refused"
  exit 1
fi
echo "check-ci control: a different corpus pin was refused, as required"

# Self-control: a self-hosted runner planted in a workflow OTHER than ci.yml
# must FAIL, proving the runner rule reaches every workflow file.
cp "$WORKFLOWS_DIR"/*.yml "$scratch_dir"/
sed 's|^\([[:space:]]*runs-on:\).*|\1 [self-hosted, Linux, X64]|' "$WORKFLOWS_DIR/nightly-conformance.yml" > "$scratch_dir/nightly-conformance.yml"
if check_workflows "$scratch_dir"; then
  echo "check-ci CONTROL FAIL: expected a self-hosted runner in another workflow to be refused"
  exit 1
fi
echo "check-ci control: a self-hosted runner in another workflow was refused, as required"

# Self-control: a mutable action tag planted in a workflow OTHER than ci.yml
# must FAIL, proving the commit-SHA pin rule reaches every workflow file.
rm -rf "$scratch_dir" && mkdir -p "$scratch_dir"
cp "$WORKFLOWS_DIR"/*.yml "$scratch_dir"/
printf '      - uses: actions/checkout@v4\n' >> "$scratch_dir/nightly-fuzz.yml"
if check_workflows "$scratch_dir"; then
  echo "check-ci CONTROL FAIL: expected a mutable action ref in another workflow to be refused"
  exit 1
fi
echo "check-ci control: a mutable action ref in another workflow was refused, as required"
