INCLUDE "module_common.bas"
ModuleImage = 10
BufReserve = 4000
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"

AttachModule(10)
IF NOT LoadSystemMeta() THEN END
IF ActiveBase >= 0
  ReadBaseMeta(ActiveBase)
  OpenModem()
ELSE
  LoadDefaultBase()
ENDIF

FileName = DataDrive$
FileName =+ "MSGEDIT.TMP"
CLOSE #FileCh
OPEN #FileCh, 4, 0, FileName
INPUT #FileCh, ScratchText
INPUT #FileCh, SpecText
INPUT #FileCh, Q4
St = ERR()
IF St <> 1 OR ScratchText <> "MUTINREX EDIT 2" OR Q4 <> 10
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  PRINT #ModemCh; "EDITOR DRAFT ERROR"
ELIF SpecText = "EDIT"
  CLOSE #FileCh
  FileName = TextDrive$ : FileName =+ "fse.com"
  Q1 = ResolveCachePath()
  RunModule(8)
ELIF SpecText = "ABORT"
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName
  PRINT #ModemCh; "MESSAGE ABORTED"
ELSE
  INPUT #FileCh, Q5
  INPUT #FileCh, MessageNumberText
  INPUT #FileCh, SubjectText
  INPUT #FileCh, FromName
  INPUT #FileCh, ToName
  INPUT #FileCh, MsgLines
  IF SpecText <> "SAVE" OR Q5 < 0 OR Q5 > Msgs OR MsgLines < 1 OR MsgLines > 16
    St = 18
  ELSE
    FOR Q1 = 1 TO MsgLines
      INPUT #FileCh, ScratchText
      CommitStoreLine(Q1)
    NEXT Q1
    St = ERR()
  ENDIF
  CLOSE #FileCh
  FileName = DataDrive$
  FileName =+ "MSGEDIT.TMP"
  XIO 33, #FileCh, 0, 0, FileName
  IF St = 1 THEN CommitMessage(Q5) ELSE PRINT #ModemCh; "EDITOR DRAFT ERROR"
ENDIF

FileName = TextDrive$ : FileName =+ "message.com"
Q1 = ResolveCachePath()
RunModule(4)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "textio.bas"
INCLUDE "message_base.bas"
INCLUDE "user_stats.bas"
INCLUDE "message_commit.bas"
