INCLUDE "module_common.bas"
ModuleImage = 3
BufReserve = 2300
INCLUDE "module_env.bas"

AttachModule(3)
IF NOT LoadSystemMeta() THEN END
MainBbsLoop()
SaveSystemMeta()
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RunModule(1)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "callers.bas"
INCLUDE "callers_list.bas"
INCLUDE "users_admin.bas"
INCLUDE "main_loop.bas"
