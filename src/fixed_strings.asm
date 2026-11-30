; Compact string storage for the BBS.
;
; exBASIC normally allocates 256 bytes on the first assignment to every
; string variable.  AMIS has known field limits (the original BASIC used
; DIM L$(120), NAME$(40), MSGNO$(4), and so on), so point the variables at
; buffers sized for those limits.  The BASIC code still uses ordinary
; string assignment, comparison, INPUT/PRINT and ADR operations.

        .export BIND_FIXED_STRINGS, REMMS_CALL0, REMMS_CALL1, REMMS_NATIVE_CALL0
        .export FIXED_STRING_SCRATCH

        .import fb_str_SYSOPNAME, fb_str_MODEMINIT
        .import fb_str_DATADRIVE, fb_str_MSGDRIVE
        .import fb_str_TEXTDRIVE, fb_str_FILEDRIVE
        .import fb_str_CFGFILE, fb_str_CFGTAG
        .import fb_str_L, fb_str_S, fb_str_T, fb_str_SPEC
        .import fb_str_NAME, fb_str_ADDR, fb_str_PROMPT, fb_str_PEERUPLOAD
        .import fb_str_NOWDATE, fb_str_NOWTIME
        .import fb_str_MSGNO, fb_str_SUBJ, fb_str_MARKER
        .import fb_str_MDATE, fb_str_MTIME
        .import fb_str_FROM, fb_str_TOWHO, fb_str_FILENAME
        .import fb_str_BASENAME, fb_str_BASEDESC, fb_str_CTRLMSG
        .import fb_str_MIF, fb_str_MDF, fb_str_CDF
        .import fb_str_USERFILE, fb_str_SYSTEMFILE, fb_str_USERPASS
        .import fb_var_STARTOPTION, fb_var_CONTROLCHAR

; Point each exBASIC string variable at its fixed buffer and make it empty.
; A table plus one loop is ~300 bytes smaller than unrolled stores, which
; matters to WFC's EOS-cartridge heap (HEAPA is page aligned after the code).
;
; DIM'd arrays live on the exBASIC heap, which in FILES starts above $8900
; where the transfer overlay loads. The small arrays that must survive a
; transfer are repointed at fixed storage below FIXED_STRING_SCRATCH; this
; runs after their DIM, and the loop below clears them.
        .code
.proc BIND_FIXED_STRINGS
        ldx     #0
@next:  lda     bind_table,x            ; variable slot
        sta     @lo+1
        clc
        adc     #1
        sta     @hi+1
        lda     bind_table+1,x
        sta     @lo+2
        adc     #0
        sta     @hi+2
        lda     bind_table+2,x          ; buffer
        sta     @clr+1
@lo:    sta     $FFFF
        lda     bind_table+3,x
        sta     @clr+2
@hi:    sta     $FFFF
        lda     #0
@clr:   sta     $FFFF                   ; empty string: length byte is zero
        inx
        inx
        inx
        inx
        cpx     #bind_table_end - bind_table
        bne     @next
        ldx     #arr_end - arr_startoption - 1
@zero:  sta     arr_startoption,x       ; A is still zero
        dex
        bpl     @zero
        ldx     #0
        rts
.endproc

bind_table:
        .word   fb_str_SYSOPNAME,   buf_sysopname
        .word   fb_str_MODEMINIT,   buf_modeminit
        .word   fb_str_DATADRIVE,   buf_datadrive
        .word   fb_str_MSGDRIVE,    buf_msgdrive
        .word   fb_str_TEXTDRIVE,   buf_textdrive
        .word   fb_str_FILEDRIVE,   buf_filedrive
        .word   fb_str_CFGFILE,     buf_cfgfile
        .word   fb_str_CFGTAG,      buf_cfgtag
        .word   fb_str_L,           buf_l
        .word   fb_str_S,           buf_s
        .word   fb_str_T,           buf_t
        .word   fb_str_SPEC,        buf_spec
        .word   fb_str_NAME,        buf_name
        .word   fb_str_ADDR,        buf_addr
        .word   fb_str_PROMPT,      buf_prompt
        .word   fb_str_PEERUPLOAD,  buf_peerupload
        .word   fb_str_NOWDATE,     buf_nowdate
        .word   fb_str_NOWTIME,     buf_nowtime
        .word   fb_str_MSGNO,       buf_msgno
        .word   fb_str_SUBJ,        buf_subj
        .word   fb_str_MARKER,      buf_marker
        .word   fb_str_MDATE,       buf_mdate
        .word   fb_str_MTIME,       buf_mtime
        .word   fb_str_FROM,        buf_from
        .word   fb_str_TOWHO,       buf_towho
        .word   fb_str_FILENAME,    buf_filename
        .word   fb_str_BASENAME,    buf_basename
        .word   fb_str_BASEDESC,    buf_basedesc
        .word   fb_str_CTRLMSG,     buf_ctrlmsg
        .word   fb_str_MIF,         buf_mif
        .word   fb_str_MDF,         buf_mdf
        .word   fb_str_CDF,         buf_cdf
        .word   fb_str_USERFILE,    buf_userfile
        .word   fb_str_SYSTEMFILE,  buf_systemfile
        .word   fb_str_USERPASS,    buf_userpass
        .word   fb_var_STARTOPTION, arr_startoption
        .word   fb_var_CONTROLCHAR, arr_controlchar
bind_table_end:

; REMMS 1.10 deliberately publishes the Atari BASIC USR convention: its
; entry points pull an argument count and arguments from the CPU stack and
; return the 16-bit value in FR0.  exBASIC instead pushes only its 16-bit
; arguments and expects A/X.  These two small thunks translate the calling
; convention without changing the public REMMS ABI or any EOS driver.
FR0 = $00D4

.proc REMMS_CALL0
        pla                         ; target high
        sta     remms_call_target+2
        pla                         ; target low
        sta     remms_call_target+1
        lda     #>(remms_return-1)
        pha
        lda     #<(remms_return-1)
        pha
        lda     #0                  ; Atari BASIC argument count
        pha
        jmp     remms_call_target
.endproc

.proc REMMS_CALL1
        pla                         ; value high
        sta     remms_value+1
        pla                         ; value low
        sta     remms_value
        pla                         ; target high
        sta     remms_call_target+2
        pla                         ; target low
        sta     remms_call_target+1
        lda     #>(remms_return-1)
        pha
        lda     #<(remms_return-1)
        pha
        lda     remms_value         ; Atari BASIC pushes low, high, count
        pha
        lda     remms_value+1
        pha
        lda     #1
        pha
        jmp     remms_call_target
.endproc

; REMMS's transfer service table is a native 6502 jump table rather than the
; public Atari BASIC USR ABI. exBASIC still passes the target on its stack, so
; remove that argument and call the selected entry without an argument-count
; byte. The service returns normally to this thunk.
.proc REMMS_NATIVE_CALL0
        pla                         ; target high
        sta     remms_native_target+2
        pla                         ; target low
        sta     remms_native_target+1
remms_native_target:
        jsr     $ffff
        ldx     #0
        rts
.endproc

remms_call_target:
        jmp     $FFFF

remms_return:
        lda     FR0
        ldx     FR0+1
        rts

remms_value:   .word 0

; One length byte followed by the maximum number of characters.
; HEAPA is below EXB_FREE, so FRE() automatically excludes these buffers.
;
; FILES and FMNET load the native transfer overlay at $8900-$9C1F, over the
; top of their own HEAPA. Everything a transfer must preserve comes first;
; only per-command scratch (L$, S$, T$, Spec$, then the area-path work
; buffers linked after this file) may extend past $8900. tools/build.py
; audits FIXED_STRING_SCRATCH <= $8900 for every overlay-loading module.
        .segment "HEAPA"
buf_sysopname:  .res 41         ; 40
buf_modeminit:  .res 81         ; 80
buf_datadrive:  .res 31         ; 30
buf_msgdrive:   .res 31         ; 30
buf_textdrive:  .res 31         ; 30
buf_filedrive:  .res 31         ; 30
buf_cfgfile:    .res 17         ; 16
buf_cfgtag:     .res 15         ; MUTINREX CFG 1 (14)
buf_name:       .res 41         ; 40
buf_addr:       .res 41         ; 40
buf_prompt:     .res 46         ; 45
buf_peerupload: .res 41         ; 40, ExpressNet upload dial command
buf_nowdate:    .res 11         ; MM/DD/YYYY
buf_nowtime:    .res 9          ; HH:MM:SS
buf_msgno:      .res 5          ; 4 digits
buf_subj:       .res 34         ; 33
buf_marker:     .res 2          ; + or *
buf_mdate:      .res 11         ; MM/DD/YYYY
buf_mtime:      .res 9          ; HH:MM:SS
buf_from:       .res 41         ; 40
buf_towho:      .res 41         ; 40
buf_filename:   .res 65         ; 30-char drive/folder + 12-char name
buf_basename:   .res 33         ; 32
buf_basedesc:   .res 71         ; 70
buf_ctrlmsg:    .res 47         ; original CTRL$(46)
buf_mif:        .res 49         ; message index path
buf_mdf:        .res 49         ; message data path
buf_cdf:        .res 49         ; callers path
buf_userfile:   .res 49         ; users path
buf_systemfile: .res 49         ; system metadata path
buf_userpass:   .res 7          ; PASSWORD,LEVEL while reading
arr_startoption: .res 3         ; StartOption(2) BYTE
arr_controlchar: .res 3         ; ControlChar(2) BYTE
arr_end:
; Per-command scratch: nothing here survives a native transfer.
FIXED_STRING_SCRATCH:
buf_l:          .res 121        ; 120, original L$
buf_s:          .res 256        ; unrestricted disk/work input
buf_t:          .res 121        ; 120, original TEMP$
buf_spec:       .res 121        ; command number list
