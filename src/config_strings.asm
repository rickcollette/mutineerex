; Compact global strings used by CONFIG and the area registry.  CONFIG runs
; with the EOS cartridge mapped, so ordinary 256-byte allocations for these
; known-size fields would exhaust the heap before its menu appears.

        .export BIND_CONFIG_STRINGS

        .import eb_str_SYSOPNAME, eb_str_MODEMINIT
        .import eb_str_DATADRIVE, eb_str_MSGDRIVE
        .import eb_str_TEXTDRIVE, eb_str_FILEDRIVE
        .import eb_str_CFGFILE, eb_str_CFGTAG
        .import eb_str_IN, eb_str_F, eb_str_S, eb_str_T
        .import eb_str_NAME, eb_str_DESC
        .import eb_str_TARGET, eb_str_NEWNAME, eb_str_OLDNAME
        .import eb_str_BASENAME, eb_str_BASEDESC
        .import eb_str_AREAPATH, eb_str_AREALINE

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
.proc BIND_CONFIG_STRINGS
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
        bind eb_str_NAME,      buf_name, 40
        bind eb_str_DESC,      buf_desc, 70
        bind eb_str_TARGET,    buf_target, 48
        bind eb_str_NEWNAME,   buf_newname, 48
        bind eb_str_OLDNAME,   buf_oldname, 48
        bind eb_str_BASENAME,  buf_basename, 32
        bind eb_str_BASEDESC,  buf_basedesc, 70
        bind eb_str_AREAPATH,  buf_areapath, 30
        bind eb_str_AREALINE,  buf_arealine, 80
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
buf_name:      .res 41
        .res 1
buf_desc:      .res 71
        .res 1
buf_target:    .res 49
        .res 1
buf_newname:   .res 49
        .res 1
buf_oldname:   .res 49
        .res 1
buf_basename:  .res 33
        .res 1
buf_basedesc:  .res 71
        .res 1
buf_areapath:  .res 31
        .res 1
buf_arealine:  .res 81
