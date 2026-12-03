# Antigravity

In **Settings → Antigravity → Read usage from**, **Public resets only** is the default and does not read the user's account. Choose **CLI**, then click **Refresh** or the Antigravity ring to load personal quota once. Blinky never starts the CLI for a scheduled refresh. Sign in directly in Google's [official CLI](https://antigravity.google/docs/install) by running `agy` in your terminal. Blinky reads its output; it does not handle sign-in codes, stored credentials, browsers, or cookies. The old Desktop app choice resolves to Public resets only, rather than choosing a different account automatically.

## Public reset announcements

The Antigravity detail card shows the latest public reset announcement and an upcoming time or forecast window when [AllResets](https://allresets.com/zh-cn#tool-card-antigravity) reports one. Blinky reads the public [status API](https://allresets.com/api/docs), using only the Antigravity feed. A forecast window is not a confirmed time; a missing forecast is not a countdown. Blinky polls only while Antigravity is shown and enabled, and keeps the last successful snapshot if the feed is stale or unavailable.

This is read-only. No Google credentials, account information, or local usage data is sent to AllResets. The public feed does not change personal quota, use reset cards, or trigger Codex's predicted-reset notifications. The existing 5-hour and weekly countdowns still come from the Antigravity account.

## Personal quota

Google's [current FAQ](https://antigravity.google/docs/faq) permits running the unmodified CLI in supported headless mode. The [v1.1.11 release notes](https://antigravity.google/docs/changelog#v1111) explicitly document `agy -p "/usage" --output-format json` as read-only, without an agent turn or quota spend. Blinky requires at least that version; an unknown version is not run. Before starting print mode, Blinky checks only the documented [`disableSlashCommands` preference](https://antigravity.google/docs/cli/reference#configuration-keys-settingsjson) in the CLI settings file. If slash commands are disabled or the settings cannot be read, Blinky skips the refresh so that `/usage` is not sent as a prompt. Blinky does not alter the preference. It does not pass undocumented CLI flags or authentication environment overrides. If personal quota is unavailable, use **Settings → Models** in the official app or [`/usage` in the official CLI](https://antigravity.google/docs/cli/commands/usage).

The CLI response is the source of model groups, remaining fraction, 5-hour and weekly reset times. When the CLI uses the Unix epoch as a reset-time placeholder, Blinky shows the reported limit without a reset countdown. No data is fabricated, and the CLI does not report the plan name on this route. Old readings taken through other routes do not stand in for CLI data. Blinky does not read private desktop RPCs, process tokens, conversation databases, or third-party token-spend captures for this provider. There is no Antigravity support in Window Starter.

A refresh does not start `agy` while this Mac has no network route. If the official CLI requires sign-in, Blinky leaves that flow to Google; it does not replace the browser opener. Antigravity is not a Token Spend history source. Blinky does not read or display its private conversation files or legacy local captures, and it does not delete them.
