' FILES-specific run-time declarations and startup.
' Kept as one executable, with only the strings and heap buffer FILES uses.

INCLUDE "settings.bas"

FileCh = 1
ModemCh = 2
KbdCh = 3
LogCh = 4

DIM LocalMode, AMode, LMode, XMode, Lost, Bye, LogOk
DIM ControlChar(2) BYTE, Il
DIM Buf(0) BYTE
DIM BufSize, BufLen, St
DIM From, Upto, Dir, NoEcho, RawText, UserLevel, CfgStatus
DIM ActiveBase, RemmsApi, RemmsPublic, RemmsSession, SerialReady
DIM CurrentApp, NextApp, UserNumber
DIM Q1, Q2, Q3, Q4, Q5, Q6

Q1 = USR(@BIND_FIXED_STRINGS)
Q1 = USR(@BIND_FILES_BUFFER)
InitSettings()

L$ = ""
S$ = ""
T$ = ""
Name$ = ""
Addr$ = ""
Prompt$ = ""
NowDate$ = ""
NowTime$ = ""
FileName$ = ""
BaseName$ = ""
BaseDesc$ = ""
CtrlMsg$ = "CTRL<S>=PAUSE, ANY KEY=RESUME"
UserFile$ = ""
SystemFile$ = ""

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
UserFile$ = DataDrive$ : UserFile$ =+ "USERS.DAT"
SystemFile$ = DataDrive$ : SystemFile$ =+ "SYSTEM.MET"
ActiveBase = -2

' RDCONF copies only the sources selected in D1:RAMCACHE.CFG. The manifest
' records an explicit O: (EOS) or DO: (SDX CIO) runtime target for each file;
' selection is authoritative and never a probe/fallback.
FileName$ = ""

' FILES uses a fixed 128-byte work buffer in DATA so startup heap remains
' available for the runtime frame and module handoff.
DATA MonthDays() BYTE = 0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31

BufSize = 128

INCLUDE "ramcache.bas"
