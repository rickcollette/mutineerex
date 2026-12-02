; Six-band GRAPHICS 0 display helper for WFC only.
;
; The installer accepts only the standard OS GRAPHICS 0 display-list shape.
; It preserves the vector, NMI state, patched bytes, and color shadows so a
; failed validation is a harmless single-color fallback and every handoff can
; restore the machine exactly.

        .export WFC_DISPLAY_INSTALL, WFC_DISPLAY_RESTORE, WFC_STATUS_COLOR

VDSLST  = $0200
SDLSTL  = $0230
COLOR1  = $02C1
COLOR2  = $02C2
WSYNC   = $D40A
NMIEN   = $D40E
COLPF1  = $D017
COLPF2  = $D018

        .code
.proc WFC_DISPLAY_INSTALL
        lda     installed
        beq     @validate
        jsr     restore_internal
@validate:
        lda     SDLSTL
        sta     dl_get_instruction+1
        sta     dl_put_instruction+1
        lda     SDLSTL+1
        sta     dl_get_instruction+2
        sta     dl_put_instruction+2
        ldy     #0
        jsr     dl_get
        and     #$7f
        cmp     #$70
        beq     @valid0
        jmp     @fail
@valid0:
        iny
        jsr     dl_get
        and     #$7f
        cmp     #$70
        beq     @valid1
        jmp     @fail
@valid1:
        iny
        jsr     dl_get
        and     #$7f
        cmp     #$70
        beq     @valid2
        jmp     @fail
@valid2:
        ldy     #3
        jsr     dl_get
        and     #$7f
        cmp     #$42
        beq     @valid3
        jmp     @fail
@valid3:
        ldy     #6
@rows: jsr     dl_get
        and     #$7f
        cmp     #$02
        beq     @validrow
        jmp     @fail
@validrow:
        iny
        cpy     #29
        bne     @rows
        jsr     dl_get
        and     #$7f
        cmp     #$41
        beq     @validated
        jmp     @fail
@validated:

        lda     NMIEN
        sta     saved_nmien
        and     #$7f
        sta     NMIEN
        lda     VDSLST
        sta     saved_vector
        lda     VDSLST+1
        sta     saved_vector+1
        lda     COLOR1
        sta     saved_color1
        lda     COLOR2
        sta     saved_color2
        lda     #0
        sta     phase
        sta     COLOR2
        sta     COLPF2
        lda     #$1c
        sta     status_color

        ldx     #0
@patch:
        ldy     patch_offsets,x
        jsr     dl_get
        sta     saved_bytes,x
        ora     #$80
        jsr     dl_put
        inx
        cpx     #6
        bne     @patch
        lda     #<wfc_dli
        sta     VDSLST
        lda     #>wfc_dli
        sta     VDSLST+1
        lda     saved_nmien
        ora     #$80
        sta     NMIEN
        lda     #1
        sta     installed
        ldx     #0
        rts
@fail: lda     #0
        tax
        rts
.endproc

.proc WFC_STATUS_COLOR
        pla                     ; high byte of direct USR argument
        pla                     ; low byte
        sta     status_color
        lda     #0
        tax
        rts
.endproc

.proc WFC_DISPLAY_RESTORE
        jsr     restore_internal
        lda     #0
        tax
        rts
.endproc

restore_internal:
        lda     installed
        beq     @done
        lda     NMIEN
        and     #$7f
        sta     NMIEN
        ldx     #0
@unpatch:
        ldy     patch_offsets,x
        lda     saved_bytes,x
        jsr     dl_put
        inx
        cpx     #6
        bne     @unpatch
        lda     saved_vector
        sta     VDSLST
        lda     saved_vector+1
        sta     VDSLST+1
        lda     saved_color1
        sta     COLOR1
        sta     COLPF1
        lda     saved_color2
        sta     COLOR2
        sta     COLPF2
        lda     saved_nmien
        sta     NMIEN
        lda     #0
        sta     installed
@done:  rts

dl_get:
dl_get_instruction:
        lda     $ffff,y
        rts

dl_put:
dl_put_instruction:
        sta     $ffff,y
        rts

wfc_dli:
        pha
        txa
        pha
        tya
        pha
        ldx     phase
        lda     band_colors,x
        cpx     #5
        bne     @color
        lda     status_color
@color: sta     WSYNC
        sta     COLPF1
        lda     #0
        sta     COLPF2
        inx
        cpx     #6
        bne     @save
        ldx     #0
@save:  stx     phase
        pla
        tay
        pla
        tax
        pla
        rti

patch_offsets: .byte 2, 8, 13, 19, 24, 26
band_colors:   .byte $b8, $1c, $c8, $88, $c8, $1c

        .data
installed:     .byte 0
phase:         .byte 0
status_color:  .byte $1c
saved_nmien:   .byte 0
saved_vector:  .word 0
saved_color1:  .byte 0
saved_color2:  .byte 0
saved_bytes:   .res 6
