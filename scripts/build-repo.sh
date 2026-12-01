#!/usr/bin/env bash
# Builds the APT repository (flat layout) into an output directory,
# downloading the .deb packages from the Antares GitHub releases.
#
# Usage: scripts/build-repo.sh <output-dir>
#
# Environment:
#   GH_TOKEN         token used by the gh CLI (GITHUB_TOKEN is enough, the source repo is public)
#   SOURCE_REPO      repository with the releases (default: antares-sql/antares)
#   KEEP_RELEASES    how many stable releases to publish (default: 1)
#   RELEASE_TAG      publish this tag as the newest release instead of the latest one (optional)
#   GPG_PRIVATE_KEY  ASCII-armored private key used to sign the repository
#   GPG_PASSPHRASE   passphrase of the private key (optional)
#   PUBLIC_KEY_FILE  public key used to verify the signature (default: key.gpg)
set -euo pipefail

OUT_DIR="${1:?Usage: $0 <output-dir>}"
SOURCE_REPO="${SOURCE_REPO:-antares-sql/antares}"
KEEP_RELEASES="${KEEP_RELEASES:-1}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"

rm -rf "$OUT_DIR"
mkdir -p "$OUT_DIR/deb"
OUT_DIR="$(cd "$OUT_DIR" && pwd)"

# --- Pick the releases to publish (stable only: no drafts, no pre-releases)
if [[ -n "${RELEASE_TAG:-}" ]]; then
  TAGS=("$RELEASE_TAG")
  if (( KEEP_RELEASES > 1 )); then
    mapfile -t OLDER < <(gh release list -R "$SOURCE_REPO" --exclude-drafts --exclude-pre-releases \
      --limit 50 --json tagName --jq '.[].tagName' | grep -vx "$RELEASE_TAG" | head -n $((KEEP_RELEASES - 1)))
    TAGS+=("${OLDER[@]}")
  fi
else
  mapfile -t TAGS < <(gh release list -R "$SOURCE_REPO" --exclude-drafts --exclude-pre-releases \
    --limit "$KEEP_RELEASES" --json tagName --jq '.[].tagName')
fi

if (( ${#TAGS[@]} == 0 )); then
  echo "No stable releases found in $SOURCE_REPO" >&2
  exit 1
fi

# --- Download the packages
for tag in "${TAGS[@]}"; do
  echo "Downloading .deb packages of $tag"
  gh release download "$tag" -R "$SOURCE_REPO" --pattern '*.deb' --dir "$OUT_DIR/deb" --clobber
done

if ! compgen -G "$OUT_DIR/deb/*.deb" > /dev/null; then
  echo "No .deb assets found in releases: ${TAGS[*]}" >&2
  exit 1
fi

# --- Package indexes
cd "$OUT_DIR"
dpkg-scanpackages --multiversion deb /dev/null > Packages
gzip -k -9 -n Packages

# Release is written to a temp file first, so it doesn't list itself
RELEASE_TMP="$(mktemp)"
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin="Antares SQL" \
  -o APT::FTPArchive::Release::Label="Antares SQL" \
  -o APT::FTPArchive::Release::Description="Antares SQL APT repository" \
  release . > "$RELEASE_TMP"
mv "$RELEASE_TMP" Release

# --- Signing
if [[ -z "${GPG_PRIVATE_KEY:-}" ]]; then
  echo "GPG_PRIVATE_KEY is not set, cannot sign the repository" >&2
  exit 1
fi

export GNUPGHOME="$(mktemp -d)"
trap 'rm -rf "$GNUPGHOME"' EXIT
printf '%s\n' "$GPG_PRIVATE_KEY" | gpg --batch --quiet --import
GPG_OPTS=(--batch --yes --pinentry-mode loopback --passphrase "${GPG_PASSPHRASE:-}" --digest-algo SHA512)

gpg "${GPG_OPTS[@]}" --armor --detach-sign --output Release.gpg Release
gpg "${GPG_OPTS[@]}" --clearsign --output InRelease Release

# Sanity check: the published public key must verify the signature
VERIFY_HOME="$(mktemp -d)"
gpg --homedir "$VERIFY_HOME" --batch --quiet --import "${PUBLIC_KEY_FILE:-$ROOT_DIR/key.gpg}"
gpg --homedir "$VERIFY_HOME" --batch --verify InRelease
rm -rf "$VERIFY_HOME"

# --- Static files
cp "$ROOT_DIR/key.gpg" "$ROOT_DIR/list_file.list" .
cp "$ROOT_DIR/site/index.html" .
printf '%s\n' "${TAGS[0]}" > VERSION

echo "Repository built in $OUT_DIR for: ${TAGS[*]}"
du -sh "$OUT_DIR"
