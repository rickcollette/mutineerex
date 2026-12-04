' Minimal active-base path/metadata loader for cartridge-constrained MESSAGE.

FUNC BuildBasePaths()
  St = ResolveMessageArea(From)
  IF St <> 1
    MessageDataFile = "" : MessageIndexFile = "" : FileName = ""
    IF St = 0 THEN St = 170 ELSE St = AreaError
    RETURN
  ENDIF
  TempText = STR$(AreaLevel)
  MessageDataFile = AreaPath
  MessageDataFile =+ "MESSAGE.D"
  MessageDataFile =+ CHR$(65 + From)
  MessageDataFile =+ TempText
  MessageIndexFile = AreaPath
  MessageIndexFile =+ "MESSAGE.I"
  MessageIndexFile =+ CHR$(65 + From)
  MessageIndexFile =+ TempText
  FileName = AreaPath
  FileName =+ "MESSAGE.M"
  FileName =+ CHR$(65 + From)
  FileName =+ TempText
ENDFUNC

FUNC ReadBaseMeta(K)
  From = K
  BuildBasePaths()
  IF St <> 1 THEN RETURN
  OPEN #FileCh, 4, 0, FileName
  St = ERR()
  IF St = 1
    INPUT #FileCh, ScratchText
    BaseName = ScratchText[1, 32]
    INPUT #FileCh, ScratchText
    BaseDescription = ScratchText[1, 70]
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
