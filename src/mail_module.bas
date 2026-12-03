INCLUDE "module_common.bas"
ModuleImage = 9
BufReserve = 4000
INCLUDE "module_env.bas"

AttachModule(9)
IF NOT LoadSystemMeta() THEN END
Q1 = ResumeMailEditor()
IF NOT Lost THEN MailLoop()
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
INCLUDE "user_stats.bas"
INCLUDE "mail.bas"
