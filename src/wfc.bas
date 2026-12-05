INCLUDE "module_common.bas"
ModuleImage = 1
' WFC performs no buffered database work. Keep its heap buffer at 257 bytes
' and leave the recovered space as audited runtime/DLI headroom below the SDX
' cartridge.
BufReserve = 9600
INCLUDE "module_env.bas"
' Color display font: 1 KB at a 1 KB boundary, so 2 KB of storage.
INCLUDE "wfc_jobs.bas"

AttachModule(1)
InitializeClock()
IF NOT LoadSystemMeta() THEN END
CurrentApp = 1
NextApp = 1
RemmsSaveSession()
Q1 = WaitForCall()
IF Q1 = 0 THEN END
IF Q1 = 3
  CurrentApp = 11
  NextApp = 11
  RemmsSaveSession()
  FileName = TextDrive$ : FileName =+ "jobs.com"
  Q1 = ResolveCachePath()
  RunModule(11)
ENDIF
CurrentApp = 2
NextApp = 2
RemmsSaveSession()
FileName = TextDrive$ : FileName =+ "login.com"
Q1 = ResolveCachePath()
RunModule(2)

INCLUDE "clock.bas"
INCLUDE "clock_start.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "wfc_flow.bas"
