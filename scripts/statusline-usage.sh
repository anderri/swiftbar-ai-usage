#!/bin/bash
# Record Claude Code plan limits and render the terminal status line.
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
jq=$(command -v jq) || { printf "%s\n" "Install jq to display Claude usage."; exit 1; }

CACHE="$HOME/.claude/usage-cache.json"
input="$(cat)"

if printf '%s\n' "$input" | "$jq" -e '.rate_limits | (.five_hour // .seven_day)' >/dev/null 2>&1; then
  tmp="$(mktemp "$CACHE.XXXXXX")" || exit 1
  printf '%s\n' "$input" | "$jq" --argjson now "$(date +%s)" \
    '{updated_at: $now, model: (.model.display_name // null), rate_limits: .rate_limits}' >"$tmp" \
    && mv "$tmp" "$CACHE" || rm -f "$tmp"
fi

printf '%s\n' "$input" | "$jq" -r '
  def pct(w): if w then "\(w.used_percentage | floor)%" else "–" end;
  [(.model.display_name // empty),
   (if .rate_limits then "5h \(pct(.rate_limits.five_hour)) · 7d \(pct(.rate_limits.seven_day))" else empty end)]
  | join("  ")' 2>/dev/null
