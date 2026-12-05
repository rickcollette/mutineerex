' Per-module attachment to REMMS and normal BBS devices.

FUNC AttachModule(App)
  IF NOT RemmsDiscover()
    PRINT "REMMS 1.10 / SESSION 9 NOT RESIDENT"
    PRINT "LOAD REMMS.COM BEFORE WFC"
    END
  ENDIF
  POKE RemmsSession + 339, 21
  SerialReady = RemmsHasR()
  IF SerialReady
    IF USR(@REMMS_CALL0, RemmsApi) <> 0
      POKE RemmsSession + 339, 22
      PRINT "REMMS COULD NOT INSTALL R: WRAPPERS"
      END
    ENDIF
  ENDIF
  POKE RemmsSession + 339, 23
  CurrentApp = App
  RemmsLoadSession()
  POKE RemmsSession + 339, 24
  CurrentApp = App
  IF Fps = 0
    Fps = 60
    IF (PEEK($D014) & 14) = 0 THEN Fps = 50
  ENDIF
  IF LastTick = 0 THEN LastTick = TIME
  ' RunModule leaves a connected caller suspended while the next executable
  ' is loaded. Keep it suspended through this module's startup disk reads;
  ' OpenModem resumes the stream when caller I/O is actually ready.
  CLOSE #ModemCh
  CLOSE #KbdCh
  OPEN #ModemCh, 12, 0, "E:"
  OPEN #KbdCh, 4, 0, "K:"
  POKE RemmsSession + 339, 25
  LogOk = 0
  IF UsePrinter
    CLOSE #LogCh
    OPEN #LogCh, 8, 0, "P:"
    IF ERR() = 1 THEN LogOk = 1
  ENDIF
  RemmsApplyRoute()
  POKE RemmsSession + 339, 27
ENDFUNC

FUNC LoadSystemMeta()
  POKE RemmsSession + 339, 30
  ' WFC owns the initial disk read. Module RUN handoffs use REMMS's resident
  ' Mutineer control block so modules do not reread SYSTEM.MET from a 16 MB
  ' D1 before every caller prompt.
  IF PEEK(RemmsSession + 340) = 83
    CSect = DPEEK(RemmsSession + 341)
    CByte = DPEEK(RemmsSession + 343)
    CallNo = DPEEK(RemmsSession + 345)
    POKE RemmsSession + 339, 31
    RETURN 1
  ENDIF
  POKE RemmsSession + 339, 32
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, SystemFile
  INPUT #FileCh, CSect, CByte, CallNo
  St = ERR()
  CLOSE #FileCh
  IF St <> 1 AND St <> 136
    PRINT "CAN'T READ "; SystemFile; ", ERROR "; St
    PRINT "RUN CONFIG AND INITIALIZE FIRST"
    RETURN 0
  ENDIF
  CacheSystemMeta()
  POKE RemmsSession + 339, 33
  RETURN 1
ENDFUNC

FUNC CacheSystemMeta()
  POKE RemmsSession + 340, 83
  POKE RemmsSession + 341, CSect & 255
  Q1 = (CSect & $7FFF) / 256
  IF CSect < 0 THEN Q1 = Q1 + 128
  POKE RemmsSession + 342, Q1
  POKE RemmsSession + 343, CByte & 255
  Q1 = (CByte & $7FFF) / 256
  IF CByte < 0 THEN Q1 = Q1 + 128
  POKE RemmsSession + 344, Q1
  POKE RemmsSession + 345, CallNo & 255
  Q1 = (CallNo & $7FFF) / 256
  IF CallNo < 0 THEN Q1 = Q1 + 128
  POKE RemmsSession + 346, Q1
ENDFUNC

FUNC SetPrompt()
  IF XMode
    PromptText = "OK >"
  ELSE
    PromptText = "A,B,C,D,E,F,G,H,L,M,T,W,X,Y,Z,? >"
  ENDIF
ENDFUNC
