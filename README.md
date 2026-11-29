# Custom_Tailscale_exitNode

One script that turns a Proxmox VE host into the home end of a Tailscale VPN:
a tiny Debian 12 container (`ts-gw`) that works as **exit node** and
**subnet router** for your home networks (including several VLANs), with
**4via6** routes so your home stays reachable even from a network that uses
the same IP range. At the end it prints ready-to-paste commands to reach your
NAS by name from macOS and Linux.

```
laptop / phone ── Tailscale ──► ts-gw (LXC on Proxmox) ──► home LAN / VLANs / NAS
                                └── exit node: all your traffic leaves from home
```

## What you get

- Unprivileged Debian 12 LXC: 2 cores, 512 MB RAM, 512 MB swap, 4 GB disk, starts on boot.
- `/dev/net/tun` passed through, IPv4 + IPv6 forwarding, UDP GRO tuning.
- Tailscale from the official apt repository (`pkgs.tailscale.com`).
- Advertised: every subnet you list, the 4via6 version of each, and (optionally) exit node.
- Client commands for `/etc/hosts` and mounting an SMB share.

## Requirements

- Proxmox VE 8 or 9, shell as `root` on the host, internet access.
- A Tailscale account (free plan is fine). Your own tailnet: nothing here touches anyone else's.
- An **auth key**: <https://login.tailscale.com/admin/settings/keys> → *Generate auth key*.
  One-off (not reusable) is enough. Tailscale has no username/password login for
  servers; the key is how the container joins your tailnet.

## Quick start

On the Proxmox host:

```bash
apt install -y git
git clone https://github.com/czaja1994/Custom_Tailscale_exitNode.git
cd Custom_Tailscale_exitNode
./install.sh
```

Want to see what it would do first? `./install.sh --dry-run` asks the same
questions and prints every command without changing anything.

## The questions

| Question | Default | Notes |
|---|---|---|
| Container ID | next free | Refuses an ID that already exists |
| Hostname | `ts-gw` | Also the machine name in Tailscale |
| Bridge | `vmbr0` | |
| VLAN tag | empty | VLAN the container itself lives in (empty = untagged) |
| Container IP | `dhcp` | e.g. `192.168.10.50/24`; a fixed IP is recommended |
| Gateway | – | Only asked for a fixed IP |
| DNS | `1.1.1.1` | Space separated |
| Storage | `local-lvm` | Where the 4 GB disk goes |
| Subnets to share | container's subnet | Comma separated, e.g. `192.168.10.0/24, 192.168.20.0/24` |
| 4via6 site ID | `1` | 0–65535, unique per location if you ever add a second site |
| Exit node | `yes` | |
| Auth key | – | Hidden while typing, never printed, handed to the container as a 0600 file |
| NAS IP / name / share | – | Only used to print the client commands |

Answers are saved to `.env` (`chmod 600`, git-ignored; it contains the auth
key, so keep it private or delete it after the install).

## Approve the routes (once)

Tailscale does not trust new routes automatically. After the install open
<https://login.tailscale.com/admin/machines>, click your `ts-gw` →
**Edit route settings**, tick every subnet and **Use as exit node**.

**Then disable key expiry** for `ts-gw` on the same page (*…* → *Disable key
expiry*). Otherwise the gateway silently drops off your tailnet after 180 days.

The installer also prints an optional `autoApprovers` block for your tailnet
policy (*Access controls*). It only applies to routes advertised after you
save it. For a stricter setup create a tag (e.g. `tag:ts-gw`), generate the
auth key with that tag, and use the tag as the approver.

## VLANs

`ts-gw` can share any subnet it can reach. With several VLANs:

1. Put the container in one VLAN (the *VLAN tag* question), usually your main LAN or a management VLAN.
2. List **all** subnets you want reachable in *Subnets to share*.
3. On your router/firewall add a rule: **source = IP of `ts-gw`, destination = those VLANs, allow**.
   Without it the routes are advertised but traffic is dropped between VLANs.

Return traffic is fine without extra routes: Tailscale NATs (masquerades) to
the container's IP by default.

## Why 4via6?

Most home routers use `192.168.0.0/24` or `192.168.1.0/24`. If you connect
to a hotel or friend's Wi-Fi that uses the same range as your home, your
computer sends `192.168.1.x` to the local network instead of home, and your
NAS "disappears".

4via6 gives every home subnet a unique IPv6 alias inside Tailscale, e.g.
`192.168.1.20` at site 1 → `fd7a:115c:a1e0:b1a:0:1:c0a8:114`. That address can
never collide with a local network. The installer advertises both versions;
the client commands show both and tell you which to use.

## Client setup

The installer prints this block at the end; print it again any time with:

```bash
./install.sh --client-only
```

On every client, accept subnet routes once:

- **Linux:** `sudo tailscale set --accept-routes`
- **macOS:** Tailscale menu → *Settings* → enable **Use Tailscale subnets**

### Reaching the NAS by name

Finder/Bonjour names (`My-NAS.local`) and NetBIOS names do **not** travel
through Tailscale. Add a line to `/etc/hosts` instead. Pick **one**:

- **4via6 address**: works anywhere, needs Tailscale connected.
- **IPv4 address**: simplest, also works at home with Tailscale off, but breaks on a remote network with the same range.

Do not put both for the same name: the system may try the unreachable one first.

macOS example (the installer prints yours):

```bash
echo "fd7a:115c:a1e0:b1a:0:1:c0a8:114 nas.home" | sudo tee -a /etc/hosts
sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder
open "smb://nas.home/media"
```

Linux example:

```bash
echo "fd7a:115c:a1e0:b1a:0:1:c0a8:114 nas.home" | sudo tee -a /etc/hosts
sudo mkdir -p /mnt/media
sudo mount -t cifs //nas.home/media /mnt/media -o username=YOUR_USER,uid=$(id -u),gid=$(id -g)
```

The printed block also has an `/etc/fstab` line for a permanent mount.

### macOS: connect automatically outside home

Tailscale menu → *Settings* → **VPN On Demand**: Wi-Fi → *Connect on all
networks except* → add your home Wi-Fi names. Ethernet only offers
always/never (macOS cannot tell networks apart by cable), so leave it at
*No rule*. While a rule says "connect", macOS will not let you switch the
VPN off by hand; disable On Demand first.

## Manual mode (Proxmox GUI)

Prefer clicking? Create a Debian 12 container yourself (unprivileged,
2 cores, 512 MB RAM, 4 GB disk), stop it, add these two lines to
`/etc/pve/lxc/<ID>.conf` on the host, and start it:

```
lxc.cgroup2.devices.allow: c 10:200 rwm
lxc.mount.entry: /dev/net/tun dev/net/tun none bind,create=file
```

Then copy `lib/setup-in-ct.sh` into the container and run it:

```bash
TS_AUTHKEY=tskey-auth-... TS_HOSTNAME=ts-gw \
TS_ROUTES=192.168.10.0/24,fd7a:115c:a1e0:b1a:0:1:c0a8:a00/120 \
TS_EXIT_NODE=yes bash setup-in-ct.sh
```

The 4via6 prefix for a subnet comes from `tailscale debug via <site-id> <subnet>`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `/dev/net/tun missing` | The two `lxc.*` lines are not in the CT config; add them and restart the CT |
| Clients cannot reach home subnets | Routes not approved in the admin console, or the client lacks `--accept-routes` / *Use Tailscale subnets* |
| One VLAN unreachable | Firewall rule from `ts-gw` to that VLAN missing |
| `smb://name` fails, IP works | Bonjour/NetBIOS name; add the `/etc/hosts` line |
| Slow at home with Tailscale on | Traffic hairpins through `ts-gw`; use On Demand so Tailscale is off at home |

## Re-running and uninstalling

`lib/setup-in-ct.sh` is safe to re-run inside the container (it updates the
advertised routes). To remove everything:

```bash
pct stop <ID> && pct destroy <ID>
```

and delete the machine at <https://login.tailscale.com/admin/machines>.

## Development

```bash
bash tests/run.sh          # unit + dry-run tests (bash 4+)
shellcheck -x install.sh lib/*.sh tests/*.sh
```

## License

MIT
