; BOOTWAIT.COM -- SDX AUTOEXEC startup gate.
;
; Display a five-second countdown, then return status 0 so AUTOEXEC.BAT
; continues into the BBS.
; Any buffered console key is consumed and returns status 170; the generated
; batch skips its boot block on that status and reaches a normal SDX prompt.

RTCLOK1 = $0013
RTCLOK2 = $0014
PAL     = $0062
CH      = $02FC
CONSOL  = $D01F
CIOV    = $E456
ICCOM   = $0342
ICBAL   = $0344
ICBAH   = $0345
ICBLL   = $0348
ICBLH   = $0349
ERR_ABORT = 170

ERRNO   smb 'ERRNO'

        blk sparta $3000
bootwait
        lda #60
        sta frames_per_second
        lda PAL
        beq save_start
        lda #50
        sta frames_per_second

save_start
        lda RTCLOK1
        sta start_tick_hi
        lda RTCLOK2
        sta start_tick_lo
        lda #5
        sta countdown
        ora #'0'
        jsr put_char

wait_loop
        lda CONSOL
        and #$07
        cmp #$07
        bne drop_to_dos
        lda CH
        cmp #$FF
        bne drop_to_dos

        ; RTCLOK's low 16 bits count video frames. Advance the visible digit
        ; once per NTSC/PAL second and keep polling all console inputs between
        ; updates.
        sec
        lda RTCLOK2
        sbc start_tick_lo
        sta elapsed_lo
        lda RTCLOK1
        sbc start_tick_hi
        bne next_second
        lda elapsed_lo
        cmp frames_per_second
        bcc wait_loop

next_second
        lda RTCLOK1
        sta start_tick_hi
        lda RTCLOK2
        sta start_tick_lo
        dec countdown
        beq boot_bbs
        lda #' '
        jsr put_char
        lda countdown
        ora #'0'
        jsr put_char
        jmp wait_loop

boot_bbs
        lda #155
        jsr put_char
        lda #$00
        sta ERRNO
        rts

drop_to_dos
        lda #155
        jsr put_char
        lda #$FF
        sta CH
        lda #ERR_ABORT
        sta ERRNO
        rts

put_char
        sta output_char
        ldx #0
        lda #11
        sta ICCOM,x
        lda #<output_char
        sta ICBAL,x
        lda #>output_char
        sta ICBAH,x
        lda #1
        sta ICBLL,x
        lda #0
        sta ICBLH,x
        jmp CIOV

start_tick_hi
        dta b(0)
start_tick_lo
        dta b(0)
elapsed_lo
        dta b(0)
frames_per_second
        dta b(0)
countdown
        dta b(0)
output_char
        dta b(0)

