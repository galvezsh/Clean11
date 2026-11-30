# Clean11

A PowerShell script that strips **Windows 11 IoT Enterprise LTSC 2024** down to what you actually use: telemetry,
Windows AI (Recall, Copilot, local models), Edge and WebView2, OEM bloat, unused services and apps. It works in
blocks you can pick, **simulates by default**, and saves the previous state so every reversible change can be undone.

> Console output and script comments are in Spanish.

## Features

- **Block-based**: each area (telemetry, AI, Edge, printing…) is a block. Run the defaults or only the ones you choose.
- **Data-driven**: all services, tasks, registry values and packages live in one `$Config` table at the top of the
  script, separate from the engine. Changing what it does means editing data, not code.
- **Simulation first**: without `-Apply` it only prints a table with the current state and the planned change.
- **Idempotent**: items already in the right state are reported as such, missing ones are skipped. Re-run it after
  major Windows updates to undo what they bring back.
- **Reversible**: `-Apply` creates a restore point and a `state.json` backup; `-Restore` rolls a run back.
- **Hardware-aware**: keeps pen and handwriting on touch/pen devices, mobile broadband on machines with a WWAN modem,
  and English speech/OCR when English is in use.
- **Protected list**: services that must keep working are never disabled (see [Safety](#safety)).

## Requirements

- Windows 11 IoT Enterprise LTSC 2024 (tested on 26H2). Other Windows 11 editions are untested.
- **Windows PowerShell 5.1** (`powershell.exe`). PowerShell 7 is refused.
- Administrator rights to apply or restore (an elevated console or Windows `sudo`). Listing and simulating do not need them.

## Usage

```powershell
.\Clean11.ps1 -List                 # list blocks, whether they run by default and what they do
.\Clean11.ps1                       # simulate the default blocks (changes nothing)
.\Clean11.ps1 -Measure              # processes, svchost count, running services and RAM in use
Get-Help .\Clean11.ps1 -Full        # built-in help

sudo powershell -NoProfile -ExecutionPolicy Bypass -File .\Clean11.ps1 -Apply
sudo powershell -NoProfile -ExecutionPolicy Bypass -File .\Clean11.ps1 -Apply -Blocks Telemetry,AI
sudo powershell -NoProfile -ExecutionPolicy Bypass -File .\Clean11.ps1 -Restore "$env:USERPROFILE\Clean11\backups\<date>\state.json"
```

| Parameter | Effect |
|---|---|
| `-Apply` | Apply the changes (admin). Without it, the script only simulates |
| `-Blocks a,b` | Process only these blocks (`Keep` is always included). Without it, the default blocks run |
| `-SkipRestorePoint` | With `-Apply`, continue without a restore point (by default it stops if one cannot be created) |
| `-List` | Show the blocks |
| `-Measure` | Show resource usage |
| `-Restore <state.json>` | Revert the services, registry, tasks, startup entries, features and capabilities changed by one run (admin) |

Logs and backups are written to `%USERPROFILE%\Clean11\logs` and `%USERPROFILE%\Clean11\backups`, wherever the script is.

## Blocks

`*` runs by default; the rest only when named with `-Blocks`.

| Block | What it does |
|---|---|
| `Keep` * | Ensures smart cards (including the Spanish DNIe), mobile hotspot and Windows Hello stay usable |
| `Telemetry` * | Telemetry, diagnostics, error reporting, suggestions and ads (services, tasks and policies) |
| `AI` * | Recall, Click to Do, Copilot and local AI models (Phi Silica, `WindowsWorkload.*`, WorkloadsSessionHost) |
| `OEM` * | HP and Intel telemetry and diagnostic services, HP One Agent, HP System Information, Intel Arc Software |
| `OEMDrivers` | Removes the HP driver packages that install those services (**not reversible**) |
| `EdgeRemoval` * | Uninstalls Edge and Edge Update and prevents Edge from being reinstalled |
| `WebView2Removal` * | Uninstalls the WebView2 Runtime (Start menu search keeps working) |
| `BlockWebView2Reinstall` | Prevents other installers from reinstalling WebView2 (breaks installers that require it) |
| `Secondary` * | Maps, location, Xbox, telephony/SMS, mobile broadband, file sharing, mail/contacts sync, cross-device features (Phone Link, Resume), pen |
| `Printing` * | Print spooler and scanning ("Print to PDF" stops working) |
| `Apps` * | Paint, Steps Recorder, IE mode, Windows Media Player, handwriting, English speech/OCR, PowerShell ISE, parental controls… |
| `Performance` * | SysMain, Windows Search indexer and AutoPlay |
| `Shell` * | Dark theme, automatic accent colour, search as an icon, auto-hide taskbar, visible file extensions and hidden files, no Bing results, "End task" on the taskbar |
| `Cleanup` * | Leftovers of removed apps, telemetry logs, Windows Update download cache and old temp files (**not reversible**) |
| `VBScript` | Removes VBScript |
| `SvcHostGrouping` * | Groups services into fewer `svchost.exe` processes |
| `Defender` | Defender policies and scheduled tasks (its services must be disabled manually, see below) |

## Safety

- **Never disabled**: smart card, hotspot and Wi-Fi, Windows Hello, keyboard and touchpad, sensors, firewall,
  Windows Update, BitLocker, audio, Bluetooth, incoming Remote Desktop, OEM function keys and Intel power/thermal services.
- **Not covered by `-Restore`**: deleted files (`Cleanup`), removed driver packages (`OEMDrivers`) and uninstalled
  programs. Reinstall those with winget if needed (`Microsoft.Edge`, `Microsoft.EdgeWebView2Runtime`…).
- Review the simulation before applying, especially on hardware other than the reference machine.

## Manual steps

**Disabling Defender** cannot be scripted while Tamper Protection is on, and its services can only be changed in Safe Mode:

1. Turn off **Tamper Protection** (Windows Security › Virus & threat protection › Manage settings).
2. Optional: `-Apply -Blocks Defender` (policies, tasks and a backup of the services' state).
3. `bcdedit /set {current} safeboot minimal` and reboot. Sign in with the password (the PIN may not work).
4. In `regedit`, set `Start` = `4` under `HKLM\SYSTEM\CurrentControlSet\Services\` for `WinDefend`, `WdNisSvc`,
   `WdNisDrv`, `WdFilter`, `WdBoot`, `MDCoreSvc`, `Sense`, `webthreatdefsvc`, `webthreatdefusersvc` and `webthreatdefusersvc_*`.
5. `bcdedit /deletevalue {current} safeboot` and reboot.

**Default browser**: after removing Edge, choose another one in Settings › Apps › Default apps. Windows protects this
setting from scripts.

## Results

Measured on the author's laptop (a Copilot+ PC), before and after a reboot.

| | Before | After |
|---|---|---|
| Processes | 229 | 131 |
| svchost processes | 89 | 41 |
| Running services | 129 | 92 |
| RAM in use | 9.4 GB | 6.8 GB |

The largest savings came from the local AI models (about 1.5 GB of RAM and 3.9 GB of disk), Edge (about 0.9 GB of RAM)
and svchost grouping (about 0.8 GB). Cleanup freed another 2.9 GB of disk.

## Known issues

- Intel graphics driver updates re-enable `IGSDSserviceIntegrated` (Intel Shader Distributor). Disable it again with
  `Set-Service` (re-running `OEM` also works, but see the next point).
- The `OEM` block disables `HPSysInfoCap`, which some HP models need for hotkeys such as microphone mute. Re-enable it
  if those keys stop working.
- With Edge Update removed, a reinstalled WebView2 Runtime no longer updates itself.

## License

[MIT](LICENSE) © 2026 Alberto Gálvez.
