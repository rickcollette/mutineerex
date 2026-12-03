' Minimal message writer used after FSE returns a completed draft.

DIM NoteSect, NoteByte

FUNC CommitStoreLine(K)
  LOCAL N, Dest, I
  N = LEN(S$) : IF N > 120 THEN N = 120
  Dest = ADR(MsgText) + (K - 1) * 121
  POKE Dest, N
  FOR I = 1 TO N : POKE Dest + I, PEEK(ADR(S$) + I) : NEXT I
ENDFUNC

FUNC CommitMessage(Rec)
  LOCAL K, Sect, Bt, Code, P, NRec, NewMessage
  NewMessage = Rec = 0
  IF Rec = 0
    INC HMsg
    MsgNo$ = STR$(10000 + HMsg)[2]
  ENDIF
  PRINT #ModemCh; "SAVING MESSAGE...."
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, MDF$
  NOTE #FileCh, NoteSect, NoteByte
  POINT #FileCh, MSect, MByte
  GetTime()
  Sect = MSect
  Bt = MByte
  PRINT #FileCh; MsgNo$
  PRINT #FileCh; Subj$
  PRINT #FileCh; NowDate$
  PRINT #FileCh; NowTime$
  PRINT #FileCh; From$
  PRINT #FileCh; ToWho$
  PRINT #FileCh; MsgLines
  Code = ERR()
  FOR K = 1 TO MsgLines
    PRINT #FileCh; $(ADR(MsgText) + (K - 1) * 121)
    St = ERR()
    IF St <> 1 THEN Code = St
  NEXT K
  NOTE #FileCh, MSect, MByte
  CLOSE #FileCh
  IF Code <> 1
    MSect = Sect
    MByte = Bt
    IF Rec = 0 THEN DEC HMsg
    OpenModem()
    PRINT #ModemCh; "MESSAGE FILE FULL, NOT SAVED"
    RETURN
  ENDIF
  IF Rec = 0
    PRINT #LogCh; "MSG #:"; MsgNo$; ".  SUBJ:"; Subj$; ".  FROM:"; From$; ".  TO:"; ToWho$
  ELSE
    PRINT #LogCh; "CHANGED MSG #:"; MsgNo$; " BY "; Name$
  ENDIF
  FOR K = 1 TO MsgLines
    PRINT #LogCh; $(ADR(MsgText) + (K - 1) * 121)
  NEXT K
  LogCheck()
  FileName$ = MIF$
  IF ReadFile() <> 1 THEN RETURN
  CloseModem()
  NRec = BufLen / 40
  IF Rec = 0
    IF (NRec + 1) * 40 > BufSize
      OpenModem()
      PRINT #ModemCh; "MESSAGE INDEX FULL"
      RETURN
    ENDIF
    INC NRec
    Rec = NRec
  ENDIF
  P = ADR(Buf) + (Rec - 1) * 40
  MOVE ADR(MsgNo$) + 1, P, 4
  MSET P + 4, 33, 32
  MOVE ADR(Subj$) + 1, P + 4, LEN(Subj$)
  K = (Sect & $7FFF) / 256
  IF Sect < 0 THEN K = K + 128
  POKE P + 37, K
  POKE P + 38, Sect & 255
  POKE P + 39, Bt
  BufLen = NRec * 40
  OPEN #FileCh, 8, 0, MIF$
  BPUT #FileCh, ADR(Buf), BufLen
  CLOSE #FileCh
  Msgs = NRec
  SaveBaseMeta()
  IF NewMessage
    Q1 = UpdateUserStatistic(Name$, 2)
    Q1 = UpdateUserStatistic(ToWho$, 3)
  ENDIF
  PRINT #LogCh; MSect - NoteSect
  LogCheck()
  OpenModem()
  PRINT #ModemCh; "SAVED AS MSG#"; MsgNo$
ENDFUNC
