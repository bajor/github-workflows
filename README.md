# Shared GitHub workflows

## Remove merged generated artifacts

Existing callers of `delete-visual-explanation-svgs.yml` continue to remove only
tracked SVG files under `visual-explanations/`. Enable Raccoon in that same caller,
not a second competing cleanup workflow:

```yaml
name: Clean merged generated artifacts
on:
  push:
    branches: [main]
permissions:
  contents: write
jobs:
  cleanup:
    uses: bajor/github-workflows/.github/workflows/delete-visual-explanation-svgs.yml@main
    with:
      delete-raccoon-artifacts: true
    secrets:
      REMOVE_VISUALS_MAIN: ${{ secrets.REMOVE_VISUALS_MAIN }}
```

The input deletes tracked `raccoon-artifacts/pr-N/` material listed by the catalog, including copied
source files, manifests and diagrams. It leaves an empty `catalog.json` so the
web reader can import an authoritative empty repository. Other files, untracked
notes and source outside the generated directories are not removed. Catalog
ownership and format are validated before any deletion; symlink catalogs are rejected.

Create a fine-grained PAT with repository Contents read/write. For a protected-main
ruleset, add its owner to the ruleset bypass list. Store it as `REMOVE_VISUALS_MAIN`. Grant the caller
`contents: write`. Do not put token values in YAML or documentation.

The workflow serializes each caller and never force-pushes. A concurrent source push
may safely reject the cleanup push; rerun the workflow if the next queued run
does not clean it. Bot-triggered runs are not excluded, but pushes made using
`GITHUB_TOKEN` do not trigger new push workflows. Automations merging with that
token must explicitly dispatch cleanup or use a PAT that triggers push workflows.
A second PAT-triggered cleanup is a no-op.

The format is the strict version-1 catalog owned by
[Raccoon MCP](https://github.com/bajor/raccoon-mcp/blob/cdcf9dc/src/contract.ts).
Unknown versions or fields fail closed. After a repository rename or transfer,
regenerate the catalog for the new repository identity before enabling cleanup.
Unlisted PR directories are preserved, not assumed to be generated.

The workflow pins its composite action to an immutable commit, so a caller pinned
to a workflow release does not silently run cleanup code from a later `main`.
When updating the cleanup script, commit it first, then update the workflow's
action SHA in a second commit in the same PR.

Deletion affects the current `main` tree, not Git history or snapshots already
imported into a browser. GitSync must synchronize, then the reader must re-import.

## Portable HYG-01 checks (`secrets` and `repo-hygiene`)

Portable bash checks under `checks/` enforce secret scanning and repository
hygiene identically in local `pre-commit` hooks and GitHub Actions:

- `lib/install-release.sh` downloads release archives with SHA-256 verification
  and caches verified binaries under `${XDG_CACHE_HOME:-$HOME/.cache}/unpolar-ci-checks/`.
- `checks/secrets.sh` runs cached, SHA-256-verified `gitleaks` in three modes:
  - `--staged`: scans staged changes (`pre-commit`), reusing the cached binary offline.
  - `--base <ref>`: scans strictly commits in `<ref>..HEAD` (diff-scoped PRs).
  - default (no flags): scans full git history (for `main`).
- `checks/repo-hygiene.sh` rejects files larger than 5 MiB and forbidden model
  weight/dataset extensions (`.gguf`, `.safetensors`, `.bin`, `.pt`, etc.) in
  three modes:
  - `--staged`: inspects `git diff --cached` (`pre-commit`).
  - `--base <ref>`: inspects added/modified blobs in `<ref>..HEAD` (PRs).
  - default (no flags): inspects full `HEAD` (for `main`).

Composite actions `.github/actions/secrets` and `.github/actions/repo-hygiene`
expose both checks for GitHub Actions workflows with optional `base_sha`.

The reusable workflow `.github/workflows/hygiene.yml` runs both checks as a fast
Stage 1 gate (diff-scoped on PRs when `base_sha` is provided, full `HEAD` and
history scan on `main` when omitted):

```yaml
jobs:
  hygiene:
    name: "shared secrets and repo-hygiene (HYG-01)"
    uses: bajor/github-workflows/.github/workflows/hygiene.yml@v1.0.0
    with:
      base_sha: ${{ github.event_name == 'pull_request' && github.event.pull_request.base.sha || '' }}
```

Like `delete-visual-explanation-svgs.yml`, `.github/workflows/hygiene.yml` pins
its composite action calls to an immutable merged `main` commit SHA.

## Verification

Run `shellcheck -x lib/*.sh checks/*.sh`, `bats --timing tests/repo-hygiene.bats tests/secrets.bats tests/repo-contract.bats`,
`python3 -m unittest discover -s tests -v`, `actionlint`, and `git diff --check`.
