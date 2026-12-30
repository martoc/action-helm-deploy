#!/usr/bin/env bash
# Tests of values.sh. No network and no credentials: run with `make test`.
set -uo pipefail

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/values.sh"
FAILED=0
WORK=$(mktemp -d)
trap 'rm -rf "${WORK}"' EXIT
mkdir -p "${WORK}/cloud/aws/main"
echo "replicas: 2" >"${WORK}/cloud/default.yaml"
echo "replicas: 3" >"${WORK}/cloud/aws/main/default.yaml"
echo "replicas: 4" >"${WORK}/cloud/aws/main/sanoma.yaml"

# run <chart_value_file>: sets STATUS, OUT, ARGS_OUT, LAST_OUT
run() {
  local output
  output=$(mktemp)
  OUT=$(cd "${WORK}" && CHART_VALUE_FILE="$1" GITHUB_OUTPUT="${output}" "${SCRIPT}" 2>&1)
  STATUS=$?
  ARGS_OUT=$(sed -n 's/^args=//p' "${output}")
  LAST_OUT=$(sed -n 's/^last=//p' "${output}")
  rm -f "${output}"
}

check() {
  if [[ "$2" == "$3" ]]; then
    echo "PASS: $1"
  else
    echo "FAIL: $1"
    echo "  expected: $2"
    echo "  got:      $3"
    FAILED=$((FAILED + 1))
  fi
}

refused() {
  check "$1: fails" 1 "${STATUS}"
  if [[ "${OUT}" == *"$2"* ]]; then
    echo "PASS: $1: says why"
  else
    echo "FAIL: $1: says why"
    echo "  expected to find: $2"
    echo "  in: ${OUT}"
    FAILED=$((FAILED + 1))
  fi
}

run "cloud/aws/main/default.yaml"
check "one file: succeeds" 0 "${STATUS}"
check "one file: one --values" "--values cloud/aws/main/default.yaml" "${ARGS_OUT}"
check "one file: names the manifest" "cloud/aws/main/default.yaml" "${LAST_OUT}"

run $'cloud/default.yaml\ncloud/aws/main/default.yaml\ncloud/aws/main/sanoma.yaml'
check "three lines: in the order given" \
  "--values cloud/default.yaml --values cloud/aws/main/default.yaml --values cloud/aws/main/sanoma.yaml" "${ARGS_OUT}"
check "three lines: the last file names the manifest" "cloud/aws/main/sanoma.yaml" "${LAST_OUT}"

run "cloud/default.yaml, cloud/aws/main/sanoma.yaml"
check "commas separate too" "--values cloud/default.yaml --values cloud/aws/main/sanoma.yaml" "${ARGS_OUT}"

run $'\n  cloud/default.yaml  \n\n'
check "blank lines and padding are ignored" "--values cloud/default.yaml" "${ARGS_OUT}"

run ""
refused "no file" "names no file"

run $'cloud/default.yaml\ncloud/missing.yaml'
refused "a missing file" "cloud/missing.yaml does not exist"

run 'cloud/default.yaml; rm -rf x'
refused "a path with a shell character" "is not a values file path"

echo "----------------------------------------"
if [[ "${FAILED}" -gt 0 ]]; then
  echo "${FAILED} test(s) failed."
  exit 1
fi
echo "All values tests passed."
