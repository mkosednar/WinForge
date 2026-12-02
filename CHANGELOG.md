# Spremembe / Changelog

Seznam sprememb za uporabnike. Opis vsake izdaje na GitHubu in GitLabu se samodejno vzame iz tega
dokumenta (razdelek `## vX.Y.Z`).

## v0.4.6

- Ob zagonu z `irm https://kosednar.eu/winforge | iex` ali z bližnjice se v ozadju ne odpirajo več dodatna okna PowerShell.

**English**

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
