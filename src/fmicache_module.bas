INCLUDE "module_common.bas"
ModuleImage = 14
BufReserve = 900
INCLUDE "module_env.bas"

AttachModule(14)
Q1 = CacheFmailInbound()
POKE RemmsSession + 329, 1
CLOSE #FileCh : OPEN #FileCh, 4, 0, "D1:SDX.ENV"
IF ERR() = 1 THEN POKE RemmsSession + 329, 2
CLOSE #FileCh
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RunModule(1)

INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "fmail_inbound_cache.bas"
