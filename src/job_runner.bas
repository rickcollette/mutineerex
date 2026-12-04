' Scheduled, caller-independent maintenance. FileName is the copy source
' and ScratchText the destination for JobCopy().

FUNC JobCopy()
  LOCAL Code, Got
  CLOSE #5 : CLOSE #6
  OPEN #5, 4, 0, FileName
  Code = ERR()
  IF Code <> 1 THEN CLOSE #5 : RETURN 0
  OPEN #6, 8, 0, ScratchText
  Code = ERR()
  IF Code <> 1 THEN CLOSE #5 : CLOSE #6 : RETURN 0
  DO
    BGET #5, ADR(Buf), 255
    Code = ERR()
    Got = DPEEK($398)
    IF Got > 0
      BPUT #6, ADR(Buf), Got
      IF ERR() <> 1 THEN Code = ERR() : EXIT
    ENDIF
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #5 : CLOSE #6
  IF Code = 136 THEN Code = 1
  St = Code
  RETURN Code = 1
ENDFUNC

FUNC JobPath(Role)
  FileName = AreaPath
  FileName =+ "MESSAGE."
  FileName =+ CHR$(Role)
  FileName =+ CHR$(65 + From)
  FileName =+ STR$(BaseLevel(From))
ENDFUNC

FUNC JobDelete(Role)
  JobPath(Role)
  XIO 33, #5, 0, 0, FileName
ENDFUNC

FUNC JobCopyRole(SourceRole, DestRole)
  JobPath(SourceRole)
  TempText = FileName
  JobPath(DestRole)
  ScratchText = FileName
  FileName = TempText
  RETURN JobCopy()
ENDFUNC

FUNC RestoreJobBase()
  Q1 = JobCopyRole(66, 68)
  Q1 = JobCopyRole(67, 73)
  Q1 = JobCopyRole(69, 77)
ENDFUNC

FUNC InstallJobBase()
  IF NOT JobCopyRole(68, 66) THEN RETURN 0
  IF NOT JobCopyRole(73, 67) THEN RETURN 0
  IF NOT JobCopyRole(77, 69) THEN RETURN 0
  IF NOT JobCopyRole(78, 68) THEN RestoreJobBase() : RETURN 0
  IF NOT JobCopyRole(74, 73) THEN RestoreJobBase() : RETURN 0
  IF NOT JobCopyRole(75, 77) THEN RestoreJobBase() : RETURN 0
  JobDelete(66) : JobDelete(67) : JobDelete(69)
  JobDelete(78) : JobDelete(74) : JobDelete(75)
  RETURN 1
ENDFUNC

' Rewrites one base from its live index. N/J/K are temporary D/I/M roles;
' B/C/E are last-known-good backups during installation.
FUNC MaintainOneBase(K)
  LOCAL NRec, First, R, I, Lines, Sect, Bt, Code, Got, Records
  ReadBaseMeta(K)
  IF St <> 1 THEN RETURN 0
  CLOSE #1
  OPEN #1, 4, 0, MessageIndexFile
  St = ERR()
  IF St <> 1 THEN CLOSE #1 : RETURN 0
  BufLen = 0
  DO
    Q1 = BufSize - BufLen
    IF Q1 > 255 THEN Q1 = 255
    IF Q1 <= 0 THEN St = 18 : EXIT
    BGET #1, ADR(Buf) + BufLen, Q1
    Code = ERR() : Got = DPEEK($358)
    BufLen = BufLen + Got
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #1
  IF St <> 18 AND Code = 136 THEN St = 1
  IF St <> 1 OR BufLen MOD 40 THEN RETURN 0
  NRec = BufLen / 40
  First = 1
  IF JobSetting(4) > 0 AND NRec > JobSetting(4) THEN First = NRec - JobSetting(4) + 1

  JobDelete(78) : JobDelete(74) : JobDelete(75)
  OPEN #1, 4, 0, MessageDataFile
  JobPath(78) : OPEN #3, 8, 0, FileName
  JobPath(74) : OPEN #4, 8, 0, FileName
  St = ERR()
  IF St <> 1 THEN CLOSE #1 : CLOSE #3 : CLOSE #4 : RETURN 0
  FOR R = First TO NRec
    MOVE ADR(Buf) + (R - 1) * 40, ADR(JobRec), 40
    Sect = JobRec(37) * 256 + JobRec(38)
    Bt = JobRec(39)
    POINT #1, Sect, Bt
    NOTE #3, Sect, Bt
    JobRec(37) = (Sect & $7FFF) / 256
    IF Sect < 0 THEN JobRec(37) = JobRec(37) + 128
    JobRec(38) = Sect & 255
    JobRec(39) = Bt
    FOR I = 1 TO 6
      INPUT #1, ScratchText
      St = ERR()
      IF St <> 1 THEN EXIT
      PRINT #3; ScratchText
    NEXT I
    IF St <> 1 THEN EXIT
    INPUT #1, Lines
    PRINT #3; Lines
    FOR I = 1 TO Lines
      INPUT #1, ScratchText
      St = ERR()
      IF St <> 1 THEN EXIT
      PRINT #3; ScratchText
    NEXT I
    IF St <> 1 THEN EXIT
    BPUT #4, ADR(JobRec), 40
    St = ERR()
    IF St <> 1 THEN EXIT
    INC Records
  NEXT R
  NOTE #3, MSect, MByte
  CLOSE #1 : CLOSE #3 : CLOSE #4
  IF St <> 1 OR Records <> NRec - First + 1
    JobDelete(78) : JobDelete(74)
    RETURN 0
  ENDIF
  Msgs = Records
  JobPath(75)
  OPEN #1, 8, 0, FileName
  St = ERR()
  IF St = 1
    PRINT #1; BaseName
    PRINT #1; BaseDescription
    PRINT #1; MSect
    PRINT #1; MByte
    PRINT #1; Msgs
    PRINT #1; HMsg
    St = ERR()
  ENDIF
  CLOSE #1
  IF St <> 1 THEN RETURN 0
  RETURN InstallJobBase()
ENDFUNC

FUNC MaintainMessageBases()
  LOCAL K, Good
  PRINT "MESSAGE COMPRESSION / ROTATION"
  DiscoverBases()
  Good = 1
  FOR K = 0 TO 25
    IF BasePresent(K)
      PRINT "  BASE "; CHR$(65 + K); " ... ";
      IF MaintainOneBase(K)
        PRINT "OK ("; Msgs; " MESSAGES)"
      ELSE
        PRINT "FAILED ERROR "; St
        Good = 0
      ENDIF
    ENDIF
  NEXT K
  RETURN Good
ENDFUNC

FUNC JobCatalogDescription()
  LOCAL P, Code
  BaseDescription = "No description available."
  TempText = FileDrive$ : TempText =+ "FILES.DAT"
  CLOSE #4 : OPEN #4, 4, 0, TempText
  Code = ERR()
  IF Code = 1
    DO
      INPUT #4, TempText
      Code = ERR()
      IF Code <> 1 THEN EXIT
      P = INSTR(TempText, "|")
      IF P > 1 AND TempText[1, P - 1] = FileName
        BaseDescription = TempText[P + 1, 70]
        EXIT
      ENDIF
    LOOP
  ENDIF
  CLOSE #4
ENDFUNC

FUNC RebuildFileIndex()
  LOCAL Area, Code, P
  PRINT "FILE CATALOG INDEX"
  TempText = FileDrive$ : TempText =+ "FILES.NEW"
  XIO 33, #3, 0, 0, TempText
  OPEN #3, 8, 0, TempText
  St = ERR()
  IF St <> 1 THEN CLOSE #3 : RETURN 0
  JobCount = 0
  FOR Area = 0 TO 5
    IF ResolveFileArea(Area) <> 1 THEN St = AreaError : EXIT
    ScratchText = AreaPath : ScratchText =+ "*.???"
    CLOSE #2 : OPEN #2, 6, 0, ScratchText
    DO
      INPUT #2, ScratchText
      Code = ERR()
      IF Code <> 1 OR INSTR(ScratchText, "FREE SECTORS") > 0 THEN EXIT
      IF LEN(ScratchText) >= 13
        Q1 = PEEK(ADR(ScratchText) + 11)
        Q2 = PEEK(ADR(ScratchText) + 12)
        Q3 = PEEK(ADR(ScratchText) + 13) - 48
        IF (Q1 = 71 OR Q1 = 65 OR Q1 = 84 OR Q1 = 82 OR Q1 = 85) AND (Q2 = 67 OR Q2 = 69 OR Q2 = 88 OR Q2 = 66 OR Q2 = 84 OR Q2 = 85) AND Q3 >= 1 AND Q3 <= 9
          FileName = ""
          FOR Q4 = 3 TO 10
            IF PEEK(ADR(ScratchText) + Q4) <> 32 THEN FileName =+ CHR$(PEEK(ADR(ScratchText) + Q4))
          NEXT Q4
          FileName =+ "." : FileName =+ ScratchText[11, 3]
          IF FileStorageArea(FileName) = Area
            JobCatalogDescription()
            PRINT #3; FileName; "|"; BaseDescription
            INC JobCount
          ENDIF
        ENDIF
      ENDIF
    LOOP
    CLOSE #2
    IF Code <> 1 AND Code <> 136 THEN St = Code : EXIT
  NEXT Area
  CLOSE #3
  IF St <> 1 THEN RETURN 0
  FileName = FileDrive$ : FileName =+ "FILES.DAT"
  ScratchText = FileDrive$ : ScratchText =+ "FILES.BAK"
  Q1 = JobCopy()
  FileName = FileDrive$ : FileName =+ "FILES.NEW"
  ScratchText = FileDrive$ : ScratchText =+ "FILES.DAT"
  IF NOT JobCopy() THEN RETURN 0
  XIO 33, #3, 0, 0, FileName
  PRINT "  "; JobCount; " CONTROLLED FILES INDEXED"
  RETURN 1
ENDFUNC
