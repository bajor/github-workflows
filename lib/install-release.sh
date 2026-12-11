# shellcheck shell=bash
# Sourced by checks that download a tool. Each check owns its version and
# per-platform checksums; this file owns how an archive is fetched, verified,
# and optionally cached.

sha256_of() {
  if command -v sha256sum >/dev/null; then
    sha256sum "$1" | cut -d ' ' -f 1
  else
    shasum -a 256 "$1" | cut -d ' ' -f 1
  fi
}

# Downloads a .tar.gz or .zip release, refuses it unless its SHA-256 matches,
# extracts one member into dest_dir, and prints that member's path. Each
# command returns explicitly because callers run this in $(...), where set -e
# does not apply.
# Usage: install_release_binary <url> <expected_sha256> <member> <dest_dir>
install_release_binary() {
  local url="$1" expected_sha256="$2" member="$3" dest_dir="$4"
  local archive="$dest_dir/release-archive"
  curl --fail --silent --show-error --location --output "$archive" "$url" || return 1

  local actual_sha256
  actual_sha256="$(sha256_of "$archive")" || return 1
  if [[ "$actual_sha256" != "$expected_sha256" ]]; then
    echo "checksum mismatch for $url (got $actual_sha256)" >&2
    return 1
  fi
  case "$url" in
    *.zip) unzip -q "$archive" "$member" -d "$dest_dir" || return 1 ;;
    *) tar -xzf "$archive" -C "$dest_dir" "$member" || return 1 ;;
  esac
  echo "$dest_dir/$member"
}

# Prints the absolute persistent cache root for downloaded binaries.
# Per the XDG Base Directory Specification, a relative XDG_CACHE_HOME is
# ignored in favor of $HOME/.cache.
release_cache_root() {
  local base_cache
  if [[ "${XDG_CACHE_HOME:-}" == /* ]]; then
    base_cache="$XDG_CACHE_HOME"
  elif [[ "${HOME:-}" == /* ]]; then
    base_cache="$HOME/.cache"
  else
    echo "cache directory unavailable: set an absolute XDG_CACHE_HOME or HOME" >&2
    return 1
  fi
  echo "$base_cache/unpolar-ci-checks"
}

# Verifies that a cached binary and its .sha256 sidecar are regular files
# matching expected_binary_sha256 before execution.
verify_cached_binary() {
  local cached_binary="$1" cached_sha_file="$2" expected_binary_sha256="$3"
  local actual_sha256 recorded_sha256

  if [[ ! -f "$cached_binary" || -L "$cached_binary" || ! -x "$cached_binary" ]]; then
    echo "invalid cached binary at $cached_binary" >&2
    return 1
  fi
  actual_sha256="$(sha256_of "$cached_binary")" || return 1
  if [[ "$actual_sha256" != "$expected_binary_sha256" ]]; then
    echo "cached binary checksum mismatch for $cached_binary (got $actual_sha256)" >&2
    return 1
  fi
  if [[ ! -f "$cached_sha_file" || -L "$cached_sha_file" ]]; then
    echo "missing or invalid cached checksum file $cached_sha_file" >&2
    return 1
  fi
  recorded_sha256="$(cat "$cached_sha_file")" || return 1
  if [[ "$recorded_sha256" != "$expected_binary_sha256" ]]; then
    echo "cached checksum mismatch for $cached_sha_file (got $recorded_sha256)" >&2
    return 1
  fi
}

# Installs a release binary into the persistent cache keyed by the archive
# SHA-256, verifying the archive SHA-256 on download and the extracted binary
# SHA-256 before every execution.
# Usage: install_cached_release_binary <url> <archive_sha256> <member> <binary_sha256>
install_cached_release_binary() {
  local url="$1" expected_archive_sha256="$2" member="$3" expected_binary_sha256="$4"
  local cache_root cache_dir cached_binary cached_sha_file tmp_dir extracted actual_sha256

  cache_root="$(release_cache_root)" || return 1
  cache_dir="$cache_root/$expected_archive_sha256"
  cached_binary="$cache_dir/$member"
  cached_sha_file="$cached_binary.sha256"

  if [[ -e "$cached_binary" || -L "$cached_binary" ]]; then
    verify_cached_binary "$cached_binary" "$cached_sha_file" "$expected_binary_sha256" || return 1
    echo "$cached_binary"
    return 0
  fi

  mkdir -p "$cache_dir" || return 1
  (
    tmp_dir="$(mktemp -d "$cache_dir/.tmp.XXXXXX")" || exit 1
    trap 'rm -rf "$tmp_dir"' EXIT
    extracted="$(install_release_binary "$url" "$expected_archive_sha256" "$member" "$tmp_dir")" || exit 1
    actual_sha256="$(sha256_of "$extracted")" || exit 1
    if [[ "$actual_sha256" != "$expected_binary_sha256" ]]; then
      echo "extracted binary checksum mismatch for $member (got $actual_sha256)" >&2
      exit 1
    fi

    mkdir -p "$(dirname "$cached_binary")" || exit 1
    chmod 0755 "$extracted" || exit 1
    printf '%s\n' "$actual_sha256" > "$tmp_dir/binary.sha256" || exit 1
    mv -f "$tmp_dir/binary.sha256" "$cached_sha_file" || exit 1
    mv -f "$extracted" "$cached_binary" || exit 1
  ) || return 1
  echo "$cached_binary"
}

# Fails with a message naming the check when no checksum is pinned for this
# machine, instead of running an unverified binary.
unsupported_platform() {
  echo "$1: no pinned build for $(uname -s)-$(uname -m)" >&2
  exit 1
}
