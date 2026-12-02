"""Builds Mutineer-eX: the programs and the EOS work disk.

Usage:  python tools/build.py [--no-disk]

  build/WFC.XEX            wait-for-call module
                           (includes login/register)
  build/MAINBBS.XEX        main BBS loop
  build/MESSAGE.XEX        message bases
  build/MSGSAVE.XEX        FSE message-commit helper
  build/MAIL.XEX           private user-to-user e-mail
  build/FSE.XEX            native ATASCII full-screen text editor
  build/JOBS.XEX           scheduled maintenance runner
  build/FMAIL.XEX          ExpressNet packet preparation/import
  build/FMNET.XEX          ExpressNet link transport
  build/FILES.XEX          file bases
  build/DOORS.XEX          door catalog and launcher
  build/BJACK.XEX          blackjack game door
  build/SLOTS.XEX          three-reel slot-machine door
  build/REMMS.COM          REMMS 1.10 resident serial/session manager
  drivers/RHND850.COM      Atari 850 resident R: handler
  drivers/RS232.COM        legacy Atari 850 bootstrap retained for reference
  build/RVRFULL.SYS        full-handshake R-Verter EOS device driver
  build/RVRTWOW.SYS        two-wire R-Verter EOS device driver
  build/NHAND.SYS          FujiNet EOS device driver
  build/TDAPE.COM          transient APETime helper
  build/CONFIG.XEX         four-part administration console
  build/JOBCONF.XEX        scheduled-job editor
  build/FMCONF.XEX         ExpressNet/FMail editor
  build/RDCONF.XEX         RAM-disk capacity planner and file picker
  build/INIT.XEX           one-time board initialization
  disk/mutinrex-eos-v<VERSION>.atr  exOS work disk (native EOSFS v2 format)
  disk/mutinrex-sdx-v<VERSION>.atr  SpartaDOS X work disk (SDFS 2.1 format)

The programs use lowercase .com names on the case-sensitive EOSFS disk. EOS
loads exactly one R: backend from eossys.sys with DEVICE, then eosauto.bat
starts remms.com and wfcload.com.
The SDX image packages the same relocatable backends as uppercase .COM files.
exBASIC RUN chains the remaining modules.

Every screen has an ASCII text/*.txt file and a native ATASCII
text/*.ata file. Both versions are copied to disk as NAME.TXT and
NAME.ATA. See tools/atascii.py for editing the binary .ata files.
"""
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
_TOOL_ROOTS = (
    os.path.join(ROOT, "tools"),
    r"C:\Program Files\exBASIC Studio Contributors\exBASIC Studio\tools",
    os.path.expandvars(r"%LOCALAPPDATA%\Programs\exBASIC Studio\tools"),
    os.path.expandvars(r"%LOCALAPPDATA%\Programs\exBASIC Studio personal-rick\tools"),
)
TOOLS = next((candidate for candidate in _TOOL_ROOTS
              if os.path.isfile(os.path.join(candidate, "exbasic", "exbasic.exe"))),
             _TOOL_ROOTS[0])
EXBASIC = os.environ.get("EXBASIC", os.path.join(TOOLS, "exbasic", "exbasic.exe"))
# exOS 0.4 uses native EOSFS v2 ($47) with extent maps and 44-byte directory
# entries. Keep the former 16 MiB capacity while reproducing the metadata and
# boot sectors emitted by exOS FORMAT.
DISK_SECTORS = 65535
DISK_SECTOR_SIZE = 256
ATR_SIZE = 16_776_592
PRODUCT_NAME = "Mutineer-eX"
PRODUCT_ID = "mutinrex"
VOLUME_NAME = "MUTINREX"
FORBIDDEN_BRANDS = (
    "ex" + "AMIS",
    "exA." + "M.I.S.",
    "AMIS" + " CFG",
    "AMIS" + "_exBASIC",
)


def read_version():
    """Return the release version shared by packaging and documentation."""
    with open(os.path.join(ROOT, "VERSION"), encoding="ascii") as f:
        version = f.read().strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version):
        sys.exit("VERSION must contain a semantic version such as 1.0.0")
    return version


VERSION = read_version()
EOS_ATR_RELATIVE_PATH = "disk/%s-eos-v%s.atr" % (PRODUCT_ID, VERSION)
SDX_ATR_RELATIVE_PATH = "disk/%s-sdx-v%s.atr" % (PRODUCT_ID, VERSION)
SOURCE_VERSION = re.compile(rb"Mutineer-eX ([0-9]+\.[0-9]+\.[0-9]+)")


def audit_source_versions():
    """Keep compiled on-screen banners aligned with the release artifact."""
    failures = []
    source_root = os.path.join(ROOT, "src")
    for name in sorted(os.listdir(source_root)):
        if not name.lower().endswith(".bas"):
            continue
        filename = os.path.join(source_root, name)
        with open(filename, "rb") as f:
            contents = f.read()
        for match in SOURCE_VERSION.finditer(contents):
            found = match.group(1).decode("ascii")
            if found != VERSION:
                failures.append("src/%s displays %s" % (name, found))
    text_root = os.path.join(ROOT, "text")
    for name in sorted(os.listdir(text_root)):
        if not name.lower().endswith(".txt"):
            continue
        filename = os.path.join(text_root, name)
        with open(filename, "rb") as f:
            contents = f.read()
        for match in SOURCE_VERSION.finditer(contents):
            found = match.group(1).decode("ascii")
            if found != VERSION:
                failures.append("text/%s displays %s" % (name, found))
    if failures:
        sys.exit("source banners do not match VERSION %s:\n  %s\n"
                 "run tools/build_all.py so the release bump updates them" %
                 (VERSION, "\n  ".join(failures)))


def audit_explicit_console_input():
    """Reject inherited-console reads outside GRAPHICS-owned admin tools."""
    failures = []
    pattern = re.compile(r"\b(?:INPUT|GET)\b(?!\s*#)", re.IGNORECASE)

    def basic_code(line):
        """Remove quoted strings and apostrophe comments from one BASIC line."""
        code = []
        quoted = False
        for char in line:
            if char == "'" and not quoted:
                break
            if char == '"':
                quoted = not quoted
                code.append(" ")
            elif quoted:
                code.append(" ")
            else:
                code.append(char)
        return "".join(code)

    graphics_console_sources = {
        "config.bas", "config_common.bas", "config_files.bas",
        "config_general.bas", "config_messages.bas", "config_users.bas",
        "config_areas.bas", "config_jobs.bas", "jobconf.bas",
        "fmconf.bas", "init.bas", "rdconf.bas",
    }
    for entrypoint in ("config.bas", "init.bas", "rdconf.bas"):
        with open(path("src/" + entrypoint), encoding="ascii") as f:
            lines = list(f)
        graphics_line = next(
            (number for number, line in enumerate(lines, 1)
             if "GRAPHICS 0" in basic_code(line).upper()), None)
        input_line = next(
            (number for number, line in enumerate(lines, 1)
             if pattern.search(basic_code(line))), None)
        if graphics_line is None or (input_line is not None and
                                     graphics_line > input_line):
            failures.append("src/%s does not initialize IOCB #0 before input" %
                            entrypoint)
    for name in sorted(os.listdir(path("src"))):
        if not name.lower().endswith(".bas"):
            continue
        filename = path("src/" + name)
        with open(filename, encoding="ascii") as f:
            for line_number, line in enumerate(f, 1):
                if (pattern.search(basic_code(line)) and
                        name.lower() not in graphics_console_sources):
                    failures.append("src/%s:%d" % (name, line_number))
    if failures:
        sys.exit("console INPUT/GET depends on an inherited IOCB:\n  " +
                 "\n  ".join(failures))


def audit_branding():
    """Reject retired branding in maintained source and packaged screens."""
    ignored_dirs = {".git", "build", "disk", "listings", "original", "tmp"}
    checked_suffixes = {
        ".asm", ".ata", ".bas", ".md", ".ps1", ".py", ".txt"
    }
    failures = []
    for directory, dirs, files in os.walk(ROOT):
        dirs[:] = [name for name in dirs if name not in ignored_dirs]
        for name in files:
            if os.path.splitext(name)[1].lower() not in checked_suffixes:
                continue
            filename = os.path.join(directory, name)
            with open(filename, "rb") as f:
                contents = f.read().lower()
            for retired in FORBIDDEN_BRANDS:
                if retired.lower().encode("ascii") in contents:
                    failures.append("%s contains %s" %
                                    (os.path.relpath(filename, ROOT), retired))
    if failures:
        sys.exit("retired branding remains:\n  " + "\n  ".join(failures))


def audit_packaged_branding(atr, expect_eos):
    """Reject malformed filesystem metadata and retired packaged branding."""
    volume = sdfs.Volume(atr)
    entries = volume.check()
    if volume.errors:
        sys.exit("invalid release ATR: " + "; ".join(volume.errors))
    failures = []
    if volume.eosfs != expect_eos:
        failures.append("filesystem is %s, expected %s" %
                        ("EOSFS" if volume.eosfs else "SDFS",
                         "EOSFS" if expect_eos else "SDFS"))
    if expect_eos:
        expected_mapents = (volume.seclen - 4) // 4
        if volume.header_mapents != expected_mapents:
            failures.append("EOSFS header has %d extent slots, expected %d" %
                            (volume.header_mapents, expected_mapents))
        boot = (volume.img.sector(1) + volume.img.sector(2) +
                volume.img.sector(3))
        expected_boot = sdfs.EOSFS_BOOTCODE
        if (boot[6:9] != expected_boot[6:9] or
                boot[44:] != expected_boot[44:]):
            failures.append("EOSFS boot sectors do not match EOS FORMAT")
    elif volume.version != 0x21:
        failures.append("SDFS revision is $%02X, expected $21" % volume.version)
    alloc_hint = volume.boot[18] | volume.boot[19] << 8
    if alloc_hint and alloc_hint in volume.bitmap_used():
        failures.append("EOSFS allocation hint points at used sector %d" %
                        alloc_hint)
    for filename, entry in entries:
        candidate = filename.encode("latin-1") + b"\0" + entry.get("data", b"")
        lowered = candidate.lower()
        for retired in FORBIDDEN_BRANDS:
            if retired.lower().encode("ascii") in lowered:
                failures.append("%s contains %s" % (filename, retired))
    if failures:
        sys.exit("invalid release ATR:\n  " + "\n  ".join(failures))

# An 8 KB bank of EOS.car is mapped at $A000-$BFFF.  In GRAPHICS 0 the
# last byte below the screen is therefore about $9C1F.  CONFIG must leave
# enough heap for every compiler string, its small fixed arrays and some
# runtime headroom; otherwise it exits with ERROR- 2 before showing a menu.
EOS_CART_MEMTOP = 0x9C1F
CONFIG_ARRAY_BYTES = 125 + 125 + 26 + 26 + 26
CONFIG_HEAP_SAFETY = 1024
# 43 strings have linked fixed buffers. Two additional compiler string
# slots are borrowed function parameters and never own 256-byte storage.
CONFIG_FIXED_STRINGS = 45
# ControlChar(0..2), StartOption(0..2), MsgText(0), BaseLevel(0..25),
# BasePresent(0..25), MonthDays(0..12), and WfcJob(0..4) WORD.
WFC_ARRAY_BYTES = 3 + 3 + 1 + 26 + 26 + 13 + 10
WFC_BUFFER_BYTES = 257
WFC_BUFFER_RESERVE = 9600
# LoadSettings.Value$ is the one startup string that deliberately keeps the
# compiler's normal 256-byte allocation. Resolver/area temporaries are bound
# by fixed_area_strings.asm and are already below EXB_FREE.
WFC_DYNAMIC_STRING_BYTES = 256
WFC_HEAP_SAFETY = 768
WFCLOAD_ARRAY_BYTES = 960 + 125 + 25 + 3
WFCLOAD_HEAP_SAFETY = 768
RDCONF_ARRAY_BYTES = 4224 + 186 + 176 + 88 + 125 + 3
RDCONF_HEAP_SAFETY = 2048
VARIABLE_TABLE_BYTES = 512
VARIABLE_HEADROOM = {
    "src/message_module.bas": 8,
    "src/fmail_module.bas": 8,
}
# Modules that load the native XMODEM/YMODEM overlay at $8900 over their own
# memory (see LoadTransferOverlay and FMNET).
OVERLAY_LOADERS = ("src/files_module.bas", "src/fmnet_module.bas")

sys.path.insert(0, os.path.join(ROOT, "tools"))
import atascii  # noqa: E402
import sdfs  # noqa: E402
import wfc_screen  # noqa: E402

PROGRAMS = [
    ("src/wfc.bas", "build/WFC.XEX", "wfc.com", ["src/fixed_strings.asm", "src/wfc_display.asm"]),
    ("src/wfc_old.bas", "build/WFCOLD.XEX", "wfcold.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/login_module.bas", "build/LOGIN.XEX", "login.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/mainbbs.bas", "build/MAINBBS.XEX", "mainbbs.com", ["src/fixed_strings.asm"]),
    ("src/message_module.bas", "build/MESSAGE.XEX", "message.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/msgsave_module.bas", "build/MSGSAVE.XEX", "msgsave.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/mail_module.bas", "build/MAIL.XEX", "mail.com", ["src/fixed_strings.asm"]),
    ("src/fse_module.bas", "build/FSE.XEX", "fse.com", ["src/fixed_strings.asm"]),
    ("src/jobs_module.bas", "build/JOBS.XEX", "jobs.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/fmail_module.bas", "build/FMAIL.XEX", "fmail.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/fmnet_module.bas", "build/FMNET.XEX", "fmnet.com", ["src/fixed_strings.asm"]),
    ("src/wfcload.bas", "build/WFCLOAD.XEX", "wfcload.com", []),
    ("src/files_module.bas", "build/FILES.XEX", "files.com", ["src/fixed_strings.asm", "src/fixed_area_strings.asm"]),
    ("src/doors_module.bas", "build/DOORS.XEX", "doors.com", ["src/fixed_strings.asm"]),
    ("src/door_blackjack.bas", "build/BJACK.XEX", "bjack.com", ["src/fixed_strings.asm"]),
    ("src/door_slots.bas", "build/SLOTS.XEX", "slots.com", ["src/fixed_strings.asm"]),
    ("src/rdconf.bas", "build/RDCONF.XEX", "rdconf.com", ["src/rdconf_strings.asm"]),
    ("src/config.bas", "build/CONFIG.XEX", "config.com", ["src/config_strings.asm"]),
    ("src/jobconf.bas", "build/JOBCONF.XEX", "jobconf.com", []),
    ("src/fmconf.bas", "build/FMCONF.XEX", "fmconf.com", []),
    ("src/init.bas", "build/INIT.XEX", "init.com", []),
]
SCREENS = ["WFC", "WELC", "BULL", "FUNC", "HELP", "MESGM", "FILEM",
           "NEWU"]
ATASCII_DOWNLOADS = [("TEST.UDL.txt", "TEST.TT1")]
FILE_CATALOG = ("FILES.dat", "FILES.DAT")
DOOR_CATALOG = ("DOORS.dat", "DOORS.DAT")
HIGH_SCORE_FILES = [("BJHI10.txt", "BJHI10.TXT"),
                    ("SLOTHI10.txt", "SLOTHI10.TXT")]
DRIVER_FILES = [
    ("drivers/RHND850.COM", "rhnd850.com"),
    ("drivers/RS232.COM", "rs232.com"),
    # exOS DEVICE appends lowercase `.sys`; native EOSFS names are case
    # sensitive, so the on-disk extensions must match exactly.
    ("build/RVRFULL.SYS", "RVRFULL.sys"),
    ("build/RVRTWOW.SYS", "RVRTWOW.sys"),
    ("build/NHAND.SYS", "NHAND.sys"),
    ("build/REMMS.COM", "remms.com"),
    ("build/TDAPE.COM", "tdape.com"),
]
SDX_ONLY_FILES = [("build/BOOTWAIT.COM", "BOOTWAIT.COM")]
SDX_DRIVER_RENAMES = {
    "RVRFULL.sys": "RVRFULL.COM",
    "RVRTWOW.sys": "RVRTWOW.COM",
    "NHAND.sys": "NHAND.COM",
}
TOOLKIT_FILES = [("/apetime.com", "apetime.com")]
EOS_TOOLKIT = "RESOURCES/EOSTK.atr"
# CONFIG rewrites this as DEVICE RTIME8 when that clock source is selected.
# JIFFY is the safe initial driver because it needs no optional RTC hardware.
EOS_SYSTEM_FILES = [
    ("eossys.sys", b"SET PATH=CAR:;D1:\x9bDEVICE JIFFY\x9b"),
    ("eosauto.bat", b"SET PATH=CAR:;D1:\x9b"),
]
EOS_PLATFORM_MARKER = ("EOS.ENV", b"MUTINREX EOS 1\x9b")
SDX_PLATFORM_MARKER = ("SDX.ENV", b"MUTINREX SDX 1\x9b")
def ramcache_default(target_prefix):
    """Build explicit source-to-runtime cache mappings for one platform."""
    sources = [
        "D1:wfcload.com", "D1:wfc.com", "D1:login.com", "D1:WFC.SCR",
        "D1:mainbbs.com", "D1:message.com", "D1:msgsave.com",
        "D1:mail.com", "D1:fse.com", "D1:files.com", "D1:doors.com",
        "D1:jobs.com", "D1:fmail.com", "D1:fmnet.com", "D1:bjack.com", "D1:slots.com",
    ]
    sources += [
        "D1:%s.%s" % (name, extension)
        for name in SCREENS for extension in ("TXT", "ATA")
    ]
    if target_prefix == "O:":
        sources.insert(0, "D1:BBS.CFG")
    lines = ["MUTINREX RAMCACHE 2"]
    lines += [source + "|" + target_prefix + source.split(":", 1)[1]
              for source in sources]
    return ("\x9b".join(lines) + "\x9b").encode("latin-1")


SHARED_CONFIG_FILES = [
    ("JOBS.CFG", b"MUTINREX JOBS 1\x9b0\x9b3\x9b0\x9b7\x9b500\x9b0\x9b"),
    ("FMAIL.CFG", b"MUTINREX FMAIL 2\x9bMUTINEER-EX\x9bUNKNOWN\x9b0\x9b"),
    ("FMBASE.CFG", b"MUTINREX FMBASE 1\x9bNNNNNNNNNNNNNNNNNNNNNNNNNN\x9b"),
]


def path(rel):
    return os.path.join(ROOT, *rel.split("/"))


def toolkit_file(name):
    """Read one file from the exOS release's native EOSFS toolkit disk."""
    volume = sdfs.Volume(path(EOS_TOOLKIT))
    for filename, entry in volume.check():
        if filename.lower() == name.lower() and not entry["status"] & sdfs.ST_DIR:
            if volume.errors:
                sys.exit("invalid exOS toolkit image: " + "; ".join(volume.errors))
            return entry["data"]
    sys.exit("missing %s in %s" % (name, EOS_TOOLKIT))


MADS = os.environ.get("MADS", path("tools/mads.exe"))
XFER_OVERLAY_BASE = 0x8900
XFER_OVERLAY_LIMIT = 0x9C20
XFER_OVERLAYS = [
    ("RESOURCES/transfer/xmodem/xmsend.asm", "build/XMSEND.XEX",
     "build/XMSEND.OVL", "xmsend.ovl", 1, 1),
    ("RESOURCES/transfer/xmodem/xmrecv.asm", "build/XMRECV.XEX",
     "build/XMRECV.OVL", "xmrecv.ovl", 1, 2),
    ("RESOURCES/transfer/ymodem/ymsend.asm", "build/YMSEND.XEX",
     "build/YMSEND.OVL", "ymsend.ovl", 4, 1),
    ("RESOURCES/transfer/ymodem/ymrecv.asm", "build/YMRECV.XEX",
     "build/YMRECV.OVL", "ymrecv.ovl", 4, 2),
]


def compile_program(src, out, modules):
    cmd = [EXBASIC, "-t:atari", "-I:" + path("src"), "-I:" + path("lib"),
           "-o", path(out)]
    # REMMS 1.10 occupies $1E00-$3CFE. The live BBS modules load above it;
    # CONFIG and INIT run before REMMS (or after WFC quits) and keep their
    # lower address because CONFIG needs the extra EOS-cartridge heap.
    if src not in ("src/config.bas", "src/init.bas"):
        cmd.append("-S:16384")
    if src in ("src/message_module.bas", "src/msgsave_module.bas", "src/mail_module.bas", "src/fse_module.bas"):
        # The message/mail editors are over the address-space limit when
        # their hottest paths are expanded to native 6502; bytecode is smaller.
        cmd.append("-no-native")
    if src == "src/files_module.bas":
        # FILES loads the native XMODEM/YMODEM overlay at $8900-$9C1F, so its
        # code, fixed strings and first heap arrays must end below $8900
        # (audited by audit_overlay_clearance). Bytecode keeps them there.
        cmd.append("-no-native")
    if src in ("src/jobs_module.bas", "src/fmail_module.bas",
               "src/login_module.bas"):
        # The automatic optimizer probes six layouts.  Its native-all and
        # hot-with-extended-instructions candidates cannot fit below $BC20,
        # so these larger modules emit ld65 overflow errors before the
        # successful candidate.
        # Select that known-good candidate directly: one link, no false
        # overflow diagnostics, and the same hot-path native code as before.
        cmd += ["-native:hot", "-no-ext"]
    if src in ("src/wfc.bas", "src/wfc_old.bas"):
        # EOS keeps its cartridge mapped at $A000-$BFFF while starting WFC.
        # exBASIC allocates default string storage before BASIC can call the
        # compact-string binder, so the native-heavy image crosses MEMTOP and
        # exits to EOS with ERROR- 2.  Bytecode leaves startup headroom while
        # preserving the REMMS ABI and all WFC behavior.
        cmd.append("-no-native")
    if src == "src/rdconf.bas":
        # RDCONF runs while the EOS cartridge is mapped and holds the full
        # candidate table plus directory strings.  Bytecode leaves about
        # 1.3 KB more runtime heap than the optimizer's mixed native image.
        cmd.append("-no-native")
    if src == "src/config.bas":
        # Area migration adds several disk-copy paths to CONFIG. Bytecode
        # keeps the EOS-cartridge heap margin while fixed buffers hold the
        # known-size global strings.
        cmd.append("-no-native")
    # Keep debugger symbols/listings for programs whose memory layout is
    # audited below or constrained by the mapped EOS cartridge. WFC's symbols
    # are also the canonical address map for diagnosing startup ERROR- 2.
    if out in ("build/CONFIG.XEX", "build/WFC.XEX", "build/WFCLOAD.XEX",
               "build/RDCONF.XEX",
               "build/FMNET.XEX", "build/MESSAGE.XEX", "build/FMAIL.XEX",
               "build/FILES.XEX"):
        cmd.append("-g")
    cmd += [path(src)] + [path(module) for module in modules]
    print(">", os.path.basename(src))
    result = subprocess.run(cmd, capture_output=True, text=True)
    diagnostics = result.stdout + result.stderr
    for line in diagnostics.splitlines():
        if not line.startswith(("BAS compile", "ASM assemble", "LINK")):
            print("  " + line)
    if result.returncode != 0:
        sys.exit("compile failed: " + src)
    if "ld65: Error:" in diagnostics:
        sys.exit("compiler tried a failed link layout: " + src)
    if src in VARIABLE_HEADROOM:
        audit_variable_headroom(src, out, VARIABLE_HEADROOM[src])
    if src in OVERLAY_LOADERS:
        audit_overlay_clearance(src, out)


def audit_overlay_clearance(src, out):
    """Keep live module data out of the transfer overlay's load area.

    The overlay is read into $8900-$9C1F while the module is resident. Its
    variables and persistent fixed strings must end below $8900; only the
    per-command scratch buffers from FIXED_STRING_SCRATCH upward (and the
    heap above them) may be overwritten. Otherwise a download or upload
    silently replaces FileName$, SystemFile$ and friends with overlay code.
    """
    label_file = os.path.splitext(path(out))[0] + ".lbl"
    with open(label_file, encoding="ascii") as f:
        labels = f.read()
    found = {}
    for name in ("FIXED_STRING_SCRATCH", "EXB_FREE"):
        match = re.search(r"^al\s+([0-9A-Fa-f]+)\s+\.%s$" % name,
                          labels, re.MULTILINE)
        if match is None:
            sys.exit("cannot audit overlay clearance (%s): %s" % (name, src))
        found[name] = int(match.group(1), 16)
    scratch = found["FIXED_STRING_SCRATCH"]
    print("  overlay clearance: live data ends $%04X (%d bytes below $%04X)"
          % (scratch, XFER_OVERLAY_BASE - scratch, XFER_OVERLAY_BASE))
    if scratch > XFER_OVERLAY_BASE:
        sys.exit("%s: live data reaches $%04X, inside the transfer overlay "
                 "at $%04X" % (src, scratch, XFER_OVERLAY_BASE))


def audit_variable_headroom(src, out, minimum):
    """Require spare exBASIC variable slots in the two tightest modules."""
    label_file = os.path.splitext(path(out))[0] + ".lbl"
    with open(label_file, encoding="ascii") as f:
        labels = f.read()
    start_match = re.search(
        r"^al\s+([0-9A-Fa-f]+)\s+\.EXB_VARS$", labels, re.MULTILINE)
    end_match = re.search(
        r"^al\s+([0-9A-Fa-f]+)\s+\.EXB_VARS_END$", labels, re.MULTILINE)
    if start_match is None or end_match is None:
        sys.exit("cannot audit variable table: " + src)
    used = int(end_match.group(1), 16) - int(start_match.group(1), 16)
    free = VARIABLE_TABLE_BYTES - used
    print("  variable table: %d/%d bytes (%d free)" %
          (used, VARIABLE_TABLE_BYTES, free))
    if free < minimum:
        sys.exit("variable-table headroom below %d bytes: %s has %d" %
                 (minimum, src, free))


def assemble(source, output, defines=()):
    """Assemble one REMMS component, retaining labels/listing for audits."""
    stem = os.path.splitext(os.path.basename(output))[0]
    cmd = [MADS, os.path.basename(source)]
    cmd += ["-d:" + define for define in defines]
    cmd += ["-o:" + path(output),
            "-l:" + path("build/" + stem + ".lst"),
            "-t:" + path("build/" + stem + ".lab")]
    print("> " + os.path.basename(source))
    result = subprocess.run(cmd, cwd=path(os.path.dirname(source)),
                            capture_output=True, text=True)
    for line in (result.stdout + result.stderr).splitlines():
        if line.strip():
            print("  " + line)
    if result.returncode != 0:
        sys.exit("compile failed: " + source)


def compile_remms():
    """Build the matched REMMS 1.10 core and every R: backend."""
    assemble("RESOURCES/REMMS/src/remms_sdx.asm", "build/REMMS.COM")
    assemble("RESOURCES/REMMS/rverter/rvrhand.asm", "build/RVRFULL.SYS",
             ("RVR_FULL=1",))
    assemble("RESOURCES/REMMS/rverter/rvrhand.asm", "build/RVRTWOW.SYS",
             ("RVR_FULL=0",))
    assemble("RESOURCES/REMMS/nhand/nhand.asm", "build/NHAND.SYS")
    assemble("RESOURCES/REMMS/td/tdape.asm", "build/TDAPE.COM")
    assemble("src/bootwait.asm", "build/BOOTWAIT.COM")


def flatten_xfer_overlay(source, output, protocol, direction):
    """Convert a MADS XEX into the flat image loaded at $8900."""
    with open(path(source), "rb") as f:
        data = f.read()
    segments = []
    at = 0
    while at < len(data):
        if at + 2 > len(data):
            sys.exit("truncated XEX marker in " + source)
        start = int.from_bytes(data[at:at + 2], "little")
        at += 2
        if start == 0xFFFF:
            continue
        if at + 2 > len(data):
            sys.exit("truncated XEX segment in " + source)
        end = int.from_bytes(data[at:at + 2], "little")
        at += 2
        size = end - start + 1
        if size <= 0 or at + size > len(data):
            sys.exit("invalid XEX segment in " + source)
        payload = data[at:at + size]
        at += size
        if start == 0x02E0 and end == 0x02E1:
            continue
        if start < XFER_OVERLAY_BASE or end >= XFER_OVERLAY_LIMIT:
            sys.exit("transfer overlay segment $%04X-$%04X is outside "
                     "$%04X-$%04X" % (start, end, XFER_OVERLAY_BASE,
                                       XFER_OVERLAY_LIMIT - 1))
        segments.append((start, payload))
    if not segments:
        sys.exit("transfer overlay has no load segments: " + source)
    last = max(start + len(payload) for start, payload in segments)
    image = bytearray(last - XFER_OVERLAY_BASE)
    for start, payload in segments:
        offset = start - XFER_OVERLAY_BASE
        image[offset:offset + len(payload)] = payload
    if image[:4] != b"MXP1" or image[4] != 1 or image[5] != protocol:
        sys.exit("invalid native transfer overlay header: " + source)
    if image[6] != direction:
        sys.exit("native transfer overlay direction mismatch: " + source)
    direct = int.from_bytes(image[12:14], "little")
    if not XFER_OVERLAY_BASE <= direct < last:
        sys.exit("native transfer overlay has invalid direct entry: " + source)
    with open(path(output), "wb") as f:
        f.write(image)
    print("  %-12s $%04X-$%04X direct=$%04X" %
          (os.path.basename(output), XFER_OVERLAY_BASE, last - 1, direct))


def compile_xfer_overlays():
    """Build the native XMODEM overlays consumed by FMNET."""
    define = "PROTO_BASE=$%04X" % XFER_OVERLAY_BASE
    for source, xex, overlay, _, protocol, direction in XFER_OVERLAYS:
        assemble(source, xex, (define,))
        flatten_xfer_overlay(xex, overlay, protocol, direction)


def verify_remms_locator():
    """Keep discovery inside resident RAM and below the module load address."""
    labels = {}
    with open(path("build/REMMS.lab"), encoding="ascii") as source:
        for line in source:
            match = re.match(
                r"^\S+\s+([0-9A-Fa-f]{4})\s+([A-Za-z_][A-Za-z0-9_]*)$",
                line.strip(),
            )
            if match:
                labels[match.group(2).upper()] = int(match.group(1), 16)
    required = ("REMMS_LOCATOR", "REMMS_END")
    missing = [name for name in required if name not in labels]
    if missing:
        sys.exit("REMMS listing lacks " + ", ".join(missing))
    locator = labels["REMMS_LOCATOR"]
    resident_end = labels["REMMS_END"]
    if locator != 0x3EB0 or resident_end != locator + 16:
        sys.exit("REMMS resident locator moved or has the wrong size")
    if resident_end > 0x4000:
        sys.exit("REMMS resident locator overlaps the $4000 module region")
    print("  resident locator: $%04X-$%04X; module gap: %d bytes" %
          (locator, resident_end - 1, 0x4000 - resident_end))


def verify_config_heap():
    """Reject CONFIG builds that cannot run while EOS.car is mapped."""
    with open(path("build/CONFIG.lbl"), encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels, re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/CONFIG.lbl")
    free_start = int(match.group(1), 16)

    with open(path("build/CONFIG.lst"), encoding="utf-8") as f:
        string_count = sum("; string variable" in line for line in f)
    dynamic_strings = string_count - CONFIG_FIXED_STRINGS
    if dynamic_strings < 0:
        sys.exit("CONFIG fixed-string count exceeds compiler string table")
    required = dynamic_strings * 256 + CONFIG_ARRAY_BYTES + CONFIG_HEAP_SAFETY
    available = EOS_CART_MEMTOP + 1 - free_start
    if required > available:
        sys.exit("CONFIG needs %d heap bytes but EOS.car leaves %d; "
                 "reduce arrays or strings" % (required, available))
    print("  EOS cartridge heap margin: %d bytes" % (available - required))


def verify_wfc_heap():
    """Ensure WFC retains startup heap with EOS.car mapped."""
    with open(path("build/WFC.lbl"), encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels, re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/WFC.lbl")
    free_start = int(match.group(1), 16)
    available = EOS_CART_MEMTOP + 1 - free_start
    if available > WFC_BUFFER_RESERVE + 256:
        sys.exit("WFC can select a larger Buf under EOS; increase its "
                 "BufReserve or update the heap audit")
    required = (WFC_ARRAY_BYTES + WFC_BUFFER_BYTES +
                WFC_DYNAMIC_STRING_BYTES + WFC_HEAP_SAFETY)
    if available < required:
        sys.exit("WFC needs %d heap bytes but EOS.car leaves %d; reduce its "
                 "linked image or fixed buffers" % (required, available))
    margin = available - required
    if margin < 256:
        sys.exit("WFC audited heap headroom is %d bytes; at least 256 bytes "
                 "is required beyond the 768-byte safety reserve" % margin)
    print("  EOS WFC startup heap margin: %d bytes" % margin)


def verify_wfcload_heap():
    """Audit WFCLOAD's fixed snapshot work areas and transient strings."""
    with open(path("build/WFCLOAD.lbl"), encoding="ascii") as source:
        labels = source.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels,
                      re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/WFCLOAD.lbl")
    free_start = int(match.group(1), 16)
    with open(path("build/WFCLOAD.lst"), encoding="utf-8") as source:
        string_count = sum("; string variable" in line for line in source)
    available = EOS_CART_MEMTOP + 1 - free_start
    required = (WFCLOAD_ARRAY_BYTES + string_count * 256 +
                WFCLOAD_HEAP_SAFETY)
    if available < required:
        sys.exit("WFCLOAD needs %d heap bytes (%d strings, snapshot arrays, "
                 "and 768 safety) but EOS.car leaves %d" %
                 (required, string_count, available))
    print("  EOS WFCLOAD heap margin: %d bytes (%d strings)" %
          (available - required, string_count))


def build_wfc_template(destination):
    """Generate the raw ROM screen-code asset from its editable source."""
    with open(path("text/WFC.ata.txt"), encoding="ascii") as source:
        payload = wfc_screen.build_template(source.read())
    with open(destination, "wb") as output:
        output.write(payload)
    print("  WFC.SCR: 40x24, %d bytes, %d fixed fields" %
          (len(payload), len(wfc_screen.FIELDS)))


def audit_wfc_display_helper():
    """Keep the native dashboard helper within the six-DLI compromise."""
    with open(path("src/wfc_display.asm"), encoding="ascii") as source:
        text = source.read()
    match = re.search(r"patch_offsets:\s*\.byte\s*([^\r\n]+)", text)
    if not match:
        sys.exit("WFC display helper has no audited patch_offsets table")
    offsets = [value.strip() for value in match.group(1).split(",")]
    if len(offsets) != 6:
        sys.exit("WFC display helper must use exactly six DLIs, found %d" %
                 len(offsets))
    if re.search(r"\b(?:CHBASE|CHBAS)\b", text, re.IGNORECASE):
        sys.exit("WFC display helper must not install custom character memory")


def verify_rdconf_heap():
    """Keep RDCONF clear of ERROR-2 with SDX/EOS and handlers resident."""
    with open(path("build/RDCONF.lbl"), encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels, re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/RDCONF.lbl")
    free_start = int(match.group(1), 16)
    available = EOS_CART_MEMTOP + 1 - free_start
    required = RDCONF_ARRAY_BYTES + RDCONF_HEAP_SAFETY
    if required > available:
        sys.exit("RDCONF needs %d heap bytes but a mapped cartridge leaves %d; "
                 "reduce arrays or linked data" % (required, available))
    print("  cartridge heap margin after RDCONF arrays: %d bytes" %
          (available - required))


def main():
    if not os.path.isfile(EXBASIC):
        sys.exit("exBASIC compiler not found at %s; install exBASIC Studio, "
                 "extract the standalone compiler into tools/exbasic, or set "
                 "EXBASIC to exbasic.exe" % EXBASIC)
    if not os.path.isfile(MADS):
        sys.exit("MADS assembler not found at %s; restore tools/mads.exe or set "
                 "MADS to mads.exe" % MADS)
    audit_branding()
    audit_source_versions()
    audit_explicit_console_input()
    audit_wfc_display_helper()
    os.makedirs(path("build"), exist_ok=True)
    compile_remms()
    verify_remms_locator()
    compile_xfer_overlays()
    for src, out, _, modules in PROGRAMS:
        compile_program(src, out, modules)
        if out == "build/WFC.XEX":
            verify_wfc_heap()
        if out == "build/WFCLOAD.XEX":
            verify_wfcload_heap()
        if out == "build/RDCONF.XEX":
            verify_rdconf_heap()
        if out == "build/CONFIG.XEX":
            verify_config_heap()
    if "--no-disk" in sys.argv:
        return
    stage = path("build/disk")
    if os.path.isdir(stage):
        for old in os.listdir(stage):
            os.remove(os.path.join(stage, old))
    os.makedirs(stage, exist_ok=True)
    files = []
    for _, out, name, _ in PROGRAMS:
        dest = os.path.join(stage, name)
        with open(path(out), "rb") as f, open(dest, "wb") as g:
            g.write(f.read())
        files.append(dest)
    for source_name, disk_name in DRIVER_FILES:
        dest = os.path.join(stage, disk_name)
        with open(path(source_name), "rb") as f, open(dest, "wb") as g:
            g.write(f.read())
        files.append(dest)
    for _, _, source_name, disk_name, _, _ in XFER_OVERLAYS:
        dest = os.path.join(stage, disk_name)
        with open(path(source_name), "rb") as f, open(dest, "wb") as g:
            g.write(f.read())
        files.append(dest)
    for source_name, disk_name in TOOLKIT_FILES:
        dest = os.path.join(stage, disk_name)
        with open(dest, "wb") as g:
            g.write(toolkit_file(source_name))
        files.append(dest)
    for name in SCREENS:
        # Host .txt uses normal newlines. Disk ASCII uses CR so the
        # caller's optional R: line-feed setting remains authoritative.
        with open(path("text/" + name + ".txt"), encoding="ascii") as f:
            ascii_data = f.read().replace("\r\n", "\n").replace("\r", "\n")
        dest = os.path.join(stage, name + ".TXT")
        with open(dest, "wb") as g:
            g.write(ascii_data.replace("\n", "\r").encode("ascii"))
        files.append(dest)
        dest = os.path.join(stage, name + ".ATA")
        template = path("text/" + name + ".ata.txt")
        if os.path.exists(template):
            with open(template, encoding="ascii") as f, open(dest, "wb") as g:
                g.write(atascii.to_atari(f.read()))
        else:
            with open(path("text/" + name + ".ata"), "rb") as f, open(dest, "wb") as g:
                g.write(f.read())
        files.append(dest)
    dest = os.path.join(stage, "WFC.SCR")
    build_wfc_template(dest)
    files.append(dest)
    for source_name, disk_name in ATASCII_DOWNLOADS:
        dest = os.path.join(stage, disk_name)
        with open(path("text/" + source_name), encoding="ascii") as f, open(dest, "wb") as g:
            g.write(atascii.to_atari(f.read()))
        files.append(dest)
    source_name, disk_name = FILE_CATALOG
    dest = os.path.join(stage, disk_name)
    with open(path("text/" + source_name), encoding="ascii") as f, open(dest, "wb") as g:
        g.write(atascii.to_atari(f.read()))
    files.append(dest)
    source_name, disk_name = DOOR_CATALOG
    dest = os.path.join(stage, disk_name)
    with open(path("text/" + source_name), encoding="ascii") as f, open(dest, "wb") as g:
        g.write(atascii.to_atari(f.read()))
    files.append(dest)
    for source_name, disk_name in HIGH_SCORE_FILES:
        dest = os.path.join(stage, disk_name)
        with open(path("text/" + source_name), encoding="ascii") as f, open(dest, "wb") as g:
            g.write(atascii.to_atari(f.read()))
        files.append(dest)
    for disk_name, contents in EOS_SYSTEM_FILES:
        dest = os.path.join(stage, disk_name)
        with open(dest, "wb") as g:
            g.write(contents)
        files.append(dest)
    for disk_name, contents in SHARED_CONFIG_FILES:
        dest = os.path.join(stage, disk_name)
        with open(dest, "wb") as g:
            g.write(contents)
        files.append(dest)
    os.makedirs(path("disk"), exist_ok=True)
    contents = {}
    for filename in files:
        with open(filename, "rb") as f:
            contents[os.path.basename(filename)] = f.read()
    contents["RAMCACHE.CFG"] = ramcache_default("O:")
    contents[EOS_PLATFORM_MARKER[0]] = EOS_PLATFORM_MARKER[1]

    eos_atr = path(EOS_ATR_RELATIVE_PATH)
    print("> " + EOS_ATR_RELATIVE_PATH)
    sdfs.build(eos_atr, DISK_SECTORS, DISK_SECTOR_SIZE, contents,
               volname=VOLUME_NAME, eosfs=True)
    if os.path.getsize(eos_atr) != ATR_SIZE:
        sys.exit("wrong EOS ATR size after template build")
    audit_packaged_branding(eos_atr, True)

    sdx_contents = {}
    eos_only = {name for name, _ in EOS_SYSTEM_FILES}
    eos_only.add(EOS_PLATFORM_MARKER[0])
    for name, data in contents.items():
        if name in eos_only:
            continue
        sdx_contents[SDX_DRIVER_RENAMES.get(name, name).upper()] = data
    sdx_contents["RAMCACHE.CFG"] = ramcache_default("DO:")
    sdx_contents[SDX_PLATFORM_MARKER[0]] = SDX_PLATFORM_MARKER[1]
    for source_name, disk_name in SDX_ONLY_FILES:
        with open(path(source_name), "rb") as source:
            sdx_contents[disk_name] = source.read()
    sdx_atr = path(SDX_ATR_RELATIVE_PATH)
    print("> " + SDX_ATR_RELATIVE_PATH)
    sdfs.build(sdx_atr, DISK_SECTORS, DISK_SECTOR_SIZE, sdx_contents,
               volname=VOLUME_NAME, eosfs=False)
    if os.path.getsize(sdx_atr) != ATR_SIZE:
        sys.exit("wrong SDX ATR size after template build")
    audit_packaged_branding(sdx_atr, False)

    # A versioned build is a complete two-image release.  Remove older ATRs
    # only after both current images have been built and audited successfully,
    # so disk/ cannot misleadingly contain stale release candidates.
    keep = {os.path.abspath(eos_atr), os.path.abspath(sdx_atr)}
    for name in os.listdir(path("disk")):
        if not re.fullmatch(r"mutinrex-(?:(?:eos|sdx)-)?v[0-9]+\.[0-9]+\.[0-9]+\.atr",
                            name, re.IGNORECASE):
            continue
        candidate = os.path.abspath(path("disk/" + name))
        if candidate not in keep:
            os.remove(candidate)
            print("  Removed stale " + os.path.relpath(candidate, ROOT))


if __name__ == "__main__":
    main()
