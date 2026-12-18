<div align="center">

# ☀️ Sunshine Display

### A self-hosted PC game streaming setup that streams directly to your laptop

**Turn Sunshine on when you want to play, and fully off when you don't.**

![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?style=flat-square)
![PowerShell 5.1](https://img.shields.io/badge/PowerShell-5.1-5391FE?style=flat-square)
![Network: Local only](https://img.shields.io/badge/Network-Local%20only-2EA44F?style=flat-square)

### Downloads

[![Download Sunshine](https://img.shields.io/badge/Sunshine-Streaming%20host-F5A623?style=for-the-badge&logo=github&logoColor=white)](https://github.com/SunshineStream/Sunshine)
[![Download Moonlight](https://img.shields.io/badge/Moonlight-Streaming%20client-4C6EF5?style=for-the-badge&logo=github&logoColor=white)](https://github.com/moonlight-stream/moonlight-qt)
[![Download Virtual Display Driver](https://img.shields.io/badge/Virtual%20Display%20Driver-Monitors%20off-7950F2?style=for-the-badge&logo=github&logoColor=white)](https://github.com/VirtualDrivers/Virtual-Display-Driver)

[Overview](#overview-) · [How It Works](#how-it-works-) · [Known Issues](#known-issues-) · [Setup](#setup-) · [Troubleshooting](#troubleshooting-) · [Undo Everything](#undo-everything-) · [Resources](#resources-)

</div>

> [!CAUTION]
> ## ⚠️ USE AT YOUR OWN RISK ⚠️
>
> **I am not responsible for any damage to your PC, data loss, security problems, or other issues that result from using this project.**
>
> These scripts run as administrator and change Windows services and firewall rules. They are provided **as is, with no warranty of any kind**. Read the scripts and make sure you understand what they do before running them.
>
> I am also not responsible for any third-party software linked here, including Sunshine, Moonlight, and Virtual Display Driver.

---

## Overview 🎮

I use [Sunshine](https://github.com/SunshineStream/Sunshine) to stream games from my Windows PC to my laptop, which runs [Moonlight](https://github.com/moonlight-stream/moonlight-qt). Everything stays on my home network. I also use [Virtual Display Driver](https://github.com/VirtualDrivers/Virtual-Display-Driver), which lets me stream games with my PC's monitors turned off.

<picture>
  <source media="(min-width: 768px)" srcset="images/overview-animated.svg">
  <img src="images/overview.png" alt="Diagram: a controller connects to the gaming PC, where Virtual Display Driver feeds Sunshine. Sunshine streams over the home network to Moonlight on the laptop." width="900">
</picture>

By default, Sunshine starts with Windows and leaves its firewall rules open all the time. I only stream to one laptop, so I didn't want Sunshine running and reachable when I wasn't playing.

This mini project fixes that with four PowerShell scripts and three desktop shortcuts:

| Shortcut | What it does | Needs admin? |
| --- | --- | :---: |
| 🟢 **Sunshine ON** | Opens Sunshine's firewall rules and starts its service | Yes |
| 🔴 **Sunshine OFF** | Stops the service, ends leftover processes, and closes the firewall rules | Yes |
| 🔵 **Sunshine Status** | Shows the service, firewall rules, and ports without changing anything | No |

## How It Works 🔧

| Script | What it's for |
| --- | --- |
| [`Setup-Sunshine.ps1`](SunshineToggle/Setup-Sunshine.ps1) | Run this once. It stops Sunshine from starting at boot, creates the shortcuts, and can limit access to one laptop |
| [`Start-Sunshine.ps1`](SunshineToggle/Start-Sunshine.ps1) | Runs when you open **Sunshine ON** |
| [`Stop-Sunshine.ps1`](SunshineToggle/Stop-Sunshine.ps1) | Runs when you open **Sunshine OFF** |
| [`Status-Sunshine.ps1`](SunshineToggle/Status-Sunshine.ps1) | Runs when you open **Sunshine Status** |

**Design choices**

- 🔍 **No hardcoded names.** The scripts search for Sunshine's service and firewall rules.
- 🎯 **Only Sunshine is touched.** Matched firewall rules are printed before anything changes, and all other rules are left alone.
- ✅ **The results are checked.** ON and OFF read the real state back at the end instead of assuming they worked.
- 🔁 **It's safe to run twice.** Turning Sunshine on when it's already on does no harm.

## Known Issues 💥

| Issue | What happened |
| --- | --- |
| **I wrote the scripts before installing Sunshine** | I made them on my laptop first, so early tests used a simulated Sunshine service and firewall. Everything has since been fully tested with Sunshine installed. |
| **The tests failed, but the scripts were fine** | A helper function in the test script was named `R`, which is already a PowerShell alias for `Invoke-History`, so PowerShell ran the alias instead. Renaming the function fixed it. |
| **My Wi-Fi was set to Public** | Limiting the rules to Private networks would have blocked Moonlight. That limit is optional (`-PrivateOnly`), and Setup warns you if the network isn't Private. |
| **Moving the folder breaks the shortcuts** | They point to the scripts' full paths, so you need to run Setup again after a move. |

> [!TIP]
> **Controller setup:** I connect my controller to my main PC instead of the laptop I'm streaming to because it gives me less input delay. With a wireless controller, you could leave it connected to the host PC for a more mobile setup that still feels responsive.

## Setup 🚀

> [!NOTE]
> Sunshine must already be installed on the PC you stream **from**, and Moonlight on the laptop you stream **to**.

### 1. Download this repo

Save it on the Sunshine PC, somewhere permanent.

### 2. Find your laptop's IP address

On the laptop, open PowerShell and run `ipconfig`. Note the **IPv4 Address** for your home network, such as `192.168.1.50`.

### 3. Run Setup on the Sunshine PC

Open PowerShell in this repo's folder and run this with your laptop's address:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\SunshineToggle\Setup-Sunshine.ps1" -LaptopIP 192.168.1.50
```

Then accept the administrator prompt.

| Option | Effect |
| --- | --- |
| `-LaptopIP <address>` | Only that address can connect. Leave it out to keep the rules' current scope |
| `-PrivateOnly` | The rules only work on networks marked Private. Check yours under **Settings > Network & internet** first |

### 4. Turn Sunshine off

Double-click **Sunshine OFF**, since Setup doesn't stop Sunshine if it's already running.

From then on, use **Sunshine ON** before streaming and **Sunshine OFF** afterward.

> [!IMPORTANT]
> Run Setup again if you update or reinstall Sunshine (the installer can undo these settings), if the laptop's IP address changes, or if you move the folder.

> [!WARNING]
> ON and OFF run as administrator. If the folder is somewhere your account can edit, malware on your account could change the scripts. Keeping it in `C:\Program Files` avoids that.

## Troubleshooting 🩺

If Moonlight can't connect, run **Sunshine Status** and check these in order:

1. **Is Sunshine on?** The service should be Running and the rules Enabled.
2. **Did the laptop's IP address change?** Compare `ipconfig` on the laptop with `RemoteAddress` in Status. If they differ, run Setup again with the new address. Switching between Wi-Fi and Ethernet, using a VPN, or turning on "Random hardware addresses" can change it.
3. **Is the network Public?** If the rules say `Profile: Private`, the Sunshine PC's network must be marked Private.
4. **Is Moonlight using IPv6?** With `-LaptopIP`, the rules only allow an IPv4 address. Add the PC to Moonlight manually by its IPv4 address.
5. **Is a Block rule enabled?** It overrides every Allow rule, so disable it in Windows Defender Firewall.
6. **Still stuck?** [Remove the IP limit](#undo-everything-). If that fixes it, the address was wrong.

## Undo Everything 🔄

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

Then delete this repo's folder. Sunshine will start at the next reboot.

**To remove only the IP limit**, run the two lines starting with `$ids` and `$rules =` above as administrator, then run:

```powershell
$rules | Set-NetFirewallRule -RemoteAddress Any
```

</details>

## Resources 🎥

**Video I followed:** [Self Hosted Game Streaming / Remote Desktop Server (Sunshine + Moonlight)](https://www.youtube.com/watch?v=HVuYQ8UQ9Yg&t=192s) by Madhu Kraft

<div align="center">

---

[⬆️ Back to top](#top)

</div>
