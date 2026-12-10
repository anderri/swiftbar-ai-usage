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
  local window="$1" action="$2" value="$3" label current
  if [ "$window" = colors ]; then
    configure_alert_colors "$action" "$value"
    return $?
  fi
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
  write_alert_preference "swiftbar-alert-$window" "$value"
}

write_alert_preference() {
  local name="$1" value="$2" tmp
  mkdir -p "$alert_dir" || return 1
  tmp="$(mktemp "$alert_dir/.swiftbar-alert.XXXXXX")" || return 1
  if ! printf '%s\n' "$value" > "$tmp" || ! mv -f "$tmp" "$alert_dir/$name"; then
    rm -f "$tmp"
    return 1
  fi
}

alert_palette_color() {
  case "$1" in
    Cyan) printf '%s' '#006B78,#67E8F9';;
    Orange) printf '%s' '#9A4200,#FDBA74';;
    Blue) printf '%s' '#1747A6,#93C5FD';;
    Purple) printf '%s' '#6B21A8,#D8B4FE';;
    Green) printf '%s' '#166534,#86EFAC';;
    Pink) printf '%s' '#9D174D,#F9A8D4';;
    *) return 2;;
  esac
}

read_alert_colors() {
  local first second extra
  if { read -r first second extra < "$alert_dir/swiftbar-alert-colors"; } 2>/dev/null &&
     [ -z "$extra" ] && [ "$first" != "$second" ] &&
     alert_palette_color "$first" >/dev/null && alert_palette_color "$second" >/dev/null; then
    printf '%s %s\n' "$first" "$second"
  else
    printf '%s\n' 'Cyan Orange'
  fi
}

configure_alert_colors() {
  local action="$1" pair="$2" first second extra
  case "$action" in
    reset) rm -f "$alert_dir/swiftbar-alert-colors"; return $?;;
    prompt)
      read -r first second <<< "$(read_alert_colors)"
      pair="$(/usr/bin/osascript - "$first" "$second" <<'APPLESCRIPT'
on run argv
  set palette to {"Cyan", "Orange", "Blue", "Purple", "Green", "Pink"}
  set firstChoice to choose from list palette with title "SwiftBar Alert Colors" with prompt "Choose the first alert color." default items {item 1 of argv}
  if firstChoice is false then return ""
  set firstColor to item 1 of firstChoice
  set remainingColors to {}
  repeat with colorName in palette
    if (contents of colorName) is not firstColor then set end of remainingColors to contents of colorName
  end repeat
  set secondDefault to item 2 of argv
  if secondDefault is firstColor then set secondDefault to item 1 of remainingColors
  set secondChoice to choose from list remainingColors with title "SwiftBar Alert Colors" with prompt "Choose the second alert color." default items {secondDefault}
  if secondChoice is false then return ""
  return firstColor & " " & item 1 of secondChoice
end run
APPLESCRIPT
      )" || return 1
      [ -n "$pair" ] || return 0
      ;;
    set) ;;
    *) return 2;;
  esac
  read -r first second extra <<< "$pair"
  [ -z "$extra" ] && [ "$first" != "$second" ] &&
    alert_palette_color "$first" >/dev/null && alert_palette_color "$second" >/dev/null || return 2
  write_alert_preference swiftbar-alert-colors "$first $second"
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
  local first second
  read -r first second <<< "$(read_alert_colors)"
  if [ $((now / 10 % 2)) -eq 0 ]; then
    alert_palette_color "$first"
  else
    alert_palette_color "$second"
  fi
}

show_alert_menu() {
  local window label threshold action first second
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
  read -r first second <<< "$(read_alert_colors)"
  printf '%s\n' "--Choose alert colors ($first / $second)… | $command param3=colors param4=prompt terminal=false refresh=true"
  if [ -f "$alert_dir/swiftbar-alert-colors" ]; then
    printf '%s\n' "--Restore default alert colors | $command param3=colors param4=reset terminal=false refresh=true"
  fi
}
