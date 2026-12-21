# lumo-usage-tracker.ps1
# Tracks daily Lumo AI quota via account.proton.me API and appends to quota-history.csv
# Also fetches monthly API credit balance from lumo.proton.me (payments API).
# Token source: Lumo Code's own session (~/.lumo/credentials.json) — READ-ONLY.
# This script never refreshes and never writes credentials: rotation stays Lumo Code's job.

# --- Settings ---
$ApiUrl     = "https://account.proton.me/api/ai/v1/limits"
$CreditUrl  = "https://lumo.proton.me/api/payments/v5/products/lumo-credit"
$CsvPath    = Join-Path $PSScriptRoot "quota-history.csv"
$CsvHeadersOld = "timestamp,lite_remaining,max_remaining,images_remaining,note"
$CsvHeaders = "timestamp,lite_remaining,max_remaining,images_remaining,credits_remaining,note"
$CredPath   = Join-Path $env:USERPROFILE ".lumo\credentials.json"
# Raw diagnostic dumps go to %TEMP%, not the repo folder (keeps account data out of git).
$DumpPath   = Join-Path $env:TEMP "lumo-last-response.txt"

# Ensure CSV exists with headers
if (-not (Test-Path $CsvPath)) {
    Set-Content -Path $CsvPath -Value $CsvHeaders -Encoding UTF8
}
# One-time upgrade: old 5-column file -> add empty credits column
elseif ((Get-Content -Path $CsvPath -TotalCount 1) -eq $CsvHeadersOld) {
    $lines = Get-Content -Path $CsvPath
    $newLines = @($CsvHeaders)
    foreach ($l in ($lines | Select-Object -Skip 1)) {
        if ([string]::IsNullOrWhiteSpace($l)) { continue }
        $p = $l -split ','
        if ($p.Count -ge 5) { $newLines += "$($p[0]),$($p[1]),$($p[2]),$($p[3]),,$($p[4])" }
        else { $newLines += $l }
    }
    Set-Content -Path $CsvPath -Value $newLines -Encoding UTF8
}

$timestamp = Get-Date -Format "yyyy-MM-ddTHH:mm:ss"
$lite = ""; $max = ""; $imgs = ""; $credits = ""; $note = ""
$success = $false

# --- Borrow token from Lumo Code (read-only) ---
if (-not (Test-Path $CredPath)) {
    throw "Lumo Code credentials not found at $CredPath - run 'lumo' once to log in"
}
$cred = Get-Content $CredPath -Raw | ConvertFrom-Json
$AccessToken = $cred.tokens.access_token
$PmUid       = $cred.tokens.uid

if ([string]::IsNullOrWhiteSpace($AccessToken) -or [string]::IsNullOrWhiteSpace($PmUid)) {
    throw "No access_token/uid inside Lumo Code credentials - re-auth Lumo Code"
}

# Shared auth headers for both endpoints
# (lumo.proton.me rejects requests without appversion/accept headers: 400)
$headers = @{
    "Authorization"  = "Bearer $AccessToken"
    "x-pm-uid"       = $PmUid
    "x-pm-appversion" = "web-lumo@2.1.2.1"
    "accept"         = "application/vnd.protonmail.v1+json"
}

try {
    $resp = Invoke-RestMethod -Uri $ApiUrl -Headers $headers -Method GET -ErrorAction Stop

    if ($null -eq $resp -or $null -eq $resp.limits -or $null -eq $resp.limits.lite) {
        # Dump whatever Proton actually returned so we can see the real shape
        $raw = $resp | ConvertTo-Json -Depth 8
        Set-Content -Path $DumpPath -Value $raw -Encoding UTF8
        throw "Unexpected response format (raw saved to $DumpPath)"
    }

    $lite   = [string]$resp.limits.lite
    $max    = [string]$resp.limits.max
    $imgs   = [string]$resp.limits.images
    $success = $true
}
catch {
    $note = $_.Exception.Message.Replace("`r", " ").Replace("`n", " ")
}

# --- Credit balance (separate endpoint; failure here should not kill the whole run) ---
try {
    $credResp = Invoke-RestMethod -Uri $CreditUrl -Headers $headers -Method GET -ErrorAction Stop
    if ($null -ne $credResp.Balance) {
        # Show like the Lumo app does: 14.9646811000 -> 14.96
        $credits = "{0:N2}" -f [double]$credResp.Balance
    }
}
catch {
    if ([string]::IsNullOrEmpty($note)) {
        $note = "Credits fetch failed: " + $_.Exception.Message.Replace("`r", " ").Replace("`n", " ")
    }
}

# CSV-escape the note: commas and quotes would otherwise break the row's column count.
$q = [char]34
$noteOut = $q + ($note -replace [regex]::Escape($q), ($q + $q)) + $q

# Append one row (never overwrite existing data)
$row = "$timestamp,$lite,$max,$imgs,$credits,$noteOut"
Add-Content -Path $CsvPath -Value $row -Encoding UTF8

# --- Rainmeter feed: write vars file so the skin can display them ---
if ($success) {
    $skinsRoot = Join-Path $env:USERPROFILE "Documents\Rainmeter\Skins\LumoQuota"
    if (-not (Test-Path $skinsRoot)) { New-Item -ItemType Directory -Path $skinsRoot -Force | Out-Null }
    $updatedStamp = Get-Date -Format "yyyy-MM-dd HH:mm"
    $vars = "[Variables]`r`nLite=$lite`r`nMax=$max`r`nImages=$imgs`r`nCredits=$credits`r`nUpdated=$updatedStamp`r`n"
    Set-Content -Path (Join-Path $skinsRoot "quota-vars.inc") -Value $vars -Encoding ASCII

    # Tell Rainmeter to re-read the skin now that fresh values are on disk
    $rmExe = "C:\Program Files\Rainmeter\Rainmeter.exe"
    if (Test-Path $rmExe) { Start-Process $rmExe -ArgumentList '!Refresh','LumoQuota' | Out-Null }
}

# Readout
$when = Get-Date -Format "yyyy-MM-dd HH:mm zzz"
if ($success) {
    Write-Host "Lumo quota at $when"
    Write-Host ("  Lite messages : {0}" -f $lite)
    Write-Host ("  Max messages  : {0}" -f $max)
    Write-Host ("  Images        : {0}" -f $imgs)
    Write-Host ("  API credits   : {0}" -f ($(if ($credits -ne "") { $credits } else { "n/a" })))
}
else {
    Write-Host "Lumo quota check FAILED at $when"
    Write-Host ("  Reason        : {0}" -f $note)
    Write-Host "  Error row appended to CSV"
}
