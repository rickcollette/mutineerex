# Mutineer-eX — an exBASIC BBS for SpartaDOS X

Mutineer/eX is a port of **AMIS** (Atari Message and Information System), the
1983 Atari BASIC bulletin board system by Tom Giese, revised by Larry
Burdeno and Jim Steinbrecher, to [exBASIC](https://exbasic.atari8.com) for Atari 8-bit
computers. It keeps the look and the commands of the original and adds
user accounts with passwords, message ownership (create, read, update,
delete) and a setup program.

| Document | For |
|----------|-----|
| [docs/SYSOP-GUIDE.md](docs/SYSOP-GUIDE.md) | Setting up and running a board: disks, CONFIG, the sysop account, daily operation, troubleshooting |
| [docs/SDX-GUIDE.md](docs/SDX-GUIDE.md) | SpartaDOS X image, driver selection and startup sequence |
| [docs/USER-COMMANDS.md](docs/USER-COMMANDS.md) | What callers see and the commands they use |
| [docs/MODDING.md](docs/MODDING.md) | Changing the program: source layout, building, exBASIC limits, adding commands and settings |
| [docs/MODULES.md](docs/MODULES.md) | REMMS ABI, resident session handoff, module flow and door contract |
| [docs/FILE-FORMATS.md](docs/FILE-FORMATS.md) | Every data file on the work disk, byte by byte |
| [hub/oldguynet/README.md](hub/oldguynet/README.md) | Linux Go node 1 hub and native ExpressNet/FMAIL router for OldguyNET |

## Quick start

Clone `https://github.com/rickcollette/mutinrex.git`, then:

1. Build: `python tools/build.py`. This makes the SpartaDOS X work disk
   `disk/mutinrex-sdx-v<VERSION>.atr` (SDFS 2.1, 65,535 sectors, 16 MB)
   containing the programs, text screens and a controlled sample download.
   The image includes the complete REMMS 1.10/session-9 core plus the R:
   drivers `RHND850.COM` (Atari 850), `RVRFULL.COM`, `RVRTWOW.COM` and
   `NHAND.COM`.
   CONFIG item 16 can select manual entry, APETime, the current DOS clock,
   or an R-Time 8 and rewrites the clock setup automatically.
   CONFIG item 17 can use SDX's `O:` RAM drive (`DO:` from exBASIC); CONFIG
   item 6 opens RDCONF's capacity-aware individual and extension-group cache
   picker. Altirra 1088K is recommended.
2. Mount the image as D1: with the SpartaDOS X cartridge. CONFIG item 13 can
   select **850 + MODEM**, **R-VERTER FULL + MODEM**,
   **R-VERTER 2-WIRE + MODEM**, **FUJINET**, or an existing R: handler.
   Cold-restart after the startup file has been saved.
3. Type `D1:INIT.COM` once. It writes the default configuration, a 100-sector
   General message base, a 100-sector user database and a 100-sector caller
   activity area. Then run `D1:CONFIG.COM` to manage general settings, message
   bases, file areas and users.
4. Cold-restart after saving CONFIG. `D1:AUTOEXEC.BAT` loads the selected
   `.COM` backend, then starts `REMMS.COM` and `WFCLOAD.COM`.
   Press SELECT on the waiting screen and register the sysop account at the
   keyboard. Setting 15 can optionally use SDX's `X` command for a larger
   message/file buffer. Emulator users whose R: handler is already installed
   should leave CONFIG item 13 at NONE.

## What is in this folder

| Path | Contents |
|------|----------|
| `src/wfc.bas`, `src/mainbbs.bas`, `src/message_module.bas`, `src/mbase_module.bas`, `src/msgops_module.bas`, `src/msgsave_module.bas`, `src/mail_module.bas`, `src/fse_module.bas`, `src/files_module.bas`, `src/doors_module.bas` | The independently loaded caller-facing BBS modules; cached MESSAGE contains reader/new-draft paths while disk-resident MBASE and MSGOPS handle base selection and maintenance, MAIL provides private user-to-user e-mail, FSE is the native ATASCII editor, MSGSAVE commits edited message drafts, and WFC includes login/register and the idle scheduler |
| `src/jobs_module.bas`, `src/fmail_module.bas`, `src/fmnet_module.bas` | Scheduled message/file maintenance and BBS Express! Pro ExpressNet-compatible FMail packet/link modules |
| `src/door_blackjack.bas`, `src/door_slots.bas`, `text/DOORS.dat` | Blackjack and Lucky Slots doors plus their catalog |
| `src/remms.bas`, `RESOURCES/REMMS/` | exBASIC client and full REMMS 1.10/session-9 source, including all current communications drivers |
| `src/fixed_strings.asm` | Compact string storage plus the exBASIC-to-REMMS USR ABI adapters shared by the modules |
| `src/config.bas`, `src/config_*.bas`, `src/jobconf.bas`, `src/fmconf.bas`, `src/rdconf.bas` | CONFIG administration console, scheduled-job editor, ExpressNet/FMail editor, and offline RAM-disk planner/picker |
| `src/init.bas` | One-time INIT program for a new board |
| `lib/settings.bas` | Settings shared by the BBS and CONFIG (`D1:BBS.CFG`) |
| `text/*.txt`, `text/*.ata` | Paired ASCII and native ATASCII text screens; TEST.UDL.txt is the sample download source |
| `text/FILES.dat` | Download names and descriptions used by the 40-column categorized file list |
| `text/BJHI10.txt`, `text/SLOTHI10.txt` | Persistent top-ten score files for the bundled game doors |
| `tools/build.py` | Builds the programs plus the SDX disk image; also emits complete WFC debugger maps as `build/WFC.lbl` and `build/WFC.lst` |
| `tools/build_all.py` | Increments `VERSION` (patch by default), builds the SDX image, validates the ATR, and runs the SDX RDCONF, driver/cold-boot, RAM-disk, and TCP caller suites |
| `tools/release.py` | Bumps the version, validates the SDX image, creates the release commit/tag, pushes, and publishes the ATR plus checksums |
| `VERSION` | Mutineer-eX product and release-artifact version |
| `tools/atascii.py` | Converts text screens between PC text and ATASCII |
| `EXBASIC_COMPILER_FEEDBACK.md` | Living exBASIC compiler bug, optimization, measurement, workaround and regression-test log |
| `tools/atrx.py`, `tools/detok.py` | Extract files from a DOS 2 ATR and list tokenized Atari BASIC programs |
| `tools/sdfs.py` | Build, check, list and extract SpartaDOS SDFS ATR images |
| `drivers/RHND850.COM` | Supported resident R: handler for a real or emulated Atari 850 |
| `drivers/RS232.COM` | Legacy Atari 850 bootstrap retained for reference |
| `tools/sdx_bbs_test.py` | Persistent SDFS cold-boot acceptance for WFC with every packaged backend, including the Atari 850 handler |
| `tools/sdx_test_support.py` | Helpers shared by the SDX tests (symbols, BBS.CFG lines, screen text) |
| `tools/altirra_frame.py` | Saves Altirra's own emulator frame as PNG (used by `MUTINEER_WFC_SHOT`) |
| `tools/exmodem_altirra/` | The eX/MODEM firmware as an Altirra custom device; see its README |
| `tools/sdx_rdconf_test.py`, `tools/sdx_rdconf_planner_test.py` | RDCONF's SDX `AUTOEXEC.BAT` writer and its RAM-drive file picker |
| `tools/sdx_ramdisk_test.py` | Proves cached caller modules work from the `DO:` RAM cache while WFC stays on D1: |
| `tools/sdx_telnet_test.py`, `tools/sdx_ramdisk_telnet_test.py` | Real NHAND/FujiNet TCP registration and MESSAGE/MAINBBS module-chain journeys, including the no-D1-fallback RAM-disk path |
| `original/` | The files of the 1983 disk, as extracted |
| `listings/` | Listings of the original Atari BASIC programs |
| `disk/mutinrex-sdx-v<VERSION>.atr` | The versioned SpartaDOS X work disk (SDFS 2.1, volume `MUTINREX`) |

## Publishing a release

Commit the feature/fix changes to publish, make sure `gh auth status` shows the
GitHub account that owns the repository, and run from a clean worktree:

```
python tools/release.py
```

The script increments the patch version by default, synchronizes maintained
version banners, rebuilds and checks the image, runs the complete SDX
acceptance matrix, commits the version change, creates `v<VERSION>`, atomically
pushes the current branch and tag to `origin`, and publishes the ATR plus
`SHA256SUMS.txt` on GitHub. Every release advances the version; use
`--bump minor` or `--bump major` when appropriate. Use `--dry-run` to perform
the local build/package, print the remote commands, and restore the source
version afterward. The script refuses dirty trees, conflicting tags,
non-fast-forward branches, and existing releases rather than overwriting them.

## Status

Ported: the BBS (`AMIS.BBS`) as independently loaded REMMS modules, with separate INIT
and CONFIG utilities. CONFIG compacts active message data when a base path or
access level is moved, while the daily scheduler can compact/rotate every base,
rebuild the file catalog, and exchange ExpressNet FMail. The original
standalone message-file compactor (also named `MESSAGE.COM` on the 1983 disk;
the new module now uses that filename) is superseded by this maintenance job.
Still not ported are `CALLERS.COM` (trims the callers list),
`EXPAND.BAS` (makes the data files bigger) and `AUTODIAL` (a phone list
editor, not part of the BBS).
