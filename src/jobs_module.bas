INCLUDE "module_common.bas"
ModuleImage = 11
BufReserve = 2600
INCLUDE "module_env.bas"
INCLUDE "areas_runtime.bas"
INCLUDE "jobs_settings.bas"
INCLUDE "job_state.bas"
Q1 = USR(@BIND_AREA_STRINGS)

DIM JobRec(39) BYTE
DIM JobOk, JobCount

AttachModule(11)
IF Year = 0 THEN St = ClockFromEOS()
GRAPHICS 0
POKE 82, 1
PRINT CHR$(125); "Mutineer-eX Scheduled Jobs"
PRINT "----------------------------"
Q1 = LoadJobSettings()
JobOk = 1
IF JobSetting(3) & 1 THEN IF NOT MaintainMessageBases() THEN JobOk = 0
IF JobSetting(3) & 2 THEN IF NOT RebuildFileIndex() THEN JobOk = 0
IF JobSetting(3) & 4
  Q1 = SaveJobState(JobOk = 0)
  FileName$ = TextDrive$ : FileName$ =+ "fmail.com"
  Q1 = ResolveCachePath()
  RunModule(12)
ENDIF
Q1 = SaveJobState(JobOk = 0)
PRINT
IF JobOk THEN PRINT "ALL SCHEDULED JOBS COMPLETE" ELSE PRINT "ONE OR MORE JOBS FAILED"
PAUSE 60
LocalMode = 0
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RunModule(1)

INCLUDE "clock.bas"
INCLUDE "clock_start.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "base_maintenance.bas"
INCLUDE "job_runner.bas"
