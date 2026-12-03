; Compact string storage for RDCONF.
;
; exBASIC infers capacities when it can prove a maximum, but unknown writes
; and call boundaries can retain the legacy 255-character fallback. RDCONF
; runs below a mapped SDX/EOS cartridge while resident handlers may also be
; present, so bind its known-length settings and work strings to static
; storage before their first assignment.

        .export BIND_RDCONF_STRINGS

        .import eb_str_SYSOPNAME, eb_str_MODEMINIT
        .import eb_str_DATADRIVE, eb_str_MSGDRIVE
        .import eb_str_TEXTDRIVE, eb_str_FILEDRIVE
        .import eb_str_CFGFILE, eb_str_CFGTAG
        .import eb_str_IN, eb_str_S, eb_str_T, eb_str_F
        .import eb_str_NAME, eb_str_SPEC, eb_str_EXT, eb_str_DRIVE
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
.proc BIND_RDCONF_STRINGS
        bind eb_str_SYSOPNAME,  buf_sysopname, 40
        bind eb_str_MODEMINIT,  buf_modeminit, 80
        bind eb_str_DATADRIVE,  buf_datadrive, 30
        bind eb_str_MSGDRIVE,   buf_msgdrive, 30
        bind eb_str_TEXTDRIVE,  buf_textdrive, 30
        bind eb_str_FILEDRIVE,  buf_filedrive, 30
        bind eb_str_CFGFILE,    buf_cfgfile, 16
        bind eb_str_CFGTAG,     buf_cfgtag, 14
        bind eb_str_IN,         buf_in, 16
        bind eb_str_S,          buf_s, 120
        bind eb_str_T,          buf_t, 48
        bind eb_str_F,          buf_f, 48
        bind eb_str_NAME,       buf_name, 12
        bind eb_str_SPEC,       buf_spec, 48
        bind eb_str_EXT,        buf_ext, 3
        bind eb_str_DRIVE,      buf_drive, 48
        bind eb_str_AREAPATH,   buf_areapath, 30
        bind eb_str_AREALINE,   buf_arealine, 80
        ldx     #0
        rts
.endproc

; exBASIC 1.2 managed strings require a capacity byte immediately before
; the length byte addressed by the descriptor. Each reserved byte below is
; populated by the binder; the existing buffer label remains the length.
; HEAPA is below EXB_FREE, so these buffers are part of the linked image and
; are not allocated from RDCONF's runtime heap.
        .segment "HEAPA"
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
buf_cfgfile:    .res 17         ; D1:BBS.CFG
        .res 1
buf_cfgtag:     .res 15         ; MUTINREX CFG 1
        .res 1
buf_in:         .res 17         ; menu input
        .res 1
buf_s:          .res 121        ; directory/manifest line
        .res 1
buf_t:          .res 49         ; extension or cache target
        .res 1
buf_f:          .res 49         ; source path
        .res 1
buf_name:       .res 13         ; 8.3 name
        .res 1
buf_spec:       .res 49         ; source path
        .res 1
buf_ext:        .res 4          ; three-character extension
        .res 1
buf_drive:      .res 49         ; cache target path
        .res 1
buf_areapath:   .res 31         ; configured storage folder
        .res 1
buf_arealine:   .res 81         ; registry record
