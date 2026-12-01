# Claude + HA

**Install-ClaudeHA.ps1 · v1.0.0 · by [mainmind.com](https://mainmind.com)**

[🇪🇸 Español](README.md) · 🇬🇧 English

Windows installer that connects **Claude Desktop** to the **Home Assistant** MCP server (*Model Context Protocol Server* integration) on your local network or over a VPN, without exposing Home Assistant to the internet. Supports several instances (e.g. two homes).

## How the bridge works

```
Claude Desktop ──stdio──> node + mcp-remote ──HTTP(S) + token──> Home Assistant /api/mcp
```

Home Assistant's docs describe connecting Claude through a custom connector with OAuth. That connector is opened from Anthropic's servers, so it cannot reach a private IP or a VPN. This script uses a local bridge (`mcp-remote`) running on your PC, authenticated with a **long-lived access token**.

## Requirements

- Windows 10/11 with PowerShell 5.1 or later
- Claude Desktop
- On each Home Assistant: the **Model Context Protocol Server** integration and a **long-lived access token** (Profile → Security → Long-lived access tokens)
- Node.js LTS (the script offers to install it with `winget` if missing)

## Usage

```powershell
cd C:\mainmind\ClaudeHA
powershell -ExecutionPolicy Bypass -File .\Install-ClaudeHA.ps1
```

| Parameter | Description |
|---|---|
| `-Lang es\|en` | Message language. If omitted, the Windows language is detected and offered. |
| `-WorkDir <path>` | Working directory. Default `C:\mainmind\ClaudeHA`. |
| `-Name <name> -Url <url>` | Configure only that instance (token is still asked, hidden). The entry is named `ha-<name>`. |
| `-Remove <name>` | Remove one or more instances from the configuration. |
| `-ClaudeConfigPath` | Exact `claude_desktop_config.json` path; when given, only that one is edited. |
| `-SkipChecks` | No requests to Home Assistant, no bridge test. |
| `-Force` | Rewrite entries and reinstall `mcp-remote` even if up to date. |

The token is **never** a parameter: it is always read with hidden input so it does not end up in your PowerShell history.

## What it does

1. **Working directory.**
2. **Node.js:** found or installed with `winget`.
3. **mcp-remote:** installed into `WorkDir\node` (no `npx`, no global install). Claude Desktop launches `node.exe` by absolute path: no PATH dependency, no download at startup.
4. **Claude Desktop config:** finds every known `claude_desktop_config.json` location and lists existing Home Assistant entries, flagging tokens without `Bearer `.
5. **Instances:** asks name, URL and token. Strips a pasted `Bearer ` prefix; Enter keeps current values.
6. **Checks — one request per step, no retries** (to avoid triggering Home Assistant's IP ban): `/manifest.json` (403 = your IP is banned), `/api/` with the token (401 = bad token), `/api/mcp` `initialize` (404 = integration missing), `tools/list` (informational). Entries with a bad token are not saved; existing ones can be removed.
7. **Writing:** asks you to quit Claude Desktop first (it may rewrite the file on exit), backs up, writes UTF-8 without BOM, keeps everything else and verifies the result.
8. **Bridge test:** runs `node` + `mcp-remote` exactly like Claude Desktop and sends `initialize` over stdio.
9. **Security warnings:** plain HTTP to non-local addresses, tools that operate sensitive items (alarm, garage, doors, locks), broad-scope tools that suggest an admin token.
10. **Claude Desktop status**, then a summary and next steps based on the actual state.

It is idempotent: each run re-validates existing instances and **repairs** malformed entries (token without `Bearer`, old `npx`/`cmd /c` entries).

## Security

- Claude only sees and controls **entities exposed to Assist**. Keep alarms, locks and gates out unless you really want Claude to operate them.
- Use a **dedicated non-admin user** for the token.
- Tokens are stored in **plain text** in `claude_desktop_config.json`.
- With `ip_ban_enabled`, a misconfigured client can lock you out of your own Home Assistant; set a sensible `login_attempts_threshold`.
- Avoid combining this MCP with external content (web pages, email) in the same conversation: a prompt injection could operate devices in your home.

## License

MIT, like the rest of the repository. [`mcp-remote`](https://github.com/geelen/mcp-remote) is downloaded from npm under its own license.
