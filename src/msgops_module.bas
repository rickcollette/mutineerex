' MSGOPS - infrequent message-base selection, deletion and modification.
' MESSAGE hands the command through REMMS session byte +330, then this image
' returns to MESSAGE after completing the operation.
INCLUDE "module_common.bas"
ModuleImage = 14
BufReserve = 2400
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"
Q1 = USR(@BIND_AREA_STRINGS)

AttachModule(14)
IF NOT LoadSystemMeta() THEN END
IF ActiveBase >= 0
  CloseModem()
  ReadBaseMeta(ActiveBase)
  OpenModem()
ENDIF
Q1 = PEEK(RemmsSession + 330)
POKE RemmsSession + 330, 0
IF ActiveBase = -2
  PRINT #ModemCh; "NO ACCESSIBLE MESSAGE BASE"
ELIF Q1 = 75
  KillMessage()
ELIF Q1 = 77
  ModifyMessage()
ENDIF
FileName$ = TextDrive$ : FileName$ =+ "message.com"
Q1 = ResolveCachePath()
RunModule(4)

INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "clock.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "names.bas"
INCLUDE "message_admin_base.bas"
INCLUDE "message_ops.bas"
