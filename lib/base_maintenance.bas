' Message-base path/discovery subset used by caller-independent jobs.

FUNC BuildMaintBasePaths()
  St = ResolveMessageArea(From)
  IF St <> 1 THEN MessageDataFile = "" : MessageIndexFile = "" : FileName = "" : RETURN
  BaseLevel(From) = AreaLevel
  TempText = STR$(BaseLevel(From))
  MessageDataFile = AreaPath : MessageDataFile =+ "MESSAGE.D" : MessageDataFile =+ CHR$(65 + From) : MessageDataFile =+ TempText
  MessageIndexFile = AreaPath : MessageIndexFile =+ "MESSAGE.I" : MessageIndexFile =+ CHR$(65 + From) : MessageIndexFile =+ TempText
  FileName = AreaPath : FileName =+ "MESSAGE.M" : FileName =+ CHR$(65 + From) : FileName =+ TempText
ENDFUNC

FUNC DiscoverBases()
  FOR Q1 = 0 TO 25 : BasePresent(Q1) = 0 : BaseLevel(Q1) = 0 : NEXT Q1
  St = FindAreaRegistry()
  IF St < 0 THEN RETURN
  IF St = 0
    ScratchText = MsgDrive$ : ScratchText =+ "MESSAGE.M??"
    CLOSE #1 : OPEN #1, 6, 0, ScratchText
    DO
      INPUT #1, ScratchText : Q2 = ERR()
      IF Q2 <> 1 OR INSTR(ScratchText, "FREE SECTORS") > 0 THEN EXIT
      IF LEN(ScratchText) >= 13
        Q3 = PEEK(ADR(ScratchText) + 12) : Q4 = PEEK(ADR(ScratchText) + 13) - 48
        IF Q3 >= 65 AND Q3 <= 90 AND Q4 >= 1 AND Q4 <= 9
          BasePresent(Q3 - 65) = 1 : BaseLevel(Q3 - 65) = Q4
        ENDIF
      ENDIF
    LOOP
    CLOSE #1 : RETURN
  ENDIF
  OpenAreaRegistry(St)
  DO
    INPUT #6, AreaLine
    IF ERR() <> 1 THEN EXIT
    IF AreaLine[1, 1] = "M"
      ParseAreaRecord() : Q1 = AreaError - 6
      BasePresent(Q1) = 1 : BaseLevel(Q1) = AreaLevel
    ENDIF
  LOOP
  CLOSE #6
ENDFUNC

FUNC ReadBaseMeta(K)
  From = K : BuildMaintBasePaths()
  IF St <> 1 THEN RETURN
  CLOSE #1 : OPEN #1, 4, 0, FileName
  St = ERR()
  IF St = 1
    INPUT #1, BaseName : INPUT #1, BaseDescription
    INPUT #1, MSect : INPUT #1, MByte : INPUT #1, Msgs : INPUT #1, HMsg
    St = ERR() : IF St = 136 THEN St = 1
  ENDIF
  CLOSE #1
  IF St = 1 THEN ActiveBase = K
ENDFUNC

FUNC SaveBaseMeta()
  IF ActiveBase < 0 THEN RETURN
  From = ActiveBase : BuildMaintBasePaths()
  CLOSE #1 : OPEN #1, 8, 0, FileName
  PRINT #1; BaseName : PRINT #1; BaseDescription
  PRINT #1; MSect : PRINT #1; MByte : PRINT #1; Msgs : PRINT #1; HMsg
  St = ERR() : CLOSE #1
ENDFUNC
