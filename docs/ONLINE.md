# Playing online

Echo Loop has two ways to play together. Both run the same deterministic lockstep
(`scripts/net.gd`), with the same version check and the same anti-abuse rules
([SECURITY.md](SECURITY.md)).

- **Room codes**: the main way. No router setup, nothing to forward.
- **Direct IP**: same Wi-Fi, or the advanced option over the internet. See below.

## Room codes (recommended)

No router setup, no IP addresses, no Epic account.

1. **Host:** title screen, then **Play online**, then **Host a room**. After "Connecting to Epic…"
   you see a big code such as `K7Q-4MX`. Press **Copy room code** (or Ctrl+C; only the code goes
   on the clipboard) and send it to your friends in any chat app. Then pick **Open the crew lobby**.
2. **Friends (up to 3):** **Play online**, then **Join with code**. Type the code or paste it
   with Ctrl+V (gamepad: Y). Case, spaces and the dash don't matter. O reads as
   0, I or L as 1.
3. Everyone lands in the crew lobby as usual. Joiners press Enter when ready, and the host
   picks the heist.

How it works: the room is an Epic Online Services lobby (4 players max). The traffic is
Epic P2P: a direct connection when the two routers allow it, otherwise Epic's relay servers.
Each PC signs in anonymously with a device ID. Details, the plugin and licence facts:
[EOS_PLAN.md](EOS_PLAN.md).

What the messages mean:

| Message | What to do |
| --- | --- |
| Online rooms unavailable in this build | This copy has no EOS credentials (for example a development build). Use Direct IP. |
| No internet connection, or Epic didn't answer | Check the connection and try again. |
| Room … not found | Typo in the code, or the host closed the room. Ask for a new code. |
| Room … is full | 4 players are already in. |
| A different version of Echo Loop | Everyone needs the same game version. Update and retry. |
| Epic Online Services is unavailable right now | Epic outage. Try later, or use Direct IP. |

## Your player name

The first time you host or join (room code or Direct IP) the game asks for the name your crew
sees: 1-16 characters, or **Random** (TAB, gamepad **Y**, or the Random button on a phone)
for a cute one. Change it later with the name pill at the top right of **Play online** (or N).
It is saved in `settings.cfg` (`[profile] name`) on your device.

Online, the name is shown wherever a seat would otherwise read "Player B": the walkable and 2D
crew lobbies, the name tag over each crewmate, the event feed ("Pip grabbed the vase"), the
rescue marker ("Free Pip"), the fail card, echo notes, the loadout and wardrobe panels and the
results' CARRIED OUT row. The host checks every name (no control or invisible characters, no
copying another seat's name or "Host"). Names are presentation only: the simulation, its
hashes and replays never see them. Offline and local co-op keep "Player A" / "Player B".

# Direct IP (LAN / advanced)

The host's PC is the server and friends connect to its address. Use it on the **same Wi-Fi**,
or over the internet when room codes aren't available. On the title screen pick **DIRECT IP**
(or Play online, then Direct IP (advanced)), then **Host by IP** or **Join by IP**. The same
guide is in the game: press **F1** (gamepad **Y**) on the host or join screen.

## 1. Same Wi-Fi

1. The host picks **Host by IP**. The **Invite your crew** card beside the lobby shows a
   **Same Wi-Fi** address, like `192.168.1.20`.
2. The host presses **C** (gamepad **X**) to copy the address (only the address goes on the
   clipboard) and sends it, or just reads it out.
3. Friends pick **Join by IP**, paste it with **Ctrl+V** (gamepad **RB**) or type it, and press
   **Enter**. The join box accepts `ip`, `ip:port`, `[ipv6]:port`, a hostname or the whole invite.

## 2. Over the internet (advanced)

When you host, Echo Loop asks **your own router** to open UDP port **24680** on a background
thread: UPnP first, then PCP and NAT-PMP (many routers that lack UPnP speak one of these).
PCP / NAT-PMP leases last 2 hours and are renewed while you host; every mapping is removed when
you stop hosting or quit. While the router answers, the card says:

| Card says | Meaning |
|---|---|
| *Checking your router…* | Still asking. Same Wi-Fi already works. |
| *Ready: port opened automatically* | Press **I** (gamepad **RB**) to copy the Internet address and send it to friends you trust. |
| *Needs port forwarding (UDP 24680)* | The router said no or doesn't support UPnP: see 3 or 4 below. |
| *Your provider blocks direct hosting* | Your router's own address is private or carrier-grade NAT (`100.64.0.0/10`): nobody can reach you directly. Use a virtual LAN (4). |
| *Automatic setup is off* | Turn on **Settings > Gameplay > Online > Open port automatically (UPnP)**. |

Then a **connection check** runs in the background and the card shows one verdict and one fix
(**K** / gamepad **RS**: *Check again*):

| Verdict | Meaning and fix |
|---|---|
| *Friends can join* | The port is open and confirmed (your router's outside address matches your public address, or a hairpin probe came back). The fix line says how it was opened (UPnP, PCP or NAT-PMP). |
| *Probably works* | The port is open but couldn't be confirmed. If a friend can't connect, use a room code. |
| *Friends can't reach you* | No port opened, or carrier-grade NAT (your internet is shared with other homes). Use a **room code** (Epic's relay works on any connection), or turn on UPnP in your router. |
| *Couldn't check* | You seem to be offline. |

The check: the router's answer above, your public address from one STUN request, carrier-grade
NAT detection (the router's outside address is private, `100.64.0.0/10`, or not your public
address) and a hairpin probe through a short-lived test port. Many routers don't hairpin, so a
probe that doesn't come back only means "not confirmed". Windows Firewall isn't checked: allow
Echo Loop when Windows asks.

Press **P** (gamepad **LB**) to hide your public address while streaming; copying still works.

## 3. Port forwarding (if automatic setup fails)

Turn on UPnP in your router's settings and host again, or forward **UDP 24680** to your
**Same Wi-Fi** address on the router's settings page. Pages differ by brand: search
"port forwarding" with your router's name.

## 4. Virtual LAN (no router access, or the provider blocks hosting)

Everyone installs the same free virtual LAN app (**Tailscale**, **ZeroTier** or **Radmin VPN**)
and joins one network. Then play as if on the same Wi-Fi: friends join the host's virtual LAN
address (Tailscale: `100.x.y.z`).

## 5. Troubleshooting

- **Firewall:** the first time you host, Windows may ask about the firewall. Choose **Allow**
  for Echo Loop (private networks at least).
- **Same version:** everyone needs the same version. A joiner with another version is told
  which versions differ.
- **Crew is full:** a crew is up to 4 players.
- **No answer:** after 15 s the join screen gives up and says so. Check the address, that the
  host is still in their crew lobby, and (over the internet) that the port is open.

## Privacy

- **STUN:** only when you host by IP, Echo Loop sends one STUN Binding Request (a 20-byte packet
  with no personal data) to a public STUN server (`stun.l.google.com:19302`, or
  `stun.cloudflare.com:3478` if that fails) to learn your public address. Like any internet
  packet it comes from your address; nothing else is sent. Room codes, Same Wi-Fi play and
  joining never contact it.
- Otherwise the public address on the card comes from **your own router** (UPnP
  `GetExternalIPAddress`, PCP or NAT-PMP), never a "what is my IP" website.
- Addresses are shown only on the host's own screen, and only go on the clipboard when the host
  presses copy. Joiners never see the host's other addresses.
- Port mapping and the check are skipped in tests, bot runs, headless runs and with
  `-- --no-upnp`; the check (STUN) alone with `-- --no-netcheck`. The **Open port
  automatically** setting turns off all three mapping methods.

## For developers

- `scripts/online_help.gd` (`OnlineHelp`): the worker thread, the invite card, paste, the join
  timeout and the guide. Self-contained: a room-code flow can sit above it.
- `scripts/net_check.gd` (`NetCheck`): UPnP / PCP / NAT-PMP mapping, default-gateway lookup
  (`route print` / `ip route` / `route -n get default`, captured with no console window), STUN,
  hairpin and the pure `verdict()`. Packets, parsers and the verdict table are covered offline by
  `tests/netcheck_test.gd`; `tests/netcheck_live.gd -- --live` probes the real network by hand.
- `OnlineHelp.parse_address()` / `OnlineHelp.invite()` are covered by `tests/online_test.gd`;
  screenshots: `tests/online_shots.gd`.
- Nothing here touches the lockstep simulation, the version handshake or the anti-cheat in
  `scripts/net.gd` (see [SECURITY.md](SECURITY.md)).

### Room codes and the transport seam

- Transport seam: `Net.host_with(peer, kind, on_close)` and `Net.join_with(...)` take any
  `MultiplayerPeer`. `host()` / `join()` are the ENet versions. A Steam build can pass a
  `SteamMultiplayerPeer` the same way.
- Credentials: `eos_credentials.cfg` (gitignored, template `eos_credentials.example.cfg`).
  Never commit it.
- Tests: `tests/online_rooms_test.gd` (codes + UI, no network), `tests/net4.ps1` and
  `tests/net_exploit.ps1` (ENet lockstep + abuse), `tests/eos_smoke.ps1` (room code over EOS;
  skips without credentials).
