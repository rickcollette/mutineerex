' Global A-Z FMail selection. Boards upgraded without FMBASE.CFG retain the
' legacy per-peer export mask until the sysop saves Message Bases / FMail.

FUNC LoadFmailBases()
  FOR B = 0 TO 25 : BasePresent(B) = BasePresent(B) & 1 : NEXT B
  JobSetting(6) = 0
  CLOSE #6 : OPEN #6, 4, 0, "D1:FMBASE.CFG"
  IF ERR() <> 1 THEN CLOSE #6 : RETURN 0
  INPUT #6, TempText
  IF TempText <> "MUTINREX FMBASE 1" THEN CLOSE #6 : RETURN 0
  INPUT #6, TempText
  St = ERR() : CLOSE #6
  IF St <> 1 OR LEN(TempText) <> 26 THEN RETURN 0
  FOR B = 0 TO 25
    Q1 = PEEK(ADR(TempText) + B + 1)
    IF Q1 = 89 OR Q1 = 49 THEN BasePresent(B) = BasePresent(B) + 2
  NEXT B
  JobSetting(6) = 1
  RETURN 1
ENDFUNC
