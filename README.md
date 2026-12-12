# openwrt-travel-image

[OpenWrt](https://openwrt.org) image for the **GL.iNet GL-MT3000 (Beryl AX)**
as a travel router, built with the official
[ImageBuilder](https://openwrt.org/docs/guide-user/additional-software/imagebuilder)
on GitHub Actions.

It is stock OpenWrt plus the packages a travel router needs to get online
from a hotel, so a factory reset or a recovery flash away from home gives a
working router without first needing internet to install anything:

- [Travelmate](https://openwrt.org/docs/guide-user/network/wifi/wifiextenders/travelmate)
  (with its LuCI app): scans for and reconnects to known uplinks, detects
  captive portals, optional per-uplink MAC randomisation
- full `wpad-mbedtls`, so WPA-Enterprise uplinks work as well as WPA-PSK and
  open networks
- Tailscale
- `https-dns-proxy` (with its LuCI app), for DNS-over-HTTPS once past a
  captive portal (installed, not configured: portals need the uplink's DNS)
- USB tethering to a phone as a fallback uplink (Android RNDIS/NCM, iPhone)
- `python3` and an sftp server, so it can be managed with Ansible
- `prometheus-node-exporter-lua` with the Wi-Fi, netstat, thermal and OpenWrt
  collectors

Nothing personal is baked into the image: no SSH keys, passwords, uplinks,
Tailscale keys or VPN configuration. Configure those after flashing, by hand
in LuCI or with your own config management.

## Downloads

Each build is published as an **immutable** GitHub Release tagged
`v<openwrt-version>-<build>` (e.g. `v25.12.6-1`), containing:

- `openwrt-<version>-travel-mediatek-filogic-glinet_gl-mt3000-squashfs-sysupgrade.bin`
- `sha256sums.txt`

The build revision distinguishes image rebuilds on the same OpenWrt version:
changing `packages.txt` or `files/` publishes the next revision
(`v25.12.6-1` → `v25.12.6-2`) rather than overwriting the previous image. A
new OpenWrt version restarts the revision at `-1`.

The image records its own release tag (without the leading `v`) in
`/etc/openwrt_release_tag`, e.g. `25.12.6-2`. `/etc/openwrt_release` only
carries the OpenWrt version, so this is how a running system tells which build
revision it has, for example to skip an upgrade it already has. `sysupgrade`
replaces it with the new image's copy; don't add it to `/etc/sysupgrade.conf`,
or the old tag is restored over the new one.

## Installing

From the GL.iNet stock firmware:

1. Check the image against `sha256sums.txt`.
2. In the GL.iNet admin panel, upgrade with the local firmware file and
   **untick "Keep Settings"**. The stock firmware's settings aren't compatible
   with OpenWrt, and upgrading from OpenWrt 21.02-based firmware to 25.12 with
   settings kept isn't supported.
3. After it reboots, connect a computer to the **LAN** port and open
   `http://192.168.8.1`. Set a root password, add your SSH key, then set up
   the Wi-Fi access point and Travelmate.

From an older build of this image (or stock OpenWrt), use `sysupgrade` (or
LuCI → System → Backup / Flash Firmware) with settings kept as usual.

To go back to the GL.iNet firmware, use the GL.iNet U-Boot web recovery: hold
reset while powering on until the LED pattern changes, then browse to
`http://192.168.1.1` from a computer on the LAN port with a static address in
`192.168.1.0/24`, and upload a stock firmware image.

## Defaults that differ from stock OpenWrt

- **LAN is `192.168.8.1/24`**, not `192.168.1.1/24`
  (`files/etc/uci-defaults/10-travel-lan`). 192.168.1.0/24 is what many
  hotel, cafe and home networks hand out, and an uplink on the same subnet as
  the LAN can't be routed. 192.168.8.1 is also the GL.iNet stock address. Only
  the stock default is changed; a LAN address set any other way is left alone.
- **A `tailscale` firewall zone** (`files/etc/uci-defaults/20-tailscale-zone`)
  accepts input on `tailscale0`, so the router can be managed over the tailnet
  once you log in; your tailnet's access policy decides who gets through.
  Stock OpenWrt has no zone for it, so everything arriving over Tailscale is
  rejected. Nothing arrives there until you run `tailscale up`. The zone
  matches the device, with no netifd interface on `tailscale0`: a network
  reload bounces netifd's devices, which drops tailscaled's routes until it
  restarts. Forwarding from the LAN into the tailnet (e.g. to use an exit
  node for LAN clients) is left for you to add. A config that already has a
  `tailscale` zone, or a zone covering `tailscale0`, is left alone.
- **`https-dns-proxy` is installed but off**
  (`files/etc/uci-defaults/60-https-dns-proxy-off`). Its package defaults
  start it at boot and point dnsmasq at it, and DoH can't resolve anything
  behind a captive portal until you've logged in. Turn it on in LuCI once you've
  decided how to handle that (e.g. only after the portal). Only the untouched
  package defaults are changed.
- Wi-Fi stays **disabled** on first boot, as in stock OpenWrt, so the router
  never broadcasts an open network before you've configured it.

## Customising

- `packages.txt` — packages baked into the image (one per line, `-` removes)
- `files/` — files overlaid onto the root filesystem (first-boot
  `uci-defaults` scripts; these also run on the first boot after each
  sysupgrade, so they must leave existing config alone)
- `build.sh` — device profile and the OpenWrt version pin (kept current by
  Renovate, see below)

Build locally with just docker: `./build.sh`

## Updates and releases

How a new image gets published:

1. [Renovate](https://docs.renovatebot.com) watches the
   `openwrt/imagebuilder` tag pinned in `build.sh` (see `renovate.json`).
2. **Point/minor releases** (e.g. `25.12.6` → `25.12.7`): Renovate opens a PR
   as soon as the tag appears and **automerges** it. These are bug-fix and
   security releases within a series, with the same package names.
3. **Major series bumps** (e.g. `25.12` → `26.x`) open a PR but are **not**
   automerged: package names and defaults change between series, so
   `packages.txt` and `files/` need reviewing first.
4. **Digest-only updates** (the same tag rebuilt upstream) are disabled.
5. Every push to `main` that touches `build.sh`, `packages.txt`, `files/` or
   the workflow runs `.github/workflows/build.yml`. That works out the next
   `v<version>-<build>` tag, builds the image with it baked in, and publishes
   the release.

Things to keep in mind when changing this:

- **Releases are immutable** (repository setting). The workflow creates a
  **draft**, uploads the image and checksums, then publishes. Don't split it
  into create-then-upload: that publishes an empty release that can't be
  repaired.
- If a build fails before publishing, a leftover draft can consume a revision
  number. Delete the draft and re-run the workflow (`workflow_dispatch`).
- This repo only **publishes** images. Upgrading a router is up to its owner;
  do it with a wired uplink and before a trip rather than during one.
