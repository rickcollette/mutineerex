; ---------------------------------------------------------------------------
; Disk ownership for the R: stream
;
; Any SIO command ends the 850's concurrent mode, and R-Verter owns the serial
; IRQ vectors, so a connected serial stream must be released before disk SIO.
; REMMS wraps D: so applications never manage this: every D: call first
; releases a connected stream (remms_disk_release), then runs the DOS handler.
; The next caller I/O reopens it (remms_r_ready). Network backends keep R: open;
; remms_suspend_impl returns at once for them.
; ---------------------------------------------------------------------------

; Each D: vector enters its own stub, which loads that vector's offset + 1.
; The stubs do not depend on CIO's ICCOMT, which is not dependable under
; SpartaDOS X (a wrapper indexed by ICCOMT broke SDX file reads).
; BIT abs ($2C) skips the next stub's LDY.
remms_dh0
        ldy #1
        dta $2C
remms_dh2
        ldy #3
        dta $2C
remms_dh4
        ldy #5
        dta $2C
remms_dh6
        ldy #7
        dta $2C
remms_dh8
        ldy #9
        dta $2C
remms_dh10
        ldy #11
; A (the PUT byte) is parked in CIOCHR: CIO does not keep CIOCHR current
; during record writes, but nested REMMS CIO calls preserve it along with
; ICIDNO (remms_ciov_preserve_dcb), so both are reloaded for the handler.
        sta CIOCHR
remms_dh_table
        lda $FFFF,y             ; original D: table, high byte of the vector
        pha
        dey
remms_dh_table_lo
        lda $FFFF,y             ; original D: table, low byte
        pha
        jsr remms_disk_release
        ldx ICIDNO
        lda CIOCHR
        rts                     ; enter the original handler routine

; Called last by remms_refresh_handlers; must return with carry clear.
remms_hook_d
        lda #'D'
        jsr remms_find_handler
        bcs remms_hook_d_done
        lda HATABS+2,x
        cmp #>remms_d_table
        beq remms_hook_d_done   ; already wrapped (the DOS table is elsewhere)
        lda HATABS+1,x
        sta remms_dh_table+1
        sta remms_dh_table_lo+1
        lda HATABS+2,x
        sta remms_dh_table+2
        sta remms_dh_table_lo+2
        lda #<remms_d_table
        sta HATABS+1,x
        lda #>remms_d_table
        sta HATABS+2,x
remms_hook_d_done
        clc
        rts
