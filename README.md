<div align="center">

# ☀️ SunshineToggle

**Turn Sunshine game streaming on when you want to play, and fully off when you don't.**

![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?style=flat-square)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square)
![Host: Sunshine](https://img.shields.io/badge/Host-Sunshine-F5A623?style=flat-square)
![Client: Moonlight](https://img.shields.io/badge/Client-Moonlight-6C757D?style=flat-square)

[Overview](#overview) · [How it works](#how-it-works) · [Issues I ran into](#issues-i-ran-into) · [Setup](#setup) · [Troubleshooting](#troubleshooting) · [Resources](#resources)

</div>

---

## Overview

I use [Sunshine](#resources) to stream games from my Windows PC to my laptop, which runs [Moonlight](#resources). It all stays on my home network. I also use [Virtual Display Driver](#resources), which lets me stream games with my PC's monitors turned off.

By default, Sunshine starts with Windows and leaves its firewall rules open all the time. I only stream to one laptop, so I didn't want it running and reachable when I wasn't playing.

This mini project fixes that with four PowerShell scripts and three desktop shortcuts:

| Shortcut | What it does | Needs admin? |
| --- | --- | :---: |
| **Sunshine ON** | Opens Sunshine's firewall rules and starts its service | Yes |
| **Sunshine OFF** | Stops the service, ends leftover processes, and closes the firewall rules | Yes |
| **Sunshine Status** | Shows the service, firewall rules, and ports without changing anything | No |

## How it works

| Script | Job |
| --- | --- |
| [`Setup-Sunshine.ps1`](SunshineToggle/Setup-Sunshine.ps1) | Run once. Stops Sunshine starting at boot, creates the shortcuts, and can limit access to one laptop |
| [`Start-Sunshine.ps1`](SunshineToggle/Start-Sunshine.ps1) | Runs when you open **Sunshine ON** |
| [`Stop-Sunshine.ps1`](SunshineToggle/Stop-Sunshine.ps1) | Runs when you open **Sunshine OFF** |
| [`Status-Sunshine.ps1`](SunshineToggle/Status-Sunshine.ps1) | Runs when you open **Sunshine Status** |

A few design choices:

- **Nothing is hardcoded.** The scripts search for Sunshine's service and firewall rules, so they don't depend on exact names.
- **It only touches Sunshine.** Matched firewall rules are printed before anything changes, and all other rules are left alone.
- **It checks its own work.** ON and OFF read the real state back at the end instead of assuming they worked.
- **It's safe to run twice.** Turning Sunshine on when it's already on does no harm.

## Issues I ran into

**Sunshine wasn't installed on the PC where the scripts were written.**
There was nothing real to test against, so I used a simulated Sunshine service and firewall. The tests covered turning it on and off twice, a service that refuses to stop, and bad IP addresses.

**The tests failed, but the scripts were fine.**
A helper function in the test script was named `R`, which is already a PowerShell alias for `Invoke-History`. PowerShell ran the alias instead. Renaming the function fixed it.

**Turning on every Sunshine rule could break streaming.**
The original plan was to toggle all of Sunshine's firewall rules. In Windows, a Block rule beats an Allow rule, so enabling one would lock Moonlight out. The scripts now only toggle Allow rules and warn about active Block rules.

**A stuck service could have left the firewall open.**
If stopping Sunshine failed, the script could have quit before closing the rules. Each step in OFF now handles its own errors, so the firewall still gets closed.

**My Wi-Fi was set to Public.**
Limiting the rules to Private networks would have blocked Moonlight. That limit is now optional (`-PrivateOnly`), and Setup warns you if the network isn't Private.

**Moving the folder breaks the shortcuts.**
They point to the scripts' full path, so Setup has to be run again after a move.

<!-- Add any issues from installing or using Sunshine and Moonlight here, in the same format:

**Short description of the problem.**
What caused it and how you fixed it.

-->

## Setup

> [!NOTE]
> Sunshine must already be installed on the PC you stream **from**, and Moonlight on the laptop you stream **to**.

**1. Download this repo** to the Sunshine PC and put it somewhere permanent.

**2. Find your laptop's IP.** On the laptop, open PowerShell, run `ipconfig`, and note the **IPv4 Address** for your home network, such as `192.168.1.50`.

**3. Run Setup on the Sunshine PC.** Open PowerShell in this repo's folder and use your laptop's address:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\SunshineToggle\Setup-Sunshine.ps1" -LaptopIP 192.168.1.50
```

Accept the administrator prompt.

| Option | Effect |
| --- | --- |
| `-LaptopIP <address>` | Only that address can connect. Leave it out to keep the rules' current scope |
| `-PrivateOnly` | The rules only work on networks marked Private. Check yours under **Settings > Network & internet** first |

**4. Double-click Sunshine OFF.** Setup doesn't stop Sunshine if it's already running.

From then on, use **Sunshine ON** before streaming and **Sunshine OFF** afterwards.

> [!IMPORTANT]
> Run Setup again if you update or reinstall Sunshine (the installer can undo these settings), if the laptop's IP changes, or if you move the folder.

> [!WARNING]
> ON and OFF run as administrator. If the folder is somewhere your account can edit, malware on your account could change the scripts. Keeping it in `C:\Program Files` avoids that.

## Troubleshooting

If Moonlight can't connect, run **Sunshine Status** and check in this order:

1. **Is it on?** The service should be Running and the rules Enabled.
2. **Did the laptop's IP change?** Compare `ipconfig` on the laptop with `RemoteAddress` in Status. If they differ, run Setup again with the new address. Switching between Wi-Fi and Ethernet changes it, and so can a VPN or "Random hardware addresses".
3. **Is the network Public?** If the rules say `Profile: Private`, the Sunshine PC's network must be marked Private.
4. **Is Moonlight using IPv6?** With `-LaptopIP`, the rules only allow an IPv4 address. Add the PC to Moonlight manually by its IPv4 address.
5. **Is a Block rule enabled?** It overrides every Allow rule, so disable it in Windows Defender Firewall.
6. **Still stuck?** Remove the IP limit (below). If that fixes it, the address was wrong.

## Undo everything

<details>
<summary><b>Show the steps</b></summary>

<br>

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

Then delete this repo's folder. Sunshine starts at the next reboot.

**To remove only the IP limit**, run the two lines starting `$ids` and `$rules =` above as administrator, then:

```powershell
$rules | Set-NetFirewallRule -RemoteAddress Any
```

</details>

## Resources

**Software**

- [Sunshine](https://github.com/SunshineStream/Sunshine): streaming host, runs on the gaming PC
- [Moonlight](https://github.com/moonlight-stream/moonlight-qt): streaming client, runs on the laptop
- [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver): lets me stream with my monitors off

**Video I followed**

- [Self Hosted Game Streaming / Remote Desktop Server (Sunshine + Moonlight)](https://www.youtube.com/watch?v=HVuYQ8UQ9Yg&t=192s) by Madhu Kraft

---

> [!TIP]
> **Controller setup:** I connect my controller to my main PC instead of the laptop I'm streaming to, because it gives me better input delay. With a wireless controller, you could leave it connected to the host PC for a more mobile setup that still feels responsive.
