INCLUDE "module_common.bas"
ModuleImage = 16
' Runs one native file transfer for FILES, then returns to FILES. The
' overlay loads at $8900, above everything in this image (see xfer_run.bas).
INCLUDE "files_module_env.bas"

AttachModule(16)
POKE RemmsSession + 336, RunTransferRequest()
FileName = TextDrive$ : FileName =+ "files.com"
Q1 = ResolveCachePath()
RunModule(5)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "xfer_run.bas"
