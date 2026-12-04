' Fixed-width version-2 USERS.DAT activity updates shared by caller modules.

FUNC UserStatHandleMatches(CONST Handle AS STRING)
  LOCAL N, A, B
  IF LEN(ScratchText) <> LEN(Handle) THEN RETURN 0
  FOR N = 1 TO LEN(ScratchText)
    A = PEEK(ADR(ScratchText) + N) : B = PEEK(ADR(Handle) + N)
    IF A >= 97 AND A <= 122 THEN A = A - 32
    IF B >= 97 AND B <= 122 THEN B = B - 32
    IF A <> B THEN RETURN 0
  NEXT N
  RETURN 1
ENDFUNC

FUNC FormatUserCount(Value)
  LOCAL N
  ScratchText = "0000000000"
  TempText = STR$(Value)
  N = LEN(TempText)
  IF N > 10 THEN N = 10
  MOVE ADR(TempText) + LEN(TempText) - N + 1, ADR(ScratchText) + 11 - N, N
  TempText = ScratchText
ENDFUNC

' Which: 0 uploads, 1 downloads, 2 messages sent, 3 messages received.
FUNC UpdateUserStatistic(CONST Handle AS STRING, Which)
  LOCAL Code, Match, N, Value, Sect, Bt
  IF LEN(Handle) = 0 OR Which < 0 OR Which > 3 THEN RETURN 0
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, UserFile
  Code = ERR()
  IF Code = 1
    INPUT #FileCh, ScratchText
    IF ScratchText <> "MUTINREX USERS 2" THEN Code = 168
  ENDIF
  IF Code = 1
    DO
      INPUT #FileCh, ScratchText                    ' full name
      IF ERR() <> 1 OR ScratchText = "*" THEN EXIT
      INPUT #FileCh, ScratchText                    ' handle
      Match = UserStatHandleMatches(Handle)
      FOR N = 1 TO 5 : INPUT #FileCh, TempText : NEXT N
      FOR N = 0 TO 3
        NOTE #FileCh, Sect, Bt
        INPUT #FileCh, TempText
        IF Match AND N = Which
          Value = VAL(TempText) + 1
          FormatUserCount(Value)
          POINT #FileCh, Sect, Bt
          PRINT #FileCh; TempText
          Code = ERR()
          EXIT
        ENDIF
      NEXT N
      IF Match THEN EXIT
    LOOP
  ENDIF
  CLOSE #FileCh
  OpenModem()
  RETURN Code = 1 AND Match
ENDFUNC
