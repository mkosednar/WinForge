# Spremembe / Changelog

Seznam sprememb za uporabnike. Opis vsake izdaje na GitHubu in GitLabu se samodejno vzame iz tega
dokumenta (razdelek `## vX.Y.Z`).

## v0.5.2

- Pogled **Gumbi**: vsaka kategorija je čez celo širino, gumbi so v enotni mreži stolpcev – brez praznih polj, vse poravnano.
- **Sistem**: kartice v isti vrstici so enako visoke.

**English**

- **Tiles** view: every category spans the full width with buttons in a uniform column grid – no empty gaps, everything aligned.
- **System**: cards in the same row have the same height.

## v0.5.1

- **21 novih aplikacij** (skupaj 393): ownCloud, GOM Player, MusicBee, MediaMonkey, Winamp, FastStone Image Viewer, CutePDF Writer, Apache OpenOffice, Evernote, Google Earth Pro, NVDA, ImgBurn, RealVNC Server, Open-Shell, Glary Utilities, Trillian, Avira Free Security, Eclipse IDE in Temurin JDK 8/11/17.

**English**

- **21 new apps** (393 in total): ownCloud, GOM Player, MusicBee, MediaMonkey, Winamp, FastStone Image Viewer, CutePDF Writer, Apache OpenOffice, Evernote, Google Earth Pro, NVDA, ImgBurn, RealVNC Server, Open-Shell, Glary Utilities, Trillian, Avira Free Security, Eclipse IDE and Temurin JDK 8/11/17.

## v0.5.0

- **79 novih aplikacij** (skupaj 372), med njimi Zen Browser, Proton Mail/Pass/Drive, Cursor, Zed, Python 3.14, Node.js, Rust, uv, Visual Studio 2026, Amazon Corretto, PDF-XChange Editor, PDFgear, Jellyfin, Plex, Sunshine, Mullvad VPN, Cloudflare WARP, Files, Total Commander, StartAllBack, TranslucentTB, O&O ShutUp10++, NTLite, DISMTools in orodja Sysinternals (RDCMan, PsTools, TCPView, Autologon).
- **42 novih nastavitev** (vse povratne, skupaj 127), med njimi: onemogoči rezervirani prostor (sprosti 7–10 GB), telemetrija Microsoft Office, Edge in Chrome brez funkcij AI, Click to Do in AI v Slikarju izklopljeni, Defender blokira neželene programe (PUA) in zaščita omrežja, zaščita LSA, onemogoči AutoPlay, onemogoči hitri zagon, strojno pospešeno razporejanje GPE, sekunde na uri, kompakten Raziskovalec, Klepet/Teams skrit iz opravilne vrstice, klasični Outlook brez samodejne selitve.
- **Debloat: 51 novih aplikacij** (skupaj 84): dodatne Microsoftove (Bing, Sway, Pošta in Koledar, novi Teams …), vnaprej nameščene aplikacije tretjih oseb (Spotify, Netflix, Disney+, TikTok, Candy Crush …) in dodatki proizvajalcev (HP, Dell, Acer, Samsung).
- Ob zagonu z `irm https://kosednar.eu/winforge | iex` ali z bližnjice se v ozadju ne odpirajo več dodatna okna PowerShell.

**English**

- **79 new apps** (372 in total), including Zen Browser, Proton Mail/Pass/Drive, Cursor, Zed, Python 3.14, Node.js, Rust, uv, Visual Studio 2026, Amazon Corretto, PDF-XChange Editor, PDFgear, Jellyfin, Plex, Sunshine, Mullvad VPN, Cloudflare WARP, Files, Total Commander, StartAllBack, TranslucentTB, O&O ShutUp10++, NTLite, DISMTools and Sysinternals tools (RDCMan, PsTools, TCPView, Autologon).
- **42 new tweaks** (all reversible, 127 in total), including: disable reserved storage (frees 7–10 GB), Microsoft Office telemetry, Edge and Chrome without AI features, Click to Do and Paint AI off, Defender blocks unwanted apps (PUA) and network protection, LSA protection, disable AutoPlay, disable Fast Startup, hardware-accelerated GPU scheduling, seconds in the clock, compact File Explorer, Chat/Teams hidden from the taskbar, classic Outlook without automatic migration.
- **Debloat: 51 new apps** (84 in total): more Microsoft apps (Bing, Sway, Mail and Calendar, new Teams …), preinstalled third-party apps (Spotify, Netflix, Disney+, TikTok, Candy Crush …) and manufacturer extras (HP, Dell, Acer, Samsung).
- Starting with `irm https://kosednar.eu/winforge | iex` or from a shortcut no longer opens extra PowerShell windows in the background.

## v0.4.5

- Preglednejši pogled **Gumbi**: skupine so razporejene brez velikih praznih prostorov.

**English**

- Cleaner **Tiles** view: groups are arranged without large empty gaps.

## v0.4.4

- **Sistem**: ključ OEM (v BIOS/UEFI) je ob **Pokaži ključ** jasno prikazan oziroma skrit; delni ključi so označeni kot »zadnjih 5 znakov«.

**English**

- **System**: the OEM key (in BIOS/UEFI) is clearly shown or hidden with **Show key**; partial keys are labelled "last 5 characters".

## v0.4.3

- Opozorilo, ko na sistemskem disku pred namestitvijo ali posodobitvijo zmanjkuje prostora.
- Ob neuspeli namestitvi WinForge razloži najpogostejše vzroke.

**English**

- Warning when the system drive is almost full before installs or updates.
- When an install fails, WinForge explains the most common causes.

## v0.4.2

- Odpravljeno sesutje, ko filter ne pokaže nobenega elementa; okno ostane odprto tudi ob nepričakovani napaki.
- Nova nastavitev **Vklopi zaščito sistema (točke obnovitve)**.

**English**

- Fixed a crash when a filter shows no items; the window stays open on unexpected errors.
- New tweak **Turn on System Protection (restore points)**.

## v0.4.1

- Hitrejši zagon.
- WinForge se privzeto zažene **brez namestitve** in brez bližnjic; trajna namestitev s `-Install`.
- Odpravljena napaka pri uveljavitvi ene same spremembe.

**English**

- Faster startup.
- WinForge runs **without installing** and without shortcuts by default; permanent install with `-Install`.
- Fixed applying a single change.

## v0.4.0

Prva javna izdaja.

- **Aplikacije** prek winget ali Chocolatey, s podatki o izdajatelju, SHA256 in podpisu; posodobitve z enim klikom.
- **Nastavitve**, **Debloat** in **Popravila** – vsaka sprememba ima predogled in jo lahko razveljaviš v **Zgodovini**.
- **Sistem**: strojna oprema, licenci Windows in Office, ključi, uporabnik, omrežje in varnost; poročilo kopiraš ali shraniš.
- Profili (Osnovno, Pisarna, IT/Admin …), slovenščina in angleščina, temna in svetla tema.
- Kratek ukaz za zagon: `irm https://kosednar.eu/winforge | iex`

**English**

First public release.

- **Apps** via winget or Chocolatey, with publisher, SHA256 and signature details; one-click updates.
- **Tweaks**, **Debloat** and **Repairs** – every change has a preview and can be undone in **History**.
- **System**: hardware, Windows and Office licences, keys, user, network and security; copy or save the report.
- Profiles (Basic, Office, IT/Admin …), Slovenian and English, dark and light theme.
- Short run command: `irm https://kosednar.eu/winforge | iex`
