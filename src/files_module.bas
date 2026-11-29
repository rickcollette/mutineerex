INCLUDE "module_common.bas"
ModuleImage = 5
' Preserve $8900-$9C1F for the native XMODEM/YMODEM overlay.
BufReserve = 14132
INCLUDE "module_env.bas"
DIM Blk(131) BYTE
INCLUDE "areas_runtime.bas"
Q1 = USR(@BIND_AREA_STRINGS)

AttachModule(5)
IF NOT LoadSystemMeta() THEN END
FileLoop()
IF Lost
  SaveSystemMeta()
  FileName$ = "D1:wfc.com"
  Q1 = ResolveCachePath()
  RunModule(1)
ENDIF
FileName$ = "D1:mainbbs.com"
Q1 = ResolveCachePath()
RunModule(3)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "files.bas"
INCLUDE "transfer.bas"
INCLUDE "file_loop.bas"
