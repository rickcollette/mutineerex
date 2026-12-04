' ====================================================================
' Callers log (CALLERS.DAT)
' ====================================================================
' CALLERS.DAT is made by INIT with empty sectors and used as a circular
' file: each caller is the lines "+", name, city, date, time, and "*"
' marks the end (CSect/CByte).  When a record doesn't fit at the end of
' the file it is written at the start.
' The records read back are kept in FromName (name), ToName (city), MessageDate

DIM NoteSect, NoteByte
' and MessageTime.

' Writes the record of the caller and the end marker; returns the error
FUNC WriteCaller()
  LOCAL Code
  PRINT #FileCh; "+"
  PRINT #FileCh; NameText
  PRINT #FileCh; AddressText
  PRINT #FileCh; NowDate
  PRINT #FileCh; NowTime
  Code = ERR()
  NOTE #FileCh, CSect, CByte
  PRINT #FileCh; "*"
  IF ERR() <> 1 THEN Code = ERR()
  RETURN Code
ENDFUNC

' Adds the caller to CALLERS.DAT and to the log
FUNC LogCaller()
  INC CallNo
  PRINT #ModemCh; "You are caller "; CallNo
  PRINT #ModemCh; "Saving name to disk."
  CLOSE #FileCh
  OPEN #FileCh, 12, 0, CallerDataFile
  NOTE #FileCh, NoteSect, NoteByte
  POINT #FileCh, CSect, CByte
  GetTime()
  IF WriteCaller() <> 1
    POINT #FileCh, NoteSect, NoteByte
    WriteCaller()
  ENDIF
  CLOSE #FileCh
  SaveSystemMeta()
  PrinterOwn()
  PRINT #LogCh; "LOGGED ON "; NameText; " FROM "; AddressText; " ON "; NowDate; " AT "; NowTime; ".  CALLER # "; CallNo; " SECTOR # "; CSect - NoteSect
  LogCheck()
ENDFUNC

