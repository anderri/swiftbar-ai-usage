#!/bin/bash
# <swiftbar.title>GPT / Codex Usage</swiftbar.title>
# <swiftbar.desc>Shows 5-hour and weekly Codex usage.</swiftbar.desc>
/bin/bash "$HOME/.codex/codex-usage.sh" | /usr/bin/awk '{ print } NR == 1 { print "---" }'
