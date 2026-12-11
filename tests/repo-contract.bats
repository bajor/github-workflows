load helpers

@test "A1: repository contains zero legacy non-GitHub CI references" {
  legacy_ci="build""kite"
  run git -C "$REPO_DIR" grep -in "$legacy_ci"
  [ "$status" -eq 1 ]
}

@test "A1: required repository metadata, actions, and reusable hygiene workflow exist with SHA-pinned uses" {
  [ -f "$REPO_DIR/LICENSE" ]
  grep -q "Apache License" "$REPO_DIR/LICENSE"
  [ -f "$REPO_DIR/AGENTS.md" ]
  [ -f "$REPO_DIR/CLAUDE.md" ]
  [ -x "$REPO_DIR/checks/secrets.sh" ]
  [ -x "$REPO_DIR/checks/repo-hygiene.sh" ]
  [ -f "$REPO_DIR/.github/actions/secrets/action.yml" ]
  [ -f "$REPO_DIR/.github/actions/repo-hygiene/action.yml" ]
  [ -f "$REPO_DIR/.github/workflows/hygiene.yml" ]
  [ -f "$REPO_DIR/.github/workflows/ci.yml" ]

  # Every non-local uses: line in hygiene.yml and ci.yml must pin a full 40-char SHA.
  python3 - "$REPO_DIR/.github/workflows/hygiene.yml" "$REPO_DIR/.github/workflows/ci.yml" <<'PY'
import re
import sys

sha_pin = re.compile(r"@[0-9a-f]{40}(\s+#.*)?$")
for path in sys.argv[1:]:
    with open(path, encoding="utf-8") as fh:
        for lineno, line in enumerate(fh, 1):
            stripped = line.strip()
            if stripped.startswith("uses:") or stripped.startswith("- uses:"):
                ref = stripped.split("uses:", 1)[1].strip().strip("\"'")
                if ref.startswith("./"):
                    continue
                if not sha_pin.search(ref):
                    raise SystemExit(f"{path}:{lineno}: unpinned uses ref: {ref}")
PY
}
