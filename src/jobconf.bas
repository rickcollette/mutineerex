' Standalone scheduled-job editor, kept out of CONFIG's tight EOS heap.
DIM ScratchText AS STRING(40)
DIM In$
DIM St, Status, K
INCLUDE "jobs_settings.bas"

GRAPHICS 0
POKE 82, 1
ScheduledJobsConfig()
POKE 82, 2
RUN "D1:config.com"

FUNC AskNumber(Current, Low, High)
  PRINT "CURRENT "; Current; ", RANGE "; Low; "-"; High; " >";
  INPUT ; In$
  IF In$ = "" THEN RETURN Current
  K = VAL(In$)
  IF K < Low OR K > High THEN RETURN Current
  RETURN K
ENDFUNC

INCLUDE "config_jobs.bas"
