INCLUDE "module_common.bas"
ModuleImage = 6
BufReserve = 2300
INCLUDE "module_env.bas"

AttachModule(6)
IF NOT LoadSystemMeta() THEN END
DoorLoop()
IF Lost
  FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
  Q1 = ResolveCachePath()
  RunModule(1)
ENDIF
FileName$ = TextDrive$ : FileName$ =+ "mainbbs.com"
Q1 = ResolveCachePath()
RunModule(3)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "door_loop.bas"
