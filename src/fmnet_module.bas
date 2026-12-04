INCLUDE "module_common.bas"
ModuleImage = 13
' Reserve the top of RAM for the native XMODEM overlay at $8900-$9C1F.
' FMNET no longer stages packets in BASIC memory.
BufReserve = 14000
INCLUDE "module_env.bas"
INCLUDE "jobs_settings.bas"

DIM Route(312) BYTE
DIM FPtr(207) WORD, FNode(7) WORD
DIM FMask(25) BYTE
DIM FmailPeers, PeerNode, PeerRemoteUser, PeerLocalUser
DIM FmailGood, FmailUploadGood

AttachModule(13)
Q1 = LoadJobSettings()
FmailGood = LoadFmailHeader()
IF FmailGood
  CLOSE #1 : OPEN #1, 4, 0, "D1:FMAIL.RUN"
  IF ERR() = 1
    INPUT #1, ScratchText : INPUT #1, Q6 : INPUT #1, Q5 : INPUT #1, Q4
  ENDIF
  CLOSE #1
  IF ScratchText = "MUTINREX FMAILRUN 1" AND LoadFmailPeer(Q6)
    PRINT "EXPRESSNET UPLOAD TO NODE "; PeerNode
    FmailUploadGood = FmailUploadPeer()
    IF NOT FmailUploadGood THEN Q4 = 1
    PRINT "EXPRESSNET DOWNLOAD FROM NODE "; PeerNode
    FmailGood = FmailCallPeer()
    IF NOT FmailGood THEN Q4 = 1
    CLOSE #1 : OPEN #1, 8, 0, "D1:FMAIL.RUN"
    PRINT #1; "MUTINREX FMAILRUN 1" : PRINT #1; Q6 : PRINT #1; FmailGood : PRINT #1; Q4
    CLOSE #1
  ELSE
    FmailGood = 0
  ENDIF
ENDIF
LocalMode = 0
FileName = TextDrive$ : FileName =+ "fmail.com"
Q1 = ResolveCachePath()
RunModule(12)

INCLUDE "clock.bas"
INCLUDE "remms.bas"
INCLUDE "module_support.bas"
INCLUDE "fmail_config.bas"
INCLUDE "fmail_transport.bas"
