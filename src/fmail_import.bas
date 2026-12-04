' Import one received ExpressNet packet into native Mutineer-eX bases.

FUNC AppendImportedMessage(Base)
  ReadBaseMeta(Base)
  IF St <> 1 OR NOT ReadIndexFile() THEN RETURN 0
  NRec = BufLen / 40
  IF BufLen + 40 > BufSize THEN St = 18 : RETURN 0
  INC HMsg : IF HMsg > 9999 THEN HMsg = 1
  MessageNumberText = STR$(10000 + HMsg)[2]
  CLOSE #1 : OPEN #1, 12, 0, MessageDataFile
  St = ERR() : IF St <> 1 THEN CLOSE #1 : RETURN 0
  POINT #1, MSect, MByte : NOTE #1, Sect, Bt
  PRINT #1; MessageNumberText : PRINT #1; SubjectText : PRINT #1; MessageDate
  PRINT #1; MessageTime : PRINT #1; FromName : PRINT #1; ToName
  PRINT #1; MsgLines
  FOR I = 1 TO MsgLines : PRINT #1; $(ADR(MsgText) + (I - 1) * 121) : NEXT I
  Code = ERR() : NOTE #1, MSect, MByte : CLOSE #1
  IF Code <> 1 THEN St = Code : RETURN 0
  P = ADR(Buf) + NRec * 40
  MOVE ADR(MessageNumberText) + 1, P, 4 : MSET P + 4, 33, 32
  MOVE ADR(SubjectText) + 1, P + 4, LEN(SubjectText)
  I = (Sect & $7FFF) / 256 : IF Sect < 0 THEN I = I + 128
  POKE P + 37, I : POKE P + 38, Sect & 255 : POKE P + 39, Bt
  BufLen = BufLen + 40
  CLOSE #1 : OPEN #1, 8, 0, MessageIndexFile
  IF ERR() = 1 THEN BPUT #1, ADR(Buf), BufLen
  St = ERR() : CLOSE #1
  IF St <> 1 THEN RETURN 0
  Msgs = NRec + 1 : SaveBaseMeta()
  RETURN HMsg
ENDFUNC

FUNC SkipPacketBytes(N)
  FOR K = 1 TO N
    GET #3, Q1
    IF ERR() <> 1 THEN RETURN 0
  NEXT K
  RETURN 1
ENDFUNC

FUNC FmailImport()
  PromptText = LineText[1, 26]
  ' Keep the inbound packet on its own IOCB. AppendImportedMessage uses #1
  ' for the destination base's index/data files and closes it as it works.
  CLOSE #3 : OPEN #3, 4, 0, FileName
  Code = ERR()
  IF Code = 170 THEN CLOSE #3 : RETURN 1
  IF Code <> 1 THEN CLOSE #3 : RETURN 0
  Added = 0 : Dir = 0
  DO
    BGET #3, ADR(Pkt), 4
    Code = ERR() : Got = DPEEK($378)
    ' Native XMODEM keeps its final 128-byte block on disk. Accept the
    ' standard repeated padding byte at a record boundary; this also handles
    ' the legacy ExpressNet count byte when its value happens to be "M".
    IF Pkt(0) = Pkt(1) AND Pkt(0) = Pkt(2) AND Pkt(0) = Pkt(3) AND Pkt(0) < 128 THEN Code = 1 : EXIT
    IF Got <> 4 THEN Code = 18 : EXIT
    IF Pkt(0) <> 77 THEN Code = 18 : EXIT
    RecLen = Pkt(1) + 256 * Pkt(2)
    IF RecLen < 406 THEN Code = 18 : EXIT
    BGET #3, ADR(Pkt) + 4, 406
    IF DPEEK($378) <> 406 THEN Code = 18 : EXIT
    Remain = RecLen - 406 : Chunks = Pkt(99) : MsgLines = 0
    FOR I = 1 TO Chunks
      GET #3, N
      IF ERR() <> 1 THEN Code = ERR() : EXIT
      DEC Remain
      IF N > Remain THEN Code = 18 : EXIT
      IF MsgLines < 16
        INC MsgLines : Keep = N : IF Keep > 120 THEN Keep = 120
        POKE ADR(MsgText) + (MsgLines - 1) * 121, Keep
        IF Keep > 0 THEN BGET #3, ADR(MsgText) + (MsgLines - 1) * 121 + 1, Keep
        IF N > Keep THEN Q1 = SkipPacketBytes(N - Keep)
      ELSE
        Q1 = SkipPacketBytes(N)
      ENDIF
      Remain = Remain - N
    NEXT I
    IF Code <> 1 AND Code <> 136 THEN EXIT
    IF Remain > 0 THEN Q1 = SkipPacketBytes(Remain)
    Dir = Dir + RecLen + 4
    RemoteBase = Pkt(3) : Dest = -1
    IF RemoteBase >= 1 AND RemoteBase <= 26
      N = PEEK(ADR(PromptText) + RemoteBase)
      IF N >= 97 AND N <= 122 THEN N = N - 32
      IF N >= 65 AND N <= 90 THEN Dest = N - 65
    ENDIF
    IF Dest >= 0 AND JobSetting(6) AND NOT (BasePresent(Dest) & 2) THEN Dest = -1
    IF Dest >= 0 AND NOT NodeInPacket(JobSetting(5))
      ReadPacketString(4, 25) : SubjectText = ScratchText
      ReadPacketString(30, 20) : FromName = ScratchText
      ReadPacketString(51, 20) : ToName = ScratchText
      ReadPacketString(72, 10) : NativeTime()
      ReadPacketString(83, 13) : NativeDate()
      NewNo = AppendImportedMessage(Dest)
      IF NewNo
        SaveFmailRoute(Dest, NewNo) : INC Added
      ELSE
        Code = St : EXIT
      ENDIF
    ENDIF
    ' SDFS can disturb another open IOCB's effective position while the
    ' message/index files are updated. Restore the inbound packet cursor.
    POINT #3, Dir, 0
    IF ERR() <> 1 THEN Code = ERR() : EXIT
    Code = 1
  LOOP
  CLOSE #3
  IF Code = 136 THEN Code = 1
  IF Code = 1
    FileName = DataDrive$ : FileName =+ "INCOMING.DAT"
    XIO 33, #1, 0, 0, FileName
    PRINT "  IMPORTED "; Added; " MESSAGE(S)"
    RETURN 1
  ENDIF
  PRINT "  PACKET IMPORT ERROR "; Code
  RETURN 0
ENDFUNC
