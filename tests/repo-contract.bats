load helpers

@test "A1: repository contains zero legacy non-GitHub CI references" {
  legacy_ci="build""kite"
  run git -C "$REPO_DIR" grep -in "$legacy_ci"
  [ "$status" -eq 1 ]
}

@test "A1: required repository metadata and composite actions exist" {
  [ -f "$REPO_DIR/LICENSE" ]
  grep -q "Apache License" "$REPO_DIR/LICENSE"
  [ -f "$REPO_DIR/AGENTS.md" ]
  [ -f "$REPO_DIR/CLAUDE.md" ]
  [ -x "$REPO_DIR/checks/secrets.sh" ]
  [ -x "$REPO_DIR/checks/repo-hygiene.sh" ]
  [ -f "$REPO_DIR/.github/actions/secrets/action.yml" ]
  [ -f "$REPO_DIR/.github/actions/repo-hygiene/action.yml" ]
  [ -f "$REPO_DIR/.github/workflows/ci.yml" ]
}
