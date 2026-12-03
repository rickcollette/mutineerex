' ====================================================================
' Scheduled maintenance timing and job selection
' ====================================================================

FUNC SetJobOnOff(Flag)
  IF Flag THEN S$ = "ON" ELSE S$ = "OFF"
ENDFUNC

FUNC UpperJobInput()
  LOCAL I, C
  FOR I = 1 TO LEN(In$)
    C = PEEK(ADR(In$) + I)
    IF C >= 97 AND C <= 122 THEN POKE ADR(In$) + I, C - 32
  NEXT I
ENDFUNC

FUNC ScheduledJobsConfig()
  LOCAL C
  LoadJobSettings()
  DO
    CLS
    PRINT "       SCHEDULED JOBS"
    PRINT "       --------------"
    SetJobOnOff(JobSetting(0)) : PRINT " 1 SCHEDULER  "; S$
    PRINT " 2 HOUR       "; JobSetting(1)
    PRINT " 3 MINUTE     "; JobSetting(2)
    SetJobOnOff(JobSetting(3) & 1) : PRINT " 4 MESSAGES   "; S$
    SetJobOnOff(JobSetting(3) & 2) : PRINT " 5 FILE INDEX "; S$
    SetJobOnOff(JobSetting(3) & 4) : PRINT " 6 FMAIL      "; S$
    PRINT " 7 KEEP MSGS  "; JobSetting(4)
    PRINT
    PRINT " S SAVE  X BACK"
    PRINT "SETTING >";
    INPUT ; In$
    UpperJobInput()
    C = VAL(In$)
    IF In$ = "S"
      Status = SaveJobSettings()
      IF Status = 1 THEN PRINT "SCHEDULE SAVED" ELSE PRINT "SAVE ERROR "; Status
      PAUSE 90
    ELIF In$ = "X"
      RETURN
    ELIF C = 1
      JobSetting(0) = NOT JobSetting(0)
    ELIF C = 2
      JobSetting(1) = AskNumber(JobSetting(1), 0, 23)
    ELIF C = 3
      JobSetting(2) = AskNumber(JobSetting(2), 0, 59)
    ELIF C >= 4 AND C <= 6
      IF C = 4 THEN Status = 1
      IF C = 5 THEN Status = 2
      IF C = 6 THEN Status = 4
      JobSetting(3) = JobSetting(3) ! Status
    ELIF C = 7
      JobSetting(4) = AskNumber(JobSetting(4), 0, 9999)
    ENDIF
  LOOP
ENDFUNC
