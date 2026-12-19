#!/usr/bin/env bash
# Rebases the Plait patch series (the `plaitos` branch of Craterbrain/tailscale) onto an upstream Tailscale commit,
# runs the tunnel tests and builds PlaitOS's two system binaries (tailscaled and plait-tunnels) for arm64.
#
#   UPSTREAM_REF=main scripts/rebase-and-build.sh OUTDIR
#
# Environment: UPSTREAM_REF (branch, tag or commit; default main), UPSTREAM_URL, PLAIT_URL, PLAIT_BRANCH, WORK (scratch dir),
#              ARCH (default arm64).
# Exit codes: 0 built; 10 the patches no longer apply on that upstream commit (nothing was built).
set -euo pipefail
UPSTREAM_URL=${UPSTREAM_URL:-https://github.com/tailscale/tailscale.git}
PLAIT_URL=${PLAIT_URL:-https://github.com/Craterbrain/tailscale.git}
PLAIT_BRANCH=${PLAIT_BRANCH:-plaitos}
UPSTREAM_REF=${UPSTREAM_REF:-main}
ARCH=${ARCH:-arm64}
OUT=$(realpath -m "${1:?usage: rebase-and-build.sh OUTDIR}")
WORK=${WORK:-$(mktemp -d)}
export GIT_TERMINAL_PROMPT=0

mkdir -p "$OUT" "$WORK/src"
cd "$WORK/src"
git init -q
git config user.name "plait-tunnels-builds"; git config user.email "noreply@users.noreply.github.com"
git remote add upstream "$UPSTREAM_URL"
git remote add plait "$PLAIT_URL"
# Commit history only (file contents are fetched when a checkout needs them)
git fetch -q --filter=blob:none upstream main
UPMAIN=$(git rev-parse FETCH_HEAD)
git fetch -q --filter=blob:none upstream "$UPSTREAM_REF"
UP=$(git rev-parse FETCH_HEAD)
git fetch -q --filter=blob:none plait "$PLAIT_BRANCH"
PLAIT=$(git rev-parse FETCH_HEAD)

# The patches are the commits on the Plait branch that upstream's main does not have
BASE=$(git merge-base "$UPMAIN" "$PLAIT")
N=$(git rev-list --count "$BASE..$PLAIT")
[ "$N" -gt 0 ] || { echo "no Plait commits on $PLAIT_BRANCH" >&2; exit 1; }
echo "upstream $UPSTREAM_REF = ${UP:0:12}; Plait branch ${PLAIT:0:12} is $N commit(s) on ${BASE:0:12}"

git checkout -q -b build "$PLAIT"
# A conflict confined to go.mod / go.sum is settled by taking upstream's file: Plait's own edits there are only
# dependency bookkeeping, and the tests and the build below fail loudly if a dependency was really needed.
# Any other conflict stops the run.
git rebase -q --onto "$UP" "$BASE" build >/dev/null 2>&1 || true
tries=0
while [ -d .git/rebase-merge ] || [ -d .git/rebase-apply ]; do
  tries=$((tries + 1))
  unmerged=$(git diff --name-only --diff-filter=U || true)
  other=$(grep -vxE 'go\.mod|go\.sum' <<<"$unmerged" || true)
  if [ -n "$other" ] || [ -z "$unmerged" ] || [ "$tries" -gt 20 ]; then
    echo "Rebase stopped on: ${other:-${unmerged:-no conflicted file}}" >&2
    git rebase --abort || true
    echo "The Plait patches do not apply on upstream ${UP:0:12} ($UPSTREAM_REF)." >&2
    exit 10
  fi
  echo "Settling a go.mod/go.sum conflict with upstream's version"
  git checkout --ours -- go.mod go.sum 2>/dev/null || true     # during a rebase, "ours" is the upstream side
  git add go.mod go.sum 2>/dev/null || true
  GIT_EDITOR=true git rebase --continue >/dev/null 2>&1 || true
done
HEAD_SHA=$(git rev-parse HEAD)

./tool/go version
./tool/go test ./cmd/plait-tunnels/ ./net/dns/ ./net/netns/ ./wgengine/router/osrouter/
cmd/plait-tunnels/build.sh "$ARCH" "$OUT"

mkdir -p "$OUT/patches"
git format-patch -q -N -o "$OUT/patches" "$UP..HEAD"
cp LICENSE "$OUT/LICENSE.tailscale"
{
  echo "Tailscale version: $(cat VERSION.txt)"
  echo "Upstream ref:      $UPSTREAM_REF"
  echo "Upstream commit:   $UP"
  echo "Plait branch:      $PLAIT_BRANCH at $PLAIT (commits: $N, based on $BASE)"
  echo "Rebased commit:    $HEAD_SHA"
  echo "Go:                $(./tool/go version)"
  echo "Target:            linux/$ARCH"
  echo; echo "Patches:"; git log --format='  %h %s' "$UP..HEAD"
} > "$OUT/BUILD-INFO.txt"
( cd "$OUT" && sha256sum tailscaled plait-tunnels > SHA256SUMS && cat SHA256SUMS )
{
  echo "VERSION=$(cat VERSION.txt)"; echo "UPSTREAM=$UP"; echo "PLAIT=$PLAIT"; echo "REBASED=$HEAD_SHA"; echo "PATCHES=$N"
} > "$OUT/build.env"
