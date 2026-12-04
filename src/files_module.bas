INCLUDE "module_common.bas"
ModuleImage = 5
' Binary transfers run in the XFER module (StartTransfer), which loads the
' native overlay over this image and then runs FILES again.
INCLUDE "files_module_env.bas"
INCLUDE "areas_runtime.bas"

AttachModule(5)
IF NOT LoadSystemMeta() THEN END
IF PEEK(RemmsSession + 348) = 16
  FinishTransfer()
  FileLoop(1)
ELSE
  FileLoop(0)
ENDIF
IF Lost
  SaveSystemMeta()
  FileName = TextDrive$ : FileName =+ "wfcload.com"
  Q1 = ResolveCachePath()
  RunModule(1)
ENDIF
FileName = TextDrive$ : FileName =+ "mainbbs.com"
Q1 = ResolveCachePath()
RunModule(3)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "files.bas"
INCLUDE "transfer.bas"
INCLUDE "user_stats.bas"
INCLUDE "file_loop.bas"
