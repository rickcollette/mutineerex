' Minimal active-base path/metadata loader for cartridge-constrained MESSAGE.

FUNC BuildBasePaths()
  St = ResolveMessageArea(From)
  IF St <> 1
    MDF$ = "" : MIF$ = "" : FileName$ = ""
    IF St = 0 THEN St = 170 ELSE St = AreaError
    RETURN
  ENDIF
  T$ = STR$(AreaLevel)
  MDF$ = AreaPath$
  MDF$ =+ "MESSAGE.D"
  MDF$ =+ CHR$(65 + From)
  MDF$ =+ T$
  MIF$ = AreaPath$
  MIF$ =+ "MESSAGE.I"
  MIF$ =+ CHR$(65 + From)
  MIF$ =+ T$
  FileName$ = AreaPath$
  FileName$ =+ "MESSAGE.M"
  FileName$ =+ CHR$(65 + From)
  FileName$ =+ T$
ENDFUNC

FUNC ReadBaseMeta(K)
  From = K
  BuildBasePaths()
  IF St <> 1 THEN RETURN
  OPEN #FileCh, 4, 0, FileName$
  St = ERR()
  IF St = 1
    INPUT #FileCh, S$
    BaseName$ = S$[1, 32]
    INPUT #FileCh, S$
    BaseDesc$ = S$[1, 70]
    INPUT #FileCh, MSect
    INPUT #FileCh, MByte
    INPUT #FileCh, Msgs
    INPUT #FileCh, HMsg
    St = ERR()
    IF St = 136 THEN St = 1
  ENDIF
  CLOSE #FileCh
  IF St = 1 THEN ActiveBase = K
ENDFUNC
