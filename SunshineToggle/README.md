# SunshineToggle

Keeps Sunshine fully off (service stopped, firewall closed) except while you stream.

## First-time setup

Sunshine must already be installed on this PC.

**1. Find your laptop's IP.** On the laptop (the one running Moonlight), open PowerShell, run `ipconfig`, and note the **IPv4 Address** under the adapter it uses for your home network, such as `192.168.1.50`.

**2. Run Setup on this PC** with that address:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\Desktop\SunshineToggle\Setup-Sunshine.ps1" -LaptopIP 192.168.1.50
```

Accept the administrator prompt. Options:

- `-LaptopIP <address>`: only that address can connect. Omit it to leave the rules' scope alone.
- `-PrivateOnly`: the rules only work on networks marked Private. Check yours under Settings > Network & internet. If it says Public, switch it to Private first, or Moonlight won't connect.

**3. Double-click Sunshine OFF.** Setup doesn't stop a Sunshine that is already running.

Run Setup again after updating or reinstalling Sunshine (the installer can undo these settings), if the laptop's IP changes, or if you move this folder.

## Daily use

- **Sunshine ON** before streaming
- **Sunshine OFF** afterwards
- **Sunshine Status** to check; it changes nothing

The scripts turn Sunshine's Allow rules on and off. They never change Block rules.

## Undo everything

Open PowerShell **as administrator** and paste this. It restores automatic startup, re-enables the rules, and removes the IP and Private-only limits:

```powershell
# Service: start at boot again
Get-Service | Where-Object { $_.Name -like '*Sunshine*' -or $_.DisplayName -like '*Sunshine*' } |
    Set-Service -StartupType Automatic

# Firewall: find Sunshine's Allow rules, then enable and un-restrict them
$ids = @(Get-NetFirewallApplicationFilter | Where-Object { $_.Program -match '(^|\\)sunshine\.exe$' } | ForEach-Object { $_.InstanceID })
$rules = Get-NetFirewallRule | Where-Object { "$($_.Action)" -eq 'Allow' -and ($_.DisplayName -like '*Sunshine*' -or $ids -contains $_.Name) }
$rules | Select-Object DisplayName, Name      # shows what will change
$rules | Set-NetFirewallRule -Enabled True -RemoteAddress Any -Profile Any
```

In a **normal** PowerShell window, delete the shortcuts:

```powershell
$desktop = [Environment]::GetFolderPath('Desktop')
'ON', 'OFF', 'Status' | ForEach-Object { Remove-Item "$desktop\Sunshine $_.lnk" -ErrorAction SilentlyContinue }
```

Then delete the `SunshineToggle` folder. Sunshine starts at the next reboot.

To remove **only the IP limit**, run the two lines starting `$ids` and `$rules =` above, then `$rules | Set-NetFirewallRule -RemoteAddress Any`.

## Moonlight can't connect after a scope change

Run **Sunshine Status**, then check in this order:

1. **Is it ON?** The service should be Running and the rules Enabled.
2. **Did the laptop's IP change?** Compare `ipconfig` on the laptop with `RemoteAddress` in Status. If they differ, run Setup again with the new address. Switching between Wi-Fi and Ethernet changes it, as can a VPN or "Random hardware addresses" on the laptop.
3. **Is the network Public?** If the rules say `Profile: Private`, this PC's network must be marked Private.
4. **Is Moonlight using IPv6?** The rules only allow the laptop's IPv4 address. In Moonlight, add this PC manually by its IPv4 address.
5. **Is there an enabled Block rule?** Status lists it as `Block`. It overrides every Allow rule, so disable it in Windows Defender Firewall.
6. **Still stuck?** Remove the IP limit (above). If that fixes it, the address was wrong.
