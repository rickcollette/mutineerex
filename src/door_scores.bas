' Shared persistent top-ten support for game doors.
' The caller sets FileName to the final file, BaseDescription to a temporary
' filename, SpecText to the full backup path, DoorBackupName to its bare name,
' PromptText to the bare final filename, and BaseName to the title.

FUNC AppendScorePlayerName()
  LOCAL K, N
  IF NameText = "" THEN TempText =+ "LOCAL PLAYER" : RETURN
  N = LEN(NameText) : IF N > 20 THEN N = 20
  FOR K = 1 TO N
    TempText =+ CHR$(PEEK(ADR(NameText) + K))
  NEXT K
ENDFUNC

FUNC ShowDoorScores()
  LOCAL Rank, P, OldScore, Code
  OpenModem()
  PRINT #ModemCh,
  PRINT #ModemCh; "+------------------------------------+"
  PRINT #ModemCh; " "; BaseName
  PRINT #ModemCh; "+------------------------------------+"
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  Rank = 0
  IF Code = 1
    DO
      INPUT #FileCh, TempText
      Code = ERR()
      IF Code <> 1 THEN EXIT
      P = INSTR(TempText, "|")
      IF P > 1
        OldScore = VAL(TempText[1, P - 1])
        INC Rank
        PRINT #ModemCh; Rank; ". "; OldScore; "  "; TempText[P + 1]
        IF Rank = 10 THEN EXIT
      ENDIF
    LOOP
  ENDIF
  CLOSE #FileCh
  IF Rank = 0 THEN PRINT #ModemCh; "NO SCORES YET. YOU COULD BE FIRST!"
  PRINT #ModemCh; "+------------------------------------+"
ENDFUNC

FUNC WriteDoorScore(Score)
  TempText = STR$(Score) : TempText =+ "|" : AppendScorePlayerName()
  PRINT #5; TempText
  RETURN ERR()
ENDFUNC

FUNC SaveDoorScore(Score)
  LOCAL Count, Inserted, P, OldScore, Code, OldMoved
  ' Build the replacement completely before touching the live leaderboard.
  XIO 33, #5, 0, 0, BaseDescription
  CLOSE #5
  OPEN #5, 8, 0, BaseDescription
  IF ERR() <> 1 THEN RETURN

  CLOSE #FileCh
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  IF Code = 1
    DO
      INPUT #FileCh, ScratchText
      Code = ERR()
      IF Code <> 1 THEN EXIT
      P = INSTR(ScratchText, "|")
      IF P > 1
        OldScore = VAL(ScratchText[1, P - 1])
        IF NOT Inserted AND Score > OldScore AND Count < 10
          Code = WriteDoorScore(Score)
          IF Code <> 1 THEN EXIT
          INC Count
          Inserted = 1
        ENDIF
        IF Count < 10
          PRINT #5; ScratchText
          Code = ERR()
          IF Code <> 1 THEN EXIT
          INC Count
        ENDIF
      ENDIF
    LOOP
  ELIF Code = 170
    Code = 1
  ENDIF
  CLOSE #FileCh
  IF Code <> 1 AND Code <> 136 THEN CLOSE #5 : RETURN
  IF NOT Inserted AND Count < 10
    Code = WriteDoorScore(Score)
    IF Code = 1 THEN Inserted = 1
  ENDIF
  CLOSE #5
  IF Code <> 1 THEN RETURN

  ' EOS XIO 32 renames OLD,NEW. Keep a backup until the new file is live.
  TempText = SpecText
  XIO 33, #FileCh, 0, 0, TempText
  ScratchText = FileName : ScratchText =+ "," : ScratchText =+ DoorBackupName
  XIO 32, #FileCh, 0, 0, ScratchText
  Code = ERR()
  IF Code = 1 THEN OldMoved = 1
  ' SpartaDOS X 4.49e fails every CIO rename with error 165 (fixed in
  ' 4.49f).  The list is at most ten lines, so rewrite it in place.
  IF Code <> 1 AND Code <> 170 THEN CopyDoorScores() : RETURN

  ScratchText = BaseDescription : ScratchText =+ "," : ScratchText =+ PromptText
  XIO 32, #FileCh, 0, 0, ScratchText
  Code = ERR()
  IF Code <> 1 AND OldMoved
    ScratchText = TempText : ScratchText =+ "," : ScratchText =+ PromptText
    XIO 32, #FileCh, 0, 0, ScratchText
    RETURN
  ENDIF
  IF Code = 1 THEN XIO 33, #FileCh, 0, 0, TempText
ENDFUNC

' Copies the completed temporary list BaseDescription over FileName.
FUNC CopyDoorScores()
  LOCAL Code
  CLOSE #5
  OPEN #5, 4, 0, BaseDescription
  IF ERR() <> 1 THEN CLOSE #5 : RETURN
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  OPEN #FileCh, 8, 0, FileName
  Code = ERR()
  DO
    IF Code <> 1 THEN EXIT
    INPUT #5, ScratchText
    Code = ERR()
    IF Code = 1 THEN PRINT #FileCh; ScratchText : Code = ERR()
  LOOP
  CLOSE #5
  CLOSE #FileCh
  IF Code = 136 THEN XIO 33, #FileCh, 0, 0, BaseDescription
ENDFUNC
