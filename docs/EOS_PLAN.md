# Online rooms with Epic Online Services (EOS)

Players host a room, get a short code (for example `K7Q-4MX`) and send it to friends. The
friends type the code and join. Nobody needs an Epic account and nobody has to forward a
port. Direct IP over ENet stays for LAN play, as an advanced fallback, and for the tests.

Status: the code is in place. It has **not** been tested against Epic's servers yet,
because no credentials exist yet. Without credentials the game runs as before: "Play online"
shows "Online rooms unavailable in this build" and offers Direct IP.

## 1. How it works

| Part | What it does | Where |
| --- | --- | --- |
| Login | EOS Connect with a **Device ID**: anonymous, no Epic account, no browser. One ProductUserId per Windows user account. | `scripts/eos_transport.gd` `ensure_ready()` |
| Room | An **EOS lobby** with a maximum of 4 members. Its `code` attribute is the room code. It also holds `host` (the host's ProductUserId), `proto` (`Net.PROTOCOL`) and `ver`. | `host_room()` |
| Join | The game searches lobbies by `code`. It checks `proto` and free slots, joins the lobby, then connects P2P to the lobby owner. | `join_room()` |
| Traffic | **EOS P2P** through `EOSGMultiplayerPeer`, a Godot `MultiplayerPeer`. It handles NAT traversal and falls back to Epic's relays. | handed to `Net.host_with()` / `Net.join_with()` |
| Lockstep | Unchanged. `net.gd` runs on `SceneMultiplayer` and doesn't care which peer it gets. The version handshake, flood limits, staller kicks and all checks are the same as on ENet. | `scripts/net.gd` |
| Codes | 6 characters of Crockford base 32 (no I, L, O or U). Typing ignores case, spaces and dashes, reads O as 0 and I or L as 1, and accepts paste. | `scripts/room_code.gd` |
| UI | Play online leads to Host a room, Join with code, or Direct IP (advanced). | `scripts/online_rooms.gd` |

The plugin's helper nodes (`EOSGRuntime`, `HPlatform`, `HAuth`, `HLobbies`) are **not**
project autoloads. `eos_transport.gd` adds them under `/root` the first time someone opens
a room, so a normal start-up and the headless tests never start EOS. Nothing outside
`eos_transport.gd` (which is loaded with `load()` only when `RoomCode.available()`) uses the
plugin's classes.

The EOS overlay is switched off (`PlatformFlags.DisableOverlay`). Anonymous login and
lobbies/P2P do not need it, so there is no EOS bootstrapper or redistributable installer.
That is what makes the same build work on the MS Store and on Steam.

## 2. The plugin (facts checked 2026-12-23)

- **Epic Online Services Godot (EOSG)** by 3ddelano: <https://github.com/3ddelano/epic-online-services-godot>
- Version **3.1.0** (released 2026-12-17), file `epic-online-services-godot-windows-705827e9….zip`, downloaded from the official GitHub releases page.
- Godot **4.2+** (`compatibility_minimum = 4.2`). It loads in Godot 4.8 and the classes register (checked with `--import` and a headless run).
- Licence: **MIT** (`addons/epic-online-services-godot/LICENSE.md`).
- Includes `EOSGMultiplayerPeer` (P2P, `create_server(socket)` / `create_client(socket, remote_product_user_id)`) and lobbies (`HLobbies`, `HLobby`).
- **The release zip includes the EOS SDK binary** `EOSSDK-Win64-Shipping.dll` (EOS SDK 1.20.1.2, Authenticode-signed by Epic Games Inc., signature valid). You do **not** need to download the SDK from the portal to run the game. The SDK download (Epic login) is only needed to build the plugin from source, or to get the **Dev Auth Tool** for testing two copies on one PC.
- Copied into the repo: `addons/epic-online-services-godot/` without `csharp/` and `android/` and without the 24 MB `.pdb`. That leaves `bin/windows/` (libeosg debug + release, EOSSDK-Win64-Shipping.dll, x64/xaudio2_9redist.dll, signed by Microsoft) plus the GDScript helpers. Windows only: other platforms need their folder from the release zip.

**The binaries in `bin/` are NOT committed** (the repo is public and the EOS SDK licence's redistribution terms weren't confirmed). On a fresh clone, download EOSG 3.1.0 from the official GitHub releases page and copy `addons/epic-online-services-godot/bin/windows/` from the zip; the hashes below let you verify it. Without them the game runs with Direct IP only.

SHA-256 of the expected binaries:

```
b3424fefc43acee976e6e507c3d2ab3cdbe3e73ec55175956f05a6baf9622c2d  EOSSDK-Win64-Shipping.dll
433485a30952bad90b5e085b39323beb50e8f6156aa2b33580054d307d7447d2  libeosg.windows.template_debug.dev.x86_64.dll
a08bf8e35830c4d10d47c353cd19c3961e55751215120a9810c9e32b1787b5d0  libeosg.windows.template_release.x86_64.dll
```

### Licence and redistribution (EOS SDK)

- EOS is free to use: "the vast majority of our services ... without royalty or hosting fees" (<https://onlineservices.epicgames.com/licensing>). The plugin README says "EOS is free for any game, on any store", and EOS is cross-store by design.
- The EOS SDK is covered by the **Epic Online Services Developer Agreement** (<https://onlineservices.epicgames.com/services/terms/agreements>). You accept it when you create the organisation in the Developer Portal. Its restrictions say the SDK may be used **only with your video games**. It may not be combined with code under a licence that would put the SDK under other terms (copyleft). MIT (the plugin) and Godot (MIT) are fine.
- **UNVERIFIED:** the exact clause that allows shipping `EOSSDK-Win64-Shipping.dll` inside a commercial game. The agreement page needs a login and could not be read here. Shipping the DLL next to the game's exe is how every EOS game on Steam works, and the plugin's public releases ship it too. **Read section 2 (licence grant) of the agreement when you accept it in the portal.**
- **UNVERIFIED:** whether committing the DLL to a *public* GitHub repo (outside a game) is fine under the agreement. The plugin's own public releases do the same. If you want to be strict, add `addons/epic-online-services-godot/bin/` to `.gitignore` and get the zip from the release URL above (check the SHA-256 values).

### MSIX (MS Store) and Steam

- The game is a `runFullTrust` desktop app, so the DLLs load next to the exe like in any Win32 app. EOS writes its cache to `user://eosg-cache` (the package's AppData, which is virtualised but allowed). The overlay/bootstrapper (which wouldn't suit MSIX) is off.
- **UNVERIFIED:** an end-to-end run inside an installed MSIX. Test it with `packaging/build_msix.ps1 -SelfSign` once credentials exist.
- Steam: the same DLLs and the same credentials file next to the exe. EOS lobbies and P2P are independent of Steam. Later the Steam build can swap the peer for a `SteamMultiplayerPeer` through the same seam (`Net.host_with()` / `Net.join_with()`) if Steam lobbies are preferred.

## 3. What you must do in the Epic Developer Portal

Free; needs an Epic Games account. Menu names may differ a little. Check against the portal.

1. Open <https://dev.epicgames.com/portal> and sign in with your Epic account.
2. **Create an organisation**: enter its name (for example your studio name) and accept the **EOS Developer Agreement**. Read the licence section, see above.
3. **Create a product**: Create product, then name it `Take It Back`. The portal creates the sandboxes (Dev, Stage, Live) and a deployment for each.
4. Open the product, then **Product Settings**, then the **Clients** tab (some portal versions call it "Client Credentials").
5. **Add a client policy**:
   - Name: `EchoLoop game client`.
   - Type: **Peer2Peer** if the list offers it. Otherwise choose **Custom policy** and allow only: **Connect** (login), **Lobbies** (create, join, search, update), **P2P**. Keep "User required" **on**. Don't allow anything else (stats, storage, sanctions...): the client secret ships with the game.
   - **UNVERIFIED:** the exact policy-type names in today's portal.
6. **Add a client**: name `EchoLoop`, policy = the one from step 5. Note the **Client ID** and **Client Secret**.
7. Open **Product Settings > SDK Download & Credentials** (or the product's home page). Note the **Product ID**, plus the **Sandbox ID** and **Deployment ID** of the sandbox you'll use. Use **Dev** while testing and **Live** for the release; they have different IDs.
8. Epic Account Services and a brand review are **not** needed: players never sign in with Epic (Device ID only).
9. In the project folder, copy `eos_credentials.example.cfg` to **`eos_credentials.cfg`** and paste the five values. The file is gitignored: **never commit it**, the repo is public. Start the game: "Play online" now offers Host a room and Join with code.

Where the game looks for `eos_credentials.cfg`, first found wins: next to the exe (packaged builds), the project folder (development), then `user://`. `packaging/build_msix.ps1` copies it into the package when it exists and warns when it doesn't. `export_presets.cfg` keeps it out of the `.pck`.

Note: anyone can pull the client ID and secret out of a shipped game. That is expected for EOS game clients. The client policy (step 5) is what limits them.

## 4. Testing once you have credentials

- **Two PCs**, the best test: start the game on both. On the first, choose Play online, Host a room. On the second, choose Join with code and type the code. Or run `tests/eos_smoke.gd` on both (`-- host` / `-- join`) and copy `%TEMP%\echoloop_eos_code.txt` across.
- **One PC**: two copies share the Device ID (= the same player), so the second can't join. Use the **Dev Auth Tool** from the EOS SDK download (portal: SDK Download & Credentials, then `SDK/Tools/EOS_DevAuthTool`). Start it on port 4545, log in two Epic accounts as `Player1` / `Player2`, then run `powershell -ExecutionPolicy Bypass -File tests\eos_smoke.ps1 -DevAuth localhost:4545`. The Dev Auth login needs Epic Account Services set up for the product. **UNVERIFIED** whether Device ID-only products accept it. A second Windows user account on the same PC is the other option.
- `tests/eos_smoke.gd`: the host makes a room and writes the code. The joiner joins by code. Both play the scripted 2-player heist over EOS P2P and must end with the same world hash as offline (the same check as `net_test.gd`). Without credentials it prints `SKIP` and passes.

## 5. Errors the player can see

No internet or Epic not answering. The build's credentials refused (wrong IDs or client policy). Epic busy (rate limit). Epic unavailable. Room not found (wrong code or room closed). Room full (4 players). Version mismatch (from the lobby's `proto`, and again from the version handshake in `net.gd`). The host gone. Each one comes with a plain next step, and Direct IP stays one click away.
