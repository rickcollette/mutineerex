' FMAIL.CFG header: tag, board name, location, peer count. Each peer then
' has eight lines: node, remote user number, local user number, password,
' download dial command, upload dial command, 26-character export mask, and
' 26-character import map.

FUNC LoadFmailHeader()
  CLOSE #6
  OPEN #6, 4, 0, "D1:FMAIL.CFG"
  St = ERR()
  IF St <> 1 THEN CLOSE #6 : RETURN 0
  INPUT #6, ScratchText
  IF ScratchText <> "MUTINREX FMAIL 2" THEN CLOSE #6 : RETURN 0
  INPUT #6, NameText
  INPUT #6, AddressText
  INPUT #6, FmailPeers
  St = ERR()
  CLOSE #6
  IF FmailPeers < 0 OR FmailPeers > 8 THEN RETURN 0
  IF LEN(NameText) > 25 THEN NameText = NameText[1, 25]
  IF LEN(AddressText) > 25 THEN AddressText = AddressText[1, 25]
  RETURN St = 1
ENDFUNC

FUNC LoadFmailPeer(N)
  IF N < 1 OR N > FmailPeers THEN RETURN 0
  CLOSE #6
  OPEN #6, 4, 0, "D1:FMAIL.CFG"
  St = ERR()
  IF St <> 1 THEN CLOSE #6 : RETURN 0
  INPUT #6, ScratchText : INPUT #6, ScratchText : INPUT #6, ScratchText : INPUT #6, Q1
  FOR I = 1 TO N
    INPUT #6, PeerNode
    INPUT #6, PeerRemoteUser
    INPUT #6, PeerLocalUser
    INPUT #6, SpecText
    INPUT #6, PromptText
    INPUT #6, PeerUpload
    INPUT #6, ScratchText
    INPUT #6, LineText
  NEXT I
  St = ERR()
  CLOSE #6
  IF St <> 1 THEN RETURN 0
  IF LEN(ScratchText) < 26 OR LEN(LineText) < 26 OR LEN(SpecText) > 15 THEN RETURN 0
  FOR I = 0 TO 25 : FMask(I) = PEEK(ADR(ScratchText) + I + 1) : NEXT I
  RETURN PeerNode > 0
ENDFUNC

FUNC LoadFmailPointers()
  FOR P = 0 TO 7
    FNode(P) = 0
    FOR B = 0 TO 25 : FPtr(P * 26 + B) = 0 : NEXT B
  NEXT P
  CLOSE #6 : OPEN #6, 4, 0, "D1:FMAIL.PTR"
  IF ERR() <> 1 THEN CLOSE #6 : RETURN
  INPUT #6, ScratchText
  IF ScratchText <> "MUTINREX FMAILPTR 1" THEN CLOSE #6 : RETURN
  FOR P = 0 TO 7
    INPUT #6, FNode(P)
    IF ERR() <> 1 THEN EXIT
    FOR B = 0 TO 25 : INPUT #6, FPtr(P * 26 + B) : NEXT B
  NEXT P
  CLOSE #6
ENDFUNC

FUNC SaveFmailPointers()
  CLOSE #6 : OPEN #6, 8, 0, "D1:FMAIL.PTR"
  St = ERR()
  IF St <> 1 THEN CLOSE #6 : RETURN 0
  PRINT #6; "MUTINREX FMAILPTR 1"
  FOR P = 0 TO 7
    PRINT #6; FNode(P)
    FOR B = 0 TO 25 : PRINT #6; FPtr(P * 26 + B) : NEXT B
  NEXT P
  St = ERR()
  CLOSE #6
  RETURN St = 1
ENDFUNC

FUNC PointerSlot(N)
  ' Do not reuse global P here: FmailPrepareAll uses P as its peer-loop
  ' cursor, and resetting it in this helper repeats peer 1 forever.
  Q2 = N
  FOR N = 0 TO 7
    IF FNode(N) = Q2 THEN RETURN N
  NEXT N
  FOR N = 0 TO 7
    IF FNode(N) = 0 THEN FNode(N) = Q2 : RETURN N
  NEXT N
  RETURN -1
ENDFUNC
