' LOGIN - independently loaded terminal negotiation and authentication.
INCLUDE "module_common.bas"
ModuleImage = 2
BufReserve = 2000
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"
Q1 = USR(@BIND_AREA_STRINGS)

AttachModule(2)
IF NOT LoadSystemMeta() THEN END
POKE RemmsSession + 103, 0
Q2 = LoginCaller()
IF Q2 = 1 AND NOT LocalMode THEN POKE RemmsSession + 103, 1
SaveSystemMeta()
IF Q2 = 1
  RemmsSaveSession()
  FileName$ = TextDrive$ : FileName$ =+ "mainbbs.com"
  Q1 = ResolveCachePath()
  RunModule(3)
ENDIF
RemmsSaveSession()
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RUN FileName$

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "message_base.bas"
INCLUDE "callers.bas"
INCLUDE "users.bas"
INCLUDE "login_flow.bas"
