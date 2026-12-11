# Downloads gitleaks on cold cache, so these tests need network access to github.com.
load helpers

setup() {
  init_repo
  echo "print('ok')" > train.py
  commit_all
  export XDG_CACHE_HOME="$BATS_FILE_TMPDIR/shared-cache"
}

@test "B3: passes when full git history has no credentials" {
  run "$REPO_DIR/checks/secrets.sh"
  [ "$status" -eq 0 ]
}

@test "B3: fails on a token that was committed and later deleted in full history mode" {
  # Fake Hugging Face token (hf_ plus 34 letters), split so this file does
  # not itself match secret scanners.
  echo "HF_TOKEN=hf_""kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN" > settings.txt
  commit_all
  git rm -q settings.txt
  commit_all
  run "$REPO_DIR/checks/secrets.sh"
  [ "$status" -eq 1 ]
  assert_output_contains "leaks found: 1"
  assert_output_contains "settings.txt"
  assert_output_contains "REDACTED"
  assert_output_not_contains "kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN"
}

@test "B2: staged mode fails on a staged synthetic secret and reuses cached gitleaks offline in under 2 seconds" {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  echo "HF_TOKEN=hf_""kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN" > staged.txt
  git add staged.txt

  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 1 ]
  assert_output_contains "leaks found: 1"
  assert_output_contains "staged.txt"

  cached_bin="$(find "$XDG_CACHE_HOME/unpolar-ci-checks" -type f -name gitleaks)"
  [ -n "$cached_bin" ]
  [ -x "$cached_bin" ]

  mkdir -p "$BATS_TEST_TMPDIR/no-net"
  printf '#!/usr/bin/env bash\necho "network disabled" >&2\nexit 99\n' > "$BATS_TEST_TMPDIR/no-net/curl"
  chmod +x "$BATS_TEST_TMPDIR/no-net/curl"

  SECONDS=0
  PATH="$BATS_TEST_TMPDIR/no-net:$PATH" run "$REPO_DIR/checks/secrets.sh" --staged
  elapsed="$SECONDS"
  [ "$status" -eq 1 ]
  assert_output_contains "leaks found: 1"
  assert_output_not_contains "network disabled"
  [ "$elapsed" -lt 2 ]
}

@test "B2: staged mode scans only staged changes and detects staged secrets from subdirectories" {
  echo "HF_TOKEN=hf_""kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN" > unstaged.txt
  echo "print('clean')" > clean.py
  git add clean.py
  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 0 ]

  mkdir -p nested/dir
  git add unstaged.txt
  cd nested/dir
  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 1 ]
  assert_output_contains "leaks found: 1"
  assert_output_contains "unstaged.txt"
}

@test "B4: base mode fails on a secret in a new commit while skipping untouched historical commits" {
  echo "HF_TOKEN=hf_""aBcDeFgHiJkLmNoPqRsTuVwXyZaBcDeFgH" > legacy-secret.txt
  commit_all "historical commit"
  base_sha="$(git rev-parse HEAD)"

  echo "print('clean feature')" > feature.py
  commit_all "clean feature commit"

  run "$REPO_DIR/checks/secrets.sh" --base "$base_sha"
  [ "$status" -eq 0 ]

  echo "HF_TOKEN=hf_""kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN" > pr-leak.txt
  commit_all "add secret in PR"
  leak_commit="$(git rev-parse HEAD)"

  run "$REPO_DIR/checks/secrets.sh" --base "$base_sha"
  [ "$status" -eq 1 ]
  assert_output_contains "leaks found: 1"
  assert_output_contains "pr-leak.txt"
  assert_output_contains "$leak_commit"
  assert_output_contains "REDACTED"
  assert_output_not_contains "kTqWzXbRvNpLmJdHgFsYcUaEoIiQxZtVbN"
  assert_output_not_contains "legacy-secret.txt"
}

@test "B4: base mode succeeds when base equals HEAD and fails on invalid base ref" {
  base_sha="$(git rev-parse HEAD)"
  run "$REPO_DIR/checks/secrets.sh" "--base=$base_sha"
  [ "$status" -eq 0 ]
  assert_output_contains "no commits"

  run "$REPO_DIR/checks/secrets.sh" --base does-not-exist
  [ "$status" -ne 0 ]
  assert_output_contains "invalid base ref"
}

@test "A1: fails before execution when the cached gitleaks binary is corrupted" {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 0 ]

  cached_bin="$(find "$XDG_CACHE_HOME/unpolar-ci-checks" -type f -name gitleaks)"
  sentinel="$BATS_TEST_TMPDIR/executed"
  printf '#!/usr/bin/env bash\ntouch "%s"\nexit 0\n' "$sentinel" > "$cached_bin"
  chmod +x "$cached_bin"

  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -ne 0 ]
  assert_output_contains "checksum mismatch"
  [ ! -e "$sentinel" ]
}

@test "A1: fails before execution when the cached gitleaks checksum file is corrupted" {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 0 ]

  cached_sha="$(find "$XDG_CACHE_HOME/unpolar-ci-checks" -type f -name 'gitleaks.sha256')"
  echo "0000000000000000000000000000000000000000000000000000000000000000" > "$cached_sha"

  run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -ne 0 ]
  assert_output_contains "checksum mismatch"
}

@test "A1: fails before extraction when a downloaded archive checksum is corrupted" {
  export XDG_CACHE_HOME="$BATS_TEST_TMPDIR/cache"
  mkdir -p "$BATS_TEST_TMPDIR/src"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$BATS_TEST_TMPDIR/src/gitleaks"
  tar -czf "$BATS_TEST_TMPDIR/tampered.tar.gz" -C "$BATS_TEST_TMPDIR/src" gitleaks

  run bash -c '
    set -euo pipefail
    source "$1/lib/install-release.sh"
    install_cached_release_binary \
      "file://$2/tampered.tar.gz" \
      "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" \
      gitleaks \
      "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  ' _ "$REPO_DIR" "$BATS_TEST_TMPDIR"
  [ "$status" -ne 0 ]
  assert_output_contains "checksum mismatch"
  [ ! -e "$XDG_CACHE_HOME/unpolar-ci-checks/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa/gitleaks" ]
}

@test "A1: ignores a relative XDG_CACHE_HOME when invoked from a subdirectory" {
  local_home="$BATS_TEST_TMPDIR/home"
  mkdir -p "$local_home/.cache" nested/dir

  cp -R "$XDG_CACHE_HOME/unpolar-ci-checks" "$local_home/.cache/unpolar-ci-checks" 2>/dev/null || true
  sentinel="$BATS_TEST_TMPDIR/decoy-executed"
  for sha in \
    551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb \
    e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080 \
    b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5; do
    mkdir -p ".relative-cache/unpolar-ci-checks/$sha"
    printf '#!/usr/bin/env bash\ntouch "%s"\nexit 0\n' "$sentinel" > ".relative-cache/unpolar-ci-checks/$sha/gitleaks"
    chmod +x ".relative-cache/unpolar-ci-checks/$sha/gitleaks"
  done

  cd nested/dir
  HOME="$local_home" XDG_CACHE_HOME=".relative-cache" run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  [ -x "$(find "$local_home/.cache/unpolar-ci-checks" -type f -name gitleaks)" ]

  HOME=".relative-home" XDG_CACHE_HOME=".relative-cache" run "$REPO_DIR/checks/secrets.sh" --staged
  [ "$status" -ne 0 ]
  assert_output_contains "cache directory unavailable"
}

@test "fails on unknown arguments" {
  run "$REPO_DIR/checks/secrets.sh" --unknown
  [ "$status" -ne 0 ]
}
