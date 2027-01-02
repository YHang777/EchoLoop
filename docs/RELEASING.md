# Releasing Take It Back

Two ways for players to get the game:

| Channel | File | Windows warning? |
|---|---|---|
| **Microsoft Store** (main) | `build/EchoLoop.msix` | **None.** The Store signs the package for you. |
| GitHub Releases (extra) | `build/EchoLoop.exe` (one file, no install) | Yes, "Windows protected your PC" (not code-signed). Players click *More info* > *Run anyway*. |

Everything below runs in **PowerShell** from the project folder (`C:\Users\User\EchoLoop`).
If PowerShell refuses to run scripts, start it with
`powershell -ExecutionPolicy Bypass` first.

---

## One-time setup (already done on this PC)

- Godot 4.8 export templates are installed in `%APPDATA%\Godot\export_templates\4.8.stable`.
  On another PC: open the Godot editor > *Editor* > *Manage Export Templates* > *Download and Install*.
- The Windows SDK (for `makeappx`, `makepri`, `signtool`) is installed.
- The version number lives in `project.godot` > `config/version` (now `0.1.0`).
  Raise it before every Store update (the Store refuses the same version twice).
- The icon and Store images come from `tools/make_icons.gd`. To re-render them after
  changing the crew look: `godot --path . --script res://tools/make_icons.gd`

---

## Microsoft Store: first release

### A. Register (free, about 10 minutes plus verification)

1. Go to <https://storedeveloper.microsoft.com> and click **Get started** / **Sign up**.
2. Sign in with your personal Microsoft account.
3. Choose **Individual developer**. Registration is free.
4. Fill in your name and contact details and finish the **identity verification**
   (photo ID + selfie). It can take from minutes to a couple of days.

### B. Reserve the name

5. In Partner Center open **Apps and games** > **+ New product** > **MSIX or PWA app**.
6. Type **Take It Back** and click **Check availability** > **Reserve product name**.

### C. Copy your identity into the build

7. Open the new product > **Product management** > **Product identity**. You'll see three lines:
   - `Package/Identity/Name` (looks like `12345YourName.EchoLoop`)
   - `Package/Identity/Publisher` (looks like `CN=1A2B3C4D-....`)
   - `Package/Properties/PublisherDisplayName` (your name)
8. Build the Store package with **those exact values** (copy-paste, keep the quotes):

   ```powershell
   .\packaging\build_msix.ps1 `
       -IdentityName "12345YourName.EchoLoop" `
       -Publisher "CN=1A2B3C4D-5E6F-7A8B-9C0D-1E2F3A4B5C6D" `
       -PublisherDisplayName "Your Name"
   ```

   Tip: save that command in a text file; you'll reuse it for every update.
   The result is **`build\EchoLoop.msix`**. (The version comes from `project.godot`;
   add `-Version 0.2.0.0` to override. The last number must stay `0`.)

### D. Create the submission

9. Back in Partner Center, on the product page click **Start your submission**.
10. **Pricing and availability**: choose markets (all is fine) and **Free** (or a price).
11. **Properties**: Category **Games**, sub-category e.g. *Action & adventure* or *Puzzle & trivia*.
    - **Privacy policy URL is required** (the game has online play). Use `docs/PRIVACY.md`:
      fill in the `[DATE]`, `[YOUR NAME]`, `[YOUR GITHUB REPO URL]` and `[YOUR EMAIL]`
      placeholders, commit, push, and paste its GitHub link, e.g.
      `https://github.com/<you>/EchoLoop/blob/main/docs/PRIVACY.md`.
      (The repo must be public for the link to work. Or paste the text into a free page,
      e.g. GitHub Pages or a Google Doc shared as "anyone with the link".)
    - Game options: tick **Online multiplayer** / **Online co-op** (2-4 players).
12. **Age ratings**: answer the IARC questionnaire honestly. For Take It Back: cartoon
    characters, no blood, no gore, sneaking/stealing theme, guards that catch you,
    no gambling, no purchases, players can interact online (by direct IP, no chat).
    You'll most likely get a low rating (e.g. PEGI 7 / ESRB Everyone 10+).
13. **Packages**: drag in **`build\EchoLoop.msix`**. Partner Center checks it; if it says
    the identity doesn't match, redo step 8 with the values from step 7.
    - Partner Center will note the **runFullTrust** capability: that's normal for desktop
      games. If asked why, answer: *"Take It Back is a desktop game built with the Godot
      engine; it runs as a standard Win32 full-trust process."*
14. **Store listings** > English:
    - Description (short pitch + features) and a few keywords (co-op, heist, stealth, time loop).
    - **Screenshots**: at least 1, ideally 4+, 1920x1080 or 1366x768 PNG/JPG.
      Ready-made ones are in **`docs/media/`** (e.g. `banner.jpg`, `lobby_4p.jpg`,
      `vault_wheel.jpg`, `tablet_fog.jpg`, `crew_ghost_guard.jpg`).
    - Optional store logos: use `packaging/msix/Assets/StoreLogo.scale-400.png` or
      render a bigger `icon.png`.
15. Click **Submit to the Store**. Certification usually takes 1-3 days; you get an email.
    After it passes, the game appears in the Store and installs with no warning.

### Updates

1. Raise `config/version` in `project.godot` (e.g. `0.1.0` -> `0.2.0`).
2. Run the same build command from step 8.
3. In Partner Center: product page > **Update** (new submission) > **Packages** >
   upload the new `.msix` (remove the old one) > **Submit**.

---

## Test the Store package on your PC (optional)

The Store package itself is unsigned and can't be installed directly. For a local test:

1. `.\packaging\build_msix.ps1 -TestSign`
   This makes **`build\EchoLoop-test.msix`**, signed with a self-made test certificate
   (stored in *your* certificate store, `Cert:\CurrentUser\My`), and exports its public
   half to `build\EchoLoop-test.cer`.
2. Windows only installs it after you trust that certificate, which **needs an admin
   PowerShell** ("Run as administrator"):

   ```powershell
   Import-Certificate -FilePath .\build\EchoLoop-test.cer -CertStoreLocation Cert:\LocalMachine\TrustedPeople
   ```
3. Double-click `build\EchoLoop-test.msix` > **Install**, then start Take It Back from the Start menu.
4. When done: uninstall it from *Settings* > *Apps*, and remove the trust (admin PowerShell):

   ```powershell
   Get-ChildItem Cert:\LocalMachine\TrustedPeople | Where-Object Subject -eq "CN=EchoLoopPlaceholderPublisher" | Remove-Item
   ```

Optional check before submitting: the **Windows App Certification Kit** (admin needed)
runs the same basic tests as the Store:
`& "C:\Program Files (x86)\Windows Kits\10\App Certification Kit\appcert.exe" test -appxpackagepath "$PWD\build\EchoLoop.msix" -reportoutputpath "$PWD\build\wack.xml"`
(or open *Windows App Cert Kit* from the Start menu).

---

## GitHub Releases (single exe)

1. Once: install and log in to the GitHub CLI: `winget install GitHub.cli`, then `gh auth login`.
2. `.\packaging\release_github.ps1` (add `-Draft` to review it on GitHub before it goes public).
   It builds `build\EchoLoop.exe` and creates release `v<version>` with the exe attached and
   notes that explain the SmartScreen warning.

To only build the exe without publishing:
`godot --path . --export-release "Windows Desktop" build/EchoLoop.exe`
(not `--headless`: the shader baker needs a GPU to precompile the shaders into the exe)

---

## Online play and Windows Firewall

The host listens on **UDP port 24680**.

- **Store version**: the package declares a firewall rule for that port, so hosting
  normally works without a prompt.
- **GitHub exe**: the first time a player **hosts**, Windows Firewall asks whether to allow
  Take It Back. They should click **Allow** (private networks is enough for LAN; for internet
  play the host also needs port 24680/UDP forwarded on their router). If they clicked
  *Cancel* by mistake: *Windows Security* > *Firewall & network protection* >
  *Allow an app through firewall* > tick Take It Back.

Joining a game never needs a firewall change.
