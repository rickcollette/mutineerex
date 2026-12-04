' Resolve a configured source path through the explicit RAM-cache manifest.
' RDCONF keeps the active caller-session modules and screens from the SYSTEM
' path selected; WFCLOAD is cached, while WFC, configuration, jobs and doors
' stay on disk by default.
' FileName enters as the disk path.  It changes to O:<basename> only when
' that exact source is selected.  A selected file that failed to copy therefore
' fails visibly on O: instead of silently falling back to disk.
FUNC CachePathMatches()
  LOCAL K, A, B
  IF LEN(TempText) <> LEN(FileName) THEN RETURN 0
  FOR K = 1 TO LEN(TempText)
    A = PEEK(ADR(TempText) + K)
    B = PEEK(ADR(FileName) + K)
    IF A >= 97 AND A <= 122 THEN A = A - 32
    IF B >= 97 AND B <= 122 THEN B = B - 32
    IF A <> B THEN RETURN 0
  NEXT K
  RETURN 1
ENDFUNC

FUNC ResolveCachePath()
  LOCAL Code, P, K, C, ManifestVersion
  IF NOT StartOption(2) THEN RETURN 0
  CLOSE #FileCh
  OPEN #FileCh, 4, 0, "D1:RAMCACHE.CFG"
  Code = ERR()
  IF Code <> 1 THEN CLOSE #FileCh : RETURN 0
  INPUT #FileCh, ScratchText
  Code = ERR()
  IF ScratchText = "MUTINREX RAMCACHE 2" THEN ManifestVersion = 2
  IF ScratchText = "MUTINREX RAMCACHE 1" THEN ManifestVersion = 1
  IF Code <> 1 OR ManifestVersion = 0 THEN CLOSE #FileCh : RETURN 0
  DO
    INPUT #FileCh, ScratchText
    Code = ERR()
    IF Code <> 1 THEN EXIT
    TempText = ScratchText
    P = INSTR(ScratchText, "|")
    IF ManifestVersion = 2 AND P > 1 AND P < LEN(ScratchText)
      TempText = ScratchText[1, P - 1]
    ENDIF
    IF CachePathMatches()
      CLOSE #FileCh
      IF ManifestVersion = 2 AND P > 1 AND P < LEN(ScratchText)
        FileName = ScratchText[P + 1, LEN(ScratchText) - P]
        RETURN 1
      ENDIF
      ' Version 1 compatibility: infer the old implicit destination.
      P = 0
      FOR K = 1 TO LEN(FileName)
        C = PEEK(ADR(FileName) + K)
        IF C = 58 OR C = 47 OR C = 92 OR C = 62 THEN P = K
      NEXT K
      IF P > 0 AND P < LEN(FileName)
        ScratchText = FileName[P + 1, LEN(FileName) - P]
        ' SDX exposes its lettered RAM drive through the D: CIO handler.
        ' EOS instead needs REMMS's native O: CIO bridge.
        OPEN #FileCh, 4, 0, "D1:SDX.ENV"
        Code = ERR()
        CLOSE #FileCh
        IF Code = 1
          FileName = "DO:"
        ELSE
          FileName = "O:"
        ENDIF
        FileName =+ ScratchText
        RETURN 1
      ENDIF
      RETURN 0
    ENDIF
  LOOP
  CLOSE #FileCh
  RETURN 0
ENDFUNC
