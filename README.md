<p align="center"><img src="assets/winforge.png" width="96" alt="WinForge"></p>

<h1 align="center">WinForge</h1>

<p align="center"><b>Safe, transparent and reversible Windows setup</b><br>
Apps (winget / Chocolatey) · tweaks · debloat · repairs — every change has a preview and can be undone.</p>

<p align="center"><b>Made by Marko Kosednar</b> · <i>System Engineer</i> &nbsp;|&nbsp; <a href="README.sl.md">Slovenščina</a></p>

---

WinForge is a modern alternative to one-liners such as `irm christitus.com/win | iex` (WinUtil). It covers the same ground — installing apps, privacy/performance tweaks, removing bloatware, repairs — but is built around three rules:

1. **Preview first.** You see every registry value, service, task, feature or package that will change (`now: 1 → 0`) before anything happens.
2. **Everything is recorded.** Before each change WinForge stores the exact previous state, so one click in *History* restores it — even values that did not exist before.
3. **Nothing runs unseen.** WinForge runs from local, reviewable files (release ZIP + SHA256, optional Authenticode signature), not from code piped from a web server straight into an elevated shell.

## Highlights

| | |
|---|---|
| **293 apps** in 21 categories | browsers, Microsoft 365/Teams/OneNote, utilities, security, encryption, backup, remote support (TeamViewer, AnyDesk, RustDesk, ISL Light …), networking & VPN (FortiClient, OpenVPN, WinBox …), drivers (Snappy Driver Installer, Dell/Lenovo/HP tools), development & DevOps, databases (pgAdmin, MySQL Workbench, DBeaver, MongoDB Compass …), media, games … |
| **Two package sources** | **winget** or **Chocolatey** — switch in the sidebar. Chocolatey can run **portable** (WinForge-only folder, PATH untouched) or be installed system-wide. |
| **Legitimacy checks** | winget: publisher, manifest SHA256, *Download & verify installer* (SHA256 + Authenticode signer). Chocolatey: moderation, automated tests, VirusTotal scan, package SHA512. |
| **Updates** | Installed apps show *Up to date* or *Update → version*; *Show → Updates* + *Select all* + *Apply* updates everything. |
| **85 tweaks** | privacy, File Explorer, appearance, performance, updates, browsers (Edge/Brave policies), system (incl. System Protection for restore points), power (hibernation, Ultimate Performance), network (DNS, IPv4 preference, Teredo, NTP, OpenSSH), Windows features (.NET 3.5, Hyper-V, WSL, Sandbox …), security (SMB1, PowerShell 2.0). All reversible. |
| **Debloat** | 33 preinstalled Store apps (Copilot, new Outlook, Bing apps, Xbox …) with risk labels. |
| **Repairs & panels** | SFC, DISM, Windows Update reset, WSUS client re-registration, update scan (wuauclt / UsoClient), Print Spooler repair, network reset, disk cleanup, winget repair … plus 26 classic consoles (gpedit, MMC, regedit …) as one-click buttons. |
| **System info** | One click: model, serial number, BIOS/UEFI, Secure Boot, CPU/RAM/GPU/disks, Windows edition and activation, product and OEM keys (hidden until *Show key*), Office, user/domain/Entra ID, network, Defender/firewall/BitLocker/TPM, pending restart. Copy or save as HTML/TXT; public IP on request. |
| **Profiles** | JSON profiles for repeatable setups (*Essentials*, *Developer*, *Gamer*, *Creator*, *Office*, *IT/Admin*), also usable from the command line. |
| **UI** | Detailed list or WinUtil-style buttons (masonry layout), dark/light theme, **Slovenian / English** (the log is translated too), responsive on small screens. |

## Quick start

Open PowerShell and run:
```powershell
irm https://kosednar.eu/winforge | iex
```
It downloads the latest release from GitHub, verifies its SHA256 (and signature) and **runs WinForge without installing it**: from a temporary folder that only administrators can modify, deleted again when WinForge is closed. No shortcuts, nothing left on the PC — handy on users' computers. Undo backups and logs stay in `%ProgramData%\WinForge`.

Install permanently on your own PC (`%LOCALAPPDATA%\WinForge`), optionally with Desktop and Start-menu shortcuts:
```powershell
& ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install
& ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install -Shortcut
```
To review the script first, download it with `irm https://kosednar.eu/winforge -OutFile winforge-install.ps1`.

**Manual install:**

1. Download the latest **WinForge.zip** from [Releases](../../releases/latest) and verify it:
   ```powershell
   (Get-FileHash .\WinForge.zip -Algorithm SHA256).Hash   # compare with WinForge.zip.sha256
   ```
2. Extract it and double-click **`Start-WinForge.cmd`** (it asks for administrator rights; without them WinForge runs in preview-only mode).
3. Optional – Desktop and Start-menu shortcuts with the WinForge icon:
   ```powershell
   .\Start-WinForge.ps1 -CreateShortcut
   ```

Requirements: Windows 10 1809+ or Windows 11, Windows PowerShell 5.1 (built in), winget (*App Installer*) for the winget source.

### Typical workflow
1. Pick a page (*Apps, Tweaks, Debloat, Repairs*) and the **Buttons** or **Detailed** view.
2. Filter with **Category** and **Show** (*All, Selected, Installed, Not installed, Updates, Clean Windows install, Recommended*), then **Select all** (Ctrl+A, toggles to *Deselect all*) — or tick items yourself.
3. Click an item for **details** (versions, publisher, hashes, signature, exact registry changes).
4. **Preview** → **Apply** (a system restore point and WinForge's own backup are created first).
5. **History** → *Undo selected* restores the previous state.

### Command line / automation
```powershell
.\Start-WinForge.ps1 -ProfilePath .\profiles\it-admin.json -WhatIf   # preview only
.\Start-WinForge.ps1 -ProfilePath .\profiles\it-admin.json           # apply

Import-Module .\src\WinForge\WinForge.psd1
Get-WFTweakStatus | Format-Table
Get-WFAppUpdates
Invoke-WFApply -Tweaks privacy.telemetry -Apps 7zip.7zip -WhatIf
Get-WFBackup ; Restore-WFBackup -Id 20261201-174500
```

## What can be undone

| Change | Undo |
|---|---|
| Registry values | Exact previous value **and type**, or deleted if it did not exist (empty keys removed) |
| Services / scheduled tasks | Previous start type / enabled state |
| Windows features | Previous enabled/disabled state |
| DNS | Previous servers of each adapter, or DHCP |
| Command tweaks (hibernation, power plan, Teredo, NTP, OpenSSH …) | Their dedicated undo command |
| Installed apps | `winget uninstall` / `choco uninstall` (using the source they were installed with) |
| App updates, removed Appx packages | Not automatic (no downgrade; reinstall Appx apps from the Store) |
| Portable Chocolatey | Its folder is deleted |

## Deliberately not included

Some WinUtil options are left out or replaced with safer, reversible versions:
- **Force-removing Edge / OneDrive, appending third-party hosts lists, `icacls` deny rules, disabling BitLocker** — hard to undo or risky. WinForge offers reversible policies instead (e.g. *Edge without clutter*).
- **Windows/Office activation scripts** (e.g. `get.activated.win`) — they bypass Microsoft licensing. WinForge only opens *Settings → Activation* so you can use your own licence.

## Security notes

- WinForge locks `%ProgramData%\WinForge` (SYSTEM/Administrators full control, Users read-only). By default any user may create files in `ProgramData` subfolders, and WinForge reads backups and runs `choco.exe` from there with administrator rights.
- Undo only deletes folders inside that data folder, so a forged backup file cannot delete anything else.
- Portable Chocolatey is accepted only if the package SHA512 matches the official API **and** `choco.exe` carries a valid *Chocolatey Software, Inc* signature.
- Catalog commands come only from the catalog files shipped with the release — never from user input or the network.

## Customising

Everything is data:
- `src/WinForge/Catalog/apps.json` – apps (`id` = winget ID; optional `winget` override or `""`, `choco`, `homepage`, `essential`, `recommended`)
- `src/WinForge/Catalog/tweaks.json` – tweaks with actions of type `registry`, `service`, `task`, `feature`, `dns`, `command`
- `src/WinForge/Catalog/debloat.json`, `repairs.json` – Appx packages, repairs and panels
- `src/WinForge/Lang/strings.json` – all UI and log texts (SL/EN)
- `src/WinForge/branding.json` – the author signature (SL/EN)

Example tweak:
```json
{
  "id": "ux.example", "category": "appearance", "risk": "low", "recommended": false, "minBuild": 22000,
  "name": { "sl": "Primer", "en": "Example" },
  "description": { "sl": "Kaj naredi.", "en": "What it does." },
  "actions": [
    { "type": "registry", "path": "HKCU:\\Software\\...", "name": "Value", "valueType": "DWord", "value": 1 },
    { "type": "feature",  "name": "NetFx3", "state": "Enabled" },
    { "type": "command",  "label": "powercfg /hibernate off",
      "test": "(Get-ItemProperty 'HKLM:\\SYSTEM\\CurrentControlSet\\Control\\Power').HibernateEnabled -eq 0",
      "apply": "powercfg /hibernate off", "undo": "powercfg /hibernate on" }
  ]
}
```

## Development

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Tests\Run-Tests.ps1   # tests (no Pester needed)
.\Build-Release.ps1                                  # dist\WinForge.zip + .sha256
.\Build-Release.ps1 -CertificateThumbprint <thumb>   # + Authenticode signing
.\tools\New-WinForgeIcon.ps1                          # regenerate the icon
```

Releases: pushing a tag `v*` builds `WinForge.zip` + SHA256 on GitHub. The project is mirrored to GitLab: with the `GITLAB_TOKEN` secret (GitLab project access token, role Maintainer, `api` and `write_repository` scopes) every push to `main` and every tag is copied to GitLab automatically (*GitLab mirror*), and every release is also created on GitLab, linking to the GitHub files. Older tags: *Actions → GitLab release → Run workflow*.
`.ps1/.psm1/.psd1` files must be saved as **UTF-8 with BOM** (Windows PowerShell 5.1); `Build-Release.ps1` enforces it.

```
Start-WinForge.ps1 / .cmd     launcher (elevation, STA, -CreateShortcut, -ProfilePath)
src/WinForge/
  Catalog/*.json              apps, tweaks, debloat, repairs (data, SL/EN)
  Lang/strings.json           translations
  Private/                    actions (registry/service/task/feature/dns/command), operations, common
  Public/                     status, updates, details, plan/apply/undo, profiles
  Gui/                        WPF (XAML, themes, masonry panel), icon
profiles/                     preset profiles
docs/                         website (landing page + install script)
Tests/Run-Tests.ps1           tests
```

## License

[MIT](LICENSE) – free to use, modify and share; keep the copyright notice.

## Author

**Made by Marko Kosednar** – System Engineer · © 2026
