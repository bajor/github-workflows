# Changelog

## Unreleased

## [1.0.0] - 2026-12-11

### Added

- Portable `HYG-01` checks (`lib/install-release.sh`, `checks/secrets.sh`,
  `checks/repo-hygiene.sh`) supporting `--staged`, diff-scoped `--base <ref>`,
  and full `HEAD`/history modes with SHA-256-verified cached `gitleaks` under
  `${XDG_CACHE_HOME:-$HOME/.cache}/unpolar-ci-checks/`.
- Composite actions `.github/actions/secrets` and
  `.github/actions/repo-hygiene` accepting optional `base_sha`.
- Reusable workflow `.github/workflows/hygiene.yml` accepting optional
  `base_sha` and pinned to immutable merged `main` composite action commits.
- Fail-fast `.github/workflows/ci.yml` covering `shellcheck`, YAML parsing,
  SHA-256-verified `actionlint`, Python integration tests, BATS behavioral
  self-tests, composite action + reusable workflow self-checks, and
  unconditional `ci-gate`.
- Apache-2.0 `LICENSE`, `AGENTS.md`, `CLAUDE.md`, and Entire local session
  capture configuration.

### Fixed

- Exempt the exact GitHub SSH host `git@github.com` and integer literal
  `2147483647` from PII scans without hiding other findings on the same line.
- Quote `$GITHUB_ENV` redirects in `.github/workflows/secret-scanning.yml` so
  `actionlint` passes with zero warnings across all workflows.

## [0.3.0] - 2026-10-18

### Added

- Opt-in Raccoon artifact cleanup with a validated, empty catalog for local web imports.
- Real-Git integration tests for deletion scope, ownership, symlinks and idempotence.

### Fixed

- Allow cleanup runs triggered by bots using PATs, without an actor-based exemption.
- Limit Raccoon deletions to catalog-listed PRs and reject symlink catalogs and roots.

## [0.2.2] - 2026-09-30

### Changed

- The reusable release workflow now creates GitHub Releases for valid patch versions such as `0.12.1`.

## [0.2.1] - 2026-08-16

### Fixed

- Visual explanation SVG cleanup now requires a caller-provided `REMOVE_VISUALS_MAIN` token so cleanup pushes can authenticate as a ruleset bypass user instead of `github-actions[bot]`.

## [0.2.0] - 2026-07-29

### Added

- Added a reusable Python mutation testing workflow that reports and rejects surviving or inconclusive mutants.
- Added a reusable Python coverage workflow with a caller-defined minimum coverage threshold.

## [0.1.2] - 2026-07-10

### Added

- Added a reusable secret and sensitive data scanning workflow.

## [0.1.1] - 2026-06-29

### Fixed

- Added reusable workflow triggers to every shared workflow and run the changelog check through a repo-local reusable workflow caller.

## [0.1] - 2026-06-29

### Added

- Added a reusable workflow that deletes merged visual explanation SVG artifacts from `visual-explanations/`.
