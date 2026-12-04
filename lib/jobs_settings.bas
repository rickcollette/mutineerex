' Scheduled maintenance settings shared by WFC, CONFIG, JOBS and FMAIL.
' JOBS.CFG is deliberately separate from BBS.CFG so adding jobs does not
' change the established board configuration record.

DIM JobSetting(7) WORD

FUNC DefaultJobSettings()
  JobSetting(0) = 0
  JobSetting(1) = 3
  JobSetting(2) = 0
  JobSetting(3) = 7              ' 1 messages, 2 files, 4 ExpressNet
  JobSetting(4) = 500            ' 0 compacts without rotating
  JobSetting(5) = 0
ENDFUNC

FUNC LoadJobSettings()
  LOCAL Code
  DefaultJobSettings()
  CLOSE #1
  OPEN #1, 4, 0, "D1:JOBS.CFG"
  Code = ERR()
  IF Code = 1
    INPUT #1, ScratchText
    IF ScratchText <> "MUTINREX JOBS 1"
      Code = 18
    ELSE
      INPUT #1, JobSetting(0)
      INPUT #1, JobSetting(1)
      INPUT #1, JobSetting(2)
      INPUT #1, JobSetting(3)
      INPUT #1, JobSetting(4)
      INPUT #1, JobSetting(5)
      Code = ERR()
      IF Code = 136 THEN Code = 1
    ENDIF
  ENDIF
  CLOSE #1
  IF Code <> 1 THEN DefaultJobSettings()
  RETURN Code
ENDFUNC

FUNC SaveJobSettings()
  LOCAL Code
  CLOSE #1
  OPEN #1, 8, 0, "D1:JOBS.CFG"
  Code = ERR()
  IF Code = 1
    PRINT #1; "MUTINREX JOBS 1"
    PRINT #1; JobSetting(0)
    PRINT #1; JobSetting(1)
    PRINT #1; JobSetting(2)
    PRINT #1; JobSetting(3)
    PRINT #1; JobSetting(4)
    PRINT #1; JobSetting(5)
    Code = ERR()
  ENDIF
  CLOSE #1
  RETURN Code
ENDFUNC

