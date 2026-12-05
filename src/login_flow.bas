' LOGIN - terminal negotiation, login/registration and caller log entry.

FUNC LoginCaller()
  LOCAL C, User
  OpenModem()
  ' Drop whatever arrived before the prompt (modem result text, telnet
  ' option bursts, line noise): wait until the line has been quiet for one
  ' second, at most five, so only a key pressed after the prompt counts.
  IF NOT LocalMode
    C = TIME
    DO
      IF GetRaw(Fps) < 0 THEN EXIT
      IF TIME - C > 5 * Fps THEN EXIT
    LOOP
    IF Lost THEN RETURN 0
  ENDIF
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
      ' A telnet CR comes as CR NUL or CR LF; drop the second byte so the
      ' line-feed question below waits for a real answer.
      PAUSE 10 : DrainInput(0)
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
  FileName = TextDrive$ : FileName =+ "WELC"
  C = SendTextFile(0)
  User = UserLogin()
  IF User = 0 THEN RETURN 0
  ' Message overlays discover their own default base when entered.  Keeping
  ' that unrelated registry/parser code out of LOGIN leaves the complete
  ' login image below the SDX cartridge ceiling ($9C1F).
  LogCaller()
  FileName = TextDrive$ : FileName =+ "BULL"
  C = SendTextFile(1)
  IF C = 24
    XMode = NOT XMode
  ELIF User = 2
    FileName = TextDrive$ : FileName =+ "NEWU"
    ShowTextFile()
  ENDIF
  RETURN 1
ENDFUNC
