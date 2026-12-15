#!/usr/bin/env bash
# Prints the release notes for a version from CHANGELOG.md.
#   release-notes.sh 1.0.0          -> Markdown (GitHub release body)
#   release-notes.sh 1.0.0 --html   -> HTML for Sparkle's update window: the
#                                      version's notes as coloured groups, plus
#                                      up to 3 earlier versions, folded away
# Understands: ## <version> [date], ### Group, "- " bullets, paragraphs,
# **bold** and `code`.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:?usage: release-notes.sh <version> [--html]}"
FORMAT="${2:-}"

section() {
  awk -v v="$1" '
    /^## / { if (found) exit; ver = $2; gsub(/^[v\[]|\]$/, "", ver); found = (ver == v); next }
    found { print }
  ' CHANGELOG.md | sed -e '/./,$!d'
}

SECTION=$(section "$VERSION")
[[ -n "$SECTION" ]] || SECTION="- Bug fixes and improvements."

if [[ "$FORMAT" != "--html" ]]; then
  printf '%s\n' "$SECTION"
  exit 0
fi

# Versions listed below this one in CHANGELOG.md (newest first).
EARLIER=$(awk -v v="$VERSION" '
  /^## / { ver = $2; gsub(/^[v\[]|\]$/, "", ver); if (seen) print ver; if (ver == v) seen = 1 }
' CHANGELOG.md | head -3)

render() {
  awk '
    function esc(s) { gsub(/&/, "\\&amp;", s); gsub(/</, "\\&lt;", s); gsub(/>/, "\\&gt;", s); return s }
    function inline(s) {
      s = esc(s)
      while (match(s, /\*\*[^*]+\*\*/)) s = substr(s, 1, RSTART-1) "<b>" substr(s, RSTART+2, RLENGTH-4) "</b>" substr(s, RSTART+RLENGTH)
      while (match(s, /`[^`]+`/)) s = substr(s, 1, RSTART-1) "<code>" substr(s, RSTART+1, RLENGTH-2) "</code>" substr(s, RSTART+RLENGTH)
      return s
    }
    function kind(t,  l) {
      l = tolower(t)
      if (l ~ /^(new|added)/) return "new"
      if (l ~ /^(improved|improvements|changed)/) return "improved"
      if (l ~ /^(fixed|fixes|bug fixes)/) return "fixed"
      if (l ~ /^(privacy|security)/) return "privacy"
      if (l ~ /^(removed|deprecated)/) return "removed"
      return "other"
    }
    function close_list() { if (inlist) { print "</ul>"; inlist = 0 } }
    function close_group() { close_list(); if (ingroup) { print "</section>"; ingroup = 0 } }
    /^### / {
      close_group(); t = substr($0, 5)
      print "<section class=\"group " kind(t) "\"><span class=\"pill\">" inline(t) "</span>"
      ingroup = 1; next
    }
    /^[-*] / { if (!inlist) { print "<ul>"; inlist = 1 } print "<li>" inline(substr($0, 3)) "</li>"; next }
    /^[[:space:]]*$/ { close_list(); next }
    { close_list(); print "<p>" inline($0) "</p>" }
    END { close_group() }
  '
}

cat <<'HTML'
<style>
  :root { color-scheme: light dark; --fg: #1d1d1f; --muted: #6e6e73; --line: rgba(0,0,0,.08); --card: rgba(0,0,0,.03); }
  @media (prefers-color-scheme: dark) { :root { --fg: #f5f5f7; --muted: #a1a1a6; --line: rgba(255,255,255,.1); --card: rgba(255,255,255,.05); } }
  body { font: 13px/1.5 -apple-system, BlinkMacSystemFont, sans-serif; color: var(--fg); margin: 0; padding: 4px 6px 12px; }
  .hero { display: flex; align-items: baseline; gap: 8px; margin: 2px 0 12px; }
  .hero h2 { font-size: 17px; font-weight: 700; margin: 0; letter-spacing: -.01em; }
  .hero span { color: var(--muted); font-size: 12px; }
  p { margin: 6px 0; color: var(--muted); }
  .group { background: var(--card); border: 1px solid var(--line); border-radius: 10px; padding: 10px 12px 8px; margin: 0 0 10px; }
  .pill { display: inline-block; font-size: 11px; font-weight: 600; letter-spacing: .02em; padding: 2px 9px; border-radius: 99px; margin-bottom: 4px; }
  ul { list-style: none; margin: 4px 0 0; padding: 0; }
  li { position: relative; padding: 3px 0 3px 16px; }
  li::before { content: ""; position: absolute; left: 3px; top: 10px; width: 6px; height: 6px; border-radius: 50%; background: var(--dot); }
  b { font-weight: 600; }
  code { font: 12px ui-monospace, Menlo, monospace; background: var(--line); padding: 0 4px; border-radius: 4px; }
  .new      { --dot: #0a84ff; } .new .pill      { background: rgba(10,132,255,.14); color: #0a6fd6; }
  .improved { --dot: #bf5af2; } .improved .pill { background: rgba(191,90,242,.14); color: #9b40cc; }
  .fixed    { --dot: #30d158; } .fixed .pill    { background: rgba(48,209,88,.16);  color: #1f8f3d; }
  .privacy  { --dot: #40c8e0; } .privacy .pill  { background: rgba(64,200,224,.16); color: #1a8fa3; }
  .removed  { --dot: #ff9f0a; } .removed .pill  { background: rgba(255,159,10,.16); color: #b86e00; }
  .other    { --dot: #8e8e93; } .other .pill    { background: rgba(142,142,147,.16); color: var(--muted); }
  @media (prefers-color-scheme: dark) {
    .new .pill { color: #64b5ff; } .improved .pill { color: #da8fff; } .fixed .pill { color: #5ee07f; }
    .privacy .pill { color: #70d7ea; } .removed .pill { color: #ffb340; }
  }
  details { border-top: 1px solid var(--line); margin-top: 14px; padding-top: 10px; }
  summary { cursor: pointer; color: var(--muted); font-weight: 600; font-size: 12px; }
  details h3 { font-size: 13px; margin: 14px 0 8px; }
  details .group { padding: 8px 10px 6px; }
</style>
HTML
printf '<div class="hero"><h2>What&rsquo;s new in Clippy %s</h2></div>\n' "$VERSION"
printf '%s\n' "$SECTION" | render

if [[ -n "$EARLIER" ]]; then
  echo '<details><summary>Earlier updates</summary>'
  while IFS= read -r v; do
    body=$(section "$v")
    [[ -n "$body" ]] || continue
    printf '<h3>Version %s</h3>\n' "$v"
    printf '%s\n' "$body" | render
  done <<< "$EARLIER"
  echo '</details>'
fi
