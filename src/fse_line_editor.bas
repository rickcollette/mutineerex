' ASCII callers use the same independently loaded editor overlay as ATASCII
' callers. This keeps all message-entry code out of MESSAGE.COM while the
' draft contract and MSGSAVE commit path remain identical.

FUNC LineStore(K)
  Q2 = LEN(LineText)
  IF Q2 > 120 THEN Q2 = 120
  Q3 = ADR(MsgText) + (K - 1) * 121
  POKE Q3, Q2
  FOR Q4 = 1 TO Q2
    POKE Q3 + Q4, PEEK(ADR(LineText) + Q4)
  NEXT Q4
ENDFUNC

FUNC LineAdd()
  Il = 120
  DO
    INC MsgLines
    IF MsgLines > 16 THEN EXIT
    IF MsgLines > 13 THEN PRINT #ModemCh; "Only "; 17 - MsgLines; " Lines left"
    PRINT #ModemCh; MsgLines; " ";
    GLine()
    IF LineText = "" THEN EXIT
    LineStore(MsgLines)
  LOOP
  DEC MsgLines
ENDFUNC

FUNC LineEdit()
  LOCAL Z
  IF MsgLines = 0 THEN RETURN
  DO
    IF Lost THEN RETURN
    PRINT #ModemCh; "EDIT WHICH LINE 1-"; MsgLines; " ?";
    GLine()
    IF LineText = "" THEN RETURN
    Z = VAL(LineText)
    IF Z >= 1 AND Z <= MsgLines
      PRINT #ModemCh; "OLD LINE "; Z; " READS:"
      PRINT #ModemCh; Z; " "; $(ADR(MsgText) + (Z - 1) * 121)
      PRINT #ModemCh; "CHANGE TO:  <RETURN>=NO CHANGE"
      PRINT #ModemCh; Z; " ";
      GLine()
      IF LineText <> "" THEN LineStore(Z)
    ENDIF
  LOOP
ENDFUNC

FUNC LineList()
  FOR Q1 = 1 TO MsgLines
    PRINT #ModemCh; Q1; " "; $(ADR(MsgText) + (Q1 - 1) * 121)
  NEXT Q1
ENDFUNC

FUNC LineEditor()
  LOCAL C
  IF MsgLines = 0
    PRINT #ModemCh; "Enter Message, Two <RETURN>s when done."
    LineAdd()
  ENDIF
  DO
    IF Lost THEN RETURN 0
    PRINT #ModemCh; "(A)dd,(E)dit,(L)ist,(Q)uit,(S)ave ?";
    C = GetChr()
    PRINT #ModemCh; CHR$(C)
    IF C > 96 THEN C = C - 32
    IF C = 65
      LineAdd()
    ELIF C = 69
      LineEdit()
    ELIF C = 76
      LineList()
    ELIF C = 81
      PRINT #ModemCh; "MESSAGE ABORTED"
      RETURN 0
    ELIF C = 83 AND MsgLines > 0
      RETURN 1
    ENDIF
  LOOP
ENDFUNC
