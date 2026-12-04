' Small scheduler reader kept separate so WFC does not carry the complete
' CONFIG/JOBS settings editor and FMail identity code.
DIM WfcJob(4) WORD              ' enabled, hour, minute, flags, last date

FUNC LoadWfcJobs()
  WfcJob(0) = 0 : WfcJob(1) = 3 : WfcJob(2) = 0 : WfcJob(3) = 7
  WfcJob(4) = -1
  CLOSE #1 : OPEN #1, 4, 0, "D1:JOBS.CFG"
  IF ERR() = 1
    INPUT #1, ScratchText
    IF ScratchText = "MUTINREX JOBS 1"
      INPUT #1, WfcJob(0) : INPUT #1, WfcJob(1)
      INPUT #1, WfcJob(2) : INPUT #1, WfcJob(3)
    ENDIF
  ENDIF
  CLOSE #1 : OPEN #1, 4, 0, "D1:JOBS.STA"
  IF ERR() = 1
    INPUT #1, ScratchText
    IF ScratchText = "MUTINREX JOBSTATE 1" THEN INPUT #1, WfcJob(4)
  ENDIF
  CLOSE #1
ENDFUNC

FUNC WfcJobDate()
  RETURN Year * 512 + Month * 32 + Day
ENDFUNC

FUNC MarkWfcJob()
  CLOSE #1 : OPEN #1, 8, 0, "D1:JOBS.STA"
  IF ERR() = 1
    PRINT #1; "MUTINREX JOBSTATE 1"
    PRINT #1; WfcJobDate()
    PRINT #1; 1
  ENDIF
  CLOSE #1
  WfcJob(4) = WfcJobDate()
ENDFUNC
