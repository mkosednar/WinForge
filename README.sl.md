<p align="center"><img src="assets/winforge.png" width="96" alt="WinForge"></p>

<h1 align="center">WinForge</h1>

<p align="center"><b>Varno, pregledno in povratno nastavljanje Windows</b><br>
Aplikacije (winget / Chocolatey) · nastavitve · debloat · popravila — vsaka sprememba ima predogled in jo je mogoče razveljaviti.</p>

<p align="center"><b>Izdelal Marko Kosednar</b> · <i>Sistemski inženir</i> &nbsp;|&nbsp; <a href="README.md">English</a></p>

---

WinForge je sodobna alternativa ukazom, kot je `irm christitus.com/win | iex` (WinUtil). Pokriva isto področje – namestitev aplikacij, nastavitve zasebnosti in zmogljivosti, odstranjevanje bloatwara, popravila – a temelji na treh pravilih:

1. **Najprej predogled.** Vidiš vsako vrednost v registru, storitev, opravilo, funkcijo ali paket, ki se bo spremenil (`zdaj: 1 → 0`), preden se karkoli zgodi.
2. **Vse se zabeleži.** Pred vsako spremembo WinForge shrani natančno prejšnje stanje, zato ga en klik v *Zgodovini* povrne – tudi vrednosti, ki prej niso obstajale.
3. **Nič se ne izvede na slepo.** WinForge teče iz lokalnih, pregledljivih datotek (ZIP izdaja + SHA256, po želji podpis Authenticode), ne iz kode, ki jo spletni strežnik pošlje neposredno v skrbniško lupino.

## Glavne lastnosti

| | |
|---|---|
| **293 aplikacij** v 21 kategorijah | brskalniki, Microsoft 365/Teams/OneNote, orodja, varnost, šifriranje, varnostne kopije, oddaljena podpora (TeamViewer, AnyDesk, RustDesk, ISL Light …), omrežje in VPN (FortiClient, OpenVPN, WinBox …), gonilniki (Snappy Driver Installer, orodja Dell/Lenovo/HP), razvoj in DevOps, baze podatkov (pgAdmin, MySQL Workbench, DBeaver, MongoDB Compass …), multimedija, igre … |
| **Dva vira paketov** | **winget** ali **Chocolatey** – preklop v stranski vrstici. Chocolatey je lahko **prenosni** (mapa samo za WinForge, PATH nespremenjen) ali nameščen v sistem. |
| **Preverjanje legitimnosti** | winget: izdajatelj, SHA256 iz manifesta, *Prenesi in preveri* (SHA256 + podpis Authenticode). Chocolatey: moderacija, avtomatski testi, VirusTotal, SHA512 paketa. |
| **Posodobitve** | Nameščene aplikacije pokažejo *Posodobljeno* ali *Posodobitev → različica*; *Prikaži → Posodobitve* + *Označi vse* + *Uveljavi* posodobi vse. |
| **85 nastavitev** | zasebnost, Raziskovalec, videz, zmogljivost, posodobitve, brskalniki (politike Edge/Brave), sistem (tudi zaščita sistema za točke obnovitve), napajanje (hibernacija, Ultimate Performance), omrežje (DNS, prednost IPv4, Teredo, NTP, OpenSSH), Windows funkcije (.NET 3.5, Hyper-V, WSL, Sandbox …), varnost (SMB1, PowerShell 2.0). Vse povratne. |
| **Debloat** | 33 vnaprej nameščenih aplikacij Store (Copilot, novi Outlook, Bing, Xbox …) z oznako tveganja. |
| **Popravila in plošče** | SFC, DISM, ponastavitev Windows Update, ponovna registracija odjemalca WSUS, iskanje posodobitev (wuauclt / UsoClient), popravilo tiskalne vrste (Print Spooler), ponastavitev omrežja, čiščenje diska, popravilo winget … ter 26 klasičnih konzol (gpedit, MMC, regedit …) kot gumbi z enim klikom. |
| **Informacije o sistemu** | En klik: model, serijska številka, BIOS/UEFI, Secure Boot, CPU/RAM/GPU/diski, izdaja in aktivacija Windows, ključ izdelka in OEM (skrita do *Pokaži ključ*), Office, uporabnik/domena/Entra ID, omrežje, Defender/požarni zid/BitLocker/TPM, čakajoč ponovni zagon. Kopiranje ali shranjevanje v HTML/TXT; javni IP na zahtevo. |
| **Profili** | JSON profili za ponovljive namestitve (*Osnovno*, *Razvijalec*, *Igralec*, *Ustvarjalec*, *Pisarna*, *IT/Admin*), uporabni tudi iz ukazne vrstice. |
| **Vmesnik** | Podroben seznam ali gumbi v slogu WinUtil (masonry), temna/svetla tema, **slovenščina / angleščina** (preveden tudi dnevnik), prilagojen manjšim zaslonom. |

## Hiter začetek

Odpri PowerShell in zaženi:
```powershell
irm https://kosednar.eu/winforge | iex
```
Ukaz prenese zadnjo izdajo z GitHuba, preveri SHA256 (in podpis) in **WinForge zažene brez namestitve**: iz začasne mape, ki jo lahko spreminjajo le skrbniki in se po zaprtju pobriše. Brez bližnjic, na računalniku ne ostane nič – primerno za računalnike uporabnikov. Varnostne kopije za razveljavitev in dnevniki ostanejo v `%ProgramData%\WinForge`.

Trajna namestitev na lasten računalnik (`%LOCALAPPDATA%\WinForge`), po želji z bližnjicama na namizju in v meniju Start:
```powershell
& ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install
& ([scriptblock]::Create((irm https://kosednar.eu/winforge))) -Install -Shortcut
```
Če želiš skripto najprej pregledati, jo prenesi z `irm https://kosednar.eu/winforge -OutFile winforge-install.ps1`.

**Ročna namestitev:**

1. Prenesi zadnjo **WinForge.zip** z [Releases](../../releases/latest) in jo preveri:
   ```powershell
   (Get-FileHash .\WinForge.zip -Algorithm SHA256).Hash   # primerjaj z WinForge.zip.sha256
   ```
2. Razširi in dvoklikni **`Start-WinForge.cmd`** (zaprosi za skrbniške pravice; brez njih WinForge deluje samo v načinu predogleda).
3. Po želji – bližnjici na namizju in v meniju Start z ikono WinForge:
   ```powershell
   .\Start-WinForge.ps1 -CreateShortcut
   ```

Zahteve: Windows 10 1809+ ali Windows 11, Windows PowerShell 5.1 (vgrajen), winget (*App Installer*) za vir winget.

### Običajen potek
1. Izberi stran (*Aplikacije, Nastavitve, Debloat, Popravila*) in pogled **Gumbi** ali **Podrobno**.
2. Filtriraj s **Kategorija** in **Prikaži** (*Vse, Izbrano, Nameščeno, Ni nameščeno, Posodobitve, Za čisto namestitev, Priporočeno*), nato **Označi vse** (Ctrl+A, preklopi v *Odznači vse*) – ali označi sam.
3. Klikni element za **podrobnosti** (različice, izdajatelj, kontrolne vsote, podpis, natančne spremembe registra).
4. **Predogled** → **Uveljavi** (najprej se ustvarita točka obnovitve in lastna varnostna kopija WinForge).
5. **Zgodovina** → *Razveljavi izbrano* povrne prejšnje stanje.

### Ukazna vrstica / avtomatizacija
```powershell
.\Start-WinForge.ps1 -ProfilePath .\profiles\it-admin.json -WhatIf   # samo predogled
.\Start-WinForge.ps1 -ProfilePath .\profiles\it-admin.json           # uveljavi

Import-Module .\src\WinForge\WinForge.psd1
Get-WFTweakStatus | Format-Table
Get-WFAppUpdates
Invoke-WFApply -Tweaks privacy.telemetry -Apps 7zip.7zip -WhatIf
Get-WFBackup ; Restore-WFBackup -Id 20261201-174500
```

## Kaj se da razveljaviti

| Sprememba | Razveljavitev |
|---|---|
| Vrednosti v registru | Natančna prejšnja vrednost **in tip** ali izbris, če je prej ni bilo (prazni ključi se odstranijo) |
| Storitve / načrtovana opravila | Prejšnji način zagona / stanje |
| Windows funkcije | Prejšnje stanje (vklopljeno/izklopljeno) |
| DNS | Prejšnji strežniki vsake kartice ali DHCP |
| Nastavitve z ukazi (hibernacija, načrt napajanja, Teredo, NTP, OpenSSH …) | Njihov ukaz za razveljavitev |
| Nameščene aplikacije | `winget uninstall` / `choco uninstall` (z virom, s katerim so bile nameščene) |
| Posodobitve aplikacij, odstranjeni Appx paketi | Ni samodejno (ni vračanja na starejšo različico; Appx ponovno iz trgovine) |
| Prenosni Chocolatey | Mapa se izbriše |

## Namerno ni vključeno

Nekatere možnosti WinUtila so izpuščene ali nadomeščene z varnejšimi, povratnimi različicami:
- **Prisilna odstranitev Edge / OneDrive, dodajanje seznamov tretjih oseb v `hosts`, pravila `icacls` deny, izklop BitLockerja** – težko povratno ali tvegano. WinForge ponuja povratne politike (npr. *Edge brez navlake*).
- **Skripte za aktivacijo Windows/Office** (npr. `get.activated.win`) – obidejo Microsoftovo licenciranje. WinForge odpre le *Nastavitve → Aktivacija* za tvojo lastno licenco.

## Varnost

- WinForge zaklene `%ProgramData%\WinForge` (SYSTEM/Administratorji poln dostop, Uporabniki samo branje). Privzeto lahko vsak uporabnik ustvarja datoteke v podmapah `ProgramData`, WinForge pa od tam s skrbniškimi pravicami bere varnostne kopije in zaganja `choco.exe`.
- Razveljavitev briše mape samo znotraj te mape, zato ponarejena varnostna kopija ne more izbrisati ničesar drugega.
- Prenosni Chocolatey se sprejme le, če se SHA512 paketa ujema z uradnim API-jem **in** ima `choco.exe` veljaven podpis *Chocolatey Software, Inc*.
- Ukazi v katalogu prihajajo izključno iz datotek kataloga v izdaji – nikoli iz uporabniškega vnosa ali omrežja.

## Prilagajanje

Vse so podatki:
- `src/WinForge/Catalog/apps.json` – aplikacije (`id` = winget ID; neobvezno `winget` ali `""`, `choco`, `homepage`, `essential`, `recommended`)
- `src/WinForge/Catalog/tweaks.json` – nastavitve z akcijami `registry`, `service`, `task`, `feature`, `dns`, `command`
- `src/WinForge/Catalog/debloat.json`, `repairs.json` – Appx paketi, popravila in plošče
- `src/WinForge/Lang/strings.json` – vsa besedila (SL/EN)
- `src/WinForge/branding.json` – podpis avtorja (SL/EN)

## Razvoj

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File .\Tests\Run-Tests.ps1   # testi (brez Pesterja)
.\Build-Release.ps1                                  # dist\WinForge.zip + .sha256
.\Build-Release.ps1 -CertificateThumbprint <thumb>   # + podpis Authenticode
.\tools\New-WinForgeIcon.ps1                          # ponovno ustvari ikono
```

Izdaje: oznaka `v*` na GitHubu zgradi `WinForge.zip` + SHA256. Projekt je zrcaljen tudi na GitLab: s skrivnostjo `GITLAB_TOKEN` (žeton projekta GitLab, vloga Maintainer, pravici `api` in `write_repository`) se vsaka sprememba na `main` in vsaka oznaka samodejno prenese na GitLab (*GitLab mirror*), vsaka izdaja pa se ustvari tudi na GitLabu, s povezavami na datoteke na GitHubu. Starejše oznake: *Actions → GitLab release → Run workflow*.
Datoteke `.ps1/.psm1/.psd1` morajo biti shranjene kot **UTF-8 z BOM** (Windows PowerShell 5.1); `Build-Release.ps1` to uredi samodejno.

## Licenca

[MIT](LICENSE) – prosta uporaba, spreminjanje in deljenje; ohraniti je treba obvestilo o avtorskih pravicah.

## Avtor

**Izdelal Marko Kosednar** – sistemski inženir · © 2026
