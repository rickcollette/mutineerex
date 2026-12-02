# exOS WFC startup failure: reproduction, diagnosis, and resolution

Status: resolved and regression-tested on November 29, 2026.

This document records the exact launch that originally produced exOS
`ERROR- 2`, the later page-zero crashes exposed while enabling EOS R: drivers,
and the memory locations needed to debug either class of failure. Mutineer-eX
is adapted to exOS; EOS and the REMMS 1.10 ABI are unchanged.

## Exact release and launch

Build and check the release image:

```powershell
python tools/build.py
python tools/sdfs.py check disk/mutinrex-eos-v<VERSION>.atr
python tools/exos_bbs_test.py
python tools/exos_remms_test.py
```

The EOS release artifact is `disk/mutinrex-eos-v<VERSION>.atr`: 65,535 sectors of 256
bytes, 16,776,592 bytes total, EOSFS v2 revision `$47`, volume `MUTINREX`.

At cold boot, exOS reads these files in this order:

```text
D1:eossys.sys
  SET PATH=CAR:;D1:
  DEVICE JIFFY
  DEVICE D1:RVRFULL       (or RVRTWOW or NHAND when selected)

D1:eosauto.bat
  SET PATH=CAR:;D1:
  D1:remms.com
  D1:wfcload.com
```

`REMMS.COM` publishes REMMS 1.10 and session contract 9. `WFCLOAD.COM`
prepares `WFCVIEW.DAT`, then `WFC.COM`:

1. loads cached `O:BBS.CFG` when present, otherwise `D1:BBS.CFG`, and rejects
   every tag except `MUTINREX CFG 1`;
2. discovers REMMS through the protected `RLOC` record at `$3EB0-$3EBF`;
3. checks EOS `HATABS` for an installed R: handler;
4. installs the REMMS E:/R: wrappers only when R: exists;
5. opens E: and K:, reads `SYSTEM.MET`, and loads `WFCVIEW.DAT` or `WFC.SCR`;
6. enters REMMS wait-call mode, or stays in local-console mode if no R:
   backend is installed.

The boot acceptance test creates persistent initialized images for NONE,
RVRFULL, RVRTWOW, and NHAND. It does not depend on emulator copy-on-write
changes made by INIT:

```powershell
python tools/exos_bbs_test.py
```

Expected result:

```text
NONE: PASS
RVRFULL: PASS
RVRTWOW: PASS
NHAND: PASS
```

## Original `ERROR- 2`

The original WFC image reserved the message editor buffer, file-transfer
buffer, and a nearly all-free-memory general buffer in every independently
loaded module. With the EOS cartridge mapped at `$A000-$BFFF`, Atari OS
`MEMTOP` was `$9C1F`. exBASIC startup advanced `BASIC_TOP` to `$9D0C`, 237
bytes beyond `MEMTOP`, and returned runtime error 2 (out of memory) to EOS.

The fix is entirely in Mutineer-eX:

- WFC is compiled without native expansion to reduce its resident image.
- only MESSAGE allocates `MsgText(1935)`;
- only FILES allocates `Blk(131)`;
- WFC's 2,000-byte reserve forces the 257-byte minimum `Buf` allocation;
- compact fixed buffers cover bounded RAM-cache/path/clock/upload strings;
- the build audit counts scheduler arrays, the normal 256-byte settings input
  string and a further 768-byte safety reserve;
- WFC includes only message-base metadata code, not the full message editor.

The current linked WFC value and build-time result are:

```text
EXB_FREE                 $969C
EOS cartridge MEMTOP     $9C1F
minimum Buf allocation     257 bytes
guarded startup margin       49 bytes
```

The guarded margin is what remains after the explicit 768-byte safety reserve,
not the total free runtime heap. The build also rejects any emitted linker
error and enforces MESSAGE/FMAIL variable-table use at no more than 504/512
bytes. The EOS NHAND caller test reaches WFC, MAINBBS, MESSAGE and E-MAIL with
the cartridge mapped, so the old `ERROR- 2` launch is resolved in the complete
module chain.

## Module handoff and 16 MB directory scans

Connected module changes suspend R: before `RUN`; the new module does not
resume it until its first `OpenModem()`. This keeps disk and network SIO from
owning the bus concurrently. EOS RAM-cache startup also copies the immutable
per-boot `BBS.CFG` to O:. WFC reads `SYSTEM.MET` once and stores its three
16-bit values in REMMS offsets `+340..+346`; later modules use that resident
snapshot and update both it and D1 when saving. Without these two caches, each
module performed another slow root lookup on the 65,535-sector image before
reaching its caller prompt.

## The second failure: REMMS `USR` ABI

After the heap fix, launching with an EOS R: driver exposed a separate crash.
The CPU stopped on an illegal opcode in page zero (`$0027` or `$01A0`,
depending on the build). This was not an EOS or driver defect.

REMMS 1.10 intentionally exposes the Atari BASIC `USR` convention:

- the top stack byte is an argument count;
- each argument is below it as high byte then low byte when pulled;
- the result is returned in Atari floating-point register `FR0` at
  `$00D4-$00D5`.

exBASIC uses a different convention:

- there is no argument-count byte;
- the callee pulls two bytes for every declared argument;
- the result must be in A (low) and X (high).

Directly executing `USR(RemmsApi)` therefore made REMMS pull the exBASIC
return address as an argument count. Its final `RTS` used unrelated stack
bytes and jumped into page zero.

`src/fixed_strings.asm` now exports two Mutineer-eX adapters:

| Symbol | Purpose |
| --- | --- |
| `REMMS_CALL0` | exBASIC call to a zero-argument REMMS entry |
| `REMMS_CALL1` | exBASIC call to a one-argument REMMS entry |

The adapters remove the exBASIC arguments, construct the Atari BASIC stack
frame, jump through the published REMMS entry, copy `FR0` to A/X, and return
to exBASIC. REMMS, its public jump table, session block, and all three EOS
drivers remain unchanged.

The close call also passes its required policy argument explicitly:

```text
REMMS_CALL1(RemmsApi + 12, 0)
```

## WFC symbols

Rebuild before trusting any linked address. `build/WFC.lbl` and
`build/WFC.lst` are canonical for the packaged `WFC.COM`; source changes move
both functions and variables. For the build documented here, useful anchors
are:

| Address | Symbol or use |
| --- | --- |
| `$4000` | WFC executable load base |
| `$6811` | `AttachModule` bytecode entry |
| `$86F5` | `WaitForCall` bytecode entry |
| `$8BE4` | exBASIC-to-REMMS zero-argument native adapter |
| `$8BF8` | exBASIC-to-REMMS one-argument native adapter |
| `$8DF8` | `BufSize` variable |
| `$8E0C` | `CfgStatus` variable |
| `$969C` | `EXB_FREE`, first byte after linked WFC storage |

The BASIC function labels are exBASIC bytecode addresses, not native 6502
instruction addresses. Do not set Altirra CPU breakpoints on them. Use data
watchpoints, REMMS trace symbols, or labels for explicitly native routines.

## Fixed Atari OS, EOS, and REMMS locations

| Address/range | Meaning |
| --- | --- |
| `$000A-$000B` | `DOSVEC` |
| `$000C-$000D` | `DOSINI` |
| `$0058-$0059` | `SAVMSC`, display-memory pointer |
| `$006A` | `RAMTOP` |
| `$009C-$009D` | exBASIC `BASIC_TOP` pointer |
| `$00D4-$00D5` | Atari `FR0`, REMMS USR return value |
| `$02E0-$02E1` | `RUNAD` |
| `$02E2-$02E3` | `INITAD` |
| `$02E5-$02E6` | Atari OS `MEMTOP` |
| `$02E7-$02E8` | Atari OS/EOS `MEMLO` |
| `$02FC` | `CH`, last keyboard code |
| `$0300-$030B` | device control block (`DCB`) |
| `$031A-$0339` | device handler table (`HATABS`), twelve 3-byte entries |
| `$0340-$03BF` | eight 16-byte IOCBs |
| `$1E00-$1E3B` | REMMS public API jump table |
| `$1E60-$1E9F` | REMMS public state block |
| `$1EB0-$200F` | REMMS session block, contract version 9 |
| `$3EB0-$3EBF` | REMMS protected `RLOC` discovery record |
| `$3EC0` | first byte after the current REMMS resident allocation (`REMMS_END`) |
| `$A000-$BFFF` | mapped 8 KiB EOS cartridge bank |
| `$D01F` | `CONSOL` hardware register |
| `$D40B` | ANTIC `VCOUNT` |
| `$E456` | Atari OS `CIOV` |
| `$E459` | Atari OS `SIOV` |

The REMMS entry points are:

| Address | Entry |
| --- | --- |
| `$1E00` | install/init |
| `$1E03` | mode |
| `$1E06` | route |
| `$1E09` | open |
| `$1E0C` | close/suspend |
| `$1E0F` | status |
| `$1E12` | get |
| `$1E15` | put |
| `$1E18` | console |
| `$1E1B` | text get |
| `$1E1E/$1E21/$1E24` | pager begin/put/end |
| `$1E27` | reset |
| `$1E2A` | event |
| `$1E2D/$1E30` | text begin/end |
| `$1E33` | fail |
| `$1E36` | detach |
| `$1E39` | console configuration |

The exact REMMS internal labels are generated in `build/REMMS.lab`; the
source-correlated trace map is `build/REMMS.lst`.

## Useful live checks

At WFC, inspect the following in one debugger stop:

```text
009C L2   exBASIC BASIC_TOP
02E5 L4   OS MEMTOP and MEMLO
031A L36  HATABS; an installed backend must have one R entry
3EB0 L16  REMMS protected locator
1E60 L64  REMMS public state, including installed/open/error fields
1EB0 L352 session contract 9
7F70 L2   WFC Ready
7FA4 L2   configured RDriver
7FF0 L2   BBS.CFG load status (1 is success)
7FF6 L8   REMMS pointers and SerialReady
```

The driver-free mode intentionally has no R: entry, REMMS installed flag 0,
`SerialReady=0`, and WFC `Ready=0`; the dashboard remains operational for
local logon. Driver modes must have exactly one R: entry, installed flag 1,
and `SerialReady=1`. A physical open can still report offline when the
corresponding hardware is absent; that is a valid WFC state, not a boot
failure.
