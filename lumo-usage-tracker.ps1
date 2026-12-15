# lumo-usage-tracker.ps1
# Displays remaining Lumo AI quota via account.proton.me API and appends to quota-history.csv
# Token source: Lumo Code's own session (~/.lumo/credentials.json) — READ-ONLY.
# This script never refreshes and never writes credentials: rotation stays Lumo Code's job.

# --- Settings ---
$ApiUrl     = "https://account.proton.me/api/ai/v1/limits"
$CsvPath    = Join-Path $PSScriptRoot "quota-history.csv"
$CsvHeaders = "timestamp,lite_remaining,max_remaining,images_remaining,note"
$CredPath   = Join-Path $env:USERPROFILE ".lumo\credentials.json"

# Ensure CSV exists with headers
if (-not (Test-Path $CsvPath)) {
    Set-Content -Path $CsvPath -Value $CsvHeaders -Encoding UTF8
}

$timestamp = Get-Date -Format "yyyy-MM-ddTHH:mm:ss"
$lite = ""; $max = ""; $imgs = ""; $note = ""
$success = $false

try {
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

    $headers = @{
        "Authorization" = "Bearer $AccessToken"
        "x-pm-uid"      = $PmUid
    }
    $resp = Invoke-RestMethod -Uri $ApiUrl -Headers $headers -Method GET -ErrorAction Stop

    if ($null -eq $resp -or $null -eq $resp.limits -or $null -eq $resp.limits.lite) {
        # Dump whatever Proton actually returned so we can see the real shape
        $raw = $resp | ConvertTo-Json -Depth 8
        Set-Content -Path (Join-Path $PSScriptRoot "last-response.txt") -Value $raw -Encoding UTF8
        throw "Unexpected response format (raw saved to last-response.txt)"
    }

    $lite   = [string]$resp.limits.lite
    $max    = [string]$resp.limits.max
    $imgs   = [string]$resp.limits.images
    $success = $true
}
catch {
    $note = $_.Exception.Message.Replace("`r", " ").Replace("`n", " ")
}

# Append one row (never overwrite existing data)
$row = "$timestamp,$lite,$max,$imgs,$note"
Add-Content -Path $CsvPath -Value $row -Encoding UTF8

# --- Rainmeter feed: write vars file so the skin can display them ---
if ($success) {
    $skinsRoot = Join-Path $env:USERPROFILE "Documents\Rainmeter\Skins\LumoQuota"
    if (-not (Test-Path $skinsRoot)) { New-Item -ItemType Directory -Path $skinsRoot -Force | Out-Null }
    $updatedStamp = Get-Date -Format "yyyy-MM-dd HH:mm"
    $vars = "[Variables]`r`nLite=$lite`r`nMax=$max`r`nImages=$imgs`r`nUpdated=$updatedStamp`r`n"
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
}
else {
    Write-Host "Lumo quota check FAILED at $when"
    Write-Host ("  Reason        : {0}" -f $note)
    Write-Host ("  Error row appended to CSV" )
}
