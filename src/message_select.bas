FUNC ListMessageBases()
  LOCAL K
  Dir = ActiveBase
  DiscoverBases()
  BufLen = 0
  TempText = "MESSAGE BASES:"
  BufAdd(1)
  FOR K = 0 TO 25
    IF BasePresent(K) AND BaseLevel(K) <= UserLevel
      ReadBaseMeta(K)
      IF St = 1
        TempText = CHR$(65 + K) : TempText =+ BaseName : BufAdd(1)
        TempText = "  " : TempText =+ BaseDescription : BufAdd(1)
      ENDIF
    ENDIF
  NEXT K
  IF Dir >= 0 AND BasePresent(Dir) THEN ReadBaseMeta(Dir)
  OpenModem()
  SendBuf(1)
ENDFUNC

FUNC ChangeMessageBase()
  ListMessageBases()
  PRINT #ModemCh; "Base A-Z, RETURN=keep >";
  GLine()
  IF LineText = "" THEN RETURN
  Q1 = PEEK(ADR(LineText) + 1)
  IF Q1 >= 97 AND Q1 <= 122 THEN Q1 = Q1 - 32
  Q1 = Q1 - 65
  IF Q1 < 0 OR Q1 > 25 OR NOT BasePresent(Q1) OR BaseLevel(Q1) > UserLevel
    PRINT #ModemCh; "NO ACCESS TO THAT BASE"
    RETURN
  ENDIF
  ReadBaseMeta(Q1) : OpenModem()
  IF St <> 1
    PRINT #ModemCh; "ERROR "; St; " OPENING BASE"
  ELSE
    PRINT #ModemCh; "BASE "; CHR$(65 + ActiveBase); ": "; BaseName
  ENDIF
ENDFUNC
