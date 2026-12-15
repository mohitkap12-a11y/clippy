#!/usr/bin/env bash
# Prints the CHANGELOG.md section for a version.
#   release-notes.sh 1.0.0          -> Markdown (GitHub release body)
#   release-notes.sh 1.0.0 --html   -> HTML (Sparkle update window)
# Handles the Markdown CHANGELOG.md uses: ### headings, "- " bullets,
# paragraphs, **bold** and `code`.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: release-notes.sh <version> [--html]}"
FORMAT="${2:-}"

SECTION=$(awk -v v="$VERSION" '
  /^## / { if (found) exit; found = ($2 == v); next }
  found { print }
' CHANGELOG.md | sed -e '/./,$!d')

[[ -n "$SECTION" ]] || SECTION="- Bug fixes and improvements."

if [[ "$FORMAT" != "--html" ]]; then
  printf '%s\n' "$SECTION"
  exit 0
fi

cat <<'HTML'
<style>
  body { font: 13px/1.45 -apple-system, BlinkMacSystemFont, sans-serif; margin: 0 4px; color: #1d1d1f; }
  h3 { font-size: 13px; margin: 14px 0 4px; }
  ul { margin: 4px 0; padding-left: 20px; }
  li { margin: 3px 0; }
  code { font: 12px ui-monospace, Menlo, monospace; }
  @media (prefers-color-scheme: dark) { body { color: #f2f2f7; } }
</style>
HTML
printf '%s\n' "$SECTION" | awk '
  function esc(s) { gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s }
  function inline(s) {
    s = esc(s)
    while (match(s, /\*\*[^*]+\*\*/)) s = substr(s, 1, RSTART-1) "<b>" substr(s, RSTART+2, RLENGTH-4) "</b>" substr(s, RSTART+RLENGTH)
    while (match(s, /`[^`]+`/)) s = substr(s, 1, RSTART-1) "<code>" substr(s, RSTART+1, RLENGTH-2) "</code>" substr(s, RSTART+RLENGTH)
    return s
  }
  function close_list() { if (inlist) { print "</ul>"; inlist = 0 } }
  /^### / { close_list(); print "<h3>" inline(substr($0, 5)) "</h3>"; next }
  /^- /   { if (!inlist) { print "<ul>"; inlist = 1 } print "<li>" inline(substr($0, 3)) "</li>"; next }
  /^[[:space:]]*$/ { close_list(); next }
  { close_list(); print "<p>" inline($0) "</p>" }
  END { close_list() }
'
