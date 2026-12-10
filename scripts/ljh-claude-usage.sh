#!/bin/bash
# Render Claude Code plan limits in SwiftBar.
umask 077
export PATH="/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin:${PATH:-}"
alert_dir="$HOME/.claude"
alert_script="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
alert_helper="$(dirname "$alert_script")/swiftbar-alerts.sh"
if [ -r "$alert_helper" ]; then
  source "$alert_helper"
  if [ "${1:-}" = alert ]; then
    configure_alert "${2:-}" "${3:-}" "${4:-}"
    exit $?
  fi
fi
jq=$(command -v jq) || { printf "%s\n" "Install jq to display Claude usage."; exit 1; }

CACHE="$HOME/.claude/usage-cache.json"
STATE="$HOME/.claude/ljh-usage-alerts.state"
MODE_FILE="$HOME/.claude/ljh-usage-menubar.mode"
WARN=75
CRIT=90

if [ "$1" = "mode" ]; then
  echo "$2" >"$MODE_FILE"
  exit 0
fi
MODE="$(cat "$MODE_FILE" 2>/dev/null)"; MODE="${MODE:-full}"

if ! "$jq" -e '(.updated_at | type == "number") and (.rate_limits | type == "object")' "$CACHE" >/dev/null 2>&1; then
  echo "?"
  echo "---"
  echo "Claude usage | size=12 color=gray"
  echo "No usage data yet | color=gray"
  echo "Open Claude Code to update usage | size=12"
  if declare -F show_alert_menu >/dev/null; then show_alert_menu; fi
  exit 0
fi

now=$(date +%s)
read -r updated p5 r5 p7 r7 < <("$jq" -r '[
  .updated_at,
  (.rate_limits.five_hour.used_percentage // -1),
  (.rate_limits.five_hour.resets_at // 0),
  (.rate_limits.seven_day.used_percentage // -1),
  (.rate_limits.seven_day.resets_at // 0)] | @tsv' "$CACHE")

# A window whose reset time has passed is back to 0%.
[ "${r5%.*}" -gt 0 ] && [ "${r5%.*}" -le "$now" ] && p5=0
[ "${r7%.*}" -gt 0 ] && [ "${r7%.*}" -le "$now" ] && p7=0

int() { printf "%.0f" "$1"; }
color() { local p; p=$(int "$1"); if [ "$p" -ge $CRIT ]; then echo red; elif [ "$p" -ge $WARN ]; then echo orange; else echo green; fi; }
until_str() {
  local s=$(( ${1%.*} - now ))
  [ "$s" -le 0 ] && { echo "now"; return; }
  local d=$((s/86400)) h=$((s%86400/3600)) m=$((s%3600/60))
  if [ $d -gt 0 ]; then echo "${d}d ${h}h"; elif [ $h -gt 0 ]; then echo "${h}h ${m}m"; else echo "${m}m"; fi
}
bar() { local p n i out=""; p=$(int "$1"); n=$((p/10)); for i in 1 2 3 4 5 6 7 8 9 10; do [ $i -le $n ] && out+="█" || out+="░"; done; echo "$out"; }

# Notify once per window per threshold.
alert() { # name pct resets_at
  local name=$1 p r key level msg
  p=$(int "$2"); r=${3%.*}
  [ "$p" -lt $WARN ] && return
  level=warn; [ "$p" -ge $CRIT ] && level=crit
  key="$name:$r:$level"
  grep -qx "$key" "$STATE" 2>/dev/null && return
  echo "$key" >>"$STATE"
  msg="$name limit at ${p}% — resets in $(until_str "$r")"
  /usr/bin/osascript -e "display notification \"$msg\" with title \"Claude usage\" sound name \"Glass\"" >/dev/null 2>&1
}

headline=$p5; [ "$(int "$p5")" -lt 0 ] && headline=$p7
top=$(int "$headline"); [ "$(int "$p7")" -gt "$top" ] && top=$(int "$p7")
pct_or_dash() { [ "$(int "$1")" -ge 0 ] && echo "$(int "$1")%" || echo "–"; }
case "$MODE" in
  icon)  title="" ;;
  short) title="5h $(pct_or_dash "$p5")" ;;
  *)     title="5h $(pct_or_dash "$p5") · W $(pct_or_dash "$p7")" ;;
esac
# Normal menu bar text color until a limit nears; then orange/red.
if declare -F usage_alert_active >/dev/null && usage_alert_active "${p5%.*}" "${r5%.*}" "${p7%.*}" "${r7%.*}"; then
  echo "${title:+$title }⚠ | color=$(usage_alert_color)"
elif declare -F usage_range_color >/dev/null && range_tint="$(usage_range_color "$top")"; then
  echo "$title | color=$range_tint"
elif [ "$top" -ge $WARN ]; then
  echo "$title | color=$(color "$top")"
else
  echo "$title"
fi
echo "---"
echo "Claude usage | size=12 color=gray"

if [ "$(int "$p5")" -ge 0 ]; then
  alert "5-hour" "$p5" "$r5"
  echo "5-hour  $(bar "$p5")  $(int "$p5")% | font=Menlo color=$(color "$p5")"
  echo "--Resets in $(until_str "$r5") ($(date -r "${r5%.*}" '+%H:%M'))"
fi
if [ "$(int "$p7")" -ge 0 ]; then
  alert "Weekly" "$p7" "$r7"
  echo "Weekly  $(bar "$p7")  $(int "$p7")% | font=Menlo color=$(color "$p7")"
  echo "--Resets in $(until_str "$r7") ($(date -r "${r7%.*}" '+%a %d/%m %H:%M'))"
fi

echo "---"
age=$(( (now - ${updated%.*}) / 60 ))
if [ $age -lt 1 ]; then echo "Updated just now | size=12 color=gray"
else echo "Updated ${age} min ago | size=12 color=gray"; fi
[ $age -gt 60 ] && echo "Only updates while Claude Code is in use | size=11 color=gray"
echo "Open usage page | href=https://claude.ai/settings/usage"
echo "Refresh | refresh=true"
echo "---"
echo "Claude usage in menu bar"
for m in "full:5h and weekly (5h 22% · W 3%)" "short:5h only (5h 22%)" "icon:Hide numbers"; do
  key=${m%%:*}; label=${m#*:}
  if [ "$key" = "$MODE" ]; then echo "--$label | checked=true"
  else echo "--$label | bash='$0' param1=mode param2=$key terminal=false refresh=true"; fi
done

if declare -F show_alert_menu >/dev/null; then show_alert_menu; fi
