' Small chain trampoline used by large maintenance modules. Loading this tiny
' image first releases their executable overlap before WFC.COM is loaded.
INCLUDE "settings.bas"
CLR
FileCh = 1
InitSettings()
CfgStatus = LoadSettings()
FileName$ = TextDrive$ : FileName$ =+ "wfc.com"
Q1 = ResolveCachePath()
RUN FileName$
PRINT "CAN'T RUN "; FileName$; ", ERROR "; ERR()
END

INCLUDE "ramcache.bas"
