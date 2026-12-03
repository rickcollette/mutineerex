' MBASE - default-base discovery and interactive base selection.
INCLUDE "module_common.bas"
ModuleImage = 15
BufReserve = 2200
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"
Q1 = USR(@BIND_AREA_STRINGS)

AttachModule(15)
IF NOT LoadSystemMeta() THEN END
IF ActiveBase >= 0
  CloseModem() : ReadBaseMeta(ActiveBase) : OpenModem()
ELSE
  LoadDefaultBase()
ENDIF
Q1 = PEEK(RemmsSession + 330)
POKE RemmsSession + 330, 0
IF Q1 = 74 THEN ChangeMessageBase()
FileName$ = TextDrive$ : FileName$ =+ "message.com"
Q1 = ResolveCachePath()
RunModule(4)

INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "clock.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "message_base.bas"
INCLUDE "message_select.bas"
