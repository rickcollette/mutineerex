' Small chain trampoline used by large maintenance modules. Loading this tiny
' image first releases their executable overlap before WFC.COM is loaded.
CLR
FileName$ = "D1:wfc.com"
RUN FileName$
PRINT "CAN'T RUN "; FileName$; ", ERROR "; ERR()
END
