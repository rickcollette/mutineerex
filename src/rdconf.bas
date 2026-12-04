' ====================================================================
' RDCONF - EOS/SDX RAM-disk cache planner and multi-select editor
' ====================================================================

INCLUDE "settings.bas"
INCLUDE "areas_runtime.bas"

' 88 flat 8.3 candidates, each stored as a compact 48-byte string record.
' The smaller table leaves runtime string headroom with REMMS resident.
DIM FileSpecs(4223) BYTE
DIM AreaRoots(185) BYTE
DIM FileSectors(87) WORD
DIM Selected(87) BYTE
DIM IoBuf(124) BYTE
DIM Count, Status, K, J, G, Page, Choice, Capacity, Needed, Saved, Code
DIM ExistingCount, ExistingUsed, FreeSectors, Got, Remain, P, C
DIM WfcRam, RemmsRam, Handler850Ram, ApeRam, DriverRam, IsSdx
DIM AreaRootCount
DIM In$, S$, T$, F$, Name$, Spec$, Ext$, Drive$

Status = USR(@BIND_RDCONF_STRINGS)
InitSettings()
Status = LoadSettings()
IsSdx = DetectSdx()
GRAPHICS 0
POKE 82, 1
CLOSE #1
OPEN #1, 4, 0, "D1:RAMCACHE.APPLY"
IF ERR() = 1
  CLOSE #1
  XIO 33, #1, 0, 0, "D1:RAMCACHE.APPLY"
  Status = WriteBootFiles()
  IF Status = 1
    PRINT "SETTINGS AND STARTUP SAVED"
  ELSE
    PRINT "STARTUP SAVE ERROR "; Status
  ENDIF
  PAUSE 90
  RUN "D1:config.com"
  END
ENDIF
CLOSE #1
PRINT "SCANNING RAM-CACHE CANDIDATES..."
DiscoverFiles()
LoadManifest()
ReadRamCapacity()

DO
  ShowPlanner()
  INPUT "CHOICE >"; In$
  Choice = VAL(In$)
  IF Choice >= 1 AND Choice <= 6
    ToggleGroup(Choice - 1)
  ELIF SameText(In$, "P")
    PickFiles()
  ELIF SameText(In$, "R")
    PRINT "RESCANNING..."
    DiscoverFiles()
    LoadManifest()
    ReadRamCapacity()
  ELIF SameText(In$, "S")
    SaveManifest()
  ELIF SameText(In$, "X")
    EXIT
  ENDIF
LOOP
RUN "D1:config.com"
END

FUNC DetectSdx()
  LOCAL Result
  CLOSE #3
  OPEN #3, 4, 0, "D1:SDX.ENV"
  Result = ERR() = 1
  CLOSE #3
  RETURN Result
ENDFUNC

FUNC ParseCacheLine()
  LOCAL Q, Ch
  F$ = S$ : Drive$ = ""
  Q = INSTR(S$, "|")
  IF Q > 1 AND Q < LEN(S$)
    F$ = S$[1, Q - 1]
    Drive$ = S$[Q + 1, LEN(S$) - Q]
    RETURN 1
  ENDIF
  ' Version 1 compatibility: synthesize the formerly implicit target.
  Q = 0
  FOR Ch = 1 TO LEN(F$)
    IF PEEK(ADR(F$) + Ch) = 58 OR PEEK(ADR(F$) + Ch) = 47 OR PEEK(ADR(F$) + Ch) = 92 OR PEEK(ADR(F$) + Ch) = 62 THEN Q = Ch
  NEXT Ch
  IF Q = 0 OR Q >= LEN(F$) THEN RETURN 0
  IF IsSdx
    Drive$ = "DO:"
  ELSE
    Drive$ = "O:"
  ENDIF
  Drive$ =+ F$[Q + 1, LEN(F$) - Q]
  RETURN 1
ENDFUNC

FUNC SetCacheName()
  LOCAL Q, Ch
  T$ = ""
  Q = 0
  FOR Ch = 1 TO LEN(Drive$)
    IF PEEK(ADR(Drive$) + Ch) = 58 OR PEEK(ADR(Drive$) + Ch) = 47 OR PEEK(ADR(Drive$) + Ch) = 92 OR PEEK(ADR(Drive$) + Ch) = 62 THEN Q = Ch
  NEXT Ch
  IF Q > 0 AND Q < LEN(Drive$) THEN T$ = Drive$[Q + 1, LEN(Drive$) - Q]
ENDFUNC

FUNC SameText(CONST Left AS STRING, CONST Right AS STRING)
  LOCAL N, A, B
  IF LEN(Left) <> LEN(Right) THEN RETURN 0
  FOR N = 1 TO LEN(Left)
    A = PEEK(ADR(Left) + N)
    B = PEEK(ADR(Right) + N)
    IF A >= 97 AND A <= 122 THEN A = A - 32
    IF B >= 97 AND B <= 122 THEN B = B - 32
    IF A <> B THEN RETURN 0
  NEXT N
  RETURN 1
ENDFUNC

FUNC UpperString(BYREF Value AS STRING)
  LOCAL N, C
  FOR N = 1 TO LEN(Value)
    C = PEEK(ADR(Value) + N)
    IF C >= 97 AND C <= 122 THEN POKE ADR(Value) + N, C - 32
  NEXT N
ENDFUNC

' Keep the caller-session working set coherent. Waiting/configuration,
' scheduled-maintenance and door programs stay on the System drive; SDX O:
' is intentionally too small for the complete release. Similarly named files
' on another disk are not allowed to override the configured source.
FUNC EnsureMandatorySelection()
  FOR K = 0 TO Count - 1
    F$ = $(ADR(FileSpecs) + K * 48)
    P = 0
    FOR C = 1 TO LEN(F$)
      IF PEEK(ADR(F$) + C) = 58 OR PEEK(ADR(F$) + C) = 47 OR PEEK(ADR(F$) + C) = 92 OR PEEK(ADR(F$) + C) = 62 THEN P = C
    NEXT C
    IF P > 0 AND P < LEN(F$)
      Spec$ = F$[1, P]
      Code = SameText(Spec$, TextDrive$)
      Name$ = F$[P + 1, LEN(F$) - P]
      UpperString(Name$)
      P = INSTR(Name$, ".")
      Status = 0
      IF P > 1
        Ext$ = Name$[P + 1, LEN(Name$) - P]
        T$ = "|" : T$ =+ Name$[1, P - 1] : T$ =+ "|"
        IF Ext$ = "COM"
          S$ = "|WFCLOAD|LOGIN|MAINBBS|MESSAGE|MSGSAVE|MAIL|FSE|FILES|"
          IF INSTR(S$, T$) THEN Status = 1
        ELIF Ext$ = "ATA" OR Ext$ = "TXT"
          S$ = "|WELC|BULL|FUNC|HELP|MESGM|FILEM|NEWU|"
          IF INSTR(S$, T$) THEN Status = 1
        ENDIF
      ENDIF
      IF Status THEN Selected(K) = Code
    ENDIF
  NEXT K
ENDFUNC

FUNC SetGroupExt(N)
  IF N = 0 THEN Ext$ = "COM"
  IF N = 1 THEN Ext$ = "ATA"
  IF N = 2 THEN Ext$ = "TXT"
  IF N = 3 THEN Ext$ = "V52"
  IF N = 4 THEN Ext$ = "RIP"
  IF N = 5 THEN Ext$ = "IG"
ENDFUNC

FUNC ExtensionGroup(CONST E AS STRING)
  ' WFC.SCR can be selected manually even though WFC stays on disk by default.
  IF SameText(E, "SCR") THEN RETURN 1
  IF SameText(E, "COM") THEN RETURN 0
  IF SameText(E, "ATA") THEN RETURN 1
  IF SameText(E, "TXT") THEN RETURN 2
  IF SameText(E, "V52") THEN RETURN 3
  IF SameText(E, "RIP") THEN RETURN 4
  IF SameText(E, "IG") THEN RETURN 5
  RETURN -1
ENDFUNC

FUNC DirectoryExtra(N)
  ' Empty filesystems already own one main-directory data sector and map.
  IF IsSdx THEN RETURN ((N + 1) * 23 + 255) / 256 - 1
  RETURN ((N + 1) * 44 + 255) / 256 - 1
ENDFUNC

FUNC CountFileSectors(CONST Path AS STRING)
  LOCAL Code, N, Total
  CLOSE #2
  OPEN #2, 4, 0, Path
  Code = ERR()
  IF Code <> 1 THEN CLOSE #2 : RETURN 999
  Remain = 0
  DO
    BGET #2, ADR(IoBuf), 125
    Code = ERR()
    Got = 0
    IF Code = 1 THEN Got = DPEEK($348 + 32)
    IF Got > 0
      Remain = Remain + Got
      WHILE Remain > 255
        INC Total
        Remain = Remain - 256
      WEND
    ENDIF
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #2
  IF Remain > 0 THEN INC Total
  RETURN Total
ENDFUNC

FUNC FindSpec(CONST Path AS STRING)
  FOR K = 0 TO Count - 1
    T$ = $(ADR(FileSpecs) + K * 48)
    IF SameText(T$, Path) THEN RETURN K
  NEXT K
  RETURN -1
ENDFUNC

FUNC AddDirectoryLine(CONST Path AS STRING)
  LOCAL N
  IF LEN(S$) < 17 THEN RETURN
  ' Directory fields have fixed widths. Copy them into the compact global
  ' buffers directly instead of creating a 255-character CHR$ temporary.
  MOVE ADR(S$) + 11, ADR(Ext$) + 1, 3
  POKE ADR(Ext$), 3
  UpperString(Ext$)
  IF ExtensionGroup(Ext$) < 0 OR Count > 87 THEN RETURN
  P = 0
  FOR J = 3 TO 10
    C = PEEK(ADR(S$) + J)
    IF C <> 32
      INC P
      POKE ADR(Name$) + P, C
    ENDIF
  NEXT J
  POKE ADR(Name$) + P + 1, 46
  MOVE ADR(Ext$) + 1, ADR(Name$) + P + 2, 3
  POKE ADR(Name$), P + 4
  Spec$ = Path
  P = LEN(Spec$)
  C = LEN(Name$)
  MOVE ADR(Name$) + 1, ADR(Spec$) + P + 1, C
  POKE ADR(Spec$), P + C
  IF LEN(Spec$) > 47 OR FindSpec(Spec$) >= 0 THEN RETURN
  N = 0
  FOR J = 15 TO 17
    C = PEEK(ADR(S$) + J)
    IF C >= 48 AND C <= 57
      N = N * 10 + C - 48
    ELIF C <> 32
      N = 999
    ENDIF
  NEXT J
  IF N >= 999 THEN N = CountFileSectors(Spec$)
  MOVE ADR(Spec$), ADR(FileSpecs) + Count * 48, LEN(Spec$) + 1
  FileSectors(Count) = N
  Selected(Count) = 0
  INC Count
ENDFUNC

FUNC ScanDrive(CONST Path AS STRING)
  CLOSE #1
  F$ = Path : F$ =+ "*.???"
  OPEN #1, 6, 0, F$
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  DO
    INPUT #1, S$
    Status = ERR()
    IF Status <> 1 OR INSTR(S$, "FREE SECTORS") > 0 THEN EXIT
    IF LEN(S$) >= 17 THEN AddDirectoryLine(Path)
  LOOP
  CLOSE #1
ENDFUNC

FUNC FileAreaRootSeen()
  FOR J = 0 TO AreaRootCount - 1
    T$ = $(ADR(AreaRoots) + J * 31)
    IF SameText(T$, AreaPath$) THEN RETURN 1
  NEXT J
  RETURN 0
ENDFUNC

FUNC RememberFileAreaRoot()
  P = ADR(AreaRoots) + AreaRootCount * 31
  C = LEN(AreaPath$) : POKE P, C
  FOR J = 1 TO C : POKE P + J, PEEK(ADR(AreaPath$) + J) : NEXT J
  INC AreaRootCount
ENDFUNC

FUNC DiscoverFiles()
  Count = 0
  AreaRootCount = 0
  ScanDrive("D1:")
  IF NOT SameText(TextDrive$, "D1:") THEN ScanDrive(TextDrive$)
  IF NOT SameText(FileDrive$, "D1:") AND NOT SameText(FileDrive$, TextDrive$) THEN ScanDrive(FileDrive$)
  FOR K = 0 TO 5
    Status = ResolveFileArea(K)
    IF Status < 0
      PRINT "AREAS.CFG ERROR "; AreaError
      PAUSE 120
      RETURN
    ENDIF
    IF NOT FileAreaRootSeen()
      RememberFileAreaRoot()
      IF NOT SameText(AreaPath$, "D1:") AND NOT SameText(AreaPath$, TextDrive$) AND NOT SameText(AreaPath$, FileDrive$) THEN ScanDrive(AreaPath$)
    ENDIF
  NEXT K
ENDFUNC

FUNC LoadManifest()
  FOR K = 0 TO Count - 1
    Selected(K) = 0
  NEXT K
  CLOSE #1
  OPEN #1, 4, 0, "D1:RAMCACHE.CFG"
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  INPUT #1, S$
  Status = ERR()
  IF Status <> 1 THEN CLOSE #1 : RETURN
  IF S$ <> "MUTINREX RAMCACHE 1" AND S$ <> "MUTINREX RAMCACHE 2" THEN CLOSE #1 : RETURN
  DO
    INPUT #1, S$
    Status = ERR()
    IF Status <> 1 THEN EXIT
    Status = ParseCacheLine()
    K = FindSpec(F$)
    IF K >= 0 THEN Selected(K) = 1
  LOOP
  CLOSE #1
  EnsureMandatorySelection()
ENDFUNC

FUNC ParseDirectoryName()
  Name$ = ""
  P = 3
  FOR J = P TO P + 7
    C = PEEK(ADR(S$) + J)
    IF C <> 32 THEN Name$ =+ CHR$(C)
  NEXT J
  T$ = S$[11, 3]
  IF T$ <> "   "
    Name$ =+ "."
    FOR J = 1 TO 3
      C = PEEK(ADR(T$) + J)
      IF C <> 32 THEN Name$ =+ CHR$(C)
    NEXT J
  ENDIF
ENDFUNC

FUNC ReadRamCapacity()
  Capacity = 0
  ExistingCount = 0
  ExistingUsed = 0
  FreeSectors = 0
  CLOSE #1
  OPEN #1, 6, 0, "DO:*.*"
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  DO
    INPUT #1, S$
    Status = ERR()
    IF Status <> 1 THEN EXIT
    IF INSTR(S$, "FREE SECTORS") > 0
      FreeSectors = VAL(S$)
      EXIT
    ENDIF
    IF LEN(S$) >= 17 AND PEEK(ADR(S$) + 2) <> 58
      ParseDirectoryName()
      Spec$ = "DO:" : Spec$ =+ Name$
      K = VAL(S$[15, 3])
      IF K >= 999 THEN K = CountFileSectors(Spec$)
      ExistingUsed = ExistingUsed + K + 1
      INC ExistingCount
    ENDIF
  LOOP
  CLOSE #1
  IF Status = 1 OR Status = 136
    Capacity = FreeSectors + ExistingUsed + DirectoryExtra(ExistingCount)
  ENDIF
ENDFUNC

FUNC NeededSectors()
  LOCAL N, Files
  FOR K = 0 TO Count - 1
    IF Selected(K)
      N = N + FileSectors(K) + 1
      INC Files
    ENDIF
  NEXT K
  RETURN N + DirectoryExtra(Files)
ENDFUNC

FUNC SetGroupState(N)
  LOCAL All, On
  FOR K = 0 TO Count - 1
    Spec$ = $(ADR(FileSpecs) + K * 48)
    P = INSTR(Spec$, ".")
    IF P > 0
      Ext$ = Spec$[P + 1, 3]
    ENDIF
    IF P > 0 AND ExtensionGroup(Ext$) = N
      INC All
      IF Selected(K) THEN INC On
    ENDIF
  NEXT K
  IF All = 0
    T$ = "NONE"
  ELIF On = 0
    T$ = "OFF"
  ELIF On = All
    T$ = "ALL"
  ELSE
    T$ = "SOME"
  ENDIF
ENDFUNC

FUNC ToggleGroup(N)
  LOCAL TurnOn
  SetGroupState(N)
  TurnOn = T$ <> "ALL"
  FOR K = 0 TO Count - 1
    Spec$ = $(ADR(FileSpecs) + K * 48)
    P = INSTR(Spec$, ".")
    IF P > 0
      Ext$ = Spec$[P + 1, 3]
      IF ExtensionGroup(Ext$) = N THEN Selected(K) = TurnOn
    ENDIF
  NEXT K
ENDFUNC

FUNC ShowPlanner()
  CLS
  Needed = NeededSectors()
  PRINT "       RAMDISK FILE PLANNER"
  PRINT "       --------------------"
  IF Capacity > 0
    PRINT "O: CAPACITY "; Capacity; " SECTORS ("; (Capacity + 3) / 4; " KB)"
    PRINT "SELECTED    "; Needed; " SECTORS ("; (Needed + 3) / 4; " KB)"
    IF Needed <= Capacity
      PRINT "RESULT      FITS, "; Capacity - Needed; " SECTORS FREE"
    ELSE
      PRINT "RESULT      OVER BY "; Needed - Capacity; " SECTORS"
    ENDIF
  ELSE
    PRINT "O: NOT INSTALLED - CAPACITY UNKNOWN"
    PRINT "ENABLE RAM CACHE, COLD BOOT, RERUN"
  ENDIF
  PRINT
  FOR G = 0 TO 5
    SetGroupState(G)
    PRINT G + 1; " ["; T$; "] ALL .";
    SetGroupExt(G)
    PRINT Ext$; " FILES"
  NEXT G
  PRINT
  PRINT "P PICK FILES  R RESCAN  S SAVE  X BACK"
ENDFUNC

FUNC CandidateFits(N)
  LOCAL Was, Total
  Was = Selected(N)
  Selected(N) = 1
  Total = NeededSectors()
  Selected(N) = Was
  RETURN Capacity = 0 OR Total <= Capacity
ENDFUNC

FUNC PickFiles()
  Page = 0
  DO
    CLS
    PRINT "RAMDISK FILES "; Page * 9 + 1; "-"; Page * 9 + 9; " OF "; Count
    PRINT "# LOAD SOURCE                SIZE"
    FOR J = 0 TO 8
      K = Page * 9 + J
      IF K < Count
        Spec$ = $(ADR(FileSpecs) + K * 48)
        PRINT J + 1; " ";
        IF Selected(K)
          PRINT "[R] ";
        ELIF CandidateFits(K)
          PRINT "[D] ";
        ELSE
          PRINT "[!] ";
        ENDIF
        PRINT Spec$[1, 23]; " "; FileSectors(K); "S"
      ENDIF
    NEXT J
    PRINT
    PRINT "1-9 TOGGLE  N NEXT  P PREV  X BACK"
    PRINT "[!] WILL NOT FIT WITH SELECTION"
    INPUT "CHOICE >"; In$
    Choice = VAL(In$)
    IF Choice >= 1 AND Choice <= 9
      K = Page * 9 + Choice - 1
      IF K < Count THEN Selected(K) = NOT Selected(K)
    ELIF SameText(In$, "N") AND (Page + 1) * 9 < Count
      INC Page
    ELIF SameText(In$, "P") AND Page > 0
      DEC Page
    ELIF SameText(In$, "X")
      RETURN
    ENDIF
  LOOP
ENDFUNC

FUNC WriteSystem()
  CLOSE #1
  OPEN #1, 8, 0, "D1:eossys.sys"
  PRINT #1; "SET PATH=CAR:;D1:"
  IF StartOption(1) = 3
    PRINT #1; "DEVICE RTIME8"
  ELSE
    PRINT #1; "DEVICE JIFFY"
  ENDIF
  IF StartOption(2) THEN PRINT #1; "DEVICE RAMDISK"
  IF RDriver = 2 THEN PRINT #1; "DEVICE D1:RVRFULL"
  IF RDriver = 3 THEN PRINT #1; "DEVICE D1:RVRTWOW"
  IF RDriver = 4 THEN PRINT #1; "DEVICE D1:NHAND"
  Code = ERR()
  CLOSE #1
  IF Code = 1 THEN Code = ERR()
  RETURN Code
ENDFUNC

FUNC WriteStartup()
  WfcRam = 0 : RemmsRam = 0 : Handler850Ram = 0 : ApeRam = 0
  CLOSE #1
  IF RDriver = 0 AND AutoStart = 0
    XIO 33, #1, 0, 0, "D1:eosauto.bat"
    RETURN 1
  ENDIF
  OPEN #1, 8, 0, "D1:eosauto.bat"
  PRINT #1; "SET PATH=CAR:;D1:"
  IF AutoStart AND StartOption(2)
    PRINT #1; "FORMAT /QQ O:"
    CLOSE #2
    OPEN #2, 4, 0, "D1:RAMCACHE.CFG"
    Code = ERR()
    IF Code = 1
      INPUT #2, S$
      Code = ERR()
      Status = 0
      IF S$ = "MUTINREX RAMCACHE 1" THEN Status = 1
      IF S$ = "MUTINREX RAMCACHE 2" THEN Status = 1
      IF Code = 1 AND Status
        DO
          INPUT #2, S$
          Code = ERR()
          IF Code <> 1 THEN EXIT
          IF ParseCacheLine()
            SetCacheName()
            PRINT #1; "ECHO COPYING "; F$; " -> RAMDISK:"; T$
            PRINT #1; "cp "; F$; " O:"; T$
            IF SameText(T$, "WFCLOAD.COM") THEN WfcRam = 1
            IF SameText(T$, "REMMS.COM") THEN RemmsRam = 1
            IF SameText(F$, "D1:RS232.COM") THEN Handler850Ram = 1
            IF SameText(F$, "D1:APETIME.COM") THEN ApeRam = 1
          ENDIF
        LOOP
      ENDIF
    ENDIF
    CLOSE #2
    PRINT #1; "SET PATH=CAR:;O:;D1:"
  ENDIF
  IF RDriver = 1
    IF Handler850Ram
      PRINT #1; "O:rs232.com"
    ELSE
      PRINT #1; "D1:rs232.com"
    ENDIF
  ENDIF
  IF RemmsRam
    PRINT #1; "O:remms.com"
  ELSE
    PRINT #1; TextDrive$; "remms.com"
  ENDIF
  IF AutoStart
    IF StartOption(1) = 2
      IF ApeRam
        PRINT #1; "DO:apetime.com >>D1:APETIME.TXT"
      ELSE
        PRINT #1; "D1:apetime.com >>D1:APETIME.TXT"
      ENDIF
    ENDIF
    PRINT #1; "SET DAYTIME=1"
    IF StartOption(1) > 0
      PRINT #1; "DATE /T >>D1:BBSDATE.TXT"
      PRINT #1; "TIME /T >>D1:BBSTIME.TXT"
    ENDIF
    IF StartOption(0)
      IF WfcRam
        PRINT #1; "X DO:wfcload.com"
      ELSE
        PRINT #1; "X "; TextDrive$; "wfcload.com"
      ENDIF
    ELSE
      IF WfcRam
        PRINT #1; "DO:wfcload.com"
      ELSE
        PRINT #1; TextDrive$; "wfcload.com"
      ENDIF
    ENDIF
  ENDIF
  Code = ERR()
  CLOSE #1
  IF Code = 1 THEN Code = ERR()
  RETURN Code
ENDFUNC

FUNC WriteSdxStartup()
  WfcRam = 0 : RemmsRam = 0 : Handler850Ram = 0 : ApeRam = 0 : DriverRam = 0
  CLOSE #1
  IF RDriver = 0 AND AutoStart = 0
    XIO 33, #1, 0, 0, "D1:AUTOEXEC.BAT"
    RETURN 1
  ENDIF
  XIO 33, #1, 0, 0, "D1:AUTOEXEC.BAT"
  CLOSE #1
  OPEN #1, 8, 0, "D1:AUTOEXEC.BAT"
  Code = ERR()
  IF Code <> 1 THEN CLOSE #1 : RETURN Code
  PRINT #1; "ECHO PRESS ANY KEY TO DROP TO DOS"
  PRINT #1; "ECHO STARTING MUTINEER-EX IN"
  PRINT #1; "SETERRNO 0"
  PRINT #1; "D1:BOOTWAIT.COM"
  PRINT #1; "IF NOT ERROR 170"
  IF AutoStart AND StartOption(2)
    CLOSE #2
    OPEN #2, 4, 0, "D1:RAMCACHE.CFG"
    Code = ERR()
    IF Code = 1
      INPUT #2, S$
      Code = ERR()
      Status = 0
      IF S$ = "MUTINREX RAMCACHE 1" THEN Status = 1
      IF S$ = "MUTINREX RAMCACHE 2" THEN Status = 1
      IF Code = 1 AND Status
        DO
          INPUT #2, S$
          Code = ERR()
          IF Code <> 1 THEN EXIT
          IF ParseCacheLine()
            SetCacheName()
            PRINT #1; "ECHO COPYING "; F$; " -> RAMDISK:"; T$
            PRINT #1; "COPY "; F$; " O:"; T$
            IF SameText(T$, "WFCLOAD.COM") THEN WfcRam = 1
            IF SameText(T$, "REMMS.COM") THEN RemmsRam = 1
            IF SameText(F$, "D1:RHND850.COM") THEN Handler850Ram = 1
            IF SameText(F$, "D1:APETIME.COM") THEN ApeRam = 1
            IF RDriver = 1 AND SameText(F$, "D1:RHND850.COM") THEN DriverRam = 1
            IF RDriver = 2 AND SameText(F$, "D1:RVRFULL.COM") THEN DriverRam = 1
            IF RDriver = 3 AND SameText(F$, "D1:RVRTWOW.COM") THEN DriverRam = 1
            IF RDriver = 4 AND SameText(F$, "D1:NHAND.COM") THEN DriverRam = 1
          ENDIF
        LOOP
      ENDIF
    ENDIF
    CLOSE #2
  ENDIF
  T$ = ""
  IF RDriver = 1 THEN T$ = "RHND850.COM"
  IF RDriver = 2 THEN T$ = "RVRFULL.COM"
  IF RDriver = 3 THEN T$ = "RVRTWOW.COM"
  IF RDriver = 4 THEN T$ = "NHAND.COM"
  IF LEN(T$) > 0
    IF DriverRam
      PRINT #1; "O:"; T$
    ELSE
      PRINT #1; "D1:"; T$
    ENDIF
  ENDIF
  IF RemmsRam
    PRINT #1; "O:REMMS.COM"
  ELSE
    PRINT #1; TextDrive$; "REMMS.COM"
  ENDIF
  IF AutoStart
    IF StartOption(1) = 2
      IF ApeRam
        PRINT #1; "O:APETIME.COM >>D1:APETIME.TXT"
      ELSE
        PRINT #1; "D1:APETIME.COM >>D1:APETIME.TXT"
      ENDIF
    ENDIF
    PRINT #1; "SET DAYTIME=1"
    IF StartOption(1) > 0
      PRINT #1; "DATE /T >>D1:BBSDATE.TXT"
      PRINT #1; "TIME /T >>D1:BBSTIME.TXT"
    ENDIF
    PRINT #1; "ECHO LOADING WFC..."
    IF StartOption(0) THEN PRINT #1; "X ";
    IF WfcRam
      PRINT #1; "O:WFCLOAD.COM"
    ELSE
      PRINT #1; TextDrive$; "WFCLOAD.COM"
    ENDIF
  ENDIF
  PRINT #1; "FI"
  Code = ERR()
  CLOSE #1
  IF Code = 1 THEN Code = ERR()
  RETURN Code
ENDFUNC

FUNC WriteBootFiles()
  IF IsSdx THEN RETURN WriteSdxStartup()
  Status = WriteSystem()
  IF Status = 1 THEN Status = WriteStartup()
  RETURN Status
ENDFUNC

FUNC SaveManifest()
  EnsureMandatorySelection()
  Needed = NeededSectors()
  IF Capacity > 0 AND Needed > Capacity
    PRINT "SELECTION DOES NOT FIT O:"
    PRINT "REMOVE "; Needed - Capacity; " SECTORS FIRST"
    PAUSE 120
    RETURN
  ENDIF
  CLOSE #1
  OPEN #1, 8, 0, "D1:RAMCACHE.CFG"
  Status = ERR()
  IF Status = 1
    PRINT #1; "MUTINREX RAMCACHE 2"
    FOR K = 0 TO Count - 1
      IF Selected(K)
        F$ = $(ADR(FileSpecs) + K * 48)
        Drive$ = ""
        S$ = F$
        Status = ParseCacheLine()
        IF Status THEN PRINT #1; F$; "|"; Drive$
      ENDIF
    NEXT K
    Status = ERR()
  ENDIF
  CLOSE #1
  IF Status = 1
    Status = WriteBootFiles()
    IF Status = 1
      Saved = 1
      PRINT "RAMCACHE.CFG AND STARTUP SAVED"
      IF Capacity = 0 THEN PRINT "WARNING: FIT COULD NOT BE VERIFIED"
    ELSE
      PRINT "STARTUP SAVE ERROR "; Status
    ENDIF
  ELSE
    PRINT "SAVE ERROR "; Status
  ENDIF
  PAUSE 120
ENDFUNC
