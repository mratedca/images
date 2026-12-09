#!/usr/bin/env bash
# Writes a one-hour GitHub App installation token for one repository, limited to the
# permissions given, to the step output `token`, masked. Used in place of a personal token (NOTELY-542).
#
# Not actions/create-github-app-token: on the self-hosted runner, job containers run under
# podman, which drops the hyphenated INPUT_* variables a JavaScript action reads its inputs from.
#
#   APP_KEY_BASE64=<base64 PEM> app-token.sh <app-id> <owner/repo> '{"contents":"write"}'
set -euo pipefail
app_id="$1" repo="$2" permissions="$3"

key="$(mktemp)"
trap 'rm -f "$key"' EXIT
printf '%s' "${APP_KEY_BASE64:?}" | base64 -d > "$key"
grep -q "BEGIN" "$key" || { echo "APP_KEY_BASE64 is not a base64 PEM" >&2; exit 1; }

b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
now="$(date +%s)"
unsigned="$(printf '{"alg":"RS256","typ":"JWT"}' | b64url).$(printf '{"iat":%d,"exp":%d,"iss":"%s"}' $((now - 60)) $((now + 540)) "$app_id" | b64url)"
jwt="${unsigned}.$(printf '%s' "$unsigned" | openssl dgst -sha256 -sign "$key" -binary | b64url)"

api() { curl -fsS -H "Authorization: Bearer $jwt" -H "Accept: application/vnd.github+json" "$@"; }
# The first "id" in the response is the installation's: nested objects (account) come after it.
installation="$(api "https://api.github.com/repos/${repo}/installation" | grep -o '"id": *[0-9]*' | head -1 | grep -o '[0-9]*$' || true)"
[ -n "$installation" ] || { echo "no installation id in GitHub's response for ${repo}" >&2; exit 1; }
token="$(api -X POST "https://api.github.com/app/installations/${installation}/access_tokens" \
  -d "{\"repositories\":[\"${repo#*/}\"],\"permissions\":${permissions}}" | grep -o '"token": *"[^"]*"' | head -1 | sed 's/.*"\([^"]*\)"$/\1/' || true)"
[ -n "$token" ] || { echo "no token issued for ${repo}" >&2; exit 1; }
echo "::add-mask::${token}"
echo "token=${token}" >> "${GITHUB_OUTPUT:?}"
