' ====================================================================
' XFER - runs one native XMODEM/YMODEM overlay for FILES
' ====================================================================
' FILES fills the REMMS XFR1 request (direction +168, protocol +169, path
' +192) and runs this small module. The overlay is read into $8900-$9C1F,
' which only this image leaves free: its code, data and heap all end below
' $8900. The result goes to XFR1's reserved byte (+336) before FILES returns.

' Loads the selected native transfer image. REMMS releases a serial R:
' around the disk reads; the overlay reopens it before its first service.
FUNC LoadTransferOverlay(Direction, Protocol)
  LOCAL Offset, Code, Got
  IF Protocol = 4
    IF Direction = 1 THEN ScratchText = "D1:ymsend.ovl" ELSE ScratchText = "D1:ymrecv.ovl"
  ELSE
    IF Direction = 1 THEN ScratchText = "D1:xmsend.ovl" ELSE ScratchText = "D1:xmrecv.ovl"
  ENDIF
  CLOSE #FileCh : OPEN #FileCh, 4, 0, ScratchText
  IF ERR() <> 1 THEN CLOSE #FileCh : RETURN 0
  Offset = 0 : Code = 1
  DO
    N = 255 : IF N > 4896 - Offset THEN N = 4896 - Offset
    IF N <= 0 THEN Code = 18 : EXIT
    BGET #FileCh, $8900 + Offset, N
    Code = ERR() : Got = DPEEK($348 + 16 * FileCh) : Offset = Offset + Got
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #FileCh
  IF Code <> 136 OR Offset < 16 THEN RETURN 0
  IF DPEEK($8900) <> $584D OR DPEEK($8902) <> $3150 THEN RETURN 0
  IF PEEK($8904) <> 1 OR PEEK($8905) <> Protocol OR PEEK($8906) <> Direction THEN RETURN 0
  Q1 = DPEEK($890C)
  RETURN Q1 >= $8900 AND Q1 < $9C20
ENDFUNC

' Runs the request FILES left in XFR1 and returns 1 when it completed.
FUNC RunTransferRequest()
  LOCAL Direction, Protocol, Good
  IF LocalMode THEN RETURN 0
  Direction = PEEK(RemmsSession + 168)
  ' Request protocol 2 is XMODEM-CRC; the overlay header family ID is 1.
  Protocol = PEEK(RemmsSession + 169)
  IF Protocol <> 4 THEN Protocol = 1
  IF NOT LoadTransferOverlay(Direction, Protocol) THEN RETURN 0
  Q1 = RemmsRoute(1)
  Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK($890C))
  Good = PEEK(RemmsSession + 171) = 8 AND PEEK(RemmsSession + 172) = 0
  IF DPEEK(RemmsApi + 93)
    Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 39)
    Q1 = USR(@REMMS_NATIVE_CALL0, DPEEK(RemmsApi + 93) + 3)
  ENDIF
  Q1 = RemmsRoute(2)
  OpenModem()
  ' Discard protocol leftovers (a late ACK after a repeated "C", trailing
  ' EOT/CAN) so they are not read as the next command.
  PAUSE 30
  DrainInput(0)
  RETURN Good
ENDFUNC
