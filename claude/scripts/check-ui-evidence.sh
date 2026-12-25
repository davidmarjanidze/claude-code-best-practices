#!/usr/bin/env bash
# Fails a pull request that changes UI files without before/after screenshots.
# Usage: PR_BODY="..." check-ui-evidence.sh <base-ref>
# Passes when the "## Screenshots" section has an image plus the words "before"
# and "after", or a line "N/A: <reason>".
# Override which files count as UI with UI_FILES (extended regex).
set -euo pipefail

base="${1:?usage: PR_BODY=... check-ui-evidence.sh <base-ref>}"
UI_FILES="${UI_FILES:-\.(css|scss|sass|less|styl|jsx|tsx|vue|svelte|astro|html|erb|hbs|ejs)$}"
TESTS='(\.(test|spec|stories)\.[a-z]+$|(^|/)(__tests__|tests?)/)'

all="$(git -c core.quotePath=false diff --name-only "$base...HEAD")"
changed="$(printf '%s\n' "$all" | grep -E "$UI_FILES" | grep -Ev "$TESTS" || true)"
[[ -n "$changed" ]] || { echo "No UI files changed."; exit 0; }

# The section's text, without HTML comments (the template's instructions).
section="$(printf '%s\n' "${PR_BODY:-}" | tr -d '\r' | awk '
  {
    out = ""
    while ($0 != "") {
      if (skip) { e = index($0, "-->"); if (!e) break; $0 = substr($0, e + 3); skip = 0 }
      else {
        b = index($0, "<!--")
        if (!b) { out = out $0; break }
        out = out substr($0, 1, b - 1); $0 = substr($0, b + 4); skip = 1
      }
    }
    if (out ~ /^##? /) { on = (tolower(out) ~ /^##? +screenshots/); next }
    if (on) print out
  }')"

has() { grep -Eiq -- "$1" <<< "$section"; }
if has '^[[:space:]]*N/A:[[:space:]]*[^[:space:]]'; then
  echo "Screenshots marked N/A."; exit 0
fi
if has '!\[[^]]*\]\([^)]+\)|<img |github\.com/user-attachments/' && has 'before' && has 'after'; then
  echo "Before/after screenshots found."; exit 0
fi

{
  echo "ERROR: this PR changes UI files but has no before/after screenshots:"
  printf '%s\n' "$changed" | head -n 10 | sed 's/^/  /'
  echo "Add both to the '## Screenshots' section of the PR description,"
  echo "or write 'N/A: <reason>' there if nothing visible changed."
} >&2
exit 1
