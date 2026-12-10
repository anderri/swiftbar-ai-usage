#!/bin/bash
# <swiftbar.title>Claude Code Usage</swiftbar.title>
# <swiftbar.desc>Shows 5-hour and weekly Claude Code usage.</swiftbar.desc>
"$HOME/.claude/ljh-claude-usage.sh" | /usr/bin/sed '1s/^/Claude /'
