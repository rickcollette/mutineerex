' Fixed-width version-2 USERS.DAT activity updates shared by caller modules.

FUNC UserStatHandleMatches(CONST Handle AS STRING)
  LOCAL N, A, B
  IF LEN(S$) <> LEN(Handle) THEN RETURN 0
  FOR N = 1 TO LEN(S$)
    A = PEEK(ADR(S$) + N) : B = PEEK(ADR(Handle) + N)
    IF A >= 97 AND A <= 122 THEN A = A - 32
    IF B >= 97 AND B <= 122 THEN B = B - 32
    IF A <> B THEN RETURN 0
  NEXT N
  RETURN 1
ENDFUNC

FUNC FormatUserCount(Value)
  LOCAL N
  S$ = "0000000000"
  T$ = STR$(Value)
  N = LEN(T$)
  IF N > 10 THEN N = 10
  MOVE ADR(T$) + LEN(T$) - N + 1, ADR(S$) + 11 - N, N
  T$ = S$
ENDFUNC

' Which: 0 uploads, 1 downloads, 2 messages sent, 3 messages received.
FUNC UpdateUserStatistic(CONST Handle AS STRING, Which)
  LOCAL Code, Match, N, Value, Sect, Bt
  IF LEN(Handle) = 0 OR Which < 0 OR Which > 3 THEN RETURN 0
  CloseModem()
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, UserFile$
  Code = ERR()
  IF Code = 1
    INPUT #FileCh, S$
    IF S$ <> "MUTINREX USERS 2" THEN Code = 168
  ENDIF
  IF Code = 1
    DO
      INPUT #FileCh, S$                    ' full name
      IF ERR() <> 1 OR S$ = "*" THEN EXIT
      INPUT #FileCh, S$                    ' handle
      Match = UserStatHandleMatches(Handle)
      FOR N = 1 TO 5 : INPUT #FileCh, T$ : NEXT N
      FOR N = 0 TO 3
        NOTE #FileCh, Sect, Bt
        INPUT #FileCh, T$
        IF Match AND N = Which
          Value = VAL(T$) + 1
          FormatUserCount(Value)
          POINT #FileCh, Sect, Bt
          PRINT #FileCh; T$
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
