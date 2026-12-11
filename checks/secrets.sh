#!/usr/bin/env bash
# Scans git history (default), commits in <base>..HEAD (--base <ref>), or
# staged changes (--staged) for credentials using a pinned gitleaks release
# whose archive and cached binary SHA-256 checksums are verified before every
# run. In default and --base modes, a secret removed in a later commit in the
# scanned range still fails because it remains readable in git history.
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=lib/install-release.sh
source "$script_dir/lib/install-release.sh"

usage() {
  echo "secrets: unknown arguments '$*' (usage: secrets.sh [--staged | --base <ref>])" >&2
  exit 1
}

mode="history"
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

readonly gitleaks_version="8.30.1"

case "$(uname -s)-$(uname -m)" in
  Linux-x86_64)
    platform="linux_x64"
    expected_archive_sha256="551f6fc83ea457d62a0d98237cbad105af8d557003051f41f3e7ca7b3f2470eb"
    expected_binary_sha256="88f91962aa2f93ac6ab281d553b9e125f5197bbbce38f9f2437f7299c32e5509"
    ;;
  Linux-aarch64)
    platform="linux_arm64"
    expected_archive_sha256="e4a487ee7ccd7d3a7f7ec08657610aa3606637dab924210b3aee62570fb4b080"
    expected_binary_sha256="00e91bbe655bd7c47753e8cfe61cb76ea1a5d7e7702fe161ee40102b46b3823b"
    ;;
  Darwin-arm64)
    platform="darwin_arm64"
    expected_archive_sha256="b40ab0ae55c505963e365f271a8d3846efbc170aa17f2607f13df610a9aeb6a5"
    expected_binary_sha256="ba52fb1bfabbcde42f032afad3d6e0b19dff8ed105229a16e7caa338bbc0e84f"
    ;;
  *) unsupported_platform secrets ;;
esac

repo_root="$(git rev-parse --show-toplevel)"
cd "$repo_root"

gitleaks="$(install_cached_release_binary \
  "https://github.com/gitleaks/gitleaks/releases/download/v${gitleaks_version}/gitleaks_${gitleaks_version}_${platform}.tar.gz" \
  "$expected_archive_sha256" gitleaks "$expected_binary_sha256")"

if [[ "$mode" == "staged" ]]; then
  "$gitleaks" protect --staged --verbose --no-color --redact --no-banner --exit-code 1
elif [[ "$mode" == "base" ]]; then
  if ! base_commit="$(git rev-parse --verify --quiet "${base_ref}^{commit}")"; then
    echo "secrets: invalid base ref '$base_ref'" >&2
    exit 1
  fi
  if ! head_commit="$(git rev-parse --verify --quiet "HEAD^{commit}")"; then
    echo "secrets: HEAD does not resolve to a commit" >&2
    exit 1
  fi
  if ! merge_base="$(git merge-base "$base_commit" "$head_commit")"; then
    echo "secrets: no common ancestor between '$base_ref' and HEAD" >&2
    exit 1
  fi
  commit_count="$(git rev-list --count "${merge_base}..${head_commit}")"
  if ((commit_count == 0)); then
    echo "secrets: no commits in ${merge_base}..HEAD to scan."
    exit 0
  fi
  "$gitleaks" git --log-opts="${merge_base}..${head_commit}" --verbose --no-color --redact --no-banner --exit-code 1 .
else
  "$gitleaks" git --verbose --no-color --redact --no-banner --exit-code 1 .
fi
