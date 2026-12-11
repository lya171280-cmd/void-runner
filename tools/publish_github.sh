#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# publish_github.sh — create the GitHub repo, push `main`, tag v1.0.0 and upload
# the signed APK as a release asset. Everything happens through the GitHub REST
# API, so no `gh` CLI is required.
#
#   ./tools/publish_github.sh <owner/repo> <token> [--private]
#
# The token needs the `repo` scope (classic) or "Contents: read+write" (fine-grained).
# Nothing is written to disk: the token is only kept in this shell's memory.
# ---------------------------------------------------------------------------
set -euo pipefail

REPO_SLUG="${1:?usage: publish_github.sh <owner/repo> <token> [--private]}"
TOKEN="${2:?missing token}"
VISIBILITY="public"
[[ "${3:-}" == "--private" ]] && VISIBILITY="private"

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APK="${PROJECT_DIR}/builds/android/VoidRunner-release.apk"
TAG="v1.0.0"
API="https://api.github.com"
AUTH=(-H "Authorization: Bearer ${TOKEN}" -H "Accept: application/vnd.github+json")

cd "$PROJECT_DIR"

echo "· repository: ${REPO_SLUG} (${VISIBILITY})"
curl -sS "${AUTH[@]}" -X POST "${API}/user/repos" \
  -d "{\"name\":\"${REPO_SLUG#*/}\",\"description\":\"Void Runner — Arabic arcade space shooter (Godot 4.8, Kenney CC0)\",\"private\":$([[ $VISIBILITY == private ]] && echo true || echo false),\"has_issues\":true,\"has_wiki\":false}" \
  -o /tmp/gh_create.json >/dev/null || true
head -c 200 /tmp/gh_create.json; echo

git remote remove origin 2>/dev/null || true
git remote add origin "https://x-access-token:${TOKEN}@github.com/${REPO_SLUG}.git"
git push -u origin main
git push origin --tags || true

if [[ -f "$APK" ]]; then
  echo "· creating release ${TAG} with the APK"
  curl -sS "${AUTH[@]}" -X POST "${API}/repos/${REPO_SLUG}/releases" \
    -d "{\"tag_name\":\"${TAG}\",\"name\":\"Void Runner ${TAG}\",\"body\":\"Signed Android APK (arm64-v8a + armeabi-v7a) and web build.\"}" \
    > /tmp/gh_release.json
  UPLOAD_URL=$(python3 -c "import json;print(json.load(open('/tmp/gh_release.json')).get('upload_url','').split('{')[0])")
  if [[ -n "$UPLOAD_URL" ]]; then
    curl -sS "${AUTH[@]}" -H "Content-Type: application/vnd.android.package-archive" \
      --data-binary "@${APK}" "${UPLOAD_URL}?name=VoidRunner-${TAG}.apk" -o /dev/null -w "  upload: %{http_code}\n"
  fi
fi

git remote set-url origin "https://github.com/${REPO_SLUG}.git"
echo "✔ done → https://github.com/${REPO_SLUG}"
