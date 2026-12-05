' ====================================================================
' Standalone ExpressNet / FMail configuration editor.
' Kept outside CONFIG.COM because CONFIG runs under the mapped SDX cart.
' ====================================================================

DIM In$, S$, T$, F$, Name$, Addr$, Pass$, Dial$, Upload$, Import$
DIM OldPass$, OldDial$, OldUpload$, OldExport$, OldImport$
DIM St, Status, I, P, N, Mode, Target, OldCount, FmailPeers
DIM PeerNode, PeerRemoteUser, PeerLocalUser
' jobs_settings.bas reads its header line into ScratchText.
DIM ScratchText AS STRING(40)
DIM Work(254) BYTE, BasePresent(25) BYTE, BaseFmail(25) BYTE

INCLUDE "settings.bas"
INCLUDE "jobs_settings.bas"

FUNC UpperFmString(BYREF Value AS STRING)
  LOCAL K, C
  FOR K = 1 TO LEN(Value)
    C = PEEK(ADR(Value) + K)
    IF C >= 97 AND C <= 122 THEN POKE ADR(Value) + K, C - 32
  NEXT K
ENDFUNC

InitSettings()
Status = LoadSettings()
LoadFmailAdmin()
GRAPHICS 0
POKE 82, 1

DO
  CLS
  PRINT "       FMAIL NETWORK"
  PRINT "       -------------"
  PRINT " 1 BOARD NAME  "; Name$
  PRINT " 2 LOCATION    "; Addr$
  PRINT " 3 LOCAL NODE  "; JobSetting(5)
  PRINT " B MESSAGE BASES"
  PRINT " L LIST PEERS"
  PRINT " A ADD PEER"
  PRINT " E EDIT PEER"
  PRINT " R REMOVE PEER"
  PRINT " X BACK"
  PRINT
  INPUT "CHOICE >"; In$
  UpperFmString(In$)
  IF In$ = "1"
    PRINT "BOARD NAME (25, RETURN=KEEP) >";
    INPUT ; In$
    IF In$ <> "" THEN Name$ = In$[1, 25] : Status = RewriteFmail(0, 0)
  ELIF In$ = "2"
    PRINT "LOCATION/HOST (25, RETURN=KEEP) >";
    INPUT ; In$
    IF In$ <> "" THEN Addr$ = In$[1, 25] : Status = RewriteFmail(0, 0)
  ELIF In$ = "3"
    LoadJobSettings()
    JobSetting(5) = AskFmNumber(JobSetting(5), 1, 65535)
    Status = SaveJobSettings()
  ELIF In$ = "B"
    FmailBaseManager()
  ELIF In$ = "L"
    ListFmailPeers()
  ELIF In$ = "A"
    AddFmailPeer()
  ELIF In$ = "E"
    EditFmailPeer()
  ELIF In$ = "R"
    RemoveFmailPeer()
  ELIF In$ = "X"
    POKE 82, 2
    RUN "D1:config.com"
  ENDIF
LOOP

FUNC AskFmNumber(Old, Low, High)
  LOCAL V
  PRINT "CURRENT "; Old; ", RANGE "; Low; "-"; High; " >";
  INPUT ; In$
  IF In$ = "" THEN RETURN Old
  V = VAL(In$)
  IF V < Low OR V > High THEN RETURN Old
  RETURN V
ENDFUNC

FUNC LoadFmailAdmin()
  Name$ = "MUTINEER-EX" : Addr$ = "UNKNOWN" : FmailPeers = 0
  CLOSE #1 : OPEN #1, 4, 0, "D1:FMAIL.CFG"
  St = ERR()
  IF St <> 1 THEN CLOSE #1 : LoadJobSettings() : RETURN 0
  INPUT #1, S$
  IF S$ <> "MUTINREX FMAIL 2" THEN CLOSE #1 : LoadJobSettings() : RETURN 0
  INPUT #1, Name$ : INPUT #1, Addr$ : INPUT #1, FmailPeers
  St = ERR() : CLOSE #1
  IF St <> 1 OR FmailPeers < 0 OR FmailPeers > 8
    Name$ = "MUTINEER-EX" : Addr$ = "UNKNOWN" : FmailPeers = 0
    St = 18
  ENDIF
  LoadJobSettings()
  RETURN St = 1
ENDFUNC

FUNC CopyAdminFile()
  LOCAL Code, Got
  CLOSE #5 : CLOSE #6
  OPEN #5, 4, 0, F$
  Code = ERR()
  IF Code <> 1 THEN CLOSE #5 : RETURN 0
  OPEN #6, 8, 0, S$
  Code = ERR()
  IF Code <> 1 THEN CLOSE #5 : CLOSE #6 : RETURN 0
  DO
    BGET #5, ADR(Work), 255
    Code = ERR() : Got = DPEEK($398)
    IF Got > 0 THEN BPUT #6, ADR(Work), Got
    IF ERR() <> 1 THEN Code = ERR() : EXIT
    IF Code <> 1 OR Got = 0 THEN EXIT
  LOOP
  CLOSE #5 : CLOSE #6
  IF Code = 136 THEN Code = 1
  RETURN Code = 1
ENDFUNC

FUNC InstallFmailNew()
  XIO 33, #5, 0, 0, "D1:FMAIL.BAK"
  F$ = "D1:FMAIL.CFG" : S$ = "D1:FMAIL.BAK"
  N = CopyAdminFile()
  F$ = "D1:FMAIL.NEW" : S$ = "D1:FMAIL.CFG"
  IF NOT CopyAdminFile() THEN RETURN 0
  XIO 33, #5, 0, 0, "D1:FMAIL.NEW"
  RETURN 1
ENDFUNC

FUNC PrintEditedPeer(Channel)
  PRINT #Channel; PeerNode
  PRINT #Channel; PeerRemoteUser
  PRINT #Channel; PeerLocalUser
  PRINT #Channel; Pass$
  PRINT #Channel; Dial$
  PRINT #Channel; Upload$
  PRINT #Channel; "YYYYYYYYYYYYYYYYYYYYYYYYYY"
  PRINT #Channel; Import$
ENDFUNC

' Mode 0 header, 1 add, 2 edit, 3 remove.
FUNC RewriteFmail(NewMode, NewTarget)
  LOCAL NewCount, A, B, C
  Mode = NewMode : Target = NewTarget : OldCount = FmailPeers
  NewCount = OldCount
  IF Mode = 1 THEN NewCount = OldCount + 1
  IF Mode = 3 THEN NewCount = OldCount - 1
  CLOSE #1 : OPEN #1, 4, 0, "D1:FMAIL.CFG"
  St = ERR()
  IF St = 1
    INPUT #1, S$ : INPUT #1, S$ : INPUT #1, S$ : INPUT #1, N
  ELIF OldCount > 0
    CLOSE #1 : RETURN 0
  ENDIF
  CLOSE #2 : OPEN #2, 8, 0, "D1:FMAIL.NEW"
  IF ERR() <> 1 THEN CLOSE #1 : CLOSE #2 : RETURN 0
  PRINT #2; "MUTINREX FMAIL 2" : PRINT #2; Name$ : PRINT #2; Addr$ : PRINT #2; NewCount
  FOR P = 1 TO OldCount
    INPUT #1, A : INPUT #1, B : INPUT #1, C
    INPUT #1, OldPass$ : INPUT #1, OldDial$ : INPUT #1, OldUpload$ : INPUT #1, OldExport$ : INPUT #1, OldImport$
    St = ERR()
    IF St <> 1 THEN EXIT
    IF Mode = 2 AND P = Target
      PrintEditedPeer(2)
    ELIF NOT (Mode = 3 AND P = Target)
      PRINT #2; A : PRINT #2; B : PRINT #2; C
      PRINT #2; OldPass$ : PRINT #2; OldDial$ : PRINT #2; OldUpload$ : PRINT #2; OldExport$ : PRINT #2; OldImport$
    ENDIF
  NEXT P
  IF Mode = 1 THEN PrintEditedPeer(2)
  IF OldCount = 0 THEN St = 1
  CLOSE #1 : CLOSE #2
  IF St <> 1 THEN RETURN 0
  IF NOT InstallFmailNew() THEN RETURN 0
  FmailPeers = NewCount
  PRINT "FMAIL CONFIGURATION SAVED"
  PAUSE 60
  RETURN 1
ENDFUNC

FUNC LoadAdminPeer(Wanted)
  CLOSE #1 : OPEN #1, 4, 0, "D1:FMAIL.CFG"
  IF ERR() <> 1 THEN CLOSE #1 : RETURN 0
  INPUT #1, S$ : INPUT #1, S$ : INPUT #1, S$ : INPUT #1, N
  FOR P = 1 TO Wanted
    INPUT #1, PeerNode : INPUT #1, PeerRemoteUser : INPUT #1, PeerLocalUser
    INPUT #1, Pass$ : INPUT #1, Dial$ : INPUT #1, Upload$ : INPUT #1, S$ : INPUT #1, Import$
  NEXT P
  St = ERR() : CLOSE #1
  RETURN St = 1
ENDFUNC

FUNC ValidImportMap()
  LOCAL C
  IF LEN(Import$) <> 26 THEN RETURN 0
  UpperFmString(Import$)
  FOR I = 1 TO 26
    C = PEEK(ADR(Import$) + I)
    IF C <> 45 AND (C < 65 OR C > 90) THEN RETURN 0
  NEXT I
  RETURN 1
ENDFUNC

FUNC AskPeerFields(IsNew)
  IF IsNew
    PeerNode = 1 : PeerRemoteUser = 0 : PeerLocalUser = 0
    Pass$ = "" : Dial$ = "ATDT" : Upload$ = "ATDT" : Import$ = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
  ENDIF
  PRINT "PEER NODE"
  PeerNode = AskFmNumber(PeerNode, 1, 65535)
  PRINT "USER NUMBER ASSIGNED BY PEER"
  PeerRemoteUser = AskFmNumber(PeerRemoteUser, 0, 65535)
  PRINT "LOCAL USER NUMBER FOR PEER"
  PeerLocalUser = AskFmNumber(PeerLocalUser, 0, 65535)
  PRINT "PASSWORD (15, RETURN=KEEP) >";
  INPUT ; In$
  IF In$ <> "" THEN Pass$ = In$[1, 15]
  PRINT "DIAL COMMAND (40, RETURN=KEEP)"
  PRINT Dial$
  INPUT ; In$
  IF In$ <> "" THEN Dial$ = In$[1, 40]
  PRINT "UPLOAD DIAL COMMAND (40, RETURN=KEEP)"
  PRINT Upload$
  INPUT ; In$
  IF In$ <> "" THEN Upload$ = In$[1, 40]
  DO
    PRINT "IMPORT MAP A-Z OR - (26)"
    PRINT Import$
    INPUT ; In$
    IF In$ <> "" THEN Import$ = In$
  LOOP UNTIL ValidImportMap()
ENDFUNC

FUNC PickPeer()
  IF FmailPeers = 0 THEN RETURN 0
  PRINT "PEER 1-"; FmailPeers; " >";
  INPUT ; In$
  N = VAL(In$)
  IF N < 1 OR N > FmailPeers THEN RETURN 0
  RETURN N
ENDFUNC

FUNC ListFmailPeers()
  CLS : PRINT "# NODE  DIAL COMMAND" : PRINT "- ----- -----------------------------"
  FOR I = 1 TO FmailPeers
    IF LoadAdminPeer(I) THEN PRINT I; " "; PeerNode; " "; Dial$
  NEXT I
  PRINT : PRINT "PRESS RETURN"; : INPUT ; In$
ENDFUNC

FUNC AddFmailPeer()
  CLS
  IF FmailPeers >= 8 THEN PRINT "EIGHT PEER LIMIT" : PAUSE 90 : RETURN
  AskPeerFields(1)
  Status = RewriteFmail(1, FmailPeers + 1)
ENDFUNC

FUNC EditFmailPeer()
  CLS : N = PickPeer()
  IF N = 0 OR NOT LoadAdminPeer(N) THEN RETURN
  AskPeerFields(0)
  Status = RewriteFmail(2, N)
ENDFUNC

FUNC RemoveFmailPeer()
  CLS : N = PickPeer()
  IF N = 0 OR NOT LoadAdminPeer(N) THEN RETURN
  PRINT "REMOVE NODE "; PeerNode; " (Y/N) >";
  GET I : PRINT CHR$(I)
  IF I = 89 OR I = 121 THEN Status = RewriteFmail(3, N)
ENDFUNC

FUNC DiscoverAdminBases()
  LOCAL Code, Letter, Level
  FOR I = 0 TO 25 : BasePresent(I) = 0 : NEXT I
  CLOSE #1 : OPEN #1, 4, 0, "D1:AREAS.CFG"
  IF ERR() = 1
    INPUT #1, S$
    DO
      INPUT #1, S$ : Code = ERR()
      IF Code <> 1 THEN EXIT
      IF LEN(S$) >= 7 AND S$[1, 2] = "M|"
        Letter = PEEK(ADR(S$) + 3) - 65
        IF Letter >= 0 AND Letter <= 25 THEN BasePresent(Letter) = 1
      ENDIF
    LOOP
    CLOSE #1
    RETURN
  ENDIF
  CLOSE #1
  F$ = MsgDrive$ : F$ =+ "MESSAGE.M??"
  OPEN #1, 6, 0, F$
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  DO
    INPUT #1, S$ : Code = ERR()
    IF Code <> 1 OR INSTR(S$, "FREE SECTORS") > 0 THEN EXIT
    IF LEN(S$) >= 13
      Letter = PEEK(ADR(S$) + 12) - 65 : Level = PEEK(ADR(S$) + 13) - 48
      IF PEEK(ADR(S$) + 11) = 77 AND Letter >= 0 AND Letter <= 25 AND Level >= 1 AND Level <= 9 THEN BasePresent(Letter) = 1
    ENDIF
  LOOP
  CLOSE #1
ENDFUNC

FUNC LoadAdminBases()
  FOR I = 0 TO 25 : BaseFmail(I) = 0 : NEXT I
  CLOSE #1 : OPEN #1, 4, 0, "D1:FMBASE.CFG"
  IF ERR() <> 1 THEN CLOSE #1 : RETURN
  INPUT #1, S$ : INPUT #1, T$ : St = ERR() : CLOSE #1
  IF S$ <> "MUTINREX FMBASE 1" OR LEN(T$) <> 26 THEN RETURN
  FOR I = 0 TO 25
    N = PEEK(ADR(T$) + I + 1)
    BaseFmail(I) = N = 89 OR N = 49
  NEXT I
ENDFUNC

FUNC SaveAdminBases()
  T$ = ""
  FOR I = 0 TO 25
    IF BaseFmail(I) THEN T$ =+ "Y" ELSE T$ =+ "N"
  NEXT I
  CLOSE #1 : OPEN #1, 8, 0, "D1:FMBASE.CFG"
  St = ERR()
  IF St = 1 THEN PRINT #1; "MUTINREX FMBASE 1" : PRINT #1; T$ : St = ERR()
  CLOSE #1
  RETURN St = 1
ENDFUNC

FUNC FmailBaseManager()
  LOCAL Page, First, Last, C
  DiscoverAdminBases() : LoadAdminBases() : Page = 0
  DO
    CLS : PRINT "     FMAIL MESSAGE BASES"
    PRINT "     -------------------"
    First = Page * 13 : Last = First + 12
    FOR I = First TO Last
      PRINT CHR$(65 + I); " ";
      IF NOT BasePresent(I)
        PRINT "-- NOT CONFIGURED"
      ELIF BaseFmail(I)
        PRINT "ON"
      ELSE
        PRINT "OFF"
      ENDIF
    NEXT I
    PRINT "LETTER TO TOGGLE  N NEXT"
    PRINT "S SAVE  X BACK >";
    INPUT ; In$ : UpperFmString(In$)
    IF In$ = "N"
      Page = 1 - Page
    ELIF In$ = "S"
      IF SaveAdminBases() THEN PRINT "FMAIL BASES SAVED" ELSE PRINT "SAVE ERROR "; St
      PAUSE 60
    ELIF In$ = "X"
      RETURN
    ELIF LEN(In$) = 1
      C = PEEK(ADR(In$) + 1) - 65
      IF C >= 0 AND C <= 25 AND BasePresent(C) THEN BaseFmail(C) = NOT BaseFmail(C)
    ENDIF
  LOOP
ENDFUNC
