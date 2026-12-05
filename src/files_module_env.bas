' FILES-specific run-time declarations and startup.
' Kept as one executable, with only the strings and heap buffer FILES uses.

INCLUDE "settings.bas"

FileCh = 1
ModemCh = 2
KbdCh = 3
LogCh = 4

DIM LocalMode, AMode, LMode, XMode, Lost, Bye, LogOk
DIM ControlChar(2) BYTE, Il
DIM Buf AS BLOB(128)
DIM BufSize, BufLen, St
DIM From, Upto, Dir, NoEcho, RawText, UserLevel, CfgStatus
DIM ActiveBase, RemmsApi, RemmsPublic, RemmsSession, SerialReady
DIM CurrentApp, NextApp, UserNumber
DIM Q1, Q2, Q3, Q4, Q5, Q6

DIM LineText AS STRING(120)
DIM ScratchText AS STRING(80)
DIM TempText AS STRING(48)
DIM NameText AS STRING(40)
DIM AddressText AS STRING(40)
DIM PromptText AS STRING(45)
DIM NowDate AS STRING(10)
DIM NowTime AS STRING(8)
DIM FileName AS STRING(64)
DIM BaseName AS STRING(32)
DIM BaseDescription AS STRING(70)
DIM ControlMessage AS STRING(46)
DIM UserFile AS STRING(48)
DIM SystemFile AS STRING(48)

Q1 = USR(@BIND_FIXED_STRINGS)
InitSettings()

LineText = ""
ScratchText = ""
TempText = ""
NameText = ""
AddressText = ""
PromptText = ""
NowDate = ""
NowTime = ""
FileName = ""
BaseName = ""
BaseDescription = ""
ControlMessage = "CTRL<S>=PAUSE, ANY KEY=RESUME"
UserFile = ""
SystemFile = ""

' D1:BBS.CFG is authoritative and tells us whether RAM caching is enabled.
' Never probe O: while the option is off: a persistent/stale SDX RAM disk must
' not override the configured disk IDs. The copied DO: configuration is used
' only after the D1 setting explicitly enables the RAM cache.
CfgFile$ = "D1:BBS.CFG"
CfgStatus = LoadSettings()
IF CfgStatus = 1 AND StartOption(2)
  CfgFile$ = "DO:BBS.CFG"
  Q1 = LoadSettings()
  IF Q1 = 1
    CfgStatus = 1
  ELSE
    CfgFile$ = "D1:BBS.CFG"
    CfgStatus = LoadSettings()
  ENDIF
ENDIF
UserFile = DataDrive$ : UserFile =+ "USERS.DAT"
SystemFile = DataDrive$ : SystemFile =+ "SYSTEM.MET"
ActiveBase = -2

' RDCONF copies only the sources selected in D1:RAMCACHE.CFG. The manifest
' records an explicit DO: (SDX RAM drive O: via CIO) runtime target per file;
' selection is authoritative and never a probe/fallback.
FileName = ""

' FILES uses a compiler-visible fixed 128-byte BLOB so it does not consume
' startup heap and its exact transfer capacity appears in memory reports.
DATA MonthDays() BYTE = 0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

BufSize = 128

INCLUDE "ramcache.bas"
