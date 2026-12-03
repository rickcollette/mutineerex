; Area-path strings are linked only into WFC, MESSAGE, and FILES. Keeping
; them out of MAINBBS and door programs preserves those modules' EOS heap.
; These are per-command work buffers: they follow FIXED_STRING_SCRATCH, so
; in FILES a native transfer overlay at $8900 may overwrite them.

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
        bind eb_str_AREALINE, buf_arealine, 80
        ldx     #0
        rts
.endproc

        .segment "HEAPA"
        .res 1
buf_areapath: .res 31
        .res 1
buf_arealine: .res 81
