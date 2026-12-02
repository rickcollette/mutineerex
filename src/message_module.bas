INCLUDE "module_common.bas"
ModuleImage = 4
BufReserve = 4000
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"
Q1 = USR(@BIND_AREA_STRINGS)

AttachModule(4)
IF NOT LoadSystemMeta() THEN END
IF ActiveBase >= 0
  CloseModem()
  ReadBaseMeta(ActiveBase)
  OpenModem()
ELSE
  LoadDefaultBase()
ENDIF
MessageLoop()
IF Lost
  SaveSystemMeta()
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
INCLUDE "textio.bas"
INCLUDE "names.bas"
INCLUDE "message_base.bas"
INCLUDE "messages.bas"
INCLUDE "message_loop.bas"
