' Shared run-time declarations for the Mutineer-eX modules. Every module uses
' the same field layout, while REMMS owns the serial handler and session state.

INCLUDE "settings.bas"

FileCh = 1
ModemCh = 2
KbdCh = 3
LogCh = 4

DIM LocalMode, AMode, LMode, XMode, Lost, Bye, LogOk
DIM ControlChar(2) BYTE, Il
DIM MSect, MByte, Msgs, HMsg
DIM BufSize, BufLen, St, MsgLines
DIM From, Upto, Dir, NoEcho, RawText, UserLevel, CfgStatus
DIM ActiveBase, RemmsApi, RemmsPublic, RemmsSession, SerialReady
DIM CurrentApp, NextApp, UserNumber
DIM Q1, Q2, Q3, Q4, Q5, Q6

' Compiler-visible fixed storage. Capacities are the on-disk/session field
' limits formerly hidden in fixed_strings.asm.
DIM LineText AS STRING(120)
DIM ScratchText AS STRING(255)
DIM TempText AS STRING(120)
DIM SpecText AS STRING(120)
DIM NameText AS STRING(40)
DIM AddressText AS STRING(40)
DIM PromptText AS STRING(45)
DIM PeerUpload AS STRING(40)
DIM NowDate AS STRING(10)
DIM NowTime AS STRING(8)
DIM MessageNumberText AS STRING(4)
DIM SubjectText AS STRING(33)
DIM MessageMarker AS STRING(1)
DIM MessageDate AS STRING(10)
DIM MessageTime AS STRING(8)
DIM FromName AS STRING(40)
DIM ToName AS STRING(40)
DIM FileName AS STRING(64)
DIM BaseName AS STRING(32)
DIM BaseDescription AS STRING(70)
DIM ControlMessage AS STRING(46)
DIM MessageIndexFile AS STRING(48)
DIM MessageDataFile AS STRING(48)
DIM CallerDataFile AS STRING(48)
DIM UserFile AS STRING(48)
DIM SystemFile AS STRING(48)
DIM UserPassword AS STRING(12)

Q1 = USR(@BIND_FIXED_STRINGS)
InitSettings()

LineText = ""
ScratchText = ""
TempText = ""
SpecText = ""
NameText = ""
AddressText = ""
PromptText = ""
PeerUpload = ""
NowDate = ""
NowTime = ""
MessageNumberText = ""
SubjectText = ""
MessageMarker = ""
MessageDate = ""
MessageTime = ""
FromName = ""
ToName = ""
FileName = ""
BaseName = ""
BaseDescription = ""
ControlMessage = "CTRL<S>=PAUSE, ANY KEY=RESUME"
MessageIndexFile = ""
MessageDataFile = ""
CallerDataFile = ""
UserFile = ""
SystemFile = ""
UserPassword = ""

' D1:BBS.CFG is authoritative and tells us whether RAM caching is enabled.
' Never probe O: while the option is off: a persistent/stale SDX RAM disk must
' not override the configured disk IDs. EOS may use its copied configuration
' only after the D1 setting explicitly enables the RAM cache.
CfgFile$ = "D1:BBS.CFG"
CfgStatus = LoadSettings()
IF CfgStatus = 1 AND StartOption(2)
  CfgFile$ = "O:BBS.CFG"
  Q1 = LoadSettings()
  IF Q1 = 1
    CfgStatus = 1
  ELSE
    CfgFile$ = "D1:BBS.CFG"
    CfgStatus = LoadSettings()
  ENDIF
ENDIF
CallerDataFile = DataDrive$ : CallerDataFile =+ "CALLERS.DAT"
UserFile = DataDrive$ : UserFile =+ "USERS.DAT"
SystemFile = DataDrive$ : SystemFile =+ "SYSTEM.MET"
ActiveBase = -2

' RDCONF copies only the sources selected in D1:RAMCACHE.CFG. The manifest
' records an explicit O: (EOS) or DO: (SDX CIO) runtime target for each file;
' selection is authoritative and never a probe/fallback.
FileName = ""

' Allocate only the large work areas used by this independently loaded
' module.  EOS leaves MEMTOP at $9C1F while its cartridge is mapped; making
' every module reserve both buffers caused exBASIC ERROR- 2 at startup.
' In FILES the heap starts inside the transfer overlay's $8900-$9C1F load
' area, so every heap array there is overwritten by a download or upload.
' Keep only per-command scratch on the heap of an overlay-loading module.
' StartOption and ControlChar remain in the small resident support block.
Q1 = 0
' MESSAGE streams existing bodies and copies edits directly between CIO
' channels. Only the editor/commit/mail images need the full 16-line buffer.
IF ModuleImage = 8 OR ModuleImage = 9 OR ModuleImage = 10 OR ModuleImage = 12 THEN Q1 = 1935
DIM MsgText(Q1) BYTE
DIM BaseLevel(25) BYTE
DIM BasePresent(25) BYTE

DATA MonthDays() BYTE = 0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

IF FRE() > 30000 + BufReserve
  BufSize = 30000
ELIF FRE() > BufReserve + 256
  ' Manifest lookup, module progress text, and the resident EOS O: bridge all
  ' need transient string/compiler headroom during every module transition.
  BufSize = FRE() - BufReserve
ELSE
  ' A 256-byte buffer is enough for the WFC screens and caller records and
  ' avoids unsigned wraparound when the EOS cartridge leaves little memory.
  BufSize = 256
ENDIF
DIM Buf(BufSize) BYTE

INCLUDE "ramcache.bas"
