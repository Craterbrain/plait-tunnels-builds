# plait-tunnels builds

Automatic builds of the two programs PlaitOS uses for its system tunnels (Tailscale and WireGuard running as part of the
system, not as an Android VPN): `tailscaled` and `plait-tunnels`, for Android's arm64 Linux.

They are [Tailscale](https://github.com/tailscale/tailscale) plus a small patch series, kept as the `plaitos` branch of
[Craterbrain/tailscale](https://github.com/Craterbrain/tailscale) (a fork). This repository only holds the automation.
It is **not affiliated with or endorsed by Tailscale**; the programs are built from Tailscale's BSD-3-Clause source
(see `LICENSE.tailscale` in each release).

## What the automation does

Every Monday (and on demand, **Actions → Build PlaitOS tunnels → Run workflow**, where you can choose any upstream
branch, tag or commit):

1. Fetches upstream Tailscale and the `plaitos` branch of the fork.
2. **Rebases the Plait patches onto upstream.** If they no longer apply, it opens an issue and stops.
3. Runs the tests for the patched parts, then builds both programs with Tailscale's own pinned Go toolchain
   (`cmd/plait-tunnels/build.sh`).
4. Publishes a release named `tailscale-<version>-<upstream commit>-plait<patches>-<branch commit>` with the two programs,
   `SHA256SUMS`, `BUILD-INFO.txt` (exactly which commits went in), the patches as `patches.tar.gz`, and the licence.
   A build that was already published is skipped.

## Using a build

Download the release assets and check them: `sha256sum -c SHA256SUMS`. PlaitOS takes the two programs from a release it
has pinned by checksum; moving to a newer release is a deliberate change, not automatic.

## Run it yourself

```sh
UPSTREAM_REF=main scripts/rebase-and-build.sh ./out     # needs git and network; the Go toolchain comes from upstream
```
Exit code 10 means the patches no longer apply on that upstream commit.

## Keeping the fork's branch current (optional)

The builds always rebase on the fly, so the fork's `plaitos` branch can stay where it is. To have the workflow push the
rebased branch back to the fork after each successful build, add a repository secret `FORK_PUSH_TOKEN`: a fine-grained
personal access token limited to `Craterbrain/tailscale` with **Contents** and **Workflows** write access. (GitHub's
built-in token cannot push changes to upstream's workflow files, which a rebase pulls in.)

## Licence

The scripts and workflow here: 0BSD (`LICENSE`). Built programs: Tailscale's BSD-3-Clause licence plus the patches, which
are offered under the same terms.
