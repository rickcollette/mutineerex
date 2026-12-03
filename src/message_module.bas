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
  ' Default-base discovery lives with the infrequent J/K/M operations so the
  ' cached reader keeps enough mapped-cartridge heap. MBASE is deliberately
  ' System-drive resident; do not scan the full cache manifest for an entry
  ' that the bounded default policy never contains.
  POKE RemmsSession + 330, 0
  FileName$ = TextDrive$ : FileName$ =+ "mbase.com"
  RunModule(15)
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

INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "clock.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "names.bas"
INCLUDE "message_reader_base.bas"
INCLUDE "message_reader.bas"
INCLUDE "message_loop.bas"
