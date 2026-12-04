' MESSAGE - message-base command loop.  X returns to MAINBBS.

FUNC MessageLoop()
  FileName = TextDrive$ : FileName =+ "MESGM"
  ShowTextFile()
  DO
    IF Lost OR Bye THEN RETURN
    OpenModem()
    PRINT #ModemCh; "MESSAGE >";
    Il = 120
    GLine()
    IF LineText <> ""
      Q1 = PEEK(ADR(LineText) + 1)
      IF Q1 >= 97 THEN Q1 = Q1 - 32
      IF Q1 = 88 THEN RETURN
      IF Q1 = 63
        FileName = TextDrive$ : FileName =+ "MESGM" : ShowTextFile()
      ELIF Q1 = 74
        POKE RemmsSession + 330, Q1
        FileName = TextDrive$ : FileName =+ "mbase.com"
        RunModule(15)
      ELIF Q1 = 75 OR Q1 = 77
        ' Base selection, deletion and modification live in a separate image.
        ' Keeping their call graph out of cached MESSAGE leaves safe heap below
        ' the mapped EOS cartridge. Both helpers stay on the System drive, so
        ' bypass the cache-manifest scan. +330 is private session state.
        POKE RemmsSession + 330, Q1
        FileName = TextDrive$ : FileName =+ "msgops.com"
        RunModule(14)
      ELIF Q1 = 81 OR Q1 = 82 OR Q1 = 83
        IF ActiveBase = -2
          PRINT #ModemCh; "NO ACCESSIBLE MESSAGE BASE"
        ELIF Q1 = 81
          ScanMessages(-1)
        ELIF Q1 = 82
          ScanMessages(0)
        ELSE
          ScanMessages(1)
        ENDIF
      ELIF Q1 = 69
        IF ActiveBase = -2
          PRINT #ModemCh; "NO ACCESSIBLE MESSAGE BASE"
        ELSE
          EnterMessage()
        ENDIF
      ELSE
        PRINT #ModemCh; "MESSAGE COMMAND?  TYPE ? FOR MENU"; CHR$(ControlChar(0))
      ENDIF
    ENDIF
  LOOP
ENDFUNC
