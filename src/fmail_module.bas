INCLUDE "module_common.bas"
ModuleImage = 12
BufReserve = 3532
INCLUDE "module_env.bas"
DIM Blk(131) BYTE
INCLUDE "areas_runtime.bas"
INCLUDE "jobs_settings.bas"
INCLUDE "job_state.bas"
Q1 = USR(@BIND_AREA_STRINGS)

DIM Pkt(409) BYTE, Route(312) BYTE
DIM FPtr(207) WORD, FNode(7) WORD
DIM FMask(25) BYTE
DIM FmailPeers, PeerNode, PeerRemoteUser, PeerLocalUser
DIM FmailGood

AttachModule(12)
Q1 = LoadJobSettings()
Q1 = LoadJobState() : Q4 = JobSetting(7)
IF NOT LoadFmailHeader()
  PRINT "FMAIL DISABLED: INVALID D1:FMAIL.CFG"
  FmailGood = 0 : Q4 = 1
ELSE
  FmailGood = 1
  DiscoverBases()
  Q1 = LoadFmailBases()
  LoadFmailPointers()
  GRAPHICS 0
  POKE 82, 1
  PRINT CHR$(125); "Mutineer-eX ExpressNet FMail"
  PRINT "---------------------------"
  IF JobSetting(5) = 0
    PRINT "LOCAL NODE IS 0; SET IT IN CONFIG"
    FmailGood = 0 : Q4 = 1
  ELSE
    CLOSE #1 : OPEN #1, 4, 0, "D1:FMAIL.RUN"
    IF ERR() = 1
      INPUT #1, S$ : INPUT #1, Q6 : INPUT #1, Q5 : INPUT #1, Q4
    ELSE
      S$ = ""
    ENDIF
    CLOSE #1
    IF S$ <> "MUTINREX FMAILRUN 1"
      IF NOT FmailPrepareAll() THEN FmailGood = 0 : Q4 = 1
      SaveFmailPointers()
      Q6 = 1 : Q5 = -1
    ELSE
      IF Q5 = 2 AND LoadFmailPeer(Q6)
        FileName$ = DataDrive$ : FileName$ =+ "INCOMING.DAT"
        IF NOT FmailImport() THEN FmailGood = 0 : Q4 = 1
      ELIF Q5 = 0
        FmailGood = 0 : Q4 = 1
      ENDIF
      INC Q6 : Q5 = -1
    ENDIF
    IF Q6 <= FmailPeers
      CLOSE #1 : OPEN #1, 8, 0, "D1:FMAIL.RUN"
      PRINT #1; "MUTINREX FMAILRUN 1" : PRINT #1; Q6 : PRINT #1; Q5 : PRINT #1; Q4
      CLOSE #1
      FileName$ = TextDrive$ : FileName$ =+ "fmnet.com"
      Q1 = ResolveCachePath()
      RunModule(13)
    ENDIF
    XIO 33, #1, 0, 0, "D1:FMAIL.RUN"
  ENDIF
ENDIF
Q1 = SaveJobState(Q4 OR FmailGood = 0)
LocalMode = 0
FileName$ = TextDrive$ : FileName$ =+ "wfcload.com"
Q1 = ResolveCachePath()
RunModule(1)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "base_maintenance.bas"
INCLUDE "fmail_config.bas"
INCLUDE "fmail_bases.bas"
INCLUDE "fmail_packet.bas"
INCLUDE "fmail_import.bas"
