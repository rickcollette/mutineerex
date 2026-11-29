# OldguyNET FMAIL hub

`oldguynet` is the Linux node 1 hub and network mail router for OldguyNET. It
uses the native BBS Express! Professional ExpressNet/FMAIL protocol on the
wire; it is not a FidoNet mailer and does not translate FTN packets.

The hub can serve both BBS Express! Pro and Mutineer/eX nodes. Named network
areas are mapped to each board's local message-base number, so (for example)
`GENERAL` may be base 1 on one board and base 9 on another.

## Protocol behavior

ExpressNet is deliberately asymmetric, while all physical connections remain
node-initiated:

1. A board calls the hub, authenticates, and receives its queued
   `X_node.DAT` packet.
2. The board calls its node-reserved hub upload listener and takes the native
   ExpressNet host role. The hub authenticates as node 1 and receives the
   board's queued packet.
3. The hub validates each native `M` record, maps its source base to an
   OldguyNET area, appends node 1 to the route, suppresses loops/duplicates,
   remaps the base for each subscriber, and durably spools the result.

The hub never dials a BBS, and BBS nodes never connect directly to one
another. Each board schedules both of its outbound connections to node 1.

This implements the native 21-byte credential frame, ACK/EOT negotiation,
`CC` CRC request, 128-byte XMODEM-CRC blocks, Express! Pro message records,
and the 128-node route path. The FMAIL port must be **raw TCP**. Telnet IAC,
newline, or character-set translation will corrupt binary transfers.

## Build and install on Linux

Go 1.22 or newer is sufficient; there are no third-party dependencies.

```sh
cd hub/oldguynet
CGO_ENABLED=0 go build -trimpath -o oldguynet ./cmd/oldguynet
sudo install -m 0755 oldguynet /usr/local/bin/oldguynet
sudo useradd --system --home /var/lib/oldguynet --shell /usr/sbin/nologin oldguynet
sudo install -d -o oldguynet -g oldguynet -m 0750 /var/lib/oldguynet /etc/oldguynet
sudo -u oldguynet oldguynet init -config /etc/oldguynet/hub.json -data /var/lib/oldguynet
```

Add areas to `hub.json`, retaining uppercase names. Install
[`systemd/oldguynet.service`](systemd/oldguynet.service), then run:

```sh
sudo systemctl daemon-reload
sudo systemctl enable --now oldguynet
journalctl -u oldguynet -f
```

The default download listener is TCP 24554. Each provisioned node also needs
a distinct upload-listener port. Expose the applicable ports through the
firewall and configure byte-transparent TCP modem numbers/bridges for Atari
callers. A Telnet bridge is usable only if it suppresses negotiation and
byte/newline translation for the FMAIL connection.

## Provision a board

Create a node and its area/base mapping:

```sh
oldguynet node add -config /etc/oldguynet/hub.json \
  -name "Example BBS" -sysop "Example Sysop" \
  -software expresspro -upload-listen 0.0.0.0:24556 -routes GENERAL=1
```

The command allocates the next node number, creates a 15-character password,
and prints the values for a Mutineer/eX or native ExpressNet peer entry. The
upload listener is a hub-side port reserved for that node. Configure the board
to call the shared download listener to collect mail and the reserved upload
listener to send mail.

Useful administration commands:

```sh
oldguynet check -config /etc/oldguynet/hub.json
oldguynet area add -config /etc/oldguynet/hub.json -name TECH \
  -description "Vintage computing and technical discussion"
oldguynet area list -config /etc/oldguynet/hub.json
oldguynet node list -config /etc/oldguynet/hub.json
oldguynet node show -config /etc/oldguynet/hub.json -id 2
oldguynet node route -config /etc/oldguynet/hub.json -id 2 \
  -routes GENERAL=1,TECH=4
```

Restart the service after changing configuration. Queue files are removed
only after a complete transfer and final XMODEM acknowledgement.

## Configuration model

- Hub node 1 is reserved for OldguyNET.
- `hub_user` is the user number assigned by the hub to a peer. The peer sends
  it when calling node 1.
- `remote_user` is the user number assigned by that peer to hub node 1. The
  hub sends it after accepting that node's upload connection.
- `inbound_password` authenticates the peer at the hub.
- `outbound_password` authenticates hub node 1 during the node-initiated
  upload session. Mutineer/eX uses one shared password, so the provisioning
  command initially makes both equal.
- `upload_listen` is the hub-side listener reserved for this node's uploads.
- `software` is `expresspro` or `mutineer`. Express! Pro routes retain the
  full nonzero one-byte wire base range; Mutineer/eX routes are bases 1–26.
- `routes` maps network area names to that board's local base numbers.

`config.example.json` is a safe starting shape. The live configuration
contains passwords and is written mode 0600; keep it out of source control.

## Operational limits and security

The legacy protocol provides authentication but no encryption. Use private
networking or a TCP tunnel when links cross an untrusted network, while
leaving the connection presented to the Atari software byte-transparent.
Node IDs and user IDs are 16-bit, passwords are at most 15 bytes, and Mutineer/eX
supports bases 1–26. The `seen` ledger is intentionally persistent so a
replayed packet cannot flood the network; archive it only as part of a
deliberate retention policy.

## Compatibility references

- [BBS Express! Professional manual](https://archive.org/details/bbs-express-professional-orion-micro-systems)
- [Preserved ExpressNet wire format](https://www.a8preservation.com/#/bbsexpress/bep-expressnet)
- [1988 ANTIC review describing Express! Pro networking](https://www.atarimagazines.com/v7n8/bbsxpress.php)

The tests include credential and CRC vectors, native packet validation,
route/base translation, duplicate suppression, a complete hub-to-caller
download transfer, a node-initiated upload-to-routing transfer, and a
two-emulator routed exchange through hub node 1.
