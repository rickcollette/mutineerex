# Mutineer-eX File Formats

All text files use the ATASCII end of line (155, `$9B`). "Line" below
means text followed by 155. Numbers are written as text, as `PRINT #`
writes them.

The bootstrap drives are set with CONFIG: *data* = setting 9, default
*messages* = setting 10, *system* (core modules and screens) = setting 11, and the central download
catalog/default file root = setting 12. Per-base and per-area paths are in
`D1:AREAS.CFG`.

## BBS.CFG (authoritative copy always D1:)

Written by CONFIG and read by the BBS and CONFIG
(`lib/settings.bas`). One value per line, in this order:

When RAM caching is enabled and `RAMCACHE.CFG` lists it, `AUTOEXEC.BAT`
copies this authoritative file to the SDX RAM drive, where exBASIC reaches it
as `DO:BBS.CFG`. Live modules prefer that immutable per-boot copy to avoid a full
D1 directory scan on every executable load, and fall back to `D1:BBS.CFG` if
the cache copy is absent or invalid. CONFIG always writes D1; changes take
effect after the next cold start/cache rebuild.

| Line | Value | Example |
|------|-------|---------|
| 1 | Mutineer-eX configuration signature | `MUTINREX CFG 1` |
| 2 | Sysop account name | `SYSOP` |
| 3 | Printer log, 1 or 0 | `1` |
| 4 | Carrier watch, 1 or 0 | `1` |
| 5 | Idle hang-up, minutes | `5` |
| 6 | Unused, kept for layout (the serial rate is fixed by the R: backend) | `14` |
| 7 | Modem init string | `ATE0 Q0 V1 S2=255 S4=24 S7=15` |
| 8 | Download chunk, bytes | `1024` |
| 9 | Legacy XMODEM buffer, retained for compatibility | `8` |
| 10 | Data drive | `D1:` |
| 11 | Messages drive | `D1:` |
| 12 | System drive: core modules and terminal screens | `D1:` |
| 13 | Downloads drive | `D1:` |
| 14 | R: backend: 0 = existing/none, 1 = Atari 850 (`RHND850.COM`), 2 = RVRFULL, 3 = RVRTWOW, 4 = NHAND/FujiNet | `0` |
| 15 | Start the BBS from `AUTOEXEC.BAT`, 1 or 0 | `1` |
| 16 | Start it with X (cartridge off), 1 or 0 | `0` |
| 17 | Clock: 0 = manual, 1 = DOS clock, 2 = APETime, 3 = R-Time 8 | `0` |
| 18 | RAM cache: 1 = load the caller-session working set and selected optional files from their explicit `DO:` RAM-drive targets, 0 = use configured disk drives only | `0` |

## AREAS.CFG (always D1:)

The first line is `MUTINREX AREAS 1`. It is followed by exactly six file
records and zero or more message-base records:

```text
F|0|D1:>TEXT>
F|1|D2:>GAMES>
F|2|D2:>APPS>
F|3|D3:>TOOLS>
F|4|D3:>ARCHIVE>
F|5|D1:>UNKNOWN>
M|A|1|D1:>MESSAGES>
```

File IDs are Text, Games, Applications, Tools, Archivers, and Unknown in
that order. Message IDs are A–Z and include their access level. Canonical
paths use `D1:` through `D8:`, uppercase 8.3 folder components, `>`
separators, a trailing separator, and at most 30 characters. Root paths such
as `D1:` are valid. Wildcards, commas, `.`/`..`, and unsupported devices are
invalid.

CONFIG writes `AREAS.NEW`, validates it, retains the previous valid registry
as `AREAS.BAK`, and then installs it as `AREAS.CFG`. Readers recover from a
malformed live file through a valid backup. If neither copy is valid, the BBS
stops with a configuration error. If both files are absent, legacy boards use
the message and downloads roots from `BBS.CFG`; the registry is created when
INIT or CONFIG first saves area-specific settings.

## JOBS.CFG and JOBS.STA (always D1:)

`JOBS.CFG` is written by `JOBCONF.COM` and `FMCONF.COM`. It contains seven
ATASCII lines:

1. `MUTINREX JOBS 1`;
2. scheduler enabled, 1 or 0;
3. hour, 0–23;
4. minute, 0–59;
5. job bit mask: 1 messages, 2 file index, 4 FMail;
6. newest active messages retained per base, 0–9999 (0 means compact only);
7. local ExpressNet node number, 0–65535, edited by `FMCONF.COM`.

`JOBS.STA` is the scheduler's three-line journal: `MUTINREX JOBSTATE 1`, a
packed date (`two-digit year * 512 + month * 32 + day`), and result (0
success, 1 running/failed). WFC writes it before launching a job so a reset
cannot cause the same day's outbound calls to repeat.

## ExpressNet FMail files

`FMAIL.CFG` starts with `MUTINREX FMAIL 2`, local board name, location, and a
peer count from 0 through 8. Each peer contributes eight lines: node number,
remote-assigned user number, locally assigned user number, password, download
dial command, upload dial command, 26-byte export mask, and 26-byte import
map. See the Sysop Guide for an example.

`FMBASE.CFG`, written by CONFIG's Message / FMail manager, has two lines:
`MUTINREX FMBASE 1` and exactly 26 `Y`/`N` characters for bases A–Z. An ON
base participates in both export and import. When this file is absent, an
upgraded board falls back to the legacy per-peer export masks in `FMAIL.CFG`;
after it is saved, the global base selection is authoritative.

`FMAIL.PTR` begins with `MUTINREX FMAILPTR 1`, followed by eight slots. Each
slot stores its peer node and 26 highest-exported native message numbers.
`FMAIL.RTE` is binary, with fixed 313-byte records: local base byte, local
message number little-endian, source node little-endian, board and location
Pascal strings, then the 256-byte node path. These routing records prevent a
message from being returned to a node already in its path.

Outbound packets are named `X_node.DAT` on the configured data drive; inbound
transfer uses `INCOMING.DAT`. `FMAIL.RUN` is a transient four-line module
handoff containing signature, peer index, link result, and aggregate failure.
All three are managed automatically.

An ExpressNet packet is a sequence of records. Each begins with `M` (`$4D`),
a little-endian length excluding the first four bytes, and remote base number
1–26. The following 406 bytes are the Express! Professional header: subject
at record offset 4, from 30, to 51, time 72, date 83, screen width 97, edit
flag 98, chunk count 99, source node 100, board 102, location 128, and the
128-node path at 154. Body chunks follow as one length byte and that many data
bytes. The transport wraps the stream in 128-byte XMODEM blocks with CRC-16/
CCITT (polynomial `$1021`, initial value 0).

## AUTOEXEC.BAT (D1:)

The SpartaDOS X start-up batch. INIT writes a minimal one
(`SET PATH=CAR:;D1:`, `D1:REMMS.COM`, `D1:WFCLOAD.COM`); RDCONF rewrites it
from CONFIG settings 13 to 17 (see the Sysop Guide, *Start-up on SpartaDOS X*).

## WFC.SCR (System drive or RAM cache)

Build-generated raw 40-column GRAPHICS 0 screen codes: exactly 960 bytes
(40 columns by 24 rows), built from `text/WFC.ata.txt`. It uses the standard
ROM character set: the frame is drawn with ATASCII box characters and every
other section is inverse video. It is an optional cache asset. `WFC.COM` and `WFC.SCR` stay on the System drive in the
default bounded cache policy; `WFCLOAD.COM` is cached as the startup entry.

## WFCVIEW.DAT (Data drive)

Prepared by `WFCLOAD.COM` before WFC arms the modem. It is never copied to
RAM and has an 8-byte header followed by the 960-byte screen:

| Offset | Value |
|---:|---|
| 0–3 | ASCII `MWFC` |
| 4 | format version 1 |
| 5–6 | payload length 960, little-endian (`$C0,$03`) |
| 7 | reserved, zero |
| 8–967 | GRAPHICS 0 screen-code payload |

`WFCVIEW.TMP` and `WFCVIEW.BAK` are replacement/recovery files on the same
Data drive. WFC rejects a bad header or length and falls back to `WFC.SCR`.

## RAMCACHE.CFG (always D1:)

Written by RDCONF. The current first line is `MUTINREX RAMCACHE 2`; every
following line maps one exact disk source to its runtime RAM path:

```text
D1:BBS.CFG|DO:BBS.CFG
D1:mainbbs.com|DO:mainbbs.com
```

The target is SpartaDOS X's RAM drive O, which exBASIC reaches through the D:
CIO handler as `DO:`; `AUTOEXEC.BAT` copies each source to the same name on
shell drive `O:`. Version-1 source-only
manifests remain readable and are upgraded on save. The active caller-session
modules (`WFCLOAD`, `LOGIN`, `MAINBBS`, `MESSAGE`, `MSGSAVE`, `MAIL`, `FSE`, and `FILES`)
and their standard screens are selected from the System drive whenever caching
is on; they never probe or fall back to their disk source. WFC itself, configuration,
scheduled-maintenance, and door programs stay on the System drive by default
but remain individually selectable. `BBS.CFG` is the deliberate exception
described above because D1 remains authoritative. RDCONF accounts
for file and directory overhead before allowing the manifest and startup files
to be saved.

## DOORS.DAT (data drive)

Door catalog read by `DOORS.COM`, one ATASCII line per door:

```
KEY|LEVEL|DISPLAY NAME|PATH
```

`KEY` is one character, `LEVEL` is the minimum caller access level 1–9,
and `PATH` is a full configured path or a filename resolved through the cache
manifest and then D1:. Example:
The bundled catalog contains `B|1|Blackjack Casino|bjack.com` and
`S|1|Lucky Slots|slots.com`.
Malformed records are ignored.

## BJHI10.TXT, SLOTHI10.TXT (data drive)

Blackjack and Lucky Slots each keep at most ten ATASCII text records,
sorted from the highest peak bankroll to the lowest:

```
250|SYSOP
175|ANOTHER CALLER
```

The score is the highest bankroll reached during that visit to the door,
not merely the amount held when the player quits. Game doors rewrite these
files through `.TMP` and `.BAK` files so the live leaderboard is not removed
until a complete replacement is ready. INIT deliberately preserves scores.

## BBSDATE.TXT, BBSTIME.TXT (D1:)

For automatic clock modes, written at start-up by `DATE /T` and `TIME /T`
in `AUTOEXEC.BAT`, then read and deleted by the BBS. The BBS takes the first
three numbers of each line:
month, day, year (or year, month, day when the first number is above 31)
and hours, minutes, seconds (with AM/PM if present). The BBS keeps the low
two year digits from DOS and always writes/displays the year as `20YY`.

`APETIME.TXT` is the redirected status from `APETIME.COM`. APETime mode
accepts the DOS clock snapshot only when this file contains APETime's
successful timestamp; a missing SIO host therefore falls back to manual entry
instead of accepting a stale DOS clock.

## SYSTEM.MET (data drive)

Caller-log state, written by INIT and updated by the
BBS. It has three lines:

| Line | Variable | Meaning |
|------|----------|---------|
| 1 | `CSect` | NOTE sector of the end marker `*` in CALLERS.DAT |
| 2 | `CByte` | NOTE byte of that marker |
| 3 | `CallNo` | Number of calls so far |

The NOTE values are bookmarks given by the DOS: never compute them, only
store and give them back to POINT. They are only valid for the disk and
DOS on which they were made.

WFC reads this file once at startup and mirrors all three 16-bit values into
REMMS session offsets `+340..+346` (marker `S` at `+340`). Every later module
uses that resident snapshot; every save updates the snapshot before rewriting
this file. The disk representation remains authoritative across reboots.

## USERS.DAT (data drive)

INIT preallocates 100 sectors. The first line is `MUTINREX USERS 2`. Records
occupy the beginning of the file in registration order, with eleven lines per
user:

```
first and last name     3-30 characters
handle                  3-20 characters
city/state or province  3-20 characters
password                4-12 case-sensitive characters
level                   one digit, 0 through 9
last login date          YYYY-MM-DD
last login time          HH:MM:SS
files uploaded           10 zero-padded decimal digits
files downloaded         10 zero-padded decimal digits
messages sent            10 zero-padded decimal digits
messages received        10 zero-padded decimal digits
```

Handles are unique and compared without regard to case. The handle is the
public/login identity; the full name is retained for account administration.
New users are appended at level
1, except the first account made at the BBS keyboard (or in CONFIG), which is
stored at level 9; a caller who registers on an empty board gets level 1. Every
record must contain a level from 0 through 9. Level 0 is banned or
disabled and cannot log in. The account named by the SysOp setting is always
treated as level 9. Names, handles, and cities typed by callers contain only
characters 32 through 124 and no space at either end. A line containing only
`*` follows the last record; the remaining preallocated bytes are unused.
Date, time, access, and counter fields have fixed widths so runtime activity
updates cannot move following records. There is no legacy-format reader.

## MAIL.DAT (data drive)

Created on first use by `MAIL.COM`. The first ATASCII line is the signature
`MUTINREX MAIL 1`. Each following private-mail record is:

```
status      + unread, - read, * deleted
id          global decimal mail number, 1 through 9999
from        sender's registered user name
to          recipient's canonical registered user name
date        MM/DD/YYYY
time        HH:MM:SS
subject     up to 33 characters
lines       body line count, 1 through 16
line 1      up to 120 characters
...
```

Records are append-only and IDs are not reused. Reading changes `+` to `-`
in place; deleting changes the status to `*`. `MAIL.COM` lists, reads and
deletes a record only when its `to` field matches the current logged-in user,
without regard to case. A recipient must still be an active level 1–9 entry
in `USERS.DAT` when mail is sent. There is no sent-folder copy.

## CALLERS.DAT (data drive)

Made by INIT as 100 sectors of empty lines (124 zero bytes and an EOL,
which is one sector with DOS 2). The BBS writes in it with POINT in update
mode, so it never grows:

```
+           start of a caller
name
city
date        MM/DD/YYYY
time        HH:MM:SS
...         more callers
*           end marker, at CSect/CByte
```

A record that does not fit before the end of the file is written again at
the start (the file is circular). The C command starts reading after the
end marker, at the first `+`, which is the oldest caller still in the
file.

## MESSAGE.DIL message bases (configured base path)

Each base has ID `A` through `Z` and minimum access level `1` through `9`.
The three-character extension is `DIL`: `D` is the file role, `I` the base
ID and `L` the minimum level. For base A at level 1:

| File | Purpose |
|------|---------|
| `MESSAGE.DA1` | Message data |
| `MESSAGE.IA1` | Message index |
| `MESSAGE.MA1` | Metadata and counters |

A caller cannot list or select a base whose final digit is above their
access level.

### `MESSAGE.MIL`

Six ATASCII text lines:

1. base name;
2. description;
3. NOTE sector at the end of used data;
4. NOTE byte at the end of used data;
5. number of indexed messages;
6. highest message number assigned in this base.

### `MESSAGE.IIL`

The message index is 40 bytes per message, in message-number order, with
no separator or end-of-line bytes between records.

| Bytes | Contents |
|-------|----------|
| 0–3 | Message number, 4 ASCII digits (`0012`) |
| 4–36 | Subject, 33 characters padded with spaces |
| 37 | High byte of the NOTE sector of the message in `MESSAGE.DIL` |
| 38 | Low byte of that sector |
| 39 | NOTE byte of the message |

A killed message is removed from the index; a modified message points to
its new copy.

### `MESSAGE.DIL`

Made by INIT or CONFIG's Message Bases manager as empty lines like CALLERS.DAT. Messages are written from
the start, each one at `MSect`/`MByte`, and that position moves to the
end of the new message:

```
number      0012
subject
date        MM/DD/YYYY
time        HH:MM:SS
from        author (the user name)
to          recipient or ALL
lines       number of lines, 1 to 16
line 1      up to 120 characters
...
```

The text of killed and modified messages stays in the file until CONFIG moves
the base. A path or access-level move rebuilds the active index and data,
preserves numbering, counters and allocation, and compacts those obsolete
bodies.

### `MSGEDIT.TMP` (data drive, transient)

`MESSAGE.COM` or `MAIL.COM` creates this internal ATASCII handoff before
loading `FSE.COM`. Its lines are signature (`MUTINREX EDIT 2`), state (`EDIT`,
`SAVE` or `ABORT`), return-app ID, index record (`0` for a new message), message number, subject,
author, recipient, body-line count and up to 16 body lines. Return-app 9 means
`MAIL.COM`; 10 means the message-only `MSGSAVE.COM` commit helper. `FSE.COM`
changes the state, rewrites the body and reloads that return module, which
consumes and deletes the draft. An `EDIT` draft resumes if the saver handoff
continues after an interrupted editor load. This is not a message-base or mail
database file and should not be edited.

## Text screens (text drive)

Each screen base name (`WELC`, `BULL`, `NEWU`, `FUNC`, `HELP`, `MESGM`,
`FILEM`) has two files. `NAME.TXT` is ASCII with CR line
endings; `NAME.ATA` is native ATASCII with `$9B` line endings and may use
ATASCII graphics or inverse characters. ASCII terminals receive `.TXT`;
ATASCII terminals and local mode receive `.ATA`. `MESGM` and `FILEM` are
the message-area and file-area menus.

The choice is made at the connection's `HIT <RETURN>` prompt from the
untranslated input byte: `$9B` selects ATASCII, while `$0D` or high-bit `$8D`
selects ASCII. The selected mode persists across module loads. `.TXT` bytes are
streamed in REMMS mode 33 so their CR endings remain ASCII and the caller's
optional LF setting is honored; `.ATA` bytes are streamed natively in mode 32.

## Controlled files (configured file-area paths)

Files use `NAME.CTL`: a name of one to seven letters/digits, followed by a
three-character control extension:

| Position | Values |
|----------|--------|
| C — category | `G` game, `A` application, `T` tool, `R` archiver, `U` unknown |
| T — type | `C` COM, `E` EXE, `X` XEX, `B` BAS, `T` text, `U` unknown |
| L — minimum level | `1` through `9` |

For example, `PACMAN.GC1` is a game, COM file, visible and downloadable by
levels 1 through 9. Files above the caller's level are absent from listings
and cannot be downloaded. Only levels 8 and 9 can upload or delete files.

`FILES.DAT` remains an ATASCII line-oriented catalog on the `FileDrive$`
downloads root even when payloads live in other paths.
Each record connects a complete controlled filename to its description:

```
PACMAN.GC1|Pacman is a classic Atari 8-bit game.
```

Descriptions are limited to 70 characters. The BBS wraps them into the
19-character description column of the 40-column file table. A controlled
file without a catalog record is shown as `No description available.`
Level-8/9 uploads prompt for a description and update this file; deleting a
download removes its record.

The file area initially selects Text Files. A type byte of `T` exclusively
routes the payload to Text. Every non-text file is routed by category: Games
`G`, Applications `A`, Tools `T`, Archivers `R`, or Unknown `U`. A text file
therefore appears only in Text, even when its category byte says Tool.
