load helpers

setup() {
  init_repo
  echo "print('ok')" > train.py
}

@test "B3: passes when only source files are tracked in HEAD" {
  commit_all
  run "$REPO_DIR/checks/repo-hygiene.sh"
  [ "$status" -eq 0 ]
}

@test "B3: fails when the repository has no commit to inspect" {
  run "$REPO_DIR/checks/repo-hygiene.sh"
  [ "$status" -ne 0 ]
  assert_output_not_contains "No model artifacts"
}

@test "B3: fails on tracked model weights regardless of extension case" {
  mkdir models
  echo weights > "models/Bielik 4.5B.GGUF"
  commit_all
  run "$REPO_DIR/checks/repo-hygiene.sh"
  [ "$status" -eq 1 ]
  assert_output_contains "models/Bielik 4.5B.GGUF"
}

@test "B3: fails on a tracked file larger than 5 MiB" {
  head -c $((5 * 1024 * 1024 + 1)) /dev/zero > data.csv
  commit_all
  run "$REPO_DIR/checks/repo-hygiene.sh"
  [ "$status" -eq 1 ]
  assert_output_contains "data.csv"
}

@test "B1: staged mode fails on a staged model weight not in HEAD" {
  commit_all
  mkdir models
  echo weights > "models/Bielik 4.5B.GGUF"
  git add "models/Bielik 4.5B.GGUF"
  run "$REPO_DIR/checks/repo-hygiene.sh" --staged
  [ "$status" -eq 1 ]
  assert_output_contains "models/Bielik 4.5B.GGUF"
}

@test "B1: staged mode fails on a staged file larger than 5 MiB not in HEAD" {
  commit_all
  head -c $((5 * 1024 * 1024 + 1)) /dev/zero > staged-data.csv
  git add staged-data.csv
  run "$REPO_DIR/checks/repo-hygiene.sh" --staged
  [ "$status" -eq 1 ]
  assert_output_contains "staged-data.csv"
}

@test "B1: staged mode passes on clean staged files and ignores unstaged artifacts on unborn HEAD" {
  echo weights > unstaged.gguf
  git add train.py
  run "$REPO_DIR/checks/repo-hygiene.sh" --staged
  [ "$status" -eq 0 ]
}

@test "B1: staged mode allows staging deletion of a tracked model weight" {
  echo weights > old.gguf
  commit_all
  git rm -q old.gguf
  run "$REPO_DIR/checks/repo-hygiene.sh" --staged
  [ "$status" -eq 0 ]
}

@test "B4: base mode skips untouched historical artifacts on clean PR commits" {
  echo weights > legacy.gguf
  head -c $((5 * 1024 * 1024 + 1)) /dev/zero > legacy-large.csv
  commit_all "base commit with historical files"
  base_sha="$(git rev-parse HEAD)"

  echo "print('feature')" > feature.py
  commit_all "clean feature commit"

  run "$REPO_DIR/checks/repo-hygiene.sh" --base "$base_sha"
  [ "$status" -eq 0 ]
  assert_output_not_contains "legacy.gguf"
  assert_output_not_contains "legacy-large.csv"
}

@test "B4: base mode fails on a newly added model weight while skipping untouched historical files" {
  echo weights > legacy.gguf
  commit_all "base commit"
  base_sha="$(git rev-parse HEAD)"

  mkdir weights
  echo weights > "weights/new model.gguf"
  commit_all "add new gguf"

  run "$REPO_DIR/checks/repo-hygiene.sh" --base "$base_sha"
  [ "$status" -eq 1 ]
  assert_output_contains "weights/new model.gguf"
  assert_output_not_contains "legacy.gguf"
}

@test "B4: base mode fails on a newly added file larger than 5 MiB and supports --base=<ref>" {
  echo weights > legacy.gguf
  commit_all "base commit"
  base_sha="$(git rev-parse HEAD)"

  head -c $((5 * 1024 * 1024 + 1)) /dev/zero > pr-big.csv
  commit_all "add oversized file"

  run "$REPO_DIR/checks/repo-hygiene.sh" "--base=$base_sha"
  [ "$status" -eq 1 ]
  assert_output_contains "pr-big.csv"
  assert_output_not_contains "legacy.gguf"
}

@test "B4: base mode catches renaming a clean file to a forbidden weight extension and allows deletion" {
  echo "hello" > clean.txt
  echo weights > legacy.gguf
  commit_all "base commit"
  base_sha="$(git rev-parse HEAD)"

  git mv clean.txt renamed.gguf
  commit_all "rename to gguf"

  run "$REPO_DIR/checks/repo-hygiene.sh" --base "$base_sha"
  [ "$status" -eq 1 ]
  assert_output_contains "renamed.gguf"

  git rm -q renamed.gguf legacy.gguf
  commit_all "delete forbidden files"

  run "$REPO_DIR/checks/repo-hygiene.sh" --base "$base_sha"
  [ "$status" -eq 0 ]
}

@test "B4: base mode fails on invalid base ref and unknown arguments" {
  commit_all
  run "$REPO_DIR/checks/repo-hygiene.sh" --base does-not-exist
  [ "$status" -ne 0 ]
  assert_output_contains "invalid base ref"

  run "$REPO_DIR/checks/repo-hygiene.sh" --unknown
  [ "$status" -ne 0 ]
}
