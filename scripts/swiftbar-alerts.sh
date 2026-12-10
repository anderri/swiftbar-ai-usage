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
    Cyan) printf '%s' '#8AF2FF';;
    Orange) printf '%s' '#FFD166';;
    Blue) printf '%s' '#A9CFFF';;
    Purple) printf '%s' '#E5CCFF';;
    Green) printf '%s' '#A3F7B5';;
    Pink) printf '%s' '#FFB8DF';;
    Yellow) printf '%s' '#FFF085';;
    White) printf '%s' '#FFFFFF';;
    *) return 2;;
  esac
}

valid_alert_colors() {
  local color seen=' '
  [ "$#" -gt 0 ] || return 2
  for color in "$@"; do
    alert_palette_color "$color" >/dev/null || return 2
    case "$seen" in *" $color "*) return 2;; esac
    seen="$seen$color "
  done
}

read_alert_colors() {
  local colors=()
  if { read -r -a colors < "$alert_dir/swiftbar-alert-colors"; } 2>/dev/null &&
     valid_alert_colors "${colors[@]}"; then
    printf '%s\n' "${colors[*]}"
  else
    printf '%s\n' 'Cyan Orange'
  fi
}

configure_alert_colors() {
  local action="$1" selection="$2" colors=()
  case "$action" in
    reset) rm -f "$alert_dir/swiftbar-alert-colors"; return $?;;
    prompt)
      read -r -a colors <<< "$(read_alert_colors)"
      selection="$(/usr/bin/osascript - "${colors[@]}" <<'APPLESCRIPT'
on run argv
  set palette to {"🔹  Cyan", "🟧  Orange", "🟦  Blue", "🟪  Purple", "🟩  Green", "🩷  Pink", "🟨  Yellow", "⬜  White"}
  set currentSelection to {}
  repeat with colorRow in palette
    if (last word of (contents of colorRow)) is in argv then set end of currentSelection to contents of colorRow
  end repeat
  set selectedRows to choose from list palette with title "SwiftBar Alert Palette" with prompt "Select one color for a steady alert. Select multiple colors with ⌘-click to cycle through them every 10 seconds." default items currentSelection OK button name "Save" with multiple selections allowed
  if selectedRows is false then return ""
  set savedColors to {}
  repeat with colorRow in selectedRows
    set end of savedColors to last word of (contents of colorRow)
  end repeat
  set text item delimiters to " "
  return savedColors as text
end run
APPLESCRIPT
      )" || return 1
      [ -n "$selection" ] || return 0
      ;;
    set) ;;
    *) return 2;;
  esac
  read -r -a colors <<< "$selection"
  valid_alert_colors "${colors[@]}" || return 2
  write_alert_preference swiftbar-alert-colors "${colors[*]}"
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
  local colors=()
  read -r -a colors <<< "$(read_alert_colors)"
  alert_palette_color "${colors[now / 10 % ${#colors[@]}]}"
}

show_alert_menu() {
  local window label threshold action colors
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
  colors="$(read_alert_colors)"
  printf '%s\n' "--Choose alert palette (${colors// /, })… | $command param3=colors param4=prompt terminal=false refresh=true"
  if [ -f "$alert_dir/swiftbar-alert-colors" ]; then
    printf '%s\n' "--Restore default alert colors | $command param3=colors param4=reset terminal=false refresh=true"
  fi
}
