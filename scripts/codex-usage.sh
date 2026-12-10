#!/bin/bash
# SwiftBar section renderer and official Codex App Server quota reader.
umask 077
export PATH="$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
dir="${CODEX_HOME:-$HOME/.codex}"
cache="$dir/usage-cache.json"
prefs="$dir/usage-mode"
alerts="$dir/usage-alerts"
attempt="$dir/usage-refresh-at"
lock="$dir/usage-refresh.lock"
self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
alert_dir="$dir"
alert_script="$self"
alert_helper="$(dirname "$self")/swiftbar-alerts.sh"
if [ -r "$alert_helper" ]; then
  source "$alert_helper"
  if [ "${1:-}" = alert ]; then
    configure_alert "${2:-}" "${3:-}" "${4:-}"
    exit $?
  fi
fi
jq=$(command -v jq) || { printf "%s\n" "GPT ?" "Install jq to display Codex usage."; exit 1; }
now="$(date +%s)"
official=https://chatgpt.com/codex/settings/usage

write_file() {
  local tmp
  tmp="$(mktemp "$dir/.usage.XXXXXX")" || return 1
  if ! printf '%s\n' "$2" >"$tmp" || ! mv -f "$tmp" "$1"; then
    rm -f "$tmp"
    return 1
  fi
}

read_reply() {
  local line left
  while [ "$SECONDS" -lt "$deadline" ]; do
    left=$((deadline - SECONDS))
    IFS= read -r -t "$left" line <&4 || break
    if printf '%s\n' "$line" | "$jq" -e --argjson id "$1" 'type == "object" and .id == $id' >/dev/null 2>&1; then
      printf '%s\n' "$line"
      return 0
    fi
  done
  printf 'Codex App Server: no response to request %s.\n' "$1" >&2
  return 1
}

fetch_quota() (
  local_bin="${CODEX_USAGE_BIN:-}"
  if [ -z "$local_bin" ]; then
    local_bin="$(command -v codex)"
    if [ -z "$local_bin" ]; then
      for app in /Applications/{ChatGPT,Codex}.app; do
        candidate="$app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
        if [ -x "$candidate" ]; then local_bin="$candidate"; break; fi
      done
    fi
  fi
  if [ -z "$local_bin" ]; then printf 'Codex CLI not found.\n' >&2; exit 1; fi

  tmp="$(mktemp -d "${TMPDIR:-/tmp}/codex-quota.XXXXXX")" || exit 1
  pid=
  trap 'if [ -n "$pid" ]; then kill "$pid" 2>/dev/null || true; fi; rm -f "$tmp/in" "$tmp/out"; rmdir "$tmp"' EXIT
  mkfifo "$tmp/in" "$tmp/out" || exit 1
  exec 3<>"$tmp/in" 4<>"$tmp/out"
  "$local_bin" app-server --listen stdio:// <"$tmp/in" >"$tmp/out" 2>/dev/null 3>&- 4>&- &
  pid=$!
  deadline=$((SECONDS + 8))
  printf '%s\n' '{"id":1,"method":"initialize","params":{"clientInfo":{"name":"swiftbar_codex_quota","version":"1.0.0"}}}' >&3
  reply="$(read_reply 1)" || exit 1
  printf '%s\n' "$reply" | "$jq" -e 'if .error then error("initialize RPC \(.error.code): \(.error.message)") else has("result") end' >/dev/null || exit 1
  printf '%s\n' '{"method":"initialized"}' '{"id":2,"method":"account/rateLimits/read"}' >&3
  reply="$(read_reply 2)" || exit 1
  printf '%s\n' "$reply" | "$jq" -ce --argjson now "$(date +%s)" '
    if .error then error("quota RPC \(.error.code): \(.error.message)") else
      (.result.rateLimitsByLimitId.codex // .result.rateLimits // {}) as $r
      | [$r.primary, $r.secondary]
      | map(select(type=="object" and (.usedPercent|type)=="number" and (.resetsAt|type)=="number"))
      | def window($minutes):
          map(select(.windowDurationMins==$minutes))
          | first // null
          | if . == null then null else {used_percentage: .usedPercent, resets_at: .resetsAt} end;
        {updated_at:$now, five_hour:window(300), weekly:window(10080)}
      | if .five_hour == null and .weekly == null then error("Codex did not return 5-hour or weekly limits") else . end
    end'
)

refresh() (
  [ "${CODEX_USAGE_OFFLINE:-0}" != 1 ] || exit 1
  mkdir -p "$dir" || exit 1
  # A refresh killed before its EXIT trap (e.g. by SwiftBar) leaves the lock behind.
  # The quota call times out after 8 s, so a lock older than 2 minutes is stale.
  if [ -d "$lock" ] && [ -n "$(find "$lock" -maxdepth 0 -mmin +2 2>/dev/null)" ]; then
    rmdir "$lock" 2>/dev/null || true
  fi
  mkdir "$lock" 2>/dev/null || exit 1
  trap 'rmdir "$lock" 2>/dev/null || true' EXIT
  write_file "$attempt" "$now" || exit 1
  result="$(fetch_quota)" || exit 1
  write_file "$cache" "$result"
)

case "${1:-}" in
  mode)
    case "${2:-}" in full|short|icon) mkdir -p "$dir" && write_file "$prefs" "$2"; exit $?;; *) exit 2;; esac ;;
  refresh) refresh; exit $? ;;
  probe) fetch_quota; exit $? ;;
  '') ;;
  *) exit 2 ;;
esac

mode=full
if [ -r "$prefs" ]; then read -r mode <"$prefs"; fi
updated=0
if [ -r "$cache" ]; then
  updated="$("$jq" -r '.updated_at | if type=="number" then floor else 0 end' "$cache" 2>/dev/null)"
fi
case "$updated" in ''|*[!0-9]*) updated=0;; esac
last=0
if [ -r "$attempt" ]; then read -r last <"$attempt"; fi
case "$last" in ''|*[!0-9]*) last=0;; esac
if [ "${CODEX_USAGE_OFFLINE:-0}" != 1 ] && [ $((now-updated)) -ge 300 ] && [ $((now-last)) -ge 60 ]; then
  refresh </dev/null >/dev/null 2>&1 &
fi

five=0; week=0; five_display='?'; week_display='?'; five_reset=0; week_reset=0
window() {
  "$jq" -er --arg name "$1" '
    .[$name] | select(type=="object" and (.used_percentage|type)=="number" and (.resets_at|type)=="number")
    | [(.used_percentage|floor|[0,.]|max|[100,.]|min),(.resets_at|floor|select(.>=0))]|@tsv' "$cache" 2>/dev/null
}
if [ "$updated" -gt 0 ]; then
  if IFS=$'\t' read -r five five_reset < <(window five_hour); then
    if [ "$five_reset" -le "$now" ]; then five=0; fi
    five_display="$five%"
  else
    five=0; five_reset=0
  fi
  if IFS=$'\t' read -r week week_reset < <(window weekly); then
    if [ "$week_reset" -le "$now" ]; then week=0; fi
    week_display="$week%"
  else
    week=0; week_reset=0
  fi
fi
color() {
  if [ "$1" -ge 90 ]; then printf red
  elif [ "$1" -gt 75 ]; then printf orange
  fi
}
max="$five"
if [ "$week" -gt "$max" ]; then max="$week"; fi
case "$mode" in
  icon) title=GPT ;;
  short) title="GPT 5h $five_display" ;;
  *) title="GPT 5h $five_display · W $week_display" ;;
esac
if [ "$five_display" = '?' ] && [ "$week_display" = '?' ]; then title='GPT ?'; fi
tint="$(color "$max")"
if declare -F usage_range_color >/dev/null && { [ "$five_display" != '?' ] || [ "$week_display" != '?' ]; }; then
  range_tint="$(usage_range_color "$max")"
  if [ -n "$range_tint" ]; then tint="$range_tint"; fi
fi
if declare -F usage_alert_active >/dev/null && usage_alert_active "$five" "$five_reset" "$week" "$week_reset"; then
  title="⚠ $title"
  tint="$(usage_alert_color)"
fi
printf '%s' "$title"
if [ -n "$tint" ]; then printf ' | color=%s' "$tint"; fi
printf '\nGPT / Codex | color=gray\n'

show_window() {
  local name="$1" used="$2" reset="$3" display="$4" i bar='' left at tint
  tint="$(color "$used")"
  if [ "$display" = '?' ]; then printf '%s: ?\n' "$name"; return; fi
  for ((i=0; i<10; i++)); do
    if [ "$i" -lt $(((used+5)/10)) ]; then bar="${bar}█"; else bar="${bar}░"; fi
  done
  printf '%s %s %s' "$name" "$bar" "$display"
  if [ -n "$tint" ]; then printf ' | color=%s' "$tint"; fi
  printf '\n'
  if [ "$reset" -gt "$now" ]; then
    left=$((reset - now))
    at="$(date -r "$reset" +%H:%M)"
    printf '%s\n' "--Resets in $((left/3600))h $((left%3600/60))m ($at)"
  else
    printf '%s\n' '--Reset time passed'
  fi
}

if [ "$five_display" = '?' ] && [ "$week_display" = '?' ]; then
  printf '%s\n' 'No usage data. Sign in to the Codex CLI with ChatGPT and select Refresh.'
else
  show_window '5h' "$five" "$five_reset" "$five_display"
  show_window 'Weekly' "$week" "$week_reset" "$week_display"
  age=$((now-updated))
  if [ "$age" -lt 0 ]; then age=0; fi
  printf 'Updated %d min ago\n' "$((age/60))"
fi
printf 'Official Codex usage | href=%s\n' "$official"
printf 'Display\n'
printf '%s\n' "--5h and weekly | bash=/bin/bash param1='$self' param2=mode param3=full terminal=false refresh=true"
printf '%s\n' "--5h only | bash=/bin/bash param1='$self' param2=mode param3=short terminal=false refresh=true"
printf '%s\n' "--Hide numbers | bash=/bin/bash param1='$self' param2=mode param3=icon terminal=false refresh=true"
printf "Refresh | bash=/bin/bash param1='%s' param2=refresh terminal=false refresh=true\n" "$self"

if declare -F show_alert_menu >/dev/null; then show_alert_menu; fi

notify() {
  local name="$1" used="$2" reset="$3" level entry
  [ "$reset" -gt "$now" ] || return 0
  [ "${CODEX_USAGE_OFFLINE:-0}" != 1 ] || return 0
  for level in 75 90; do
    if { [ "$level" -eq 75 ] && [ "$used" -gt 75 ]; } ||
       { [ "$level" -eq 90 ] && [ "$used" -ge 90 ]; }; then
      entry="$name:$reset:$level"
      if ! grep -qxF "$entry" "$alerts" 2>/dev/null; then
        if /usr/bin/osascript - "$name" "$used" >/dev/null 2>&1 <<'APPLESCRIPT'
on run argv
  display notification ((item 1 of argv) & ": " & (item 2 of argv) & "% of limit used") with title "GPT / Codex" sound name "Glass"
end run
APPLESCRIPT
        then printf '%s\n' "$entry" >>"$alerts"; fi
      fi
    fi
  done
}
notify 5h "$five" "$five_reset"
notify weekly "$week" "$week_reset"
