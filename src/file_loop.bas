' FILES - controlled-file command loop.  X returns to MAINBBS.

' Resumed is nonzero when FILES returns from a transfer: the caller keeps
' the category and goes straight back to the prompt.
FUNC FileLoop(Resumed)
  IF NOT Resumed
    FileCategory = 0
    FileName = TextDrive$ : FileName =+ "FILEM"
    ShowTextFile()
    TempText = ""
    FileCategoryName()
    PRINT #ModemCh; "CATEGORY: "; TempText
  ENDIF
  DO
    IF Lost OR Bye THEN RETURN
    OpenModem()
    PRINT #ModemCh; "FILE >";
    Il = 120
    GLine()
    IF LineText <> ""
      Q1 = PEEK(ADR(LineText) + 1)
      IF Q1 >= 97 THEN Q1 = Q1 - 32
      IF Q1 = 88 THEN RETURN
      IF Q1 = 63
        FileName = TextDrive$ : FileName =+ "FILEM" : ShowTextFile()
      ELIF Q1 = 68
        Download()
      ELIF Q1 = 70 OR Q1 = 73
        ListFiles()
      ELIF Q1 = 74
        ChangeFileCategory()
      ELIF Q1 = 85
        Upload()
      ELIF Q1 = 86
        DeleteFile()
      ELSE
        PRINT #ModemCh; "FILE COMMAND?  TYPE ? FOR MENU"; CHR$(ControlChar(0))
      ENDIF
    ENDIF
  LOOP
ENDFUNC
