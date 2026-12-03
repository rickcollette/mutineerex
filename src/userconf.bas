' ====================================================================
' USERCONF - user-account administration split from CONFIG
' ====================================================================

INCLUDE "settings.bas"

DIM Status, Count, Found, UserLevel, Value, CSect, CByte
DIM Uploads, Downloads, MessagesSent, MessagesReceived, NewLevel
DIM In$, F$, S$, T$, Name$, FullName$, City$, Pass$, LastDate$, LastTime$, BaseDesc$
DIM Target$, NewName$, OldName$, NewFullName$, NewCity$, NewPass$

Status = USR(@BIND_USERCONF_STRINGS)
InitSettings()
Status = LoadSettings()

GRAPHICS 0
POKE 82, 1
IF Status <> 1
  PRINT "ERROR "; Status; " READING CONFIGURATION"
  PRINT "USER EDITOR NEEDS A VALID BBS.CFG"
  PAUSE 120
ELSE
  UserEditor()
ENDIF
RUN "D1:config.com"
END

INCLUDE "config_common.bas"
INCLUDE "config_users.bas"
