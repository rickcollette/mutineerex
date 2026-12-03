' ====================================================================
' General BBS settings
' ====================================================================

FUNC GeneralConfig()
  DO
    ShowGeneralMenu()
    INPUT "SETTING, S=SAVE, X=BACK >"; In$
    UpperString(In$)
    Choice = VAL(In$)
    IF In$ = "S"
      Status = SaveSettings()
      IF Status = 1
        Changed = 0
        CLOSE #1
        OPEN #1, 4, 0, "D1:RAMCACHE.APPLY"
        Status = ERR()
        CLOSE #1
        IF Status = 1 THEN XIO 33, #1, 0, 0, "D1:RAMCACHE.APPLY"
        IF StartOption(2)
          ' RAM caching needs an explicit file plan.  Enter RDCONF instead
          ' of consuming the save as an apply-only startup rewrite.
          RUN "D1:rdconf.com"
        ELSE
          ' RDCONF owns both EOS and SDX startup generation.  With caching
          ' off, ask it to rewrite startup immediately and return to CONFIG.
          CLOSE #1
          OPEN #1, 8, 0, "D1:RAMCACHE.APPLY"
          Status = ERR()
          IF Status = 1 THEN PRINT #1; "1"
          CLOSE #1
          IF Status = 1
            RUN "D1:rdconf.com"
          ELSE
            PRINT "STARTUP REQUEST ERROR "; Status
          ENDIF
        ENDIF
      ELSE
        PRINT "SAVE ERROR "; Status
      ENDIF
      PAUSE 90
    ELIF In$ = "D"
      PRINT "RESTORE DEFAULT SETTINGS (Y/N) >";
      IF AskYes()
        DefaultSettings()
        Changed = 1
      ENDIF
    ELIF In$ = "X"
      RETURN
    ELIF Choice >= 1 AND Choice <= 17
      EditSetting(Choice)
    ENDIF
  LOOP
ENDFUNC

FUNC ShowGeneralMenu()
  CLS
  PRINT "       GENERAL CONFIG"
  PRINT "       --------------"
  PRINT " 1 SYSOP   "; SysopName$
  SetOnOff(UsePrinter)
  PRINT " 2 PRINTER "; T$
  SetOnOff(CarrierWatch)
  PRINT " 3 CARRIER "; T$
  PRINT " 4 IDLE    "; IdleMinutes; " MIN"
  ' The serial rate is fixed by the R: driver (REMMS uses XIO 36 code 14 for
  ' the whole call): 9600 on the 850, 19200 on R-Verter and FujiNet.
  PRINT " 5 BAUD    ";
  IF RDriver = 1
    PRINT "9600"
  ELIF RDriver = 0
    PRINT "SET BY R: DRIVER"
  ELSE
    PRINT "19200"
  ENDIF
  PRINT " 6 MODEM   "; ModemInit$
  PRINT " 7 DL CHUNK "; ChunkSize
  PRINT " 8 XMODEM   "; NumSect; " BLOCKS"
  PRINT " 9 DATA     "; DataDrive$
  PRINT "10 MESSAGES "; MsgDrive$
  PRINT "11 SYSTEM   "; TextDrive$
  PRINT "12 FILES    "; FileDrive$
  SetRName(RDriver)
  PRINT "13 MODEM SETUP "; T$
  SetOnOff(AutoStart)
  PRINT "14 AUTOSTART "; T$
  SetOnOff(StartOption(0))
  PRINT "15 START X   "; T$
  SetClockName(StartOption(1))
  PRINT "16 CLOCK     "; T$
  SetOnOff(StartOption(2))
  PRINT "17 RAM CACHE "; T$
  PRINT
  PRINT " S SAVE  D DEFAULTS  X BACK"
ENDFUNC

FUNC SetOnOff(Flag)
  T$ = "OFF"
  IF Flag THEN T$ = "ON"
ENDFUNC

FUNC SetRName(Driver)
  T$ = "EXISTING R: / NONE"
  IF Driver = 1 THEN T$ = "850 + MODEM"
  IF Driver = 2 THEN T$ = "R-VERTER FULL + MODEM"
  IF Driver = 3 THEN T$ = "R-VERTER 2-WIRE + MODEM"
  IF Driver = 4 THEN T$ = "FUJINET"
ENDFUNC

FUNC SetClockName(Source)
  T$ = "MANUAL"
  IF Source = 1 THEN T$ = "EOS/JIFFY"
  IF Source = 2 THEN T$ = "APETIME"
  IF Source = 3 THEN T$ = "R-TIME 8"
ENDFUNC

FUNC EditSetting(N)
  LOCAL I
  PRINT
  IF N = 1
    PRINT "SYSOP USER NAME >";
    INPUT ; In$
    IF LEN(In$) >= 3 AND LEN(In$) <= 40 THEN SysopName$ = In$ : Changed = 1
  ELIF N = 2
    UsePrinter = NOT UsePrinter : Changed = 1
  ELIF N = 3
    CarrierWatch = NOT CarrierWatch : Changed = 1
  ELIF N = 4
    IdleMinutes = AskNumber(IdleMinutes, 1, 60) : Changed = 1
  ELIF N = 5
    PRINT "BAUD IS SET BY MODEM SETUP (13)"
    PAUSE 90
  ELIF N = 6
    PRINT "MODEM INIT >";
    INPUT ; In$
    IF In$ <> ""
      ModemInit$ = In$[1, 80]
      UpperString(ModemInit$)
      Changed = 1
    ENDIF
  ELIF N = 7
    ChunkSize = AskNumber(ChunkSize, 128, 4096) : Changed = 1
  ELIF N = 8
    NumSect = AskNumber(NumSect, 1, 32) : Changed = 1
  ELIF N >= 9 AND N <= 12
    AskDrive()
    IF In$ <> ""
      IF N = 9 THEN DataDrive$ = In$
      IF N = 10 THEN MsgDrive$ = In$
      IF N = 11 THEN TextDrive$ = In$
      IF N = 12 THEN FileDrive$ = In$
      Changed = 1
    ENDIF
  ELIF N = 13
    FOR I = 0 TO 4
      SetRName(I)
      PRINT I; " = "; T$
    NEXT I
    RDriver = AskNumber(RDriver, 0, 4) : Changed = 1
  ELIF N = 14
    AutoStart = NOT AutoStart : Changed = 1
  ELIF N = 15
    StartOption(0) = NOT StartOption(0) : Changed = 1
  ELIF N = 16
    PRINT "0 = MANUAL AT EACH START"
    PRINT "1 = CURRENT EOS/JIFFY CLOCK"
    PRINT "2 = APETIME FROM SIO HOST"
    PRINT "3 = R-TIME 8 CLOCK"
    StartOption(1) = AskNumber(StartOption(1), 0, 3) : Changed = 1
  ELIF N = 17
    StartOption(2) = NOT StartOption(2) : Changed = 1
    IF StartOption(2)
      PRINT "NEEDS COMPATIBLE XE RAM"
      PRINT "1088K RECOMMENDED; COLD RESTART"
      PAUSE 120
    ENDIF
  ENDIF
ENDFUNC
