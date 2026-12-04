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
  build/XFER.XEX           native XMODEM/YMODEM transfer runner for FILES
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
  build/CONFIG.XEX         general/message/file administration console
  build/USERCONF.XEX       user-account administration console
  build/JOBCONF.XEX        scheduled-job editor
  build/FMCONF.XEX         ExpressNet/FMail editor
  build/RDCONF.XEX         RAM-disk capacity planner and file picker
  build/INIT.XEX           one-time board initialization
  disk/mutinrex-eos-v<VERSION>.atr  exOS work disk (native EOSFS v2 format)
  disk/mutinrex-sdx-v<VERSION>.atr  SpartaDOS X work disk (SDFS 2.1 format)

Only the SDX image is built by default while EOS work is paused; set
MUTINEER_PLATFORMS=eos,sdx to build both (see tools/platforms.py).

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


def audit_remms_serial_ownership():
    """Reject direct R: CIO from every application BASIC source.

    Physical serial ownership belongs to REMMS. Applications may use its
    BASIC API or wrapped E: route; only the resident core and hardware
    backends may address R: itself.
    """
    include_pattern = re.compile(r'^\s*INCLUDE\s+"([^"]+)"', re.IGNORECASE)
    direct_pattern = re.compile(
        r'\b(?:OPEN|CLOSE|GET|PUT|BGET|BPUT|STATUS|XIO|PRINT|INPUT)\b'
        r'[^\r\n\']*"R:', re.IGNORECASE)
    pending = [path("src/" + name) for name in os.listdir(path("src"))
               if name.lower().endswith(".bas")]
    visited = set()
    failures = []
    while pending:
        filename = os.path.normcase(os.path.abspath(pending.pop()))
        if filename in visited or not filename.lower().endswith(".bas"):
            continue
        visited.add(filename)
        with open(filename, encoding="ascii") as source:
            for line_number, line in enumerate(source, 1):
                code = line.split("'", 1)[0]
                if direct_pattern.search(code):
                    failures.append("%s:%d" %
                                    (os.path.relpath(filename, ROOT), line_number))
                match = include_pattern.match(code)
                if not match:
                    continue
                include = match.group(1)
                choices = (
                    os.path.join(os.path.dirname(filename), include),
                    path("src/" + include),
                    path("lib/" + include),
                )
                target = next((choice for choice in choices
                               if os.path.isfile(choice)), None)
                if target:
                    pending.append(target)
    if failures:
        sys.exit("application source bypasses REMMS for R: I/O:\n  " +
                 "\n  ".join(sorted(failures)))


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
# enough heap for its fixed arrays, true call frames and runtime headroom;
# otherwise it exits with ERROR- 2 before showing a menu.
EOS_CART_MEMTOP = 0x9C1F
CONFIG_ARRAY_BYTES = 125 + 125 + 26 + 26 + 26
# Bounded settings storage and caller-owned string helpers keep every CONFIG
# frame below 100 bytes. Retain a little growth room while rejecting a return
# to legacy 255-byte string copies/results.
CONFIG_FRAME_BUDGET = 128
CONFIG_HEAP_SAFETY = 512
# ControlChar(0..2), StartOption(0..2), MsgText(0), BaseLevel(0..25),
# BasePresent(0..25), MonthDays(0..12), and WfcJob(0..4) WORD.
WFC_ARRAY_BYTES = 3 + 3 + 1 + 26 + 26 + 13 + 10
WFC_BUFFER_BYTES = 257
WFC_BUFFER_RESERVE = 9600
# LoadSettings now owns an 80-character bounded frame buffer. Account for the
# complete call frame instead of treating it as a legacy heap string.
WFC_FRAME_BUDGET = 128
WFC_HEAP_SAFETY = 768
LOGIN_FRAME_BUDGET = 128
LOGIN_HEAP_RESERVE = 2000
MESSAGE_FRAME_BUDGET = 128
MESSAGE_HEAP_SAFETY = 256
MESSAGE_RESERVE_TOP = 0
MAPPED_MESSAGE_RESERVE = {
    "src/message_module.bas": MESSAGE_RESERVE_TOP,
    "src/msgops_module.bas": 256,
    "src/mbase_module.bas": 256,
}
# MsgText(0), BaseLevel(25), BasePresent(25), MonthDays(12), Buf(256).
MAPPED_MESSAGE_ARRAY_BYTES = 1 + 26 + 26 + 13 + 257
WFCLOAD_ARRAY_BYTES = 960 + 125 + 25 + 3
WFCLOAD_HEAP_SAFETY = 768
RDCONF_ARRAY_BYTES = 4224 + 186 + 176 + 88 + 125 + 3
# Hoisted LEN arithmetic keeps the directory-scan call chain small: SCANDRIVE
# -> ADDDIRECTORYLINE -> COUNTFILESECTORS now needs 22 bytes, while the largest
# independent frame is LoadSettings at 88 bytes. Reject legacy 259-byte
# temporaries and retain the same growth allowance used by CONFIG and WFC.
RDCONF_FRAME_BUDGET = 128
RDCONF_HEAP_SAFETY = 256
FILES_ARRAY_BYTES = 7
FILES_MIN_BUFFER_BYTES = 0
FILES_HEAP_SAFETY = 64
# Modules that load the native XMODEM/YMODEM overlay at $8900 over their own
# memory (see src/xfer_run.bas and FMNET).
OVERLAY_LOADERS = ("src/xfer_module.bas", "src/fmnet_module.bas")
OVERLAY_HEAP_SAFETY = 256

sys.path.insert(0, os.path.join(ROOT, "tools"))
import atascii  # noqa: E402
import platforms  # noqa: E402
import sdfs  # noqa: E402
import wfc_screen  # noqa: E402

PROGRAMS = [
    ("src/wfc.bas", "build/WFC.XEX", "wfc.com", ["src/runtime_support.asm", "src/wfc_display.asm"]),
    ("src/login_module.bas", "build/LOGIN.XEX", "login.com", ["src/runtime_support.asm"]),
    ("src/mainbbs.bas", "build/MAINBBS.XEX", "mainbbs.com", ["src/runtime_support.asm"]),
    ("src/message_module.bas", "build/MESSAGE.XEX", "message.com", ["src/runtime_support.asm"]),
    ("src/msgops_module.bas", "build/MSGOPS.XEX", "msgops.com", ["src/runtime_support.asm"]),
    ("src/mbase_module.bas", "build/MBASE.XEX", "mbase.com", ["src/runtime_support.asm"]),
    ("src/msgsave_module.bas", "build/MSGSAVE.XEX", "msgsave.com", ["src/runtime_support.asm"]),
    ("src/mail_module.bas", "build/MAIL.XEX", "mail.com", ["src/runtime_support.asm"]),
    ("src/fse_module.bas", "build/FSE.XEX", "fse.com", ["src/runtime_support.asm"]),
    ("src/jobs_module.bas", "build/JOBS.XEX", "jobs.com", ["src/runtime_support.asm"]),
    ("src/fmail_module.bas", "build/FMAIL.XEX", "fmail.com", ["src/runtime_support.asm"]),
    ("src/fmnet_module.bas", "build/FMNET.XEX", "fmnet.com", ["src/runtime_support.asm"]),
    ("src/wfcload.bas", "build/WFCLOAD.XEX", "wfcload.com", []),
    ("src/files_module.bas", "build/FILES.XEX", "files.com", ["src/runtime_support.asm"]),
    ("src/xfer_module.bas", "build/XFER.XEX", "xfer.com", ["src/runtime_support.asm"]),
    ("src/doors_module.bas", "build/DOORS.XEX", "doors.com", ["src/runtime_support.asm"]),
    ("src/door_blackjack.bas", "build/BJACK.XEX", "bjack.com", ["src/runtime_support.asm"]),
    ("src/door_slots.bas", "build/SLOTS.XEX", "slots.com", ["src/runtime_support.asm"]),
    ("src/rdconf.bas", "build/RDCONF.XEX", "rdconf.com", ["src/rdconf_strings.asm"]),
    ("src/config.bas", "build/CONFIG.XEX", "config.com", ["src/config_strings.asm"]),
    ("src/userconf.bas", "build/USERCONF.XEX", "userconf.com", ["src/userconf_strings.asm"]),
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
RAMCACHE_SESSION_PROGRAMS = (
    "wfcload.com", "login.com", "mainbbs.com", "message.com", "mbase.com",
    "msgops.com", "msgsave.com", "mail.com", "fse.com", "files.com",
)
RAMCACHE_SESSION_SCREENS = tuple(name for name in SCREENS if name != "WFC")


def ramcache_default(target_prefix):
    """Build the bounded caller-session cache for one platform.

    Waiting/configuration, scheduled-maintenance, and door programs deliberately
    stay on the System drive.  They are infrequent and needlessly crowd SDX's
    fixed 999-sector O: volume.
    """
    sources = ["D1:" + name for name in RAMCACHE_SESSION_PROGRAMS]
    sources += [
        "D1:%s.%s" % (name, extension)
        for name in RAMCACHE_SESSION_SCREENS for extension in ("TXT", "ATA")
    ]
    if target_prefix == "O:":
        sources.insert(0, "D1:BBS.CFG")
    lines = ["MUTINREX RAMCACHE 2"]
    lines += [source + "|" + target_prefix + source.split(":", 1)[1]
              for source in sources]
    return ("\x9b".join(lines) + "\x9b").encode("latin-1")


def audit_sdx_ramcache_default(contents, capacity=999):
    """Reject a release whose generated default cannot fit SDX O:."""
    manifest = contents["RAMCACHE.CFG"].decode("latin-1").split("\x9b")
    sources = [line.split("|", 1)[0] for line in manifest[1:] if line]
    sectors = 0
    for source in sources:
        name = source.split(":", 1)[1].upper()
        if name not in contents:
            sys.exit("RAM-cache default names missing release file: " + name)
        sectors += (len(contents[name]) + 255) // 256 + 1
    directory_extra = ((len(sources) + 1) * 23 + 255) // 256 - 1
    sectors += directory_extra
    if sectors > capacity:
        sys.exit("SDX RAM-cache default needs %d sectors; capacity is %d" %
                 (sectors, capacity))
    print("SDX RAM-cache default: %d/%d sectors" % (sectors, capacity))


SHARED_CONFIG_FILES = [
    ("JOBS.CFG", b"MUTINREX JOBS 1\x9b0\x9b3\x9b0\x9b7\x9b500\x9b0\x9b"),
    ("FMAIL.CFG", b"MUTINREX FMAIL 2\x9bMUTINEER-EX\x9bUNKNOWN\x9b0\x9b"),
    ("FMBASE.CFG", b"MUTINREX FMBASE 1\x9bNNNNNNNNNNNNNNNNNNNNNNNNNN\x9b"),
]


def path(rel):
    return os.path.join(ROOT, *rel.split("/"))


def audit_atascii_screen(name, data):
    """Reject lossy screen conversion and stray terminal ESC bytes."""
    if b"\x1b" in data:
        sys.exit("ATASCII screen %s contains unintended ESC ($1B) bytes" % name)
    editable = atascii.to_text(data)
    if atascii.to_atari(editable) != data:
        sys.exit("ATASCII screen %s does not survive an editable round trip" %
                 name)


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
    if src not in ("src/config.bas", "src/userconf.bas", "src/init.bas"):
        cmd.append("-S:16384")
    if src in ("src/message_module.bas", "src/msgops_module.bas",
               "src/mbase_module.bas", "src/msgsave_module.bas",
               "src/mail_module.bas", "src/fse_module.bas"):
        # The message/mail editors are over the address-space limit when
        # their hottest paths are expanded to native 6502; bytecode is smaller.
        cmd.append("-no-native")
    if src in MAPPED_MESSAGE_RESERVE:
        # These message images run while EOS.car remains mapped. Compile
        # against the real ceiling and retain minimum streaming/index heap.
        cmd += ["-memtop:$%04X" % EOS_CART_MEMTOP,
                "-reserve-top:%d" % MAPPED_MESSAGE_RESERVE[src],
                "-no-ext"]
    if src == "src/files_module.bas":
        # FILES runs with EOS.car mapped; keep its linked data and heap below
        # the mapped-memory ceiling. Its bounded BLOB/string storage fits only
        # without extended bytecode, so select that layout directly instead of
        # accepting the compiler's failed-link fallback.
        cmd += ["-memtop:$%04X" % EOS_CART_MEMTOP, "-no-native", "-no-ext"]
    if src == "src/xfer_module.bas":
        # XFER runs from FILES with EOS.car mapped.
        cmd += ["-memtop:$%04X" % EOS_CART_MEMTOP]
    if src in ("src/jobs_module.bas", "src/fmail_module.bas"):
        # The automatic optimizer probes six layouts.  Its native-all and
        # hot-with-extended-instructions candidates cannot fit below $BC20,
        # so these larger modules emit ld65 overflow errors before the
        # successful candidate.
        # Select that known-good candidate directly: one link, no false
        # overflow diagnostics, and the same hot-path native code as before.
        cmd += ["-native:hot", "-no-ext"]
    if src == "src/login_module.bas":
        # LOGIN is entered while EOS.car remains mapped at $A000-$BFFF.
        # Its message-base discovery belongs to the MESSAGE overlays; compact
        # bytecode keeps this handoff image and its runtime heap below $9C20.
        cmd.append("-no-native")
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
    if src in ("src/config.bas", "src/userconf.bas"):
        # These administration programs run under the mapped EOS cartridge.
        # Bytecode preserves heap while fixed buffers hold known-size globals.
        cmd.append("-no-native")
    # Keep debugger symbols/listings for programs whose memory layout is
    # audited below or constrained by the mapped EOS cartridge. WFC's symbols
    # are also the canonical address map for diagnosing startup ERROR- 2.
    if out in ("build/CONFIG.XEX", "build/USERCONF.XEX", "build/WFC.XEX", "build/WFCLOAD.XEX",
               "build/LOGIN.XEX", "build/MAINBBS.XEX",
               "build/RDCONF.XEX", "build/MSGOPS.XEX", "build/MBASE.XEX",
               "build/FMNET.XEX", "build/MESSAGE.XEX", "build/FMAIL.XEX",
               "build/FILES.XEX", "build/XFER.XEX"):
        cmd.append("-g")
    # exBASIC 1.2 reports linked regions, bounded buffers, and true call
    # frames.  Keep one beside every executable so size regressions and
    # optimization work can be measured across the whole suite, not only
    # the two cartridge-constrained administration programs.
    cmd.append("-memory-report:" + os.path.splitext(path(out))[0] + ".mem")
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
    if src in OVERLAY_LOADERS:
        audit_overlay_clearance(src, out)
    if src == "src/files_module.bas":
        verify_files_heap(out)


def verify_files_heap(out):
    """Keep FILES' minimum startup arrays, buffer and largest frame below EOS."""
    label_file = os.path.splitext(path(out))[0] + ".lbl"
    with open(label_file, encoding="ascii") as source:
        labels = source.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels,
                      re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in " + label_file)
    free_start = int(match.group(1), 16)
    max_frame = report_max_frame(os.path.splitext(out)[0] + ".mem")
    required = (FILES_ARRAY_BYTES + FILES_MIN_BUFFER_BYTES + max_frame +
                FILES_HEAP_SAFETY)
    available = EOS_CART_MEMTOP + 1 - free_start
    if available < required:
        sys.exit("FILES needs %d startup heap bytes but EOS.car leaves %d" %
                 (required, available))
    print("  EOS FILES startup heap margin: %d bytes (largest frame %d)" %
          (available - required, max_frame))


def audit_overlay_clearance(src, out):
    """Keep the whole loading module out of the transfer overlay's area.

    The overlay is read into $8900-$9C1F while the module is still running,
    so its code, data and the heap it needs (from EXB_FREE: the largest call
    frame plus OVERLAY_HEAP_SAFETY) must all end below $8900. exBASIC 1.2.5
    links code above data, so checking data alone is not enough: FILES once
    overwrote its own loader this way, which is why transfers run in XFER.
    """
    label_file = os.path.splitext(path(out))[0] + ".lbl"
    with open(label_file, encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al\s+([0-9A-Fa-f]+)\s+\.EXB_FREE$",
                      labels, re.MULTILINE)
    if match is None:
        sys.exit("cannot audit overlay clearance (EXB_FREE): %s" % src)
    image_end = int(match.group(1), 16)
    max_frame = report_max_frame(os.path.splitext(out)[0] + ".mem")
    needed = image_end + max_frame + OVERLAY_HEAP_SAFETY
    print("  overlay clearance: image ends $%04X, heap needs to $%04X "
          "(%d bytes below $%04X)"
          % (image_end, needed, XFER_OVERLAY_BASE - needed, XFER_OVERLAY_BASE))
    if needed > XFER_OVERLAY_BASE:
        sys.exit("%s: code, data and heap reach $%04X, inside the transfer "
                 "overlay at $%04X" % (src, needed, XFER_OVERLAY_BASE))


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
    required = ("REMMS_LOCATOR", "REMMS_TEXT_FILE", "REMMS_TEXT_FILE_END",
                "REMMS_END")
    missing = [name for name in required if name not in labels]
    if missing:
        sys.exit("REMMS listing lacks " + ", ".join(missing))
    locator = labels["REMMS_LOCATOR"]
    text_file = labels["REMMS_TEXT_FILE"]
    text_file_end = labels["REMMS_TEXT_FILE_END"]
    resident_end = labels["REMMS_END"]
    if locator != 0x3EB0 or text_file != locator + 17:
        sys.exit("REMMS resident locator/text-file entry moved")
    # The D: ownership wrapper (remms_disk.asm) follows the text service.
    if text_file_end > resident_end:
        sys.exit("REMMS text-file service extends past the resident end")
    if resident_end > 0x4000:
        sys.exit("REMMS resident locator overlaps the $4000 module region")
    print("  resident locator: $%04X; text service: $%04X-$%04X; "
          "D: wrapper to $%04X; module gap: %d bytes" %
          (locator, text_file, text_file_end - 1, resident_end - 1,
           0x4000 - resident_end))


def report_max_frame(report_path):
    """Return the largest true call frame in an exBASIC 1.2 report."""
    with open(path(report_path), encoding="ascii") as source:
        frames = [int(match.group(1)) for line in source
                  if (match := re.match(r"^    [A-Z0-9]+: (\d+) bytes", line))]
    if not frames:
        sys.exit("no call frames in " + report_path)
    return max(frames)


def verify_config_heap():
    """Reject CONFIG builds that cannot run while EOS.car is mapped."""
    with open(path("build/CONFIG.lbl"), encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels, re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/CONFIG.lbl")
    free_start = int(match.group(1), 16)

    max_frame = report_max_frame("build/CONFIG.mem")
    if max_frame > CONFIG_FRAME_BUDGET:
        sys.exit("CONFIG call frame grew to %d bytes (budget %d)" %
                 (max_frame, CONFIG_FRAME_BUDGET))
    required = (CONFIG_ARRAY_BYTES + CONFIG_FRAME_BUDGET +
                CONFIG_HEAP_SAFETY)
    available = EOS_CART_MEMTOP + 1 - free_start
    if required > available:
        sys.exit("CONFIG needs %d heap bytes but EOS.car leaves %d; "
                 "reduce frames or split the program" % (required, available))
    print("  EOS cartridge heap margin: %d bytes (largest frame %d)" %
          (available - required, max_frame))


def verify_wfc_heap():
    """Ensure WFC retains startup heap with EOS.car mapped."""
    with open(path("build/WFC.lbl"), encoding="ascii") as f:
        labels = f.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels, re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/WFC.lbl")
    free_start = int(match.group(1), 16)
    available = EOS_CART_MEMTOP + 1 - free_start
    max_frame = report_max_frame("build/WFC.mem")
    if max_frame > WFC_FRAME_BUDGET:
        sys.exit("WFC call frame grew to %d bytes (budget %d)" %
                 (max_frame, WFC_FRAME_BUDGET))
    if available > WFC_BUFFER_RESERVE + 256:
        sys.exit("WFC can select a larger Buf under EOS; increase its "
                 "BufReserve or update the heap audit")
    required = (WFC_ARRAY_BYTES + WFC_BUFFER_BYTES +
                WFC_FRAME_BUDGET + WFC_HEAP_SAFETY)
    if available < required:
        sys.exit("WFC needs %d heap bytes but EOS.car leaves %d; reduce its "
                 "linked image or fixed buffers" % (required, available))
    margin = available - required
    if margin < 256:
        sys.exit("WFC audited heap headroom is %d bytes; at least 256 bytes "
                 "is required beyond the 768-byte safety reserve" % margin)
    print("  EOS WFC startup heap margin: %d bytes (largest frame %d)" %
          (margin, max_frame))


def verify_login_heap():
    """Keep the WFC-to-LOGIN handoff below EOS.car and leave live heap."""
    with open(path("build/LOGIN.lbl"), encoding="ascii") as source:
        labels = source.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels,
                      re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in build/LOGIN.lbl")
    free_start = int(match.group(1), 16)
    available = EOS_CART_MEMTOP + 1 - free_start
    max_frame = report_max_frame("build/LOGIN.mem")
    if max_frame > LOGIN_FRAME_BUDGET:
        sys.exit("LOGIN call frame grew to %d bytes (budget %d)" %
                 (max_frame, LOGIN_FRAME_BUDGET))
    required = LOGIN_HEAP_RESERVE + 256
    if available < required:
        sys.exit("LOGIN leaves %d bytes below EOS.car; at least %d are "
                 "required for its buffer reserve and minimum buffer" %
                 (available, required))
    print("  EOS LOGIN heap before buffer allocation: %d bytes "
          "(largest frame %d)" % (available, max_frame))


def verify_mapped_message_heap(src, out):
    """Audit the three message images against their configured EOS ceiling."""
    label_file = os.path.splitext(path(out))[0] + ".lbl"
    with open(label_file, encoding="ascii") as source:
        labels = source.read()
    match = re.search(r"^al ([0-9A-Fa-f]{6}) \.EXB_FREE$", labels,
                      re.MULTILINE)
    if not match:
        sys.exit("can't find EXB_FREE in " + label_file)
    free_start = int(match.group(1), 16)
    reserve = MAPPED_MESSAGE_RESERVE[src]
    ceiling = EOS_CART_MEMTOP + 1 - reserve
    max_frame = report_max_frame(os.path.splitext(out)[0] + ".mem")
    if max_frame > MESSAGE_FRAME_BUDGET:
        sys.exit("%s call frame grew to %d bytes (budget %d)" %
                 (src, max_frame, MESSAGE_FRAME_BUDGET))
    required = (MAPPED_MESSAGE_ARRAY_BYTES + MESSAGE_FRAME_BUDGET +
                MESSAGE_HEAP_SAFETY)
    available = ceiling - free_start
    if available < required:
        sys.exit("%s needs %d startup heap bytes but its mapped EOS target "
                 "leaves %d" % (src, required, available))
    print("  mapped EOS heap margin: %d bytes (largest frame %d, reserve %d)"
          % (available - required, max_frame, reserve))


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
    max_frame = report_max_frame("build/RDCONF.mem")
    if max_frame > RDCONF_FRAME_BUDGET:
        sys.exit("RDCONF call frame grew to %d bytes (budget %d)" %
                 (max_frame, RDCONF_FRAME_BUDGET))
    required = (RDCONF_ARRAY_BYTES + RDCONF_FRAME_BUDGET +
                RDCONF_HEAP_SAFETY)
    if required > available:
        sys.exit("RDCONF needs %d heap bytes but a mapped cartridge leaves %d; "
                 "reduce arrays or linked data" % (required, available))
    print("  cartridge heap margin after arrays and frames: %d bytes "
          "(largest frame %d)" % (available - required, max_frame))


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
    audit_remms_serial_ownership()
    audit_wfc_display_helper()
    os.makedirs(path("build"), exist_ok=True)
    compile_remms()
    verify_remms_locator()
    compile_xfer_overlays()
    for src, out, _, modules in PROGRAMS:
        compile_program(src, out, modules)
        if out == "build/WFC.XEX":
            verify_wfc_heap()
        if out == "build/LOGIN.XEX":
            verify_login_heap()
        if src in MAPPED_MESSAGE_RESERVE:
            verify_mapped_message_heap(src, out)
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
            with open(template, encoding="ascii") as f:
                ata_data = atascii.to_atari(f.read())
        else:
            with open(path("text/" + name + ".ata"), "rb") as f:
                ata_data = f.read()
        audit_atascii_screen(name + ".ATA", ata_data)
        with open(dest, "wb") as g:
            g.write(ata_data)
        files.append(dest)
    if any(name.upper().endswith(".ATS") for name in os.listdir(stage)):
        sys.exit("obsolete .ATS screen emitted; release screens must use .ATA")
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

    enabled = platforms.enabled()
    keep = set()
    if "eos" in enabled:
        eos_atr = path(EOS_ATR_RELATIVE_PATH)
        print("> " + EOS_ATR_RELATIVE_PATH)
        sdfs.build(eos_atr, DISK_SECTORS, DISK_SECTOR_SIZE, contents,
                   volname=VOLUME_NAME, eosfs=True)
        if os.path.getsize(eos_atr) != ATR_SIZE:
            sys.exit("wrong EOS ATR size after template build")
        audit_packaged_branding(eos_atr, True)
        keep.add(os.path.abspath(eos_atr))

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
    audit_sdx_ramcache_default(sdx_contents)
    if "sdx" in enabled:
        sdx_atr = path(SDX_ATR_RELATIVE_PATH)
        print("> " + SDX_ATR_RELATIVE_PATH)
        sdfs.build(sdx_atr, DISK_SECTORS, DISK_SECTOR_SIZE, sdx_contents,
                   volname=VOLUME_NAME, eosfs=False)
        if os.path.getsize(sdx_atr) != ATR_SIZE:
            sys.exit("wrong SDX ATR size after template build")
        audit_packaged_branding(sdx_atr, False)
        keep.add(os.path.abspath(sdx_atr))

    # A versioned build is complete for its enabled platforms. Remove older
    # ATRs (and a disabled platform's image) only after every enabled image
    # has been built and audited, so disk/ holds no stale release candidates.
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
