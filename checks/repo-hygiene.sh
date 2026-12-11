#!/usr/bin/env bash
# Fails when the checked-out commit (default), diff-scoped PR changes
# (--base <ref>), or staged index (--staged) holds model weights, datasets, or
# files over 5 MiB. Weights and datasets belong on external storage because a
# file committed once stays in git history even after deletion.
set -euo pipefail

usage() {
  echo "repo-hygiene: unknown arguments '$*' (usage: repo-hygiene.sh [--staged | --base <ref>])" >&2
  exit 1
}

mode="head"
base_ref=""
if (($# == 1)) && [[ "$1" == "--staged" ]]; then
  mode="staged"
elif (($# == 2)) && [[ "$1" == "--base" ]] && [[ -n "$2" ]]; then
  mode="base"
  base_ref="$2"
elif (($# == 1)) && [[ "$1" == --base=* ]] && [[ -n "${1#--base=}" ]]; then
  mode="base"
  base_ref="${1#--base=}"
elif (($# > 0)); then
  usage "$@"
fi

readonly max_file_bytes=$((5 * 1024 * 1024))
readonly artifact_pattern='\.(safetensors|gguf|ggml|bin|pt|pth|ckpt|onnx|h5|keras|pkl|pickle|npy|npz|parquet|arrow|tfrecord)$'
shopt -s nocasematch

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

work_dir="$(mktemp -d "${TMPDIR:-/tmp}/repo-hygiene.XXXXXX")"
trap 'rm -rf "$work_dir"' EXIT

failures=0
subject="tracked"
if [[ "$mode" == "staged" ]]; then
  subject="staged"
elif [[ "$mode" == "base" ]]; then
  subject="changed"
fi

check_blob() {
  local path="$1" size="$2"
  if [[ "$path" =~ $artifact_pattern ]]; then
    echo "Model or dataset artifact is ${subject}: $path"
    failures=$((failures + 1))
  elif ((size > max_file_bytes)); then
    echo "File exceeds $((max_file_bytes / 1024 / 1024)) MiB: $path ($size bytes)"
    failures=$((failures + 1))
  fi
}

scan_head() {
  # Written to a file first: a failing process substitution would not stop the
  # script, and the check would pass without reading any files.
  local tree_listing="$work_dir/tree" entry meta path size
  git ls-tree -r -l -z HEAD > "$tree_listing"
  # Each -z entry is "<mode> <type> <object> <padded size>\t<path>".
  while IFS= read -r -d '' entry; do
    meta="${entry%%$'\t'*}"
    path="${entry#*$'\t'}"
    size="${meta##* }"
    [[ "$meta" == *" blob "* ]] || continue
    check_blob "$path" "$size"
  done < "$tree_listing"
}

scan_raw_diff() {
  local diff_file="$1" label="$2"
  local oids="$work_dir/oids" paths="$work_dir/paths" sizes="$work_dir/sizes"
  local meta path old_mode new_mode old_oid new_oid status
  local expected=0 checked=0 obj_type size

  : > "$oids"
  : > "$paths"

  # Each -z raw entry is ":<old_mode> <new_mode> <old_oid> <new_oid> <status>\0<path>\0".
  while IFS= read -r -d '' meta && IFS= read -r -d '' path; do
    IFS=' ' read -r old_mode new_mode old_oid new_oid status <<< "${meta#:}"
    [[ -n "$old_mode" && -n "$old_oid" && -n "$status" ]] || {
      echo "repo-hygiene: unexpected git diff entry (${label}) for $path" >&2
      exit 1
    }
    [[ "$new_mode" != "160000" && "$new_mode" != "000000" ]] || continue
    printf '%s\n' "$new_oid" >> "$oids"
    printf '%s\0' "$path" >> "$paths"
    expected=$((expected + 1))
  done < "$diff_file"

  ((expected == 0)) && return 0

  git cat-file --batch-check='%(objecttype) %(objectsize)' < "$oids" > "$sizes"
  while IFS=' ' read -r obj_type size <&3 && IFS= read -r -d '' path <&4; do
    if [[ "$obj_type" != "blob" ]]; then
      echo "repo-hygiene: expected blob for ${label} path $path, got $obj_type" >&2
      exit 1
    fi
    check_blob "$path" "$size"
    checked=$((checked + 1))
  done 3< "$sizes" 4< "$paths"

  if ((checked != expected)); then
    echo "repo-hygiene: ${label} blob count mismatch ($checked of $expected)" >&2
    exit 1
  fi
}

scan_staged() {
  local diff_file="$work_dir/diff"
  git diff --cached --raw --no-abbrev --no-renames --no-ext-diff --no-color -z \
    --diff-filter=AMT > "$diff_file"
  scan_raw_diff "$diff_file" "staged"
}

scan_base() {
  local base_commit head_commit merge_base diff_file="$work_dir/diff"
  if ! base_commit="$(git rev-parse --verify --quiet "${base_ref}^{commit}")"; then
    echo "repo-hygiene: invalid base ref '$base_ref'" >&2
    exit 1
  fi
  if ! head_commit="$(git rev-parse --verify --quiet "HEAD^{commit}")"; then
    echo "repo-hygiene: HEAD does not resolve to a commit" >&2
    exit 1
  fi
  if ! merge_base="$(git merge-base "$base_commit" "$head_commit")"; then
    echo "repo-hygiene: no common ancestor between '$base_ref' and HEAD" >&2
    exit 1
  fi
  git diff --raw --no-abbrev --no-renames --no-ext-diff --no-color -z \
    --diff-filter=ACMRT "$merge_base" "$head_commit" > "$diff_file"
  scan_raw_diff "$diff_file" "diff"
}

if [[ "$mode" == "staged" ]]; then
  scan_staged
elif [[ "$mode" == "base" ]]; then
  scan_base
else
  scan_head
fi

if ((failures > 0)); then
  echo "Keep weights, datasets, and adapters on external storage and remove them from git." >&2
  exit 1
fi
echo "No model artifacts or files over $((max_file_bytes / 1024 / 1024)) MiB are ${subject}."
