# Start-Sunshine.ps1
# Turns Sunshine ON: enables its firewall rules, then starts its service.
# Safe to run twice. Exit code 0 = success, 1 = failure.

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

# ---------------------------------------------------------------------------
# Relaunch as administrator if needed (this script has no arguments to pass on)
# ---------------------------------------------------------------------------
if (-not (Test-Admin)) {
    Write-Warn 'Administrator rights are needed. Please accept the Windows prompt...'
    try {
        $p = Start-Process "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Verb RunAs -PassThru `
            -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`""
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
    Write-Host '=== Turning Sunshine ON ===' -ForegroundColor Cyan

    # 1. Find the service and rules before changing anything.
    $svc   = Get-SunshineService
    $rules = @(Get-SunshineRule)
    Write-Host "Service: $($svc.Name) ($($svc.DisplayName))"
    Write-Host "Matched firewall rules: $($rules.Count)"
    Show-SunshineRule $rules

    # 2. Enable the Allow rules. Block rules are left alone: a Block rule beats
    #    an Allow rule, so enabling one would stop streaming.
    $allow = @($rules | Where-Object { "$($_.Action)" -eq 'Allow' })
    foreach ($r in $allow) {
        if ("$($r.Enabled)" -ne 'True') { $r | Enable-NetFirewallRule }
    }

    # 3. Start the service and wait up to 15 seconds for it to be Running.
    $timeout = [TimeSpan]::FromSeconds(15)
    if ("$($svc.Status)" -eq 'StopPending') { $svc.WaitForStatus('Stopped', $timeout) }
    $svc.Refresh()
    if ("$($svc.Status)" -eq 'Stopped') { $svc.Start() }
    $svc.WaitForStatus('Running', $timeout)

    # 4. Read everything back so the summary shows what is really true now.
    $svc.Refresh()
    $rules    = @(Get-SunshineRule)
    $allow    = @($rules | Where-Object { "$($_.Action)" -eq 'Allow' })
    $enabled  = @($allow | Where-Object { "$($_.Enabled)" -eq 'True' })
    $blocking = @($rules | Where-Object { "$($_.Action)" -eq 'Block' -and "$($_.Enabled)" -eq 'True' })

    Write-Host "`n--- Summary ---" -ForegroundColor Cyan
    Write-Good "Service $($svc.Name): $($svc.Status)"
    if ($allow.Count -eq 0) {
        Write-Warn 'No Sunshine Allow rules exist, so Moonlight probably cannot connect.'
    } elseif ($enabled.Count -eq $allow.Count) {
        Write-Good "Firewall: $($enabled.Count) of $($allow.Count) Allow rules enabled"
    } else {
        throw "Only $($enabled.Count) of $($allow.Count) Sunshine Allow rules are enabled."
    }
    if ($blocking.Count -gt 0) {
        Write-Warn "$($blocking.Count) enabled Block rule(s) also matched and may stop Moonlight connecting:"
        Show-SunshineRule $blocking
    }
    Write-Good 'Sunshine is ON.'
    Exit-Script 0
}
catch {
    Write-Host ''
    Write-Bad "ERROR: $($_.Exception.Message)"
    Write-Warn 'Sunshine may be partly on. Run Sunshine OFF to make sure it is closed.'
    Exit-Script 1
}
