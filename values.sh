#!/usr/bin/env bash
# Turns the chart_value_file input into Helm's --values arguments. See
# action.yml for the input, which arrives as CHART_VALUE_FILE. Run from the
# workload's checkout. Outputs `args` (--values a --values b, in the order
# given) and `last` (the last file, which names the stored manifest).
set -euo pipefail

fail() {
  echo "::error::$*"
  exit 1
}

FILES=()
while IFS= read -r LINE; do
  # Leading and trailing blanks off; an empty entry is skipped.
  LINE="${LINE#"${LINE%%[![:space:]]*}"}"
  LINE="${LINE%"${LINE##*[![:space:]]}"}"
  if [[ -n "${LINE}" ]]; then
    FILES+=("${LINE}")
  fi
done < <(printf '%s\n' "${CHART_VALUE_FILE:-}" | tr ',' '\n')

if [[ "${#FILES[@]}" -eq 0 ]]; then
  fail "chart_value_file names no file"
fi

ARGS=""
for FILE in "${FILES[@]}"; do
  # The paths are interpolated into a shell command by the steps that render.
  if [[ ! "${FILE}" =~ ^[A-Za-z0-9._/-]+$ ]]; then
    fail "'${FILE}' is not a values file path: letters, digits, dots, underscores, dashes and slashes only"
  fi
  if [[ ! -f "${FILE}" ]]; then
    fail "values file ${FILE} does not exist"
  fi
  ARGS="${ARGS:+${ARGS} }--values ${FILE}"
done
LAST="${FILES[${#FILES[@]} - 1]}"

echo "Chart values, in the order Helm applies them (a later file overrides an earlier one):"
for FILE in "${FILES[@]}"; do
  echo "====== ${FILE} ======"
  cat "${FILE}"
done

if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  {
    echo "args=${ARGS}"
    echo "last=${LAST}"
  } >>"${GITHUB_OUTPUT}"
fi
