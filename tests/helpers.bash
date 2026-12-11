REPO_DIR="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

# Creates an empty git repository in a temporary directory and enters it.
init_repo() {
  cd "$BATS_TEST_TMPDIR"
  git init -q -b main repo
  cd repo
  git config user.email test@example.com
  git config user.name test
}

commit_all() {
  git add -A
  git commit -q -m "${1:-test}"
}

# Bash 3.2 (macOS /bin/bash) does not fire the ERR trap for a bare failing
# `[[ ... ]]` before a later passing command. Use explicit return-1 helpers.
assert_output_contains() {
  local expected="$1"
  if ! printf '%s\n' "$output" | grep -Fq -- "$expected"; then
    echo "expected output to contain: $expected" >&2
    echo "actual output:" >&2
    printf '%s\n' "$output" >&2
    return 1
  fi
}

assert_output_not_contains() {
  local forbidden="$1"
  if printf '%s\n' "$output" | grep -Fq -- "$forbidden"; then
    echo "expected output NOT to contain: $forbidden" >&2
    echo "actual output:" >&2
    printf '%s\n' "$output" >&2
    return 1
  fi
}
