; Compact string storage for the BBS.
;
; exBASIC infers capacities when it can prove a maximum, but unknown writes
; and call boundaries can retain the legacy 255-character fallback. These
; bindings give shared strings explicit static storage and capacities based
; on their field limits. The BASIC code still uses ordinary string operations.

        .export BIND_FIXED_STRINGS, REMMS_CALL0, REMMS_CALL1, REMMS_NATIVE_CALL0
        .export FIXED_STRING_SCRATCH
.ifdef FILES_FIXED_STRINGS
        .export BIND_FILES_BUFFER
        .import eb_var_BUF
.endif

        .import eb_str_SYSOPNAME, eb_str_MODEMINIT
        .import eb_str_DATADRIVE, eb_str_MSGDRIVE
        .import eb_str_TEXTDRIVE, eb_str_FILEDRIVE
        .import eb_str_CFGFILE, eb_str_CFGTAG
        .import eb_str_L, eb_str_S, eb_str_T
        .import eb_str_NAME, eb_str_ADDR, eb_str_PROMPT
        .import eb_str_NOWDATE, eb_str_NOWTIME
        .import eb_str_FILENAME
        .import eb_str_BASENAME, eb_str_BASEDESC, eb_str_CTRLMSG
        .import eb_str_USERFILE, eb_str_SYSTEMFILE
        .import eb_var_STARTOPTION, eb_var_CONTROLCHAR

.ifndef FILES_FIXED_STRINGS
        .import eb_str_SPEC, eb_str_PEERUPLOAD
        .import eb_str_MSGNO, eb_str_SUBJ, eb_str_MARKER
        .import eb_str_MDATE, eb_str_MTIME, eb_str_FROM, eb_str_TOWHO
        .import eb_str_MIF, eb_str_MDF, eb_str_CDF, eb_str_USERPASS
.endif

; Point each exBASIC string variable at its fixed buffer, install the 1.2
; capacity byte immediately before its length, and make it empty. A table
; plus one loop is ~300 bytes smaller than unrolled stores, which
; matters to WFC's heap below the SDX cartridge (HEAPA is page aligned after the code).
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
        sec
        sbc     #1
        sta     @cap+1
        lda     bind_table+3,x
        sta     @clr+2
@hi:    sta     $FFFF
        sbc     #0
        sta     @cap+2
        lda     bind_table+4,x          ; capacity
@cap:   sta     $FFFF
        lda     #0
@clr:   sta     $FFFF                   ; empty string: length byte is zero
        txa
        clc
        adc     #5
        tax
        cpx     #bind_table_end - bind_table
        bne     @next
        lda     #<arr_startoption
        sta     eb_var_STARTOPTION
        lda     #>arr_startoption
        sta     eb_var_STARTOPTION+1
        lda     #<arr_controlchar
        sta     eb_var_CONTROLCHAR
        lda     #>arr_controlchar
        sta     eb_var_CONTROLCHAR+1
        lda     #0
        ldx     #arr_end - arr_startoption - 1
@zero:  sta     arr_startoption,x       ; A is still zero
        dex
        bpl     @zero
        ldx     #0
        rts
.endproc

bind_table:
        .word   eb_str_SYSOPNAME,   buf_sysopname
        .byte   40
        .word   eb_str_MODEMINIT,   buf_modeminit
        .byte   80
        .word   eb_str_DATADRIVE,   buf_datadrive
        .byte   30
        .word   eb_str_MSGDRIVE,    buf_msgdrive
        .byte   30
        .word   eb_str_TEXTDRIVE,   buf_textdrive
        .byte   30
        .word   eb_str_FILEDRIVE,   buf_filedrive
        .byte   30
        .word   eb_str_CFGFILE,     buf_cfgfile
        .byte   16
        .word   eb_str_CFGTAG,      buf_cfgtag
        .byte   14
        .word   eb_str_L,           buf_l
.ifdef FILES_FIXED_STRINGS
        .byte   120
        .word   eb_str_S,           buf_s
        .byte   80
        .word   eb_str_T,           buf_t
        .byte   48
.else
        .byte   120
        .word   eb_str_S,           buf_s
        .byte   255
        .word   eb_str_T,           buf_t
        .byte   120
        .word   eb_str_SPEC,        buf_spec
        .byte   120
.endif
        .word   eb_str_NAME,        buf_name
        .byte   40
        .word   eb_str_ADDR,        buf_addr
        .byte   40
        .word   eb_str_PROMPT,      buf_prompt
        .byte   45
.ifndef FILES_FIXED_STRINGS
        .word   eb_str_PEERUPLOAD,  buf_peerupload
        .byte   40
.endif
        .word   eb_str_NOWDATE,     buf_nowdate
        .byte   10
        .word   eb_str_NOWTIME,     buf_nowtime
        .byte   8
.ifndef FILES_FIXED_STRINGS
        .word   eb_str_MSGNO,       buf_msgno
        .byte   4
        .word   eb_str_SUBJ,        buf_subj
        .byte   33
        .word   eb_str_MARKER,      buf_marker
        .byte   1
        .word   eb_str_MDATE,       buf_mdate
        .byte   10
        .word   eb_str_MTIME,       buf_mtime
        .byte   8
        .word   eb_str_FROM,        buf_from
        .byte   40
        .word   eb_str_TOWHO,       buf_towho
        .byte   40
.endif
        .word   eb_str_FILENAME,    buf_filename
        .byte   64
        .word   eb_str_BASENAME,    buf_basename
        .byte   32
        .word   eb_str_BASEDESC,    buf_basedesc
        .byte   70
        .word   eb_str_CTRLMSG,     buf_ctrlmsg
        .byte   46
.ifndef FILES_FIXED_STRINGS
        .word   eb_str_MIF,         buf_mif
        .byte   48
        .word   eb_str_MDF,         buf_mdf
        .byte   48
        .word   eb_str_CDF,         buf_cdf
        .byte   48
.endif
        .word   eb_str_USERFILE,    buf_userfile
        .byte   48
        .word   eb_str_SYSTEMFILE,  buf_systemfile
        .byte   48
.ifndef FILES_FIXED_STRINGS
        .word   eb_str_USERPASS,    buf_userpass
        .byte   12
.endif
bind_table_end:

; REMMS 1.10 deliberately publishes the Atari BASIC USR convention: its
; entry points pull an argument count and arguments from the CPU stack and
; return the 16-bit value in FR0.  exBASIC instead pushes only its 16-bit
; arguments and expects A/X.  These two small thunks translate the calling
; convention without changing the public REMMS ABI or any R: driver.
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

.ifdef FILES_FIXED_STRINGS
.proc BIND_FILES_BUFFER
        lda     #<buf_files
        sta     eb_var_BUF
        lda     #>buf_files
        sta     eb_var_BUF+1
        ldx     #0
        rts
.endproc
.endif

remms_call_target:
        jmp     $FFFF

remms_return:
        lda     FR0
        ldx     FR0+1
        rts

remms_value:   .word 0

; One capacity byte, one length byte, then the maximum characters. Persistent
; values go in DATA so overlay-loading modules keep them below $8900 even
; when 1.2.x places relocatable globals and frames later in the image.
;
; FILES and FMNET load the native transfer overlay at $8900-$9C1F, over the
; top of their own HEAPA. Everything a transfer must preserve comes first;
; only per-command scratch (L$, S$, T$, Spec$, then the area-path work
; buffers linked after this file) may extend past $8900. tools/build.py
; audits FIXED_STRING_SCRATCH <= $8900 for every overlay-loading module.
        .segment "DATA"
        .res 1
buf_sysopname:  .res 41         ; 40
        .res 1
buf_modeminit:  .res 81         ; 80
        .res 1
buf_datadrive:  .res 31         ; 30
        .res 1
buf_msgdrive:   .res 31         ; 30
        .res 1
buf_textdrive:  .res 31         ; 30
        .res 1
buf_filedrive:  .res 31         ; 30
        .res 1
buf_cfgfile:    .res 17         ; 16
        .res 1
buf_cfgtag:     .res 15         ; MUTINREX CFG 1 (14)
        .res 1
buf_name:       .res 41         ; 40
        .res 1
buf_addr:       .res 41         ; 40
        .res 1
buf_prompt:     .res 46         ; 45
        .res 1
.ifndef FILES_FIXED_STRINGS
buf_peerupload: .res 41         ; 40, ExpressNet upload dial command
        .res 1
.endif
buf_nowdate:    .res 11         ; MM/DD/YYYY
        .res 1
buf_nowtime:    .res 9          ; HH:MM:SS
        .res 1
.ifndef FILES_FIXED_STRINGS
buf_msgno:      .res 5          ; 4 digits
        .res 1
buf_subj:       .res 34         ; 33
        .res 1
buf_marker:     .res 2          ; + or *
        .res 1
buf_mdate:      .res 11         ; MM/DD/YYYY
        .res 1
buf_mtime:      .res 9          ; HH:MM:SS
        .res 1
buf_from:       .res 41         ; 40
        .res 1
buf_towho:      .res 41         ; 40
        .res 1
.endif
buf_filename:   .res 65         ; 30-char drive/folder + 12-char name
        .res 1
buf_basename:   .res 33         ; 32
        .res 1
buf_basedesc:   .res 71         ; 70
        .res 1
buf_ctrlmsg:    .res 47         ; original CTRL$(46)
        .res 1
.ifndef FILES_FIXED_STRINGS
buf_mif:        .res 49         ; message index path
        .res 1
buf_mdf:        .res 49         ; message data path
        .res 1
buf_cdf:        .res 49         ; callers path
        .res 1
.endif
buf_userfile:   .res 49         ; users path
        .res 1
buf_systemfile: .res 49         ; system metadata path
        .res 1
.ifdef FILES_FIXED_STRINGS
buf_files:      .res 128
.endif
.ifndef FILES_FIXED_STRINGS
buf_userpass:   .res 13         ; case-preserving login password
.endif
.ifdef FILES_FIXED_STRINGS
buf_l:          .res 121        ; 120
        .res 1
buf_s:          .res 81         ; 80
        .res 1
buf_t:          .res 49         ; 48
        .res 1
.endif
arr_startoption: .res 3         ; StartOption(2) BYTE
arr_controlchar: .res 3         ; ControlChar(2) BYTE
arr_end:
; Per-command scratch: nothing here survives a native transfer.
FIXED_STRING_SCRATCH:
        .segment "HEAPA"
        .res 1
.ifndef FILES_FIXED_STRINGS
buf_l:          .res 121        ; 120, original L$
        .res 1
buf_s:          .res 256        ; unrestricted disk/work input
        .res 1
buf_t:          .res 121        ; 120, original TEMP$
        .res 1
buf_spec:       .res 121        ; command number list
.endif
