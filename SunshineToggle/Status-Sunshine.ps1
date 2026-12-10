# Status-Sunshine.ps1
# Shows the state of Sunshine's service, firewall rules and network ports.
# READ-ONLY: changes nothing and does not need administrator rights.
# Exit code 0 = status was read, 1 = it could not be read.

$ErrorActionPreference = 'Stop'

# Sunshine's default ports
$TcpPorts = 47984, 47989, 47990, 48010
$UdpPorts = 47998, 47999, 48000, 48002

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

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
try {
    Write-Host '=== Sunshine status ===' -ForegroundColor Cyan

    # 1. Service
    $svc     = Get-SunshineService
    $running = "$($svc.Status)" -ne 'Stopped'
    Write-Host "`nService" -ForegroundColor Cyan
    Write-Host "  Name:         $($svc.Name) ($($svc.DisplayName))"
    Write-Host "  Status:       $($svc.Status)"
    $startText = "  Startup type: $($svc.StartType)"
    if ("$($svc.StartType)" -eq 'Automatic') { Write-Warn "$startText  (starts at boot; run Setup to change this)" }
    else { Write-Host $startText }

    # 2. Firewall rules
    $rules     = @(Get-SunshineRule)
    $openRules = @($rules | Where-Object { "$($_.Enabled)" -eq 'True' -and "$($_.Action)" -eq 'Allow' })
    Write-Host "`nFirewall rules ($($rules.Count) found)" -ForegroundColor Cyan
    if ($rules.Count -eq 0) { Write-Warn '  No Sunshine firewall rules were found.' }
    foreach ($r in $rules) {
        $remote = (Get-NetFirewallAddressFilter -AssociatedNetFirewallRule $r).RemoteAddress -join ', '
        Write-Host "  $($r.DisplayName)  [$($r.Direction) $($r.Action)]"
        Write-Host "      Enabled: $($r.Enabled)   Profile: $($r.Profile)   RemoteAddress: $remote"
    }

    # 3. Ports. One full listing is filtered, because asking for a port that is
    #    not in use would raise an error.
    Write-Host "`nPorts (Sunshine defaults)" -ForegroundColor Cyan
    $tcp = @(Get-NetTCPConnection -State Listen -ErrorAction SilentlyContinue | Where-Object { $TcpPorts -contains $_.LocalPort })
    $udp = @(Get-NetUDPEndpoint -ErrorAction SilentlyContinue | Where-Object { $UdpPorts -contains $_.LocalPort })

    function Show-Port([string]$Proto, [int]$Port, $Listeners) {
        $hits = @($Listeners | Where-Object { $_.LocalPort -eq $Port })
        if ($hits.Count -eq 0) { Write-Host "  $Proto $Port  not listening"; return }
        $names = ($hits | ForEach-Object {
            $proc = Get-Process -Id $_.OwningProcess -ErrorAction SilentlyContinue
            if ($proc) { $proc.ProcessName } else { "PID $($_.OwningProcess)" }
        } | Select-Object -Unique) -join ', '
        Write-Warn "  $Proto $Port  LISTENING  ($names)"
    }
    foreach ($port in $TcpPorts) { Show-Port 'TCP' $port $tcp }
    foreach ($port in $UdpPorts) { Show-Port 'UDP' $port $udp }
    Write-Host '  (The UDP ports normally only open during a stream.)' -ForegroundColor DarkGray

    # 4. Overall result
    $listening = ($tcp.Count + $udp.Count) -gt 0
    Write-Host "`n--- Summary ---" -ForegroundColor Cyan
    if (-not $running -and $openRules.Count -eq 0 -and -not $listening) {
        Write-Good 'Sunshine is fully OFF.'
    } elseif ("$($svc.Status)" -eq 'Running' -and $openRules.Count -gt 0) {
        Write-Good 'Sunshine is ON. Run Sunshine OFF when you finish streaming.'
    } else {
        Write-Warn 'Sunshine is PARTLY on. Run Sunshine OFF or Sunshine ON to fix it.'
    }
    Exit-Script 0
}
catch {
    Write-Host ''
    Write-Bad "ERROR: $($_.Exception.Message)"
    Exit-Script 1
}
