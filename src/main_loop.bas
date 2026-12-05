' MAINBBS - the top-level BBS command loop.

FUNC MainBbsLoop()
  LOCAL C
  Bye = 0
  SetPrompt()
  DO
    IF Lost OR Bye THEN EXIT
    OpenModem()
    PRINT #ModemCh,
    PRINT #ModemCh; PromptText;
    Il = 120
    GLine()
    IF LineText <> ""
      C = PEEK(ADR(LineText) + 1)
      IF C >= 97 THEN C = C - 32
      IF C <> 59 THEN DoMainCommand(C)
    ENDIF
  LOOP
ENDFUNC

FUNC DoMainCommand(C)
  IF C = 66
    FileName = TextDrive$ : FileName =+ "BULL" : ShowTextFile()
  ELIF C = 63
    FileName = TextDrive$ : FileName =+ "FUNC" : ShowTextFile()
  ELIF C = 72
    FileName = TextDrive$ : FileName =+ "HELP" : ShowTextFile()
  ELIF C = 87
    FileName = TextDrive$ : FileName =+ "WELC" : ShowTextFile()
  ELIF C = 88
    ToggleExpert()
  ELIF C = 84
    GetTime()
    PRINT #ModemCh; "TIME: "; NowTime; "   DATE: "; NowDate
  ELIF C = 77
    FileName = TextDrive$ : FileName =+ "message.com"
    Q1 = ResolveCachePath()
    RunModule(4)
  ELIF C = 69
    FileName = TextDrive$ : FileName =+ "mail.com"
    Q1 = ResolveCachePath()
    RunModule(9)
  ELIF C = 70
    FileName = TextDrive$ : FileName =+ "files.com"
    Q1 = ResolveCachePath()
    RunModule(5)
  ELIF C = 68
    FileName = TextDrive$ : FileName =+ "doors.com"
    Q1 = ResolveCachePath()
    RunModule(6)
  ELIF C = 89
    Yell()
  ELIF C = 71
    Goodbye()
  ELIF C = 76
    ToggleLF()
  ELIF C = 65
    SwitchMode()
  ELIF C = 67
    ListCallers()
  ELIF C = 90
    ManageUsers()
  ELSE
    PRINT #ModemCh; "I DON'T KNOW WHAT "; LineText; " MEANS."; CHR$(ControlChar(0))
  ENDIF
ENDFUNC

FUNC ToggleExpert()
  XMode = NOT XMode
  SetPrompt()
  IF XMode
    PRINT #ModemCh; "EXPERT USER MODE"
  ELSE
    PRINT #ModemCh; "NORMAL USER MODE"
  ENDIF
ENDFUNC

FUNC ToggleLF()
  LMode = 64 - LMode
  OpenModem()
  PRINT #ModemCh; "LINE-FEED ";
  IF LMode
    PRINT #ModemCh; "ON"
  ELSE
    PRINT #ModemCh; "OFF"
  ENDIF
ENDFUNC

FUNC SwitchMode()
  LOCAL C
  AMode = 32
  RemmsSetControls()
  OpenModem()
  PRINT #ModemCh; "HIT <RETURN>";
  C = GetRawChr()
  IF C <> 155 THEN AMode = 0
  RemmsSetControls()
  OpenModem()
  IF AMode
    TempText = "ATASCII Mode"
    SetInverse(1)
    PRINT #ModemCh; TempText
  ELSE
    PRINT #ModemCh; "ASCII Mode"
  ENDIF
ENDFUNC

FUNC Goodbye()
  PRINT #ModemCh; "Any Comments";
  IF YesNo()
    PRINT #ModemCh; "Enter comments"
    DO
      PRINT #ModemCh; ">";
      GLine()
      IF LineText = "" THEN EXIT
      PrinterOwn()
      PRINT #LogCh; LineText
      LogCheck()
    LOOP
  ENDIF
  GetTime()
  PrinterOwn()
  PRINT #LogCh; "LOGGED-OFF AT "; NowTime
  LogCheck()
  PRINT #ModemCh; "Thanks for calling "; NameText
  PRINT #ModemCh; "Please call again..."
  Bye = 1
ENDFUNC

' Pages the sysop for 30 seconds: the console beeps once a second and the
' caller sees a dot.  SELECT or START at the console opens chat; CTRL-X from
' the caller cancels the page.
FUNC Yell()
  LOCAL F, Start, C
  PRINT #ModemCh; "Paging "; SysopName$; ", CTRL<X> cancels ";
  PRINT
  PRINT "PAGE FROM "; NameText; " OF "; AddressText
  PRINT "PRESS SELECT OR START TO CHAT"
  FOR F = 1 TO 30
    PRINT CHR$(253);
    PUT #ModemCh, 46
    Start = TIME
    WHILE TIME - Start < Fps
      C = PEEK(53279) & 3
      IF C <> 3
        PRINT #ModemCh,
        Chat()
        RETURN
      ENDIF
      IF NOT LocalMode AND RemmsStatus()
        C = RemmsGet()
        IF C = 24 OR Lost
          PRINT #ModemCh,
          PRINT #ModemCh; "Page cancelled."
          RETURN
        ENDIF
      ENDIF
      UpdateClock()
    WEND
  NEXT F
  PRINT #ModemCh,
  PRINT #ModemCh; "Sorry, "; SysopName$; " isn't here."
  PRINT
ENDFUNC
