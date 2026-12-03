; Compact global strings for USERCONF. It runs with the EOS cartridge
; mapped, so known-size fields must not consume 256 heap bytes apiece.

        .export BIND_USERCONF_STRINGS

        .import eb_str_SYSOPNAME, eb_str_MODEMINIT
        .import eb_str_DATADRIVE, eb_str_MSGDRIVE
        .import eb_str_TEXTDRIVE, eb_str_FILEDRIVE
        .import eb_str_CFGFILE, eb_str_CFGTAG
        .import eb_str_IN, eb_str_F, eb_str_S, eb_str_T, eb_str_BASEDESC
        .import eb_str_NAME, eb_str_FULLNAME, eb_str_CITY, eb_str_PASS
        .import eb_str_LASTDATE, eb_str_LASTTIME
        .import eb_str_TARGET, eb_str_NEWNAME, eb_str_OLDNAME
        .import eb_str_NEWFULLNAME, eb_str_NEWCITY, eb_str_NEWPASS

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
.proc BIND_USERCONF_STRINGS
        bind eb_str_SYSOPNAME, buf_sysopname, 40
        bind eb_str_MODEMINIT, buf_modeminit, 80
        bind eb_str_DATADRIVE, buf_datadrive, 30
        bind eb_str_MSGDRIVE,  buf_msgdrive, 30
        bind eb_str_TEXTDRIVE, buf_textdrive, 30
        bind eb_str_FILEDRIVE, buf_filedrive, 30
        bind eb_str_CFGFILE,   buf_cfgfile, 16
        bind eb_str_CFGTAG,    buf_cfgtag, 14
        bind eb_str_IN,        buf_in, 80
        bind eb_str_F,         buf_f, 80
        bind eb_str_S,         buf_s, 120
        bind eb_str_T,         buf_t, 120
        bind eb_str_BASEDESC,  buf_basedesc, 48
        bind eb_str_NAME,      buf_name, 20
        bind eb_str_FULLNAME,  buf_fullname, 30
        bind eb_str_CITY,      buf_city, 20
        bind eb_str_PASS,      buf_pass, 12
        bind eb_str_LASTDATE,  buf_lastdate, 10
        bind eb_str_LASTTIME,  buf_lasttime, 8
        bind eb_str_TARGET,    buf_target, 48
        bind eb_str_NEWNAME,   buf_newname, 20
        bind eb_str_OLDNAME,   buf_oldname, 20
        bind eb_str_NEWFULLNAME, buf_newfullname, 30
        bind eb_str_NEWCITY,   buf_newcity, 20
        bind eb_str_NEWPASS,   buf_newpass, 12
        ldx     #0
        rts
.endproc

        .segment "HEAPA"
        .res 1
buf_sysopname: .res 41
        .res 1
buf_modeminit: .res 81
        .res 1
buf_datadrive: .res 31
        .res 1
buf_msgdrive:  .res 31
        .res 1
buf_textdrive: .res 31
        .res 1
buf_filedrive: .res 31
        .res 1
buf_cfgfile:   .res 17
        .res 1
buf_cfgtag:    .res 15
        .res 1
buf_in:        .res 81
        .res 1
buf_f:         .res 81
        .res 1
buf_s:         .res 121
        .res 1
buf_t:         .res 121
        .res 1
buf_basedesc:  .res 49
        .res 1
buf_name:      .res 21
        .res 1
buf_fullname:  .res 31
        .res 1
buf_city:      .res 21
        .res 1
buf_pass:      .res 13
        .res 1
buf_lastdate:  .res 11
        .res 1
buf_lasttime:  .res 9
        .res 1
buf_target:    .res 49
        .res 1
buf_newname:   .res 21
        .res 1
buf_oldname:   .res 21
        .res 1
buf_newfullname: .res 31
        .res 1
buf_newcity:   .res 21
        .res 1
buf_newpass:   .res 13
