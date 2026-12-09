#!/usr/bin/env bash
# Runs cirunner-synthetic against a candidate bazel_cpp_worker image and exits 0 only when the
# platform's build of it passes (NOTELY-651). The candidate reaches no other repository until it
# does: `:latest` moves after this, in the workflow's promote job.
#
# It pushes a branch of cirunner-synthetic whose //:docker_image_platform names the candidate by
# digest, waits for the check run the platform posts on that commit, and deletes the branch.
#
#   GH_TOKEN=<contents:write, checks:read on cirunner-synthetic> synthetic-gate.sh ghcr.io/mratedca/bazel_cpp_worker@sha256:...
set -euo pipefail
image="$1"
: "${GH_TOKEN:?}"
repo="mratedca/cirunner-synthetic"
check="${CHECK_NAME:-Bazel Tests}"
polls="${POLL_COUNT:-120}"
interval="${POLL_INTERVAL:-30}"
# How long the platform may take to post its check run at all before the gate gives up on it.
appear_polls="${APPEAR_POLLS:-20}"
branch="images-candidate/${GITHUB_SHA:-manual}"

[[ "$image" == ghcr.io/mratedca/bazel_cpp_worker@sha256:* ]] || { echo "::error::not a bazel_cpp_worker digest: ${image}" >&2; exit 1; }

work="$(mktemp -d)"
git clone -q --depth 1 "https://x-access-token:${GH_TOKEN}@github.com/${repo}.git" "$work"
cd "$work"
sed -i -E "s#docker://ghcr\.io/mratedca/bazel_cpp_worker[@:][^\"]*#docker://${image}#" BUILD
grep -q "\"docker://${image}\"" BUILD || { echo "::error::${repo}'s BUILD has no bazel_cpp_worker container-image to point at the candidate" >&2; exit 1; }
git -c user.name="GitHub Actions" -c user.email="actions@github.com" \
  commit -qam "Candidate bazel_cpp_worker from mratedca/images ${GITHUB_SHA:-manual}"
git push -qf origin "HEAD:refs/heads/${branch}"
sha="$(git rev-parse HEAD)"
trap 'git push -q origin --delete "${branch}" || true' EXIT
echo "candidate ${image} on ${repo}@${sha} (${branch}); waiting for '${check}'"

api() { curl -fsS -H "Authorization: Bearer ${GH_TOKEN}" -H "Accept: application/vnd.github+json" "$@"; }
for ((i = 1; i <= polls; i++)); do
  run="$(api -G "https://api.github.com/repos/${repo}/commits/${sha}/check-runs" --data-urlencode "check_name=${check}" |
    jq -c '.check_runs | sort_by(.started_at) | last // empty')"
  if [ -z "$run" ]; then
    if [ "$i" -ge "$appear_polls" ]; then
      echo "::error::the platform posted no '${check}' check run on ${repo}@${sha} in $((appear_polls * interval))s" >&2
      exit 1
    fi
  elif [ "$(jq -r .status <<<"$run")" = "completed" ]; then
    conclusion="$(jq -r .conclusion <<<"$run")"
    url="$(jq -r .html_url <<<"$run")"
    if [ "$conclusion" = "success" ]; then
      echo "synthetics passed on the candidate: ${url}"
      exit 0
    fi
    echo "::error::synthetics ${conclusion} on the candidate, so :latest stays where it is: ${url}" >&2
    exit 1
  fi
  sleep "$interval"
done
echo "::error::'${check}' on ${repo}@${sha} did not finish in $((polls * interval))s" >&2
exit 1
