# AGENTS.md: github-workflows

Shared, portable CI checks, GitHub composite actions, and reusable GitHub
Actions workflows for `github.com/bajor/*` repositories.

## Rules

1. Keep this repository free of product-specific paths, credentials, and
   non-GitHub CI scaffolding.
2. Every external `uses:` action in `.github/workflows/` and `.github/actions/`
   must be pinned to a full 40-character commit SHA with a trailing version
   comment (e.g. `# v7.0.1`).
3. Keep shell checks (`lib/*.sh`, `checks/*.sh`) portable across Linux
   (`ubuntu-latest`) and Apple Silicon macOS (`Darwin-arm64`), passing
   `shellcheck` with zero warnings and verifying SHA-256 checksums before
   executing any downloaded or cached binary.
4. Keep `checks/secrets.sh` and `checks/repo-hygiene.sh` supporting all three
   modes: `--staged` (local `pre-commit`), `--base <ref>` (diff-scoped PRs),
   and default full `HEAD`/history scan (for `main`).
5. Preserve existing shared workflows and their Python integration tests under
   `tests/`.
6. Record every PR change in `CHANGELOG.md` (enforced by
   `.github/workflows/changelog-check-self.yml`).

## Verification before pushing

Run from the repository root:

```sh
shellcheck lib/*.sh checks/*.sh
bats --timing tests/repo-hygiene.bats tests/secrets.bats tests/repo-contract.bats
python3 -m unittest discover -s tests -v
ruby -ryaml -e 'Dir.glob(".github/{workflows/*.{yml,yaml},actions/*/action.yml}").each { |f| YAML.safe_load(File.read(f), aliases: true) }'
actionlint -color .github/workflows/*.yml
git diff --check
```

Note: `tests/test_sensitive_data_integration.py` exercises GNU `sed` steps in
`.github/workflows/secret-scanning.yml` and runs authoritatively on
`ubuntu-latest` in GitHub Actions.
