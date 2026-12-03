; Area-path strings are linked only into WFC, MESSAGE, and FILES. Keeping
; them out of MAINBBS and door programs preserves those modules' EOS heap.
; Shared modules keep these in HEAPA. FILES places them in DATA so they
; survive its native transfer overlay at $8900.

        .export BIND_AREA_STRINGS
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
.proc BIND_AREA_STRINGS
        bind eb_str_AREAPATH, buf_areapath, 30
.ifdef FILES_FIXED_AREA_STRINGS
        bind eb_str_AREALINE, buf_arealine, 64
.else
        bind eb_str_AREALINE, buf_arealine, 80
.endif
        ldx     #0
        rts
.endproc

.ifdef FILES_FIXED_AREA_STRINGS
        .segment "DATA"
.else
        .segment "HEAPA"
.endif
        .res 1
buf_areapath: .res 31
        .res 1
.ifdef FILES_FIXED_AREA_STRINGS
buf_arealine: .res 65
.else
buf_arealine: .res 81
.endif
