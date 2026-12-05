' Memory-safe 40-column WFC dashboard. Static statistics are prepared by
' WFCLOAD; this module performs no database scans while the modem is armed.

FUNC InitializeClock()
  IF Year <> 0 THEN RETURN
  PRINT CHR$(125); "Mutineer-eX 1.2.2 WFC"
  IF CfgStatus = 170 THEN PRINT "NO "; CfgFile$; " - RUN INIT"
  IF CfgStatus <> 1 AND CfgStatus <> 170 THEN PRINT "INVALID "; CfgFile$; " - RUN INIT"
  St = 0
  IF AutoStart AND StartOption(1) = 2 THEN St = ClockFromAPE()
  IF AutoStart AND (StartOption(1) = 1 OR StartOption(1) = 3) THEN St = ClockFromDos()
  IF St = 0 THEN AskClock()
ENDFUNC

' Convert printable ATASCII to a GRAPHICS 0 screen code, keeping the cell's
' inverse bit so a field takes the look of the band it sits in.
FUNC WfcText(Column, Row, Width)
  LOCAL K, C, P, Inv
  P = DPEEK(88) + Row * 40 + Column
  FOR K = 0 TO Width - 1
    Inv = PEEK(P + K) & 128
    C = 32
    IF K < LEN(TempText) THEN C = PEEK(ADR(TempText) + K + 1) & 127
    IF C >= 32 AND C < 96 THEN C = C - 32
    POKE P + K, C + Inv
  NEXT K
ENDFUNC

FUNC WfcLoadScreen()
  LOCAL Code, K, C
  GRAPHICS 0
  POKE 82, 0 : POKE 83, 39 : POKE 752, 1
  ' White text on black (COLOR1 luminance, COLOR2, COLOR4 border).
  POKE 709, 14 : POKE 710, 0 : POKE 712, 0
  FileName = DataDrive$ : FileName =+ "WFCVIEW.DAT"
  CLOSE #FileCh : OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  IF Code = 1
    FOR K = 0 TO 7
      GET #FileCh, C
      IF ERR() <> 1 THEN Code = ERR() : EXIT
      Buf(K) = C
    NEXT K
    IF Buf(0) <> 77 OR Buf(1) <> 87 OR Buf(2) <> 70 OR Buf(3) <> 67 OR Buf(4) <> 1 OR Buf(5) <> 192 OR Buf(6) <> 3 OR Buf(7) <> 0 THEN Code = 18
    IF Code = 1
      BGET #FileCh, DPEEK(88), 960
      Code = ERR()
      IF DPEEK($358) <> 960 THEN Code = 18
    ENDIF
  ENDIF
  CLOSE #FileCh
  IF Code = 1
    C = PEEK(RemmsSession + 154)
    IF NOT (C & 1) THEN INC C
    POKE RemmsSession + 154, C
    RETURN 1
  ENDIF
  C = PEEK(RemmsSession + 154)
  IF C & 1 THEN DEC C
  POKE RemmsSession + 154, C
  FileName = TextDrive$ : FileName =+ "WFC.SCR"
  St = ResolveCachePath()
  OPEN #FileCh, 4, 0, FileName
  Code = ERR()
  IF Code = 1
    BGET #FileCh, DPEEK(88), 960
    Code = ERR()
    IF DPEEK($358) <> 960 THEN Code = 18
  ENDIF
  CLOSE #FileCh
  IF Code = 1 THEN RETURN 1
  PRINT CHR$(125); "MUTINEER-EX 1.2.0 / WAIT FOR CALL"
  PRINT : PRINT "DASHBOARD FILES UNAVAILABLE"
  PRINT "MODEM AND LOCAL LOGON REMAIN ACTIVE"
  PRINT : PRINT "SELECT/START LOCAL LOGON  OPTION QUIT"
  RETURN 0
ENDFUNC

FUNC WfcClock()
  GetTime()
  TempText = NowDate : WfcText(7, 5, 10)
  TempText = NowTime : WfcText(24, 5, 8)
ENDFUNC

FUNC WfcRings()
  TempText = STR$(PEEK(RemmsSession + 160))
  TempText =+ "/" : TempText =+ STR$(PEEK(RemmsSession + 159))
  WfcText(25, 17, 3)
ENDFUNC

FUNC WfcState(State)
  TempText = "ERROR" : ScratchText = "ERROR - LOCAL LOGON AVAILABLE"
  IF State = 0
    TempText = "OFFLINE" : ScratchText = "OFFLINE - LOCAL LOGON ONLY"
  ELIF State = 1
    TempText = "WAITING" : ScratchText = "WAITING FOR CALL"
  ELIF State = 2
    TempText = "RINGING" : ScratchText = "RINGING"
  ELIF State = 3
    TempText = "ANSWERING" : ScratchText = "ANSWERING CALL"
  ELIF State = 6
    ' REMMS records why the last open failed: its operation code (session
    ' +152) and CIO status (+143).
    TempText = "NO MODEM" : Q1 = PEEK(RemmsSession + 152)
    IF Q1 = 11
      ScratchText = "MODEM SILENT - RETRYING"
    ELIF Q1 = 12
      ScratchText = "NO OK FROM MODEM - RETRYING"
    ELIF PEEK(RemmsSession + 143) = 136
      ScratchText = "SERIAL OVERRUN - RETRYING"
    ELSE
      ScratchText = "R: ERROR " : ScratchText =+ STR$(PEEK(RemmsSession + 143))
      ScratchText =+ " - RETRYING"
    ENDIF
  ELIF State = 4
    TempText = "CONNECTED" : ScratchText = "CONNECTED - STARTING LOGIN"
  ELIF State = 5
    TempText = "LOST" : ScratchText = "CARRIER LOST"
  ENDIF
  WfcText(8, 16, 10)
  TempText = ScratchText : WfcText(9, 22, 30)
ENDFUNC

FUNC WfcAction(CONST Message AS STRING)
  TempText = Message : WfcText(9, 22, 30)
ENDFUNC

' Back to the OS GRAPHICS 0 colors and margins for the next module.
FUNC WfcLeave(Code)
  POKE 709, $CA : POKE 710, $94 : POKE 712, 0
  POKE 82, 2 : POKE 752, 0
  RETURN Code
ENDFUNC

' Open R: and send the init strings. Returns 1 when the modem answered AT.
' S0=0: REMMS answers on RING itself; a self-answering modem would put its
' ATA on the line to the caller.  &D2: REMMS hangs up by dropping DTR, which
' a modem left at &D0 (the eX/MODEM default) ignores.  Both follow ModemInit$
' so a sysop init string with S0=1 or &D0 cannot undo them.
FUNC WfcModemOpen()
  Q1 = RemmsClose()
  ' Hold DTR low long enough to count as a hangup (eX/MODEM needs 50 ms).
  PAUSE 6
  IF RemmsOpen() <> 0 THEN RETURN 0
  RemmsCommand("ATZ") : PAUSE 30
  RemmsCommand("ATQ0 V1") : RemmsCommand(ModemInit$)
  RemmsCommand("ATS0=0") : RemmsCommand("AT&D2")
  RETURN 1
ENDFUNC

FUNC WaitForCall()
  LOCAL Command, Ready, LastSecond, State, Retry
  Lost = 0 : LocalMode = 0 : NameText = "" : AddressText = ""
  UserLevel = 0 : UserNumber = 0 : ActiveBase = -2
  AMode = 32 : LMode = 0 : XMode = 0
  RemmsSetControls()
  IF SerialReady THEN Q1 = RemmsClose()
  LoadWfcJobs()
  POKE RemmsSession + 96, NOT SerialReady
  POKE RemmsSession + 159, 1
  Q1 = WfcLoadScreen()
  WfcClock() : WfcRings()
  WfcAction("INITIALIZING / PLEASE WAIT")
  Ready = 0 : Retry = 0
  IF SerialReady THEN Ready = WfcModemOpen()
  LastSecond = -1 : Dir = -1 : From = -1
  DO
    UpdateClock()
    IF Second <> LastSecond
      LastSecond = Second : WfcClock()
      ' A modem that missed the first AT (still booting, Wi-Fi joining, or a
      ' stalled R: buffer) gets another open every 15 seconds.
      IF SerialReady AND Ready = 0
        Retry = Retry + 1
        IF Retry >= 15
          Retry = 0 : WfcAction("RETRYING MODEM / PLEASE WAIT")
          Ready = WfcModemOpen() : Dir = -1
        ENDIF
      ENDIF
    ENDIF
    IF WfcJob(0) AND WfcJob(3) AND WfcJob(4) <> WfcJobDate() AND Hour * 60 + Minute >= WfcJob(1) * 60 + WfcJob(2)
      WfcAction("STARTING SCHEDULED JOBS")
      IF SerialReady THEN Q1 = RemmsClose()
      MarkWfcJob() : LocalMode = 1
      IF SerialReady THEN Q1 = RemmsMode(0) : Q1 = RemmsRoute(0)
      RETURN WfcLeave(3)
    ENDIF
    Command = RemmsConsole()
    IF Command = 3
      WfcAction("SHUTTING DOWN") : PAUSE 20
      IF SerialReady THEN Q1 = RemmsClose()
      RETURN WfcLeave(0)
    ENDIF
    IF Command = 1 OR Command = 2
      WfcAction("LOCAL LOGON - STARTING") : PAUSE 30
      LocalMode = 1
      IF SerialReady THEN Q1 = RemmsClose() : Q1 = RemmsMode(0) : Q1 = RemmsRoute(0)
      RETURN WfcLeave(2)
    ENDIF
    State = 0
    IF SerialReady AND Ready = 0 THEN State = 6
    IF Ready
      Q1 = RemmsStatus()
      State = PEEK(RemmsSession + 140)
    ENDIF
    IF State <> Dir THEN Dir = State : WfcState(State)
    IF PEEK(RemmsSession + 160) <> From
      From = PEEK(RemmsSession + 160) : WfcRings()
    ENDIF
    IF State = 4
      PAUSE 45 : LocalMode = 0 : Lost = 0
      Q1 = RemmsMode(1) : Q1 = RemmsRoute(2)
      RETURN WfcLeave(1)
    ENDIF
    PAUSE 5
  LOOP
ENDFUNC
