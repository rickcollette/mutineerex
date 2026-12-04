; Minimal assembly support for compiler-visible exBASIC runtime storage.
;
; Only settings and the two cross-overlay byte arrays remain resident here.
; All BBS work strings and area strings are native STRING(n)/BLOB(n) values
; declared in BASIC, so exBASIC reports and optimizes their exact storage.

        .export BIND_FIXED_STRINGS, REMMS_CALL0, REMMS_CALL1
        .export REMMS_NATIVE_CALL0, FIXED_STRING_SCRATCH

        .import eb_str_SYSOPNAME, eb_str_MODEMINIT
        .import eb_str_DATADRIVE, eb_str_MSGDRIVE
        .import eb_str_TEXTDRIVE, eb_str_FILEDRIVE
        .import eb_str_CFGFILE, eb_str_CFGTAG
        .import eb_var_STARTOPTION, eb_var_CONTROLCHAR

.macro bind var, buffer, capacity
        lda     #<buffer
        sta     var
        lda     #>buffer
        sta     var+1
        lda     #capacity
        sta     buffer-1
        lda     #0
        sta     buffer
.endmacro

        .code
.proc BIND_FIXED_STRINGS
        bind eb_str_SYSOPNAME, buf_sysopname, 40
        bind eb_str_MODEMINIT, buf_modeminit, 80
        bind eb_str_DATADRIVE, buf_datadrive, 30
        bind eb_str_MSGDRIVE, buf_msgdrive, 30
        bind eb_str_TEXTDRIVE, buf_textdrive, 30
        bind eb_str_FILEDRIVE, buf_filedrive, 30
        bind eb_str_CFGFILE, buf_cfgfile, 16
        bind eb_str_CFGTAG, buf_cfgtag, 14
        lda     #<arr_startoption
        sta     eb_var_STARTOPTION
        lda     #>arr_startoption
        sta     eb_var_STARTOPTION+1
        lda     #<arr_controlchar
        sta     eb_var_CONTROLCHAR
        lda     #>arr_controlchar
        sta     eb_var_CONTROLCHAR+1
        lda     #0
        ldx     #arr_end-arr_startoption-1
@clear: sta     arr_startoption,x
        dex
        bpl     @clear
        ldx     #0
        rts
.endproc

; REMMS publishes the Atari BASIC USR convention. exBASIC pushes only its
; 16-bit arguments and expects A/X, so these thunks preserve the public ABI.
FR0 = $00D4

.proc REMMS_CALL0
        pla
        sta     remms_call_target+2
        pla
        sta     remms_call_target+1
        lda     #>(remms_return-1)
        pha
        lda     #<(remms_return-1)
        pha
        lda     #0
        pha
        jmp     remms_call_target
.endproc

.proc REMMS_CALL1
        pla
        sta     remms_value+1
        pla
        sta     remms_value
        pla
        sta     remms_call_target+2
        pla
        sta     remms_call_target+1
        lda     #>(remms_return-1)
        pha
        lda     #<(remms_return-1)
        pha
        lda     remms_value
        pha
        lda     remms_value+1
        pha
        lda     #1
        pha
        jmp     remms_call_target
.endproc

.proc REMMS_NATIVE_CALL0
        pla
        sta     remms_native_target+2
        pla
        sta     remms_native_target+1
remms_native_target:
        jsr     $FFFF
        ldx     #0
        rts
.endproc

remms_call_target:
        jmp     $FFFF

remms_return:
        lda     FR0
        ldx     FR0+1
        rts

remms_value: .word 0

; These values must remain below the transfer overlay. The marker follows
; every compiler-emitted fixed buffer because this object is linked last.
        .segment "DATA"
        .res 1
buf_sysopname:  .res 41
        .res 1
buf_modeminit:  .res 81
        .res 1
buf_datadrive:  .res 31
        .res 1
buf_msgdrive:   .res 31
        .res 1
buf_textdrive:  .res 31
        .res 1
buf_filedrive:  .res 31
        .res 1
buf_cfgfile:    .res 17
        .res 1
buf_cfgtag:     .res 15
arr_startoption: .res 3
arr_controlchar: .res 3
arr_end:
FIXED_STRING_SCRATCH:
