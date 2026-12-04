' DOORS - catalog-driven external program launcher. X returns to MAINBBS.
' DOORS.DAT records are KEY|LEVEL|NAME|PATH, one record per ATASCII line.

FUNC ParseDoor()
  Q1 = INSTR(ScratchText, "|")
  IF Q1 <> 2 THEN RETURN 0
  Q2 = PEEK(ADR(ScratchText) + 1)
  IF Q2 >= 97 AND Q2 <= 122 THEN Q2 = Q2 - 32
  MessageMarker = CHR$(Q2)
  TempText = ScratchText[Q1 + 1, 255]
  Q1 = INSTR(TempText, "|")
  IF Q1 < 2 THEN RETURN 0
  FileCategory = VAL(TempText[1, Q1 - 1])
  IF FileCategory < 1 OR FileCategory > 9 THEN RETURN 0
  TempText = TempText[Q1 + 1, 255]
  Q1 = INSTR(TempText, "|")
  IF Q1 < 2 THEN RETURN 0
  BaseName = TempText[1, Q1 - 1]
  SpecText = TempText[Q1 + 1, 255]
  IF BaseName = "" OR SpecText = "" THEN RETURN 0
  RETURN 1
ENDFUNC

FUNC OpenDoorCatalog()
  FileName = DataDrive$ : FileName =+ "DOORS.DAT"
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  RETURN ERR()
ENDFUNC

FUNC ShowDoors()
  LOCAL Code, Count
  PRINT #ModemCh,
  PRINT #ModemCh; ".oO-[ Mutineer-eX 1.0.24 DOORS ]-Oo."
  PRINT #ModemCh; ".o  KEY  DOOR                    o."
  PRINT #ModemCh; ".oO----------------------------Oo."
  Code = OpenDoorCatalog()
  IF Code <> 1
    PRINT #ModemCh; "NO DOORS ARE CONFIGURED."
    CLOSE #FileCh
    RETURN
  ENDIF
  DO
    INPUT #FileCh, ScratchText
    Code = ERR()
    IF Code <> 1 THEN EXIT
    IF ParseDoor() AND FileCategory <= UserLevel
      PRINT #ModemCh; " ["; MessageMarker; "] "; BaseName[1, 29]
      INC Count
    ENDIF
  LOOP
  CLOSE #FileCh
  IF Count = 0 THEN PRINT #ModemCh; "NO DOORS AVAILABLE AT YOUR LEVEL."
  PRINT #ModemCh; " [X] MAIN BBS              [?] LIST"
ENDFUNC

FUNC FindDoor(CONST Key AS STRING)
  LOCAL Code
  Code = OpenDoorCatalog()
  IF Code <> 1 THEN CLOSE #FileCh : RETURN 0
  DO
    INPUT #FileCh, ScratchText
    Code = ERR()
    IF Code <> 1 THEN EXIT
    IF ParseDoor() AND MessageMarker = Key
      CLOSE #FileCh
      IF FileCategory > UserLevel THEN RETURN -1
      RETURN 1
    ENDIF
  LOOP
  CLOSE #FileCh
  RETURN 0
ENDFUNC

FUNC ResolveDoorPath()
  FileName = SpecText
  IF INSTR(FileName, ":") = 0 THEN FileName = "D1:" : FileName =+ SpecText
  Q1 = ResolveCachePath()
  RETURN 1
ENDFUNC

FUNC LaunchDoor()
  LOCAL Code
  ResolveDoorPath()
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  CLOSE #FileCh
  IF Code <> 1
    PRINT #ModemCh; "DOOR FILE NOT FOUND: "; FileName
    RETURN
  ENDIF
  RunModule(7)
ENDFUNC

FUNC DoorLoop()
  LOCAL Found
  ShowDoors()
  DO
    IF Lost OR Bye THEN RETURN
    OpenModem()
    PRINT #ModemCh; "DOOR >";
    Il = 8
    GLine()
    IF LineText <> ""
      Q1 = PEEK(ADR(LineText) + 1)
      IF Q1 >= 97 AND Q1 <= 122 THEN Q1 = Q1 - 32
      MessageMarker = CHR$(Q1)
      IF MessageMarker = "X" THEN RETURN
      IF MessageMarker = "?"
        ShowDoors()
      ELSE
        Found = FindDoor(MessageMarker)
        IF Found = 1
          LaunchDoor()
        ELIF Found = -1
          PRINT #ModemCh; "ACCESS DENIED."
        ELSE
          PRINT #ModemCh; "NO SUCH DOOR. TYPE ? FOR LIST."
        ENDIF
      ENDIF
    ENDIF
  LOOP
ENDFUNC
