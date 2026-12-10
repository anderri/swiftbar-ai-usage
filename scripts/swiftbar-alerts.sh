#!/bin/bash
# Sourced by the usage renderers after setting alert_dir and alert_script.

valid_alert_threshold() {
  [[ "$1" =~ ^([1-9][0-9]?|100)$ ]]
}

read_alert_threshold() {
  local value
  if read -r value < "$alert_dir/swiftbar-alert-$1" && valid_alert_threshold "$value"; then
    printf '%s\n' "$value"
  fi
} 2>/dev/null

configure_alert() {
  local window="$1" action="$2" value="$3" label current tmp
  case "$window" in daily) label='Daily (5-hour)';; weekly) label='Weekly';; *) return 2;; esac
  case "$action" in
    off) rm -f "$alert_dir/swiftbar-alert-$window"; return $?;;
    prompt)
      current="$(read_alert_threshold "$window")"
      value="$(/usr/bin/osascript - "$label" "${current:-80}" <<'APPLESCRIPT'
on run argv
  repeat
    set answer to text returned of (display dialog ("Enter the " & item 1 of argv & " alert threshold (1–100%).") default answer (item 2 of argv) buttons {"Cancel", "Save"} default button "Save" cancel button "Cancel" with title "SwiftBar Usage Alert")
    try
      set threshold to answer as integer
      if threshold ≥ 1 and threshold ≤ 100 and (threshold as text) = answer then return answer
    end try
    display dialog "Enter a whole number from 1 to 100." buttons {"OK"} default button "OK" with title "SwiftBar Usage Alert"
  end repeat
end run
APPLESCRIPT
      )" || return 0
      ;;
    set) ;;
    *) return 2;;
  esac
  valid_alert_threshold "$value" || return 2
  mkdir -p "$alert_dir" || return 1
  tmp="$(mktemp "$alert_dir/.swiftbar-alert.XXXXXX")" || return 1
  if ! printf '%s\n' "$value" > "$tmp" || ! mv -f "$tmp" "$alert_dir/swiftbar-alert-$window"; then
    rm -f "$tmp"
    return 1
  fi
}

alert_reached() {
  local threshold
  threshold="$(read_alert_threshold "$1")"
  [ -n "$threshold" ] && [ "$3" -gt "$now" ] && [ "$2" -ge "$threshold" ]
}

usage_alert_active() {
  alert_reached daily "$1" "$2" || alert_reached weekly "$3" "$4"
}

usage_alert_color() {
  # Each 10-second redraw alternates the menu bar indicator between two colors.
  if [ $((now / 10 % 2)) -eq 0 ]; then printf '%s' '#006B78,#67E8F9'; else printf orange; fi
}

show_alert_menu() {
  local window label threshold action
  local command="bash=/bin/bash param1='$alert_script' param2=alert"
  printf '%s\n' 'Alerts'
  for window in daily weekly; do
    case "$window" in daily) label='Daily (5-hour)';; weekly) label='Weekly';; esac
    threshold="$(read_alert_threshold "$window")"
    if [ -n "$threshold" ]; then
      action="Edit $label alert ($threshold%)…"
    else
      action="Set $label alert…"
    fi
    printf '%s\n' "--$action | $command param3=$window param4=prompt terminal=false refresh=true"
    if [ -n "$threshold" ]; then
      printf '%s\n' "--Disable $label alert | $command param3=$window param4=off terminal=false refresh=true"
    fi
  done
}
