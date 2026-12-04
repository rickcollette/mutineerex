' BBS Express! Pro ExpressNet packet codec. Record offsets include the
' four-byte M/length/base envelope; the copied Pro slot begins at offset 4.

FUNC FmailRecNum(R)
  N = 0
  FOR I = 0 TO 3 : N = N * 10 + PEEK(ADR(Buf) + (R - 1) * 40 + I) - 48 : NEXT I
  RETURN N
ENDFUNC

FUNC PutPacketString(Offset, MaxLen)
  N = LEN(ScratchText)
  IF N > MaxLen THEN N = MaxLen
  Pkt(Offset) = N
  IF N > 0 THEN MOVE ADR(ScratchText) + 1, ADR(Pkt) + Offset + 1, N
ENDFUNC

FUNC ReadPacketString(Offset, MaxLen)
  N = Pkt(Offset)
  IF N > MaxLen THEN N = MaxLen
  ScratchText = ""
  IF N > 0
    POKE ADR(ScratchText), N
    MOVE ADR(Pkt) + Offset + 1, ADR(ScratchText) + 1, N
  ENDIF
ENDFUNC

FUNC ExpressTime()
  H = VAL(MessageTime[1, 2])
  IF H = 0 THEN Q1 = 12 ELSE Q1 = H
  IF Q1 > 12 THEN Q1 = Q1 - 12
  ScratchText = " " : ScratchText =+ STR$(100 + Q1)[2]
  ScratchText =+ MessageTime[3, 6]
  IF H >= 12 THEN ScratchText =+ "p" ELSE ScratchText =+ "a"
ENDFUNC

FUNC ExpressDate()
  M = VAL(MessageDate[1, 2])
  ScratchText = "??? " : ScratchText =+ MessageDate[4, 2] : ScratchText =+ "-"
  IF M = 1 THEN ScratchText =+ "Jan"
  IF M = 2 THEN ScratchText =+ "Feb"
  IF M = 3 THEN ScratchText =+ "Mar"
  IF M = 4 THEN ScratchText =+ "Apr"
  IF M = 5 THEN ScratchText =+ "May"
  IF M = 6 THEN ScratchText =+ "Jun"
  IF M = 7 THEN ScratchText =+ "Jul"
  IF M = 8 THEN ScratchText =+ "Aug"
  IF M = 9 THEN ScratchText =+ "Sep"
  IF M = 10 THEN ScratchText =+ "Oct"
  IF M = 11 THEN ScratchText =+ "Nov"
  IF M = 12 THEN ScratchText =+ "Dec"
  ScratchText =+ "-" : ScratchText =+ MessageDate[9, 2]
ENDFUNC

FUNC NativeTime()
  H = VAL(ScratchText[2, 2])
  Q1 = PEEK(ADR(ScratchText) + 10)
  IF (Q1 = 80 OR Q1 = 112) AND H < 12 THEN H = H + 12
  IF (Q1 = 65 OR Q1 = 97) AND H = 12 THEN H = 0
  MessageTime = STR$(100 + H)[2] : MessageTime =+ ScratchText[4, 6]
ENDFUNC

FUNC MonthNumber()
  LOCAL K, C
  TempText = ""
  FOR K = 8 TO 10
    C = PEEK(ADR(ScratchText) + K)
    IF C >= 97 AND C <= 122 THEN C = C - 32
    TempText =+ CHR$(C)
  NEXT K
  IF TempText = "JAN" THEN RETURN 1
  IF TempText = "FEB" THEN RETURN 2
  IF TempText = "MAR" THEN RETURN 3
  IF TempText = "APR" THEN RETURN 4
  IF TempText = "MAY" THEN RETURN 5
  IF TempText = "JUN" THEN RETURN 6
  IF TempText = "JUL" THEN RETURN 7
  IF TempText = "AUG" THEN RETURN 8
  IF TempText = "SEP" THEN RETURN 9
  IF TempText = "OCT" THEN RETURN 10
  IF TempText = "NOV" THEN RETURN 11
  RETURN 12
ENDFUNC

FUNC NativeDate()
  M = MonthNumber()
  MessageDate = STR$(100 + M)[2] : MessageDate =+ "/"
  MessageDate =+ ScratchText[5, 2] : MessageDate =+ "/20" : MessageDate =+ ScratchText[12, 2]
ENDFUNC

FUNC FindFmailRoute(Base, Number)
  Q2 = 0
  CLOSE #6 : OPEN #6, 4, 0, "D1:FMAIL.RTE"
  IF ERR() <> 1 THEN CLOSE #6 : RETURN 0
  DO
    BGET #6, ADR(Route), 313
    Code = ERR() : Got = DPEEK($3A8)
    IF Got = 0 THEN EXIT
    IF Got <> 313 THEN EXIT
    IF Route(0) = Base AND Route(1) + 256 * Route(2) = Number
      Q2 = 1
      EXIT
    ENDIF
  LOOP
  CLOSE #6
  RETURN Q2
ENDFUNC

FUNC NodeInPacket(Node)
  IF Pkt(100) + 256 * Pkt(101) = Node THEN RETURN 1
  FOR I = 0 TO 127
    N = Pkt(154 + I * 2) + 256 * Pkt(155 + I * 2)
    IF N = 0 THEN RETURN 0
    IF N = Node THEN RETURN 1
  NEXT I
  RETURN 0
ENDFUNC

FUNC SetPacketRoute(Base, Number)
  IF FindFmailRoute(Base, Number)
    MOVE ADR(Route) + 3, ADR(Pkt) + 100, 310
    RETURN
  ENDIF
  Pkt(100) = JobSetting(5) & 255 : Pkt(101) = JobSetting(5) / 256
  LoadFmailHeader()
  ScratchText = NameText : PutPacketString(102, 25)
  ScratchText = AddressText : PutPacketString(128, 25)
  Pkt(154) = JobSetting(5) & 255 : Pkt(155) = JobSetting(5) / 256
  Pkt(156) = $1F : Pkt(157) = 1
ENDFUNC

FUNC SaveFmailRoute(Base, Number)
  Route(0) = Base
  Route(1) = Number & 255 : Route(2) = Number / 256
  FOR I = 0 TO 127
    N = Pkt(154 + I * 2) + 256 * Pkt(155 + I * 2)
    IF N = 0
      Pkt(154 + I * 2) = JobSetting(5) & 255
      Pkt(155 + I * 2) = JobSetting(5) / 256
      EXIT
    ENDIF
  NEXT I
  MOVE ADR(Pkt) + 100, ADR(Route) + 3, 310
  CLOSE #6 : OPEN #6, 9, 0, "D1:FMAIL.RTE"
  IF ERR() <> 1 THEN CLOSE #6 : OPEN #6, 8, 0, "D1:FMAIL.RTE"
  IF ERR() = 1 THEN BPUT #6, ADR(Route), 313
  CLOSE #6
ENDFUNC

FUNC LoadFmailMessage(R)
  LOCAL K, N, Dest
  Sect = PEEK(ADR(Buf) + (R - 1) * 40 + 37) * 256 + PEEK(ADR(Buf) + (R - 1) * 40 + 38)
  Bt = PEEK(ADR(Buf) + (R - 1) * 40 + 39)
  POINT #2, Sect, Bt
  INPUT #2, MessageNumberText : INPUT #2, SubjectText : INPUT #2, MessageDate
  INPUT #2, MessageTime : INPUT #2, FromName : INPUT #2, ToName
  INPUT #2, MsgLines
  St = ERR()
  IF St <> 1 THEN RETURN 0
  IF MsgLines > 16 THEN MsgLines = 16
  FOR I = 1 TO MsgLines
    INPUT #2, ScratchText
    N = LEN(ScratchText) : IF N > 120 THEN N = 120
    Dest = ADR(MsgText) + (I - 1) * 121
    POKE Dest, N
    FOR K = 1 TO N : POKE Dest + K, PEEK(ADR(ScratchText) + K) : NEXT K
  NEXT I
  RETURN ERR() = 1
ENDFUNC

FUNC AppendExpressRecord(Base, Number)
  MSET ADR(Pkt), 410, 0
  Pkt(0) = 77 : Pkt(3) = Base + 1
  ScratchText = SubjectText : PutPacketString(4, 25)
  ScratchText = FromName : PutPacketString(30, 20)
  ScratchText = ToName : PutPacketString(51, 20)
  ExpressTime() : PutPacketString(72, 10)
  ExpressDate() : PutPacketString(83, 13)
  Pkt(97) = 40 : Pkt(98) = 0
  FOR I = 1 TO MsgLines
    N = PEEK(ADR(MsgText) + (I - 1) * 121)
    IF N = 0
      INC Chunks : INC Body
    ELSE
      Pos = 0
      WHILE Pos < N
        Part = N - Pos : IF Part > 75 THEN Part = 75
        INC Chunks : Body = Body + Part + 1 : Pos = Pos + Part
      WEND
    ENDIF
  NEXT I
  Pkt(99) = Chunks
  SetPacketRoute(Base, Number)
  RecLen = 406 + Body
  Pkt(1) = RecLen & 255 : Pkt(2) = RecLen / 256
  BPUT #7, ADR(Pkt), 410
  IF ERR() <> 1 THEN RETURN 0
  FOR I = 1 TO MsgLines
    N = PEEK(ADR(MsgText) + (I - 1) * 121)
    IF N = 0
      PUT #7, 0
    ELSE
      Pos = 0
      WHILE Pos < N
        Part = N - Pos : IF Part > 75 THEN Part = 75
        PUT #7, Part
        BPUT #7, ADR(MsgText) + (I - 1) * 121 + 1 + Pos, Part
        Pos = Pos + Part
      WEND
    ENDIF
  NEXT I
  RETURN ERR() = 1
ENDFUNC

FUNC ReadIndexFile()
  CLOSE #1 : OPEN #1, 4, 0, MessageIndexFile
  St = ERR() : BufLen = 0
  IF St <> 1 THEN CLOSE #1 : RETURN 0
  DO
    N = BufSize - BufLen : IF N > 255 THEN N = 255
    IF N <= 0 THEN St = 18 : EXIT
    BGET #1, ADR(Buf) + BufLen, N
    Code = ERR() : Got = DPEEK($358) : BufLen = BufLen + Got
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #1
  IF St <> 18 AND Code = 136 THEN St = 1
  RETURN St = 1 AND BufLen MOD 40 = 0
ENDFUNC

FUNC PrepareFmailPeer(Peer)
  Slot = PointerSlot(PeerNode)
  IF Slot < 0 THEN RETURN 0
  FileName = DataDrive$ : FileName =+ "X_" : FileName =+ STR$(PeerNode) : FileName =+ ".DAT"
  CLOSE #7 : OPEN #7, 9, 0, FileName
  IF ERR() <> 1 THEN CLOSE #7 : OPEN #7, 8, 0, FileName
  IF ERR() <> 1 THEN CLOSE #7 : RETURN 0
  FOR Base = 0 TO 25
    Q1 = FMask(Base) = 89 OR FMask(Base) = 49
    IF JobSetting(6) THEN Q1 = BasePresent(Base) & 2
    IF Q1
      IF BasePresent(Base) & 1
        ReadBaseMeta(Base)
        IF St = 1 AND ReadIndexFile()
          NRec = BufLen / 40
          CLOSE #2 : OPEN #2, 4, 0, MessageDataFile
          IF ERR() = 1
            High = FPtr(Slot * 26 + Base)
            FOR R = 1 TO NRec
              N = FmailRecNum(R)
              IF N > High THEN High = N
              IF N > FPtr(Slot * 26 + Base)
                IF FindFmailRoute(Base, N)
                  MOVE ADR(Route) + 3, ADR(Pkt) + 100, 310
                  Q1 = NodeInPacket(PeerNode)
                ELSE
                  Q1 = 0
                ENDIF
                IF NOT Q1
                  IF LoadFmailMessage(R)
                    IF AppendExpressRecord(Base, N) THEN INC Sent ELSE CLOSE #2 : CLOSE #7 : RETURN 0
                  ENDIF
                ENDIF
              ENDIF
            NEXT R
            CLOSE #2
            FPtr(Slot * 26 + Base) = High
          ENDIF
        ENDIF
      ENDIF
    ENDIF
  NEXT Base
  CLOSE #7
  PRINT "  NODE "; PeerNode; ": "; Sent; " MESSAGE(S) QUEUED"
  RETURN 1
ENDFUNC

FUNC FmailPrepareAll()
  PRINT "BUILD EXPRESSNET PACKETS"
  Good = 1
  FOR P = 1 TO FmailPeers
    IF NOT LoadFmailPeer(P) OR NOT PrepareFmailPeer(P) THEN Good = 0
  NEXT P
  RETURN Good
ENDFUNC
