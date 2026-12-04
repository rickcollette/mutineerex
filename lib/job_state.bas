FUNC JobDateKey()
  RETURN Year * 512 + Month * 32 + Day
ENDFUNC

FUNC LoadJobState()
  JobSetting(6) = -1 : JobSetting(7) = 0
  CLOSE #1 : OPEN #1, 4, 0, "D1:JOBS.STA"
  St = ERR()
  IF St = 1
    INPUT #1, ScratchText
    IF ScratchText = "MUTINREX JOBSTATE 1"
      INPUT #1, JobSetting(6) : INPUT #1, JobSetting(7)
    ELSE
      St = 18
    ENDIF
  ENDIF
  CLOSE #1
  RETURN St
ENDFUNC

FUNC SaveJobState(Result)
  CLOSE #1 : OPEN #1, 8, 0, "D1:JOBS.STA"
  St = ERR()
  IF St = 1
    PRINT #1; "MUTINREX JOBSTATE 1"
    PRINT #1; JobDateKey()
    PRINT #1; Result
    St = ERR()
  ENDIF
  CLOSE #1
  JobSetting(6) = JobDateKey() : JobSetting(7) = Result
  RETURN St
ENDFUNC
