INCLUDE "module_common.bas"
ModuleImage = 8
BufReserve = 2300
INCLUDE "module_env.bas"

AttachModule(8)
IF NOT LoadEditorDraft()
  PRINT #ModemCh; "EDITOR DRAFT ERROR"
  FileName$ = DataDrive$
  FileName$ =+ "MSGEDIT.TMP"
  CloseModem()
  CLOSE #FileCh
  XIO 33, #FileCh, 0, 0, FileName$
  OpenModem()
ELSE
  Q1 = 0
  IF AMode OR LocalMode
    Q1 = FullScreenEditor()
  ELSE
    Q1 = LineEditor()
  ENDIF
  IF Lost THEN Q1 = 0
  IF NOT SaveEditorDraft(Q1) THEN PRINT #ModemCh; "EDITOR SAVE ERROR"
ENDIF
FileName$ = TextDrive$
IF NextApp = 9 THEN FileName$ =+ "mail.com" ELSE FileName$ =+ "msgsave.com"
Q1 = ResolveCachePath()
IF NextApp = 9 THEN RunModule(9) ELSE RunModule(10)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "modem.bas"
INCLUDE "chat.bas"
INCLUDE "fse_editor.bas"
INCLUDE "fse_line_editor.bas"
