#!/bin/bash
# Sourced by the usage renderers after setting alert_dir and alert_script.

valid_alert_threshold() {
  [[ "$1" =~ ^([1-9][0-9]?|100)$ ]]
}

read_alert_threshold() {
  local value color
  if read -r value color < "$alert_dir/swiftbar-alert-$1" && valid_alert_threshold "$value"; then
    printf '%s\n' "$value"
  fi
} 2>/dev/null

read_alert_color() {
  local window="$1" value color daily weekly
  if { read -r value color < "$alert_dir/swiftbar-alert-$window"; } 2>/dev/null &&
     alert_palette_color "$color" >/dev/null; then
    printf '%s\n' "$color"
    return
  fi

  # Older installations stored the palette separately from the thresholds.
  { read -r daily weekly _ < "$alert_dir/swiftbar-alert-colors"; } 2>/dev/null || true
  case "$window" in daily) color="$daily";; weekly) color="${weekly:-$daily}";; esac
  if alert_palette_color "$color" >/dev/null; then
    printf '%s\n' "$color"
  elif [ "$window" = weekly ]; then
    printf '%s\n' Orange
  else
    printf '%s\n' Cyan
  fi
}

prompt_usage_color_setting() {
  /usr/bin/osascript - "$1" "$2" "$3" "$4" "$5" <<'APPLESCRIPT'
on run argv
  set lowerBound to (item 4 of argv) as integer
  set upperBound to (item 5 of argv) as integer
  repeat
    set enteredValue to text returned of (display dialog ("Enter the starting percentage for " & item 1 of argv & " (" & lowerBound & "–" & upperBound & "%).") default answer (item 2 of argv) buttons {"Cancel", "Next"} default button "Next" cancel button "Cancel" with title "SwiftBar Usage Settings")
    try
      set threshold to enteredValue as integer
      if threshold ≥ lowerBound and threshold ≤ upperBound and (threshold as text) = enteredValue then exit repeat
    end try
    display dialog ("Enter a whole number from " & lowerBound & " to " & upperBound & ".") buttons {"OK"} default button "OK" with title "SwiftBar Usage Settings"
  end repeat
  set palette to {"🔹  Cyan", "🟧  Orange", "🟦  Blue", "🟪  Purple", "🟩  Green", "🩷  Pink", "🟨  Yellow", "⬜  White"}
  set currentSelection to {}
  repeat with colorRow in palette
    if (last word of (contents of colorRow)) is item 3 of argv then set currentSelection to {contents of colorRow}
  end repeat
  set chosen to choose from list palette with title "SwiftBar Usage Color" with prompt ("Choose the color for " & item 1 of argv & ".") default items currentSelection OK button name "Continue"
  if chosen is false then return ""
  return enteredValue & " " & (last word of (item 1 of chosen))
end run
APPLESCRIPT
}

configure_alert() {
  local window="$1" action="$2" selection="$3" label value color extra
  if [ "$window" = ranges ]; then
    configure_color_ranges "$action" "$selection"
    return $?
  fi
  case "$window" in daily) label='Daily (5-hour)';; weekly) label='Weekly';; *) return 2;; esac
  case "$action" in
    off) rm -f "$alert_dir/swiftbar-alert-$window"; return $?;;
    prompt)
      value="$(read_alert_threshold "$window")"
      color="$(read_alert_color "$window")"
      selection="$(prompt_usage_color_setting "$label alert" "${value:-80}" "$color" 1 100)" || return 0
      [ -n "$selection" ] || return 0
      ;;
    set) ;;
    *) return 2;;
  esac
  read -r value color extra <<< "$selection"
  [ -z "$extra" ] && valid_alert_threshold "$value" || return 2
  color="${color:-$(read_alert_color "$window")}"
  alert_palette_color "$color" >/dev/null || return 2
  write_alert_preference "swiftbar-alert-$window" "$value $color"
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

alert_reached() {
  local threshold
  threshold="$(read_alert_threshold "$1")"
  [ -n "$threshold" ] && [ "$3" -gt "$now" ] && [ "$2" -ge "$threshold" ]
}

usage_alert_active() {
  if alert_reached weekly "$3" "$4"; then
    alert_window=weekly
  elif alert_reached daily "$1" "$2"; then
    alert_window=daily
  else
    alert_window=
    return 1
  fi
}

usage_alert_color() {
  alert_palette_color "$(read_alert_color "$alert_window")"
}

show_alert_menu() {
  local window label threshold action color
  local command="bash=/bin/bash param1='$alert_script' param2=alert"
  printf '%s\n' 'Alerts'
  for window in daily weekly; do
    case "$window" in daily) label='Daily (5-hour)';; weekly) label='Weekly';; esac
    threshold="$(read_alert_threshold "$window")"
    if [ -n "$threshold" ]; then
      color="$(read_alert_color "$window")"
      action="Edit $label alert ($threshold%, $color)…"
    else
      action="Set $label alert…"
    fi
    printf '%s\n' "--$action | $command param3=$window param4=prompt terminal=false refresh=true"
    if [ -n "$threshold" ]; then
      printf '%s\n' "--Disable $label alert | $command param3=$window param4=off terminal=false refresh=true"
    fi
  done
  printf '%s\n' 'Color ranges'
  printf '%s\n' "--Configure three ranges… | $command param3=ranges param4=prompt terminal=false refresh=true"
  if [ -r "$alert_dir/swiftbar-color-ranges" ]; then
    local row
    while read -r threshold color; do
      printf '%s\n' "--From $threshold%: $color | color=$(alert_palette_color "$color")"
    done < "$alert_dir/swiftbar-color-ranges"
    printf '%s\n' "--Restore default display colors | $command param3=ranges param4=off terminal=false refresh=true"
  fi
}


configure_color_ranges() {
  local action="$1" values="$2" row index threshold color extra lower=0 upper
  local previous=-1 configured=''
  local starts=(0 75 90) colors=(Green Orange Pink) rows=()
  case "$action" in
    off) rm -f "$alert_dir/swiftbar-color-ranges"; return $?;;
    prompt)
      if [ -r "$alert_dir/swiftbar-color-ranges" ]; then
        index=0
        while read -r threshold color; do
          starts[index]="$threshold"
          colors[index]="$color"
          index=$((index + 1))
        done < "$alert_dir/swiftbar-color-ranges"
      fi
      for index in 0 1 2; do
        upper=$((98 + index))
        threshold="${starts[index]}"
        if [ "$threshold" -lt "$lower" ]; then threshold="$lower"; fi
        row="$(prompt_usage_color_setting "range $((index + 1)) of 3" "$threshold" "${colors[index]}" "$lower" "$upper")" || return 0
        [ -n "$row" ] || return 0
        rows+=("$row")
        read -r threshold color <<< "$row"
        lower=$((threshold + 1))
      done
      ;;
    set)
      while IFS= read -r row; do rows+=("$row"); done <<< "$values"
      ;;
    *) return 2;;
  esac
  [ "${#rows[@]}" -eq 3 ] || return 2
  for row in "${rows[@]}"; do
    read -r threshold color extra <<< "$row"
    [ -z "$extra" ] && { [ "$threshold" = 0 ] || valid_alert_threshold "$threshold"; } || return 2
    [ "$threshold" -gt "$previous" ] && alert_palette_color "$color" >/dev/null || return 2
    configured="${configured:+$configured$'\n'}$threshold $color"
    previous="$threshold"
  done
  write_alert_preference swiftbar-color-ranges "$configured"
}

usage_range_color() {
  local used="$1" threshold color selected=''
  [ -r "$alert_dir/swiftbar-color-ranges" ] || return 1
  while read -r threshold color; do
    if { [ "$threshold" = 0 ] || valid_alert_threshold "$threshold"; } &&
       [ "$used" -ge "$threshold" ] && alert_palette_color "$color" >/dev/null; then
      selected="$color"
    fi
  done < "$alert_dir/swiftbar-color-ranges"
  alert_palette_color "$selected"
}
