' LOGIN - terminal negotiation, login/registration and caller log entry.

FUNC LoginCaller()
  LOCAL C, User
  OpenModem()
  PRINT #ModemCh; "HIT <RETURN> ";
  NoEcho = 1
  DO
    C = GetRawChr()
    IF Lost THEN NoEcho = 0 : RETURN 0
    ' Telnet clients such as SyncTERM open with IAC (255) negotiation, e.g.
    ' IAC DO ($FD) SGA.  Skip the command and its option byte, or a whole
    ' IAC SB ... IAC SE subnegotiation, so none of it is taken as a
    ' terminal-type key.  No inbound peer sends a bare $FD here: ExpressNet
    ' nodes always dial out to the hub.
    IF C = 255
      C = GetRawChr()
      IF C >= 251 AND C <= 254
        C = GetRawChr()
      ELIF C = 250
        DO
          C = GetRawChr()
          IF Lost THEN EXIT
          IF C = 255
            C = GetRawChr()
            IF C = 240 OR Lost THEN EXIT
          ENDIF
        LOOP
      ENDIF
      C = 0
    ENDIF
    IF C = 155
      NoEcho = 0
      AMode = 32
      RemmsSetControls()
      OpenModem()
      PRINT #ModemCh,
      EXIT
    ENDIF
    IF C = 13 OR C = 141
      NoEcho = 0
      AMode = 0
      RemmsSetControls()
      OpenModem()
      PRINT #ModemCh; CHR$(10)
      PRINT #ModemCh; "Do you require Line Feeds";
      IF YesNo() THEN LMode = 64
      OpenModem()
      EXIT
    ENDIF
  LOOP
  FileName$ = TextDrive$ : FileName$ =+ "WELC"
  IF ReadTextFile() = 1 THEN SendBuf(0)
  User = UserLogin()
  IF User = 0 THEN RETURN 0
  ' Message overlays discover their own default base when entered.  Keeping
  ' that unrelated registry/parser code out of LOGIN leaves the complete
  ' login image below EOS's mapped-cartridge ceiling.
  LogCaller()
  FileName$ = TextDrive$ : FileName$ =+ "BULL"
  C = 0
  IF ReadTextFile() = 1 THEN C = SendBuf(1)
  IF C = 24
    XMode = NOT XMode
  ELIF User = 2
    FileName$ = TextDrive$ : FileName$ =+ "NEWU"
    ShowTextFile()
  ENDIF
  RETURN 1
ENDFUNC
