# Setup-Sunshine.ps1
# One-time setup. Safe to run again. Exit code 0 = success, 1 = failure.
#   - Stops Sunshine from starting at boot (startup type Manual)
#   - Optionally limits its firewall rules
#   - Creates the three desktop shortcuts
#
# Examples:
#   .\Setup-Sunshine.ps1
#   .\Setup-Sunshine.ps1 -LaptopIP 192.168.1.50
#   .\Setup-Sunshine.ps1 -LaptopIP 192.168.1.50 -PrivateOnly

param(
    # Only this IPv4 address may connect. Omit to leave the scope unchanged.
    [string]$LaptopIP,

    # Make the Sunshine rules apply only on networks Windows marks as Private.
    [switch]$PrivateOnly,

    # Where shortcuts go. You normally never set this: it is passed along when
    # the script elevates, so they land on YOUR desktop even if a different
    # administrator account approves the prompt.
    [string]$DesktopPath = [Environment]::GetFolderPath('Desktop')
)

$ErrorActionPreference = 'Stop'

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
function Write-Good([string]$Text) { Write-Host $Text -ForegroundColor Green }
function Write-Warn([string]$Text) { Write-Host $Text -ForegroundColor Yellow }
function Write-Bad ([string]$Text) { Write-Host $Text -ForegroundColor Red }

# Keep the window open so the output can be read, then exit.
function Exit-Script([int]$Code) {
    Write-Host ''
    try { $null = Read-Host 'Press Enter to close' } catch { }
    exit $Code
}

function Test-Admin {
    $me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Find the one service with "Sunshine" in its name or display name.
function Get-SunshineService {
    $found = @(Get-Service -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like '*Sunshine*' -or $_.DisplayName -like '*Sunshine*' })
    if ($found.Count -eq 0) {
        throw "No Windows service matching 'Sunshine' was found. Is Sunshine installed on this PC?"
    }
    if ($found.Count -gt 1) {
        $list = ($found | ForEach-Object { "  $($_.Name) ($($_.DisplayName))" }) -join "`n"
        throw "Expected one Sunshine service but found $($found.Count):`n$list"
    }
    return $found[0]
}

# Find rules with "Sunshine" in the display name, or whose program is sunshine.exe.
function Get-SunshineRule {
    # An application filter's InstanceID is the Name of the rule it belongs to.
    $byProgram = @(Get-NetFirewallApplicationFilter |
        Where-Object { $_.Program -match '(^|\\)sunshine\.exe$' } |
        ForEach-Object { $_.InstanceID })
    Get-NetFirewallRule |
        Where-Object { $_.DisplayName -like '*Sunshine*' -or $byProgram -contains $_.Name }
}

# Print each matched rule on its own line.
function Show-SunshineRule($Rules) {
    foreach ($r in $Rules) {
        $remote = (Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $r).RemoteAddress -join ', '
        Write-Host ("  - {0} [{1} {2}]  Enabled={3}  Profile={4}  RemoteAddress={5}" -f `
            $r.DisplayName, $r.Direction, $r.Action, $r.Enabled, $r.Profile, $remote)
        Write-Host "      id: $($r.Name)" -ForegroundColor DarkGray
    }
}

# Create (or replace) one shortcut that runs one of the scripts in this folder.
function New-SunshineShortcut([string]$Name, [string]$Script, [string]$Icon, [bool]$AsAdmin) {
    $lnkPath    = Join-Path $DesktopPath "$Name.lnk"
    $scriptPath = Join-Path $PSScriptRoot $Script
    if (-not (Test-Path -LiteralPath $scriptPath)) { throw "Missing script: $scriptPath" }

    $lnk = (New-Object -ComObject WScript.Shell).CreateShortcut($lnkPath)
    $lnk.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    $lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""
    $lnk.WorkingDirectory = $PSScriptRoot
    $lnk.IconLocation     = $Icon
    $lnk.Save()

    # "Run as administrator" is bit 0x20 of byte 0x15 in the .lnk file.
    if ($AsAdmin) {
        $bytes = [IO.File]::ReadAllBytes($lnkPath)
        $bytes[0x15] = $bytes[0x15] -bor 0x20
        [IO.File]::WriteAllBytes($lnkPath, $bytes)
    }
    Write-Good "Shortcut created: $lnkPath"
}

# ---------------------------------------------------------------------------
# Check -LaptopIP before doing anything else
# ---------------------------------------------------------------------------
$scopeToIP = $PSBoundParameters.ContainsKey('LaptopIP')
if ($scopeToIP) {
    # Comparing with the parsed form rejects ranges, shorthand ("5") and typos.
    $parsed = $null
    $valid  = [Net.IPAddress]::TryParse($LaptopIP, [ref]$parsed) -and
              $parsed.AddressFamily -eq 'InterNetwork' -and
              $parsed.ToString() -eq $LaptopIP -and
              $LaptopIP -notmatch '^(0|127|255)\.'
    if (-not $valid) {
        Write-Bad "'$LaptopIP' is not a usable IPv4 address. Example: -LaptopIP 192.168.1.50"
        Exit-Script 1
    }
    # Easy mistake: giving this PC's address instead of the laptop's.
    if (@(Get-NetIPAddress -ErrorAction SilentlyContinue | ForEach-Object { $_.IPAddress }) -contains $LaptopIP) {
        Write-Bad "$LaptopIP belongs to THIS PC. Give the address of the laptop you stream TO."
        Exit-Script 1
    }
}

# ---------------------------------------------------------------------------
# Relaunch as administrator if needed, passing the original arguments along
# ---------------------------------------------------------------------------
if (-not (Test-Admin)) {
    $argLine = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -DesktopPath `"$DesktopPath`""
    if ($scopeToIP)   { $argLine += " -LaptopIP $LaptopIP" }
    if ($PrivateOnly) { $argLine += ' -PrivateOnly' }

    Write-Warn 'Administrator rights are needed. Please accept the Windows prompt...'
    try {
        $p = Start-Process "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -PassThru `
            -ArgumentList $argLine
    } catch {
        Write-Bad "Could not get administrator rights: $($_.Exception.Message)"
        Exit-Script 1
    }
    $p.WaitForExit()
    exit $p.ExitCode
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
try {
    Write-Host '=== Sunshine setup ===' -ForegroundColor Cyan

    # 1. Find the service and rules before changing anything.
    $svc   = Get-SunshineService
    $rules = @(Get-SunshineRule)
    Write-Host "Service: $($svc.Name) ($($svc.DisplayName))"
    Write-Host "Matched firewall rules: $($rules.Count)"
    Show-SunshineRule $rules
    Write-Host ''

    # 2. Don't start at boot.
    Set-Service -Name $svc.Name -StartupType Manual
    Write-Good 'Startup type set to Manual (Sunshine will not start at boot).'

    # 3. Limit the firewall rules, only if asked. Only Allow rules are changed:
    #    scoping a Block rule to the laptop would block the laptop.
    if ($scopeToIP -or $PrivateOnly) {
        $allow = @($rules | Where-Object { "$($_.Action)" -eq 'Allow' })
        if ($allow.Count -eq 0) { throw 'No Sunshine Allow rules were found, so there is nothing to restrict.' }

        $change = @{}
        if ($scopeToIP)   { $change['RemoteAddress'] = $LaptopIP }
        if ($PrivateOnly) { $change['Profile'] = 'Private' }
        foreach ($r in $allow) { $r | Set-NetFirewallRule @change }

        Write-Good "Updated $($allow.Count) firewall rule(s). They are now:"
        Show-SunshineRule @(Get-SunshineRule)

        # Private-only rules do nothing while the network is marked Public.
        if ($PrivateOnly) {
            $private = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue |
                Where-Object { "$($_.NetworkCategory)" -eq 'Private' })
            if ($private.Count -eq 0) {
                Write-Warn 'WARNING: your current network is not marked Private, so Moonlight will NOT connect.'
                Write-Warn 'Fix: Settings > Network & internet > your network > Private network.'
            }
        }
    }

    # 4. Desktop shortcuts. Icons are built in to Windows (file,index).
    $dll = "$env:SystemRoot\System32\imageres.dll"
    New-SunshineShortcut 'Sunshine ON'     'Start-Sunshine.ps1'  "$dll,101" $true
    New-SunshineShortcut 'Sunshine OFF'    'Stop-Sunshine.ps1'   "$dll,100" $true
    New-SunshineShortcut 'Sunshine Status' 'Status-Sunshine.ps1' "$dll,76"  $false

    Write-Host "`n--- Summary ---" -ForegroundColor Cyan
    Write-Good 'Setup finished.'
    $svc.Refresh()
    if ("$($svc.Status)" -ne 'Stopped') {
        Write-Warn 'Sunshine is still running right now. Double-click "Sunshine OFF" to turn it off.'
    }
    Exit-Script 0
}
catch {
    Write-Host ''
    Write-Bad "ERROR: $($_.Exception.Message)"
    Write-Bad 'Setup did not finish. It is safe to run again once the problem is fixed.'
    Exit-Script 1
}
