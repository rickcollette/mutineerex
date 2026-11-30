' ExpressNet credentials and XMODEM-CRC transport.

' Claim REMMS's published native-transfer path before any ExpressNet binary
' exchange. BEGIN suppresses connected-carrier probing so credentials and
' XMODEM blocks remain byte-transparent in the concurrent R: buffer. Q4 is
' the XFR1 operation: 1 sends and 2 receives.
FUNC RemmsTransferBegin()
  IF DPEEK(RemmsApi + 93) = 0 THEN RETURN 0
  POKE RemmsSession + 163, 88 : POKE RemmsSession + 164, 70
  POKE RemmsSession + 165, 82 : POKE RemmsSession + 166, 49
  POKE RemmsSession + 167, 1
  POKE RemmsSession + 168, Q4
  POKE RemmsSession + 169, 2
  POKE RemmsSession + 172, 0 : POKE RemmsSession + 173, 0 : POKE RemmsSession + 174, 0
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93))
  IF PEEK(RemmsSession + 171) <> 3 OR PEEK(RemmsSession + 172) <> 0 THEN RETURN 0
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 36)
  RETURN PEEK(RemmsSession + 171) = 4
ENDFUNC

FUNC RemmsTransferEnd()
  IF DPEEK(RemmsApi + 93) = 0 THEN RETURN 0
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 39)
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 3)
  RETURN PEEK(RemmsSession + 171) = 0
ENDFUNC

FUNC FmailStatus()
  RETURN USR(@REMMS_CALL0, RemmsApi + 15)
ENDFUNC

FUNC GetRaw(Limit)
  Start = TIME
  DO
    IF FmailStatus()
      C = RemmsGet()
      RETURN C
    ENDIF
    IF TIME - Start > Limit THEN RETURN -1
    UpdateClock()
  LOOP
ENDFUNC

FUNC DrainInput(Echo)
  DO
    IF NOT FmailStatus() THEN EXIT
    C = RemmsGet()
    IF C < 0 THEN EXIT
    IF Echo THEN PUT C
  LOOP
ENDFUNC

FUNC FmailDisconnect()
  Q1 = RemmsTransferEnd()
  RETURN RemmsClose()
ENDFUNC

FUNC FmailOutboundReady()
  FileName$ = DataDrive$ : FileName$ =+ "X_" : FileName$ =+ STR$(PeerNode) : FileName$ =+ ".DAT"
  CLOSE #1 : OPEN #1, 4, 0, FileName$
  Code = ERR()
  IF Code <> 1 THEN CLOSE #1 : RETURN 0
  CLOSE #1
  RETURN 1
ENDFUNC

' Load one flat native overlay before dialing. The $8900-$9C1F window is
' reserved by FMNET's heap policy and remains below the EOS cartridge.
FUNC FmailLoadNativeXfer(Direction)
  IF Direction = 1 THEN FileName$ = "D1:xmsend.ovl" ELSE FileName$ = "D1:xmrecv.ovl"
  CLOSE #1 : OPEN #1, 4, 0, FileName$
  IF ERR() <> 1 THEN CLOSE #1 : RETURN 0
  Offset = 0 : Code = 1
  DO
    N = 255 : IF N > 4896 - Offset THEN N = 4896 - Offset
    IF N <= 0 THEN Code = 18 : EXIT
    BGET #1, $8900 + Offset, N
    Code = ERR() : Got = DPEEK($358) : Offset = Offset + Got
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #1
  IF Code <> 136 OR Offset < 16 THEN RETURN 0
  IF DPEEK($8900) <> $584D OR DPEEK($8902) <> $3150 THEN RETURN 0
  IF PEEK($8904) <> 1 OR PEEK($8905) <> 1 OR PEEK($8906) <> Direction THEN RETURN 0
  Q1 = DPEEK($890C)
  RETURN Q1 >= $8900 AND Q1 < $9C20
ENDFUNC

FUNC FmailRunNativeXfer(Operation)
  LOCAL Ok
  N = LEN(FileName$) : IF N < 1 OR N > 63 THEN RETURN 0
  POKE RemmsSession + 168, Operation
  POKE RemmsSession + 169, 2
  POKE RemmsSession + 170, 0
  POKE RemmsSession + 171, 1
  POKE RemmsSession + 172, 0 : POKE RemmsSession + 173, 0 : POKE RemmsSession + 174, 0
  POKE RemmsSession + 192, N
  FOR I = 1 TO N : POKE RemmsSession + 192 + I, PEEK(ADR(FileName$) + I) : NEXT I
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK($890C))
  Ok = PEEK(RemmsSession + 171) = 8 AND PEEK(RemmsSession + 172) = 0
  ' A serial backend's R: can still be released after the overlay's last
  ' disk CIO; rebuild it before the next modem exchange.
  IF PEEK(RemmsPublic + 24) = 4 THEN Q1 = RemmsResume()
  RETURN Ok
ENDFUNC

FUNC ValidatePeerCredential()
  Sum = 0 : FOR I = 0 TO 19 : Sum = Sum + Route(I) : NEXT I
  IF (Sum & 255) <> Route(20) OR Route(0) > 15 THEN RETURN 0
  Node = Route(16) + 256 * Route(17)
  User = Route(18) + 256 * Route(19)
  IF Node <> PeerNode OR User <> PeerLocalUser OR Route(0) <> LEN(Spec$) THEN RETURN 0
  FOR I = 1 TO Route(0)
    C = Route(I) : IF C >= 97 AND C <= 122 THEN C = C - 32
    Q1 = PEEK(ADR(Spec$) + I) : IF Q1 >= 97 AND Q1 <= 122 THEN Q1 = Q1 - 32
    IF C <> Q1 THEN RETURN 0
  NEXT I
  RETURN 1
ENDFUNC

' The node initiates TCP to its hub-reserved upload listener, then takes the
' native ExpressNet host role. The wire exchange remains the original $FD,
' CAN, credential, ACK/CC and XMODEM-CRC sequence; only TCP ownership changes.
FUNC FmailUploadPeer()
  Ready = FmailOutboundReady()
  IF NOT Ready THEN RETURN 1
  IF NOT FmailLoadNativeXfer(1) THEN RETURN 0
  Lost = 0 : LocalMode = 0
  Q1 = RemmsMode(1) : Q1 = RemmsRoute(1) : Q1 = RemmsOpen()
  IF Q1 THEN RETURN 0
  RemmsCommand(PeerUpload$)
  Start = TIME
  DO
    Q1 = FmailStatus()
    IF PEEK(RemmsSession + 87) = 1 THEN EXIT
  LOOP UNTIL TIME - Start > 60 * Fps
  IF PEEK(RemmsSession + 87) <> 1 THEN Q1 = RemmsClose() : RETURN 0
  Q1 = RemmsMode(1) : Q1 = RemmsRoute(1)
  Q4 = 1 : IF NOT RemmsTransferBegin() THEN Q1 = RemmsClose() : RETURN 0
  Node = 0 : Start = TIME
  DO
    C = GetRaw(3 * Fps)
    IF C = 253
      FOR Try = 1 TO 9
        Q1 = RemmsPut(24)
        ' Repeated $FD requests can already be in the modem pipeline when
        ' CAN reaches the hub. Discard them before credential byte zero.
        C = GetRaw(30 * Fps)
        WHILE C = 253 : C = GetRaw(30 * Fps) : WEND
        CredGood = C >= 0
        IF CredGood THEN Route(0) = C
        IF CredGood
          FOR I = 1 TO 20
            C = GetRaw(3 * Fps)
            IF C < 0 THEN CredGood = 0 : EXIT
            Route(I) = C
          NEXT I
        ELSE
          I = 0
        ENDIF
        Q2 = 0
        IF CredGood AND I > 20 THEN Q2 = ValidatePeerCredential()
        IF Q2 THEN Node = PeerNode : EXIT
      NEXT Try
    ENDIF
    IF Node THEN EXIT
  LOOP UNTIL TIME - Start > 75 * Fps
  IF NOT Node THEN Q1 = FmailDisconnect() : RETURN 0
  FOR I = 1 TO 4 : Q1 = RemmsPut(6) : NEXT I
  FileName$ = DataDrive$ : FileName$ =+ "X_" : FileName$ =+ STR$(PeerNode) : FileName$ =+ ".DAT"
  Good = FmailRunNativeXfer(1)
  Q1 = FmailDisconnect()
  IF Good THEN XIO 33, #1, 0, 0, FileName$
  RETURN Good
ENDFUNC

FUNC SendFmailCredential()
  MSET ADR(Route), 21, 0
  N = LEN(Spec$) : IF N > 15 THEN N = 15
  Route(0) = N
  IF N THEN MOVE ADR(Spec$) + 1, ADR(Route) + 1, N
  Route(16) = JobSetting(5) & 255 : Route(17) = JobSetting(5) / 256
  Route(18) = PeerRemoteUser & 255 : Route(19) = PeerRemoteUser / 256
  Sum = 0
  FOR I = 0 TO 19 : Sum = Sum + Route(I) : NEXT I
  Route(20) = Sum & 255
  FOR I = 0 TO 20 : Q1 = RemmsPut(Route(I)) : NEXT I
ENDFUNC

FUNC FmailCallPeer()
  IF NOT FmailLoadNativeXfer(2) THEN RETURN 0
  Lost = 0 : LocalMode = 0
  ' RHND850 can report CIO error 6 while the previous outbound TCP socket is
  ' still leaving concurrent mode. Give it one second, then retry a clean
  ' close/open up to three times instead of deferring the whole job cycle.
  PAUSE Fps
  Q1 = RemmsMode(1) : Q1 = RemmsRoute(1)
  FOR Try = 1 TO 3
    Q1 = RemmsOpen()
    IF NOT Q1 THEN EXIT
    Q2 = RemmsClose()
    PAUSE Fps
  NEXT Try
  IF Q1 THEN RETURN 0
  RemmsCommand(Prompt$)
  Start = TIME
  DO
    Q1 = FmailStatus()
    IF PEEK(RemmsSession + 87) = 1 THEN EXIT
  LOOP UNTIL TIME - Start > 60 * Fps
  IF PEEK(RemmsSession + 87) <> 1 THEN Q1 = RemmsClose() : RETURN 0
  Q1 = RemmsMode(1) : Q1 = RemmsRoute(1)
  Q4 = 2 : IF NOT RemmsTransferBegin() THEN Q1 = RemmsClose() : RETURN 0
  Start = TIME : NextSend = Start
  DO
    IF TIME - NextSend >= 15
      Q1 = RemmsPut(253)
      NextSend = TIME
    ENDIF
    IF FmailStatus()
      C = RemmsGet()
      IF C = 24 THEN SendFmailCredential()
      IF C = 6 OR C = 4 THEN EXIT
    ENDIF
  LOOP UNTIL TIME - Start > 75 * Fps
  IF C = 4 THEN Q1 = FmailDisconnect() : RETURN 1
  IF C <> 6 THEN Q1 = FmailDisconnect() : RETURN 0
  DrainInput(0)
  FileName$ = DataDrive$ : FileName$ =+ "INCOMING.DAT"
  ' ExpressNet traditionally sends two CRC requests. The native receiver
  ' supplies the second after it opens the destination file.
  Q1 = RemmsPut(67)
  Accepted = FmailRunNativeXfer(2)
  Q1 = FmailDisconnect()
  IF Accepted
    CLOSE #1 : OPEN #1, 9, 0, FileName$
    ' Two zero envelopes keep the first terminator away from physical EOF;
    ' SDFS can suppress a read whose requested bytes end exactly at EOF.
    IF ERR() = 1 THEN FOR I = 1 TO 8 : PUT #1, 0 : NEXT I
    Code = ERR() : CLOSE #1
    IF Code <> 1 THEN Accepted = 0
  ENDIF
  IF Accepted THEN RETURN 2
  RETURN 0
ENDFUNC



