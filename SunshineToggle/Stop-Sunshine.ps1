# Stop-Sunshine.ps1
# Turns Sunshine OFF: stops its service, ends leftover processes, and disables
# its firewall rules. Safe to run twice. Exit code 0 = success, 1 = failure.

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

# Sunshine's own processes: the host, its service wrapper, and any tray helper.
function Get-SunshineProcess {
    Get-Process -Name 'sunshine', 'sunshinesvc', 'sunshine*tray*' -ErrorAction SilentlyContinue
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
    Write-Host '=== Turning Sunshine OFF ===' -ForegroundColor Cyan

    # 1. Find the service and rules before changing anything.
    $svc   = Get-SunshineService
    $rules = @(Get-SunshineRule)
    Write-Host "Service: $($svc.Name) ($($svc.DisplayName))"
    Write-Host "Matched firewall rules: $($rules.Count)"
    Show-SunshineRule $rules

    # Steps 2-4 each catch their own errors, so a stuck service can never
    # prevent the firewall rules from being closed.

    # 2. Stop the service and wait up to 15 seconds.
    try {
        $timeout = [TimeSpan]::FromSeconds(15)
        if ("$($svc.Status)" -eq 'StartPending') { $svc.WaitForStatus('Running', $timeout) }
        $svc.Refresh()
        if (@('Stopped', 'StopPending') -notcontains "$($svc.Status)") { $svc.Stop() }
        $svc.WaitForStatus('Stopped', $timeout)
    } catch {
        Write-Warn "The service did not stop cleanly: $($_.Exception.Message)"
    }

    # 3. End any Sunshine process that is still running.
    try {
        $left = @(Get-SunshineProcess)
        foreach ($proc in $left) {
            Write-Warn "Ending leftover process: $($proc.ProcessName) (PID $($proc.Id))"
            # It may exit by itself in the meantime; step 5 checks the result.
            try { $proc | Stop-Process -Force } catch { Write-Warn "  $($_.Exception.Message)" }
        }
        if ($left.Count -gt 0) { Start-Sleep -Seconds 2 }
    } catch {
        Write-Warn "Problem ending processes: $($_.Exception.Message)"
    }

    # 4. Disable the Allow rules. Block rules are left alone: they only ever
    #    keep traffic out, so disabling one could make the PC less protected.
    foreach ($r in @($rules | Where-Object { "$($_.Action)" -eq 'Allow' })) {
        try {
            if ("$($r.Enabled)" -eq 'True') { $r | Disable-NetFirewallRule }
        } catch {
            Write-Warn "Could not disable rule '$($r.DisplayName)': $($_.Exception.Message)"
        }
    }

    # 5. Read everything back so the summary shows what is really true now.
    $svc.Refresh()
    $left    = @(Get-SunshineProcess)
    $allow   = @(Get-SunshineRule | Where-Object { "$($_.Action)" -eq 'Allow' })
    $enabled = @($allow | Where-Object { "$($_.Enabled)" -eq 'True' })
    $ok = $true

    Write-Host "`n--- Summary ---" -ForegroundColor Cyan
    if ("$($svc.Status)" -eq 'Stopped') { Write-Good "Service $($svc.Name): Stopped" }
    else { Write-Bad "Service $($svc.Name): $($svc.Status)"; $ok = $false }

    if ($left.Count -eq 0) { Write-Good 'Processes: none running' }
    else { Write-Bad "Processes still running: $(($left | ForEach-Object { $_.ProcessName }) -join ', ')"; $ok = $false }

    if ($allow.Count -eq 0) { Write-Warn 'Firewall: no Sunshine Allow rules exist' }
    elseif ($enabled.Count -eq 0) { Write-Good "Firewall: all $($allow.Count) Allow rules disabled" }
    else { Write-Bad "Firewall: $($enabled.Count) of $($allow.Count) Allow rules STILL ENABLED"; $ok = $false }

    if ($ok) { Write-Good 'Sunshine is OFF.'; Exit-Script 0 }
    Write-Bad 'Sunshine is NOT fully off. See the red lines above.'
    Exit-Script 1
}
catch {
    Write-Host ''
    Write-Bad "ERROR: $($_.Exception.Message)"
    Write-Bad 'Could not confirm that Sunshine is off.'
    Exit-Script 1
}
