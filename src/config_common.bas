' ====================================================================
' Shared CONFIG helpers
' ====================================================================

FUNC SameText(CONST Left AS STRING, CONST Right AS STRING)
  LOCAL I, A, B
  IF LEN(Left) <> LEN(Right) THEN RETURN 0
  FOR I = 1 TO LEN(Left)
    A = PEEK(ADR(Left) + I)
    B = PEEK(ADR(Right) + I)
    IF A >= 97 AND A <= 122 THEN A = A - 32
    IF B >= 97 AND B <= 122 THEN B = B - 32
    IF A <> B THEN RETURN 0
  NEXT I
  RETURN 1
ENDFUNC

FUNC UpperString(BYREF Value AS STRING)
  LOCAL I, C
  FOR I = 1 TO LEN(Value)
    C = PEEK(ADR(Value) + I)
    IF C >= 97 AND C <= 122 THEN POKE ADR(Value) + I, C - 32
  NEXT I
ENDFUNC

FUNC AskYes()
  LOCAL C
  DO
    GET C
    IF C > 96 THEN C = C - 32
  LOOP UNTIL C = 89 OR C = 78
  PRINT CHR$(C)
  RETURN C = 89
ENDFUNC

FUNC AskNumber(Old, Low, High)
  LOCAL N
  DO
    PRINT "FROM "; Low; " TO "; High; " (RETURN="; Old; ") >";
    INPUT ; In$
    IF In$ = "" THEN RETURN Old
    N = VAL(In$)
    IF ERR() = 1 AND N >= Low AND N <= High THEN RETURN N
    PRINT "NOT VALID"
  LOOP
ENDFUNC

FUNC AskDrive()
  LOCAL Last
  DO
    PRINT "DRIVE, LIKE D1: OR D2: >";
    INPUT ; In$
    UpperString(In$)
    IF In$ = "" THEN RETURN
    Last = PEEK(ADR(In$) + LEN(In$))
    IF In$[1, 1] = "D" AND LEN(In$) <= 30 AND (Last = 58 OR Last = 62 OR Last = 92) THEN RETURN
    PRINT "MUST START D AND END : OR > OR \"
  LOOP
ENDFUNC

FUNC PauseForKey()
  PRINT
  PRINT "PRESS RETURN";
  INPUT ; In$
ENDFUNC

FUNC FileExists()
  CLOSE #1
  OPEN #1, 4, 0, F$
  Status = ERR()
  CLOSE #1
  RETURN Status = 1
ENDFUNC

FUNC ShowError()
  PRINT
  PRINT "ERROR "; Status; " WITH"
  PRINT F$
  PauseForKey()
ENDFUNC
