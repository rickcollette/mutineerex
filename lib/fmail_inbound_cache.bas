' Cache the inbound ExpressNet authentication table while WFC owns disk SIO.
' The live FMNET module cannot read FMAIL.CFG after an Atari 850 has accepted
' a call: closing and reopening Altirra's emulated 850 loses the accepted data
' stream even though CIO reports success.  Bytes 163..328 are the inactive
' REMMS transfer workspace while WFC is waiting for a call.
'
' Layout: "FMIC", version, count, then eight 20-byte records containing
' node WORD, local-user WORD, password length, and 15 uppercase password bytes.

FUNC CacheFmailInbound()
  LOCAL Count, Entry, K, Base, CacheNode, CacheLocal
  FOR K = 0 TO 165 : POKE RemmsSession + 163 + K, 0 : NEXT K
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, "D1:FMAIL.CFG"
  IF ERR() <> 1 THEN CLOSE #FileCh : RETURN 0
  INPUT #FileCh, S$
  IF S$ <> "MUTINREX FMAIL 1" THEN CLOSE #FileCh : RETURN 0
  INPUT #FileCh, S$ : INPUT #FileCh, S$ : INPUT #FileCh, Count
  IF ERR() <> 1 OR Count < 0 OR Count > 8 THEN CLOSE #FileCh : RETURN 0
  FOR Entry = 0 TO Count - 1
    INPUT #FileCh, CacheNode
    INPUT #FileCh, Q1
    INPUT #FileCh, CacheLocal
    INPUT #FileCh, Spec$
    INPUT #FileCh, S$ : INPUT #FileCh, S$ : INPUT #FileCh, S$
    IF ERR() <> 1 OR CacheNode < 1 OR LEN(Spec$) > 15
      CLOSE #FileCh
      RETURN 0
    ENDIF
    FOR K = 1 TO LEN(Spec$)
      Q1 = PEEK(ADR(Spec$) + K)
      IF Q1 >= 97 AND Q1 <= 122 THEN POKE ADR(Spec$) + K, Q1 - 32
    NEXT K
    Base = RemmsSession + 169 + Entry * 20
    DPOKE Base, CacheNode
    DPOKE Base + 2, CacheLocal
    POKE Base + 4, LEN(Spec$)
    FOR K = 1 TO LEN(Spec$) : POKE Base + 4 + K, PEEK(ADR(Spec$) + K) : NEXT K
  NEXT Entry
  CLOSE #FileCh
  POKE RemmsSession + 163, 70 : POKE RemmsSession + 164, 77
  POKE RemmsSession + 165, 73 : POKE RemmsSession + 166, 67
  POKE RemmsSession + 167, 1 : POKE RemmsSession + 168, Count
  RETURN 1
ENDFUNC

