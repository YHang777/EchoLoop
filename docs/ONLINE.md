# Playing online: direct IP (LAN / advanced)

This is the guide to Echo Loop's **direct IP** play: the host's PC is the server and friends
connect to its address. It is always the way to play on the **same Wi-Fi**. Over the internet it
is the **advanced** option (a room-code flow that needs no setup is planned to sit above it).
The same guide is in the game: press **F1** (gamepad **Y**) on the host or join screen, or on
**HOST ONLINE** / **JOIN ONLINE** on the title screen.

## 1. Same Wi-Fi

1. The host picks **HOST ONLINE**. The **Invite your crew** card beside the lobby shows a
   **Same Wi-Fi** address, like `192.168.1.20`.
2. The host presses **C** (gamepad **X**) to copy an invite (`Join my Echo Loop crew: 192.168.1.20`)
   and sends it, or just reads the address out.
3. Friends pick **JOIN ONLINE**, paste it with **Ctrl+V** (gamepad **RB**) or type it, and press
   **Enter**. The join box accepts `ip`, `ip:port`, `[ipv6]:port`, a hostname or the whole invite.

## 2. Over the internet (advanced)

When you host, Echo Loop asks **your own router** to open UDP port **24680** (UPnP) on a
background thread, and closes it again when you stop hosting or quit. The card says:

| Card says | Meaning |
|---|---|
| *Checking your router…* | Still asking. Same Wi-Fi already works. |
| *Ready: port opened automatically* | Press **I** (gamepad **RB**) to copy the Internet invite and send it to friends you trust. |
| *Needs port forwarding (UDP 24680)* | The router said no or doesn't support UPnP: see 3 or 4 below. |
| *Your provider blocks direct hosting* | Your router's own address is private or carrier-grade NAT (`100.64.0.0/10`): nobody can reach you directly. Use a virtual LAN (4). |
| *Automatic setup is off* | Turn on **Settings > Gameplay > Online > Open port automatically (UPnP)**. |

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

- Echo Loop never sends your IP address to any server. The public address on the card comes
  only from **your own router** (UPnP `GetExternalIPAddress`), never a "what is my IP" website.
- Addresses are shown only on the host's own screen, and only go on the clipboard when the host
  presses copy. Joiners never see the host's other addresses.
- UPnP is skipped in tests, bot runs, headless runs and with `-- --no-upnp`.

## For developers

- `scripts/online_help.gd` (`OnlineHelp`): UPnP worker thread, the invite card, paste, the join
  timeout and the guide. Self-contained: a room-code flow can sit above it.
- `OnlineHelp.parse_address()` / `OnlineHelp.invite()` are covered by `tests/online_test.gd`;
  screenshots: `tests/online_shots.gd`.
- Nothing here touches the lockstep simulation, the version handshake or the anti-cheat in
  `scripts/net.gd` (see [SECURITY.md](SECURITY.md)).
