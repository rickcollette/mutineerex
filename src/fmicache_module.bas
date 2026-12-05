INCLUDE "module_common.bas"
ModuleImage = 14
BufReserve = 900
INCLUDE "module_env.bas"

AttachModule(14)
Q1 = CacheFmailInbound()
' 2 = SpartaDOS X (value 1 is retired and no longer used).
POKE RemmsSession + 329, 2
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RunModule(1)

INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "fmail_inbound_cache.bas"
