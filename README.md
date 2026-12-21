# LumoQuota — Project Gas Check

A Rainmeter skin that displays your remaining Proton Lumo AI quota (**Lite / Max / Images / API Credits**) on your desktop, with a daily scheduled fetch, a manual refresh button, and an append-only CSV history for burn-rate analysis.

**Unofficial.** Not affiliated with or endorsed by Proton. Built for personal, interactive use against your own account.

**License:** MIT (see [LICENSE](LICENSE)).

## How it works

```
Lumo Code's session (~/.lumo/credentials.json)
  -> token borrowed READ-ONLY by the tracker script
  -> GET https://account.proton.me/api/ai/v1/limits          (daily message/image quota)
  -> GET https://lumo.proton.me/api/payments/v5/products/lumo-credit   (monthly API credit balance)
  -> CSV row appended to quota-history.csv
  -> quota-vars.inc written to the Rainmeter skin folder
  -> skin auto-refreshes itself (Rainmeter !Refresh bang)
```

The script **never refreshes, rotates, or writes credentials**. Lumo Code owns token rotation; the tracker just borrows the current access token at each run. This avoids desyncing Lumo Code's session (Proton rotates refresh tokens on use — a naive refresh flow would steal the session out from under your CLI).

### Endpoints (undocumented, observed Dec 2026)

Daily quota (`account.proton.me/api/ai/v1/limits`):

```json
{ "limits": { "lite": 992, "max": 866, "images": 182 } }
```

API credit balance (`lumo.proton.me/api/payments/v5/products/lumo-credit`):

```json
{ "Balance": "14.9646811000", "AutoTopUp": { "Enabled": false, "Threshold": 20 }, "Code": 1000 }
```

Notes:
- Field names circulated elsewhere (e.g. `LiteMessagesRemaining`) do not match reality.
- The `lumo.proton.me` host **rejects requests missing the `x-pm-appversion` and `accept` headers** (HTTP 400), unlike `account.proton.me`, which accepts a bare bearer token.
- Observed values (Dec 2026) sometimes exceed the plan's advertised message caps — `limits.lite` / `limits.max` read as *remaining in a rolling pool*, not a fixed daily ceiling, so the bars' `*Cap` values are approximate and may need nudging.

## Prerequisites

- Windows with PowerShell 5+
- [Rainmeter](https://www.rainmeter.net/)
- [Lumo Code](https://proton.me/lumo) installed and logged in (`lumo` command works) — the tracker reads its session token from `%USERPROFILE%\.lumo\credentials.json`
- A paid Lumo plan (Visionary/Ultra tiers report the most interesting numbers)

## Install

1. Put `lumo-usage-tracker.ps1` and `run-hidden.vbs` somewhere permanent, e.g. `%USERPROFILE%\Documents\quota_tracker\`
2. Copy the `LumoQuota` folder (containing `lumo-quota.ini`) into your Rainmeter skins folder (`%USERPROFILE%\Documents\Rainmeter\Skins\`)
3. **Edit the marked lines** in `lumo-quota.ini`:
   - `ScriptPath` -> full path of `lumo-usage-tracker.ps1`
   - the `wscript.exe` action -> point at your `run-hidden.vbs`
   - `Background=` -> your own illustro `@Resources\Background.png`
4. Set the `*Cap` variables in `[Variables]` to your plan's allowances so the bars read correctly (defaults: `LiteCap=5000`, `MaxCap=2500`, `ImageCap=200`, `CreditCap=15` — adjust if yours differ)
5. Run the script once to generate the first vars file:
   ```powershell
   & "$env:USERPROFILE\Documents\quota_tracker\lumo-usage-tracker.ps1"
   ```
6. In Rainmeter: Manage → LumoQuota → Load
7. Register the daily task (5:05 AM, self-healing after missed runs):
   ```powershell
   $action   = New-ScheduledTaskAction -Execute "PowerShell.exe" -Argument '-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File "C:\Users\YOU\Documents\quota_tracker\lumo-usage-tracker.ps1"'
   $trigger  = New-ScheduledTaskTrigger -Daily -At 5:05AM
   $settings = New-ScheduledTaskSettingsSet -StartWhenAvailable
   Register-ScheduledTask -TaskName "LumoQuota Daily" -Action $action -Trigger $trigger -Settings $settings
   ```

## CSV history

Append-only; failures log as note rows, never overwrite history. Schema (v2):

```
timestamp,lite_remaining,max_remaining,images_remaining,credits_remaining,note
```

The script auto-migrates an old 5-column file to the 6-column schema on first run (historical rows get an empty `credits_remaining`).

## Design rules

- Tracker never refreshes or writes credentials; Lumo Code owns rotation.
- Append-only CSV; failures log as note rows, never overwrite history.
- One read-only GET per endpoint per run. Manual refresh by choice, not polling.
- A failed credits fetch never kills the quota fetch — each endpoint has its own try/catch and the quota row still lands.
- Skin shows last-known-good values plus an "Updated" timestamp, so a stale/expired token is visible, not silent.
- Manual refresh runs via `wscript.exe` + `run-hidden.vbs` (no console flash); the scheduled task uses plain `powershell.exe -WindowStyle Hidden`.

## Skin style

Matched to the default **illustro** suite — reuses illustro's own `Background.png` asset, Trebuchet MS typography, and layout grid, with Proton purple (`109,74,255`) accents on the changing values, usage bars, and the Refresh button.

Bars read **remaining** quota: full at the start, draining as you consume.

## Files

| File | Purpose |
|---|---|
| `lumo-usage-tracker.ps1` | The engine: token borrow, API fetch (limits + credits), CSV append, vars file write |
| `run-hidden.vbs` | Launches the tracker from the skin's Refresh click with a hidden console (no flash) |
| `LumoQuota/lumo-quota.ini` | The Rainmeter skin |
| `LICENSE` | MIT license text |
| `quota-history.csv` | Created on first run, in the script's folder — **not committed** (contains your personal usage data) |
| `LumoQuota/quota-vars.inc` | Generated by the script; do not edit — **not committed** (contains your personal usage data) |
