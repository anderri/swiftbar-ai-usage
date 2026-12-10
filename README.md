# SwiftBar AI Usage

Two independent SwiftBar plugins that show how much of your **Codex** and **Claude Code** 5-hour and weekly limits you’ve used, along with the reset times, in the macOS menu bar. Install either plugin or both.

![Claude Code and Codex indicators in the macOS menu bar](docs/swiftbar-menu-bar.png)

| Claude Code usage | Codex usage |
| --- | --- |
| ![Claude Code 5-hour and weekly limits](docs/swiftbar-claude-menu.png) | ![Codex 5-hour and weekly limits and menu controls](docs/swiftbar-codex-menu.png) |

## What is SwiftBar?

SwiftBar is a macOS app that runs scripts and displays their output in the menu bar. It includes a plugin catalog you can browse from **SwiftBar → Get Plugins…**, and you can add your own scripts to its plugin folder. [SwiftBar project](https://github.com/swiftbar/SwiftBar#plugin-repository)

I decided to build my own plugins because I wanted to see my Codex and Claude Code usage limits and reset times at a glance, right from the menu bar.

## 1. Set up SwiftBar

Install [SwiftBar](https://github.com/swiftbar/SwiftBar/releases) and `jq`. If you use Homebrew:

```bash
brew install --cask swiftbar
brew install jq
```

Open SwiftBar and select a plugin folder. The examples use `~/SwiftBar`. If you chose a different folder, set `plugin_dir` to that path.

Download this project using **Code → Download ZIP**, extract it, and open Terminal in the extracted folder. Run:

```bash
plugin_dir="$HOME/SwiftBar"
mkdir -p "$plugin_dir"
```

## 2. Install the Codex plugin

1. Install the [Codex CLI](https://developers.openai.com/codex/cli), run `codex login`, and sign in with your ChatGPT account.
2. From the project folder, copy the files:

   ```bash
   mkdir -p "$HOME/.codex"
   install -m 755 scripts/codex-usage.sh "$HOME/.codex/codex-usage.sh"
   install -m 644 scripts/swiftbar-alerts.sh "$HOME/.codex/swiftbar-alerts.sh"
   install -m 755 plugins/gpt.10s.sh "$plugin_dir/gpt.10s.sh"
   ```

3. Fetch the first usage snapshot and check the output. SwiftBar will show the data on its next refresh.

   ```bash
   /bin/bash "$HOME/.codex/codex-usage.sh" refresh
   "$plugin_dir/gpt.10s.sh"
   ```

The script calls `account/rateLimits/read` on the [Codex App Server](https://developers.openai.com/codex/app-server/) using your local Codex session. SwiftBar refreshes the display every 10 seconds. The script waits until the cached data is at least five minutes old before trying to fetch new values automatically.

## 3. Install the Claude Code plugin

1. Install [Claude Code](https://code.claude.com/docs/en/setup) and sign in with a Claude subscription that provides 5-hour and 7-day limits to the status line.
2. From the project folder, copy the files:

   ```bash
   mkdir -p "$HOME/.claude"
   install -m 755 scripts/ljh-claude-usage.sh "$HOME/.claude/ljh-claude-usage.sh"
   install -m 644 scripts/swiftbar-alerts.sh "$HOME/.claude/swiftbar-alerts.sh"
   install -m 755 scripts/statusline-usage.sh "$HOME/.claude/swiftbar-statusline-usage.sh"
   install -m 755 plugins/claude.10s.sh "$plugin_dir/claude.10s.sh"
   ```

3. Open `~/.claude/settings.json` in an editor. If the file doesn’t exist yet, create it with the JSON below. If it already exists, add `statusLine` to the existing JSON object and preserve the other settings. If you already use a custom status line, save your current configuration first. Claude Code runs one status line command at a time.

   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "/bin/bash \"$HOME/.claude/swiftbar-statusline-usage.sh\""
     }
   }
   ```

4. Start a new Claude Code session and send a message. After the first response that includes plan limits, check the plugin output:

   ```bash
   "$plugin_dir/claude.10s.sh"
   ```

The [Claude Code status line](https://code.claude.com/docs/en/statusline) command saves the limits it receives to a local cache. SwiftBar reads the last saved values every 10 seconds. The **Refresh** menu item rereads the cache. A new response in Claude Code can update the values.

## Configure usage alerts

Open either plugin and choose **Alerts**. Select **Set Daily (5-hour) alert…** or **Set Weekly alert…**, enter a whole percentage from 1 to 100, and click **Next**. Choose one color for that alert and click **Save**. Use **Edit** to change its percentage or color, or **Disable** to turn it off.

When usage reaches the threshold, the menu bar indicator shows ⚠ in the selected color. If both alerts are active, the weekly alert color takes priority. The indicator returns to its usual appearance when neither alert is active.

If you already installed the plugins, repeat the file-copy step for each plugin you use to install the updated scripts and the alerts helper.

## Configure display color ranges

Choose **Color ranges → Configure three ranges…** and set the starting percentage and color for each range in ascending order. For example, 0% green, 60% blue, and 85% pink means the indicator is green below 60%, blue from 60% through 84%, and pink at 85% or higher. The display uses the higher of the current 5-hour and weekly usage percentages. Below the first configured range, it uses the default display color.

An active alert overrides the display range with the alert’s own color. Use **Restore default display colors** to remove custom ranges while keeping your alerts.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| The plugin doesn’t appear | Confirm which folder SwiftBar is using and check that the executable `*.10s.sh` files are in that folder. |
| Codex shows `GPT ?` | Check `command -v jq`, `command -v codex`, and your Codex login. Run `bash ~/.codex/codex-usage.sh probe` to see the result or error. |
| Claude shows `Claude ?` | Check your JSON, restart Claude Code, and send a message. Verify that `~/.claude/usage-cache.json` exists. The available limits depend on the account and the session response. |
| Claude shows old values | Send a message in an active Claude Code session so the status line can receive fresh data. |

To remove a plugin, take its `*.10s.sh` file out of the SwiftBar plugin folder. To also stop collecting Claude usage data, remove the added `statusLine` setting or restore your previous configuration.
