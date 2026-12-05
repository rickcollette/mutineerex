.ifndef PROTO_BASE
PROTO_BASE = $7000
.endif

; Mutineer/eX keeps the authoritative REMMS locator inside MEMLO-protected
; resident RAM.  Page three is loader scratch and is deliberately not used.
REMMS_LOCATOR = $3EB0
REMMS_XFR_BASE = 163
REMMS_API_XFER_TABLE_PTR = 93
; remms_r_caps: the R: backend's XIO 42 capability byte, at session+111.
REMMS_SESSION_R_CAPS = 111
REMMS_SESSION_PHYSICAL = 139
REMMS_PHYS_RESUME_PENDING = 4
REMMS_R_CAP_NETWORK = $40
DOSVEC = $000A
RUNAD = $02E0
COMTAB_LBUF = 63
IOCB = $0340
ICCOM = IOCB+$02
ICBAL = IOCB+$04
ICBAH = IOCB+$05
ICBLL = IOCB+$08
ICBLH = IOCB+$09
ICAX1 = IOCB+$0A
ICAX2 = IOCB+$0B
CIOV = $E456
FR0 = $D4
VCOUNT = $D40B

CIO_OPEN = 3
CIO_GETCHR = 7
CIO_PUTCHR = 11
CIO_CLOSE = 12
OPEN_READ = 4
OPEN_WRITE = 8
OPEN_APPEND = 9
EOL = $9B

XFER_SIGNATURE = 0
XFER_VERSION = 4
XFER_OPERATION = 5
XFER_PROTOCOL = 6
XFER_STATE = 8
XFER_RESULT = 9
XFER_DETAIL = 10
XFER_DOS = 11
XFER_RETRY = 12
XFER_WAIT_JIFFIES = 600
RTCLOK_JIFFY = $14
XFER_BLOCK_NO = 13
XFER_BLOCK_SIZE = 15
XFER_BYTES = 17
XFER_EXPECTED = 21
XFER_PATH_LEN = 29
XFER_PATH = 30
XFER_REMOTE_LEN = 94
XFER_REMOTE = 95
XFER_DISPLAY_LEN = 127
XFER_DISPLAY = 128

XFER_STATE_TRANSFERRING = 5
XFER_STATE_WAIT_ACK = 6
XFER_STATE_FINALIZING = 7
XFER_RESULT_OK = 0
XFER_RESULT_RETRY = 1
XFER_RESULT_CANCELED = 2
XFER_RESULT_CARRIER = 3
XFER_RESULT_IO = 4
XFER_RESULT_BAD_REQUEST = 5

XFER_SERVICE_CLAIM = 0
XFER_SERVICE_GET = 6
XFER_SERVICE_PUT = 9
XFER_SERVICE_PUMP = 15
XFER_SERVICE_PHASE = 18
XFER_SERVICE_ERROR = 21
XFER_SERVICE_ADD_BYTES = 24
XFER_SERVICE_CANCEL = 27
XFER_SERVICE_FLUSH_IN = 30
XFER_SERVICE_BEGIN = 36
XFER_SERVICE_END = 39
XFER_SERVICE_SUSPEND = 42
XFER_SERVICE_RESUME = 45

SOH = $01
STX = $02
EOT = $04
ACK = $06
NAK = $15
CAN = $18
; A caller's CTRL-C, the BBS remote abort key, also cancels while a
; protocol waits for its lead byte, where it can never be valid.
REMOTE_ABORT = $03
CRC_C = $43
CPMEOF = $1A

DISK_IOCB = $10
ZP_PTR = $CB
ZP_PTR2 = $CD
ZP_CMD = $CF

        org PROTO_BASE
xfer_protocol_header
        dta c'MXP1'
        dta b(1)
        dta b(PROTO_ID)
        dta b(PROTO_DIRECTION)
        dta b(PROTO_FEATURES)
        dta a(PROTO_BLOCK_SIZE)
        dta a(xfer_protocol_entry)
        ; Direct native entry for an already-running Mutineer/eX module.
        ; Unlike the public entry it does not consume an Atari BASIC USR
        ; argument list or inspect a stale SpartaDOS command line.
        dta a(xfer_protocol_direct_entry)
        dta b(0,0,0,0,0)

xfer_protocol_entry
        cld
        pla
        tax
xfer_drop_args
        cpx #0
        beq xfer_args_done
        pla
        pla
        dex
        bne xfer_drop_args
xfer_args_done
        jsr xfer_save_zero_page
        jsr xfer_select_disk_mode
        jsr xfer_load_discovery
        jsr xfer_seed_request_if_needed
        bcs xfer_entry_done
        jsr xfer_parse_sdx_args
        jmp xfer_begin

xfer_protocol_direct_entry
        cld
        jsr xfer_save_zero_page
        jsr xfer_select_disk_mode
        jsr xfer_load_discovery
        jsr xfer_seed_request_if_needed
        bcs xfer_entry_done
xfer_begin
        ldy #XFER_SERVICE_CLAIM
        jsr xfer_call_service_y
        bcs xfer_entry_done
        ldy #XFER_SERVICE_BEGIN
        jsr xfer_call_service_y
        bcs xfer_entry_done
        lda #XFER_STATE_TRANSFERRING
        jsr xfer_set_phase
.if PROTO_ID = 4
.if PROTO_DIRECTION = 1
        jsr ymodem_send_main
.else
        jsr ymodem_recv_main
.endif
.else
.if PROTO_DIRECTION = 1
        jsr xmodem_send_main
.else
        jsr xmodem_recv_main
.endif
.endif
        bcs xfer_entry_fail
        lda #XFER_STATE_FINALIZING
        jsr xfer_set_phase
        ldy #XFER_SERVICE_END
        jsr xfer_call_service_y
        jmp xfer_entry_done
xfer_entry_fail
        lda xfer_error_class
        ldy xfer_error_detail
        ldx xfer_error_dos
        jsr xfer_set_error
xfer_entry_done
        jsr xfer_restore_zero_page
        cld
        lda #0
        sta FR0
        sta FR0+1
        rts

xfer_save_zero_page
        ldx #5
xfer_save_zero_page_loop
        lda ZP_PTR,x
        sta xfer_saved_zero_page,x
        dex
        bpl xfer_save_zero_page_loop
        rts

xfer_restore_zero_page
        ldx #5
xfer_restore_zero_page_loop
        lda xfer_saved_zero_page,x
        sta ZP_PTR,x
        dex
        bpl xfer_restore_zero_page_loop
        rts

xfer_load_discovery
        lda REMMS_LOCATOR+0
        cmp #'R'
        bne xfer_discovery_bad
        lda REMMS_LOCATOR+1
        cmp #'L'
        bne xfer_discovery_bad
        lda REMMS_LOCATOR+2
        cmp #'O'
        bne xfer_discovery_bad
        lda REMMS_LOCATOR+3
        cmp #'C'
        bne xfer_discovery_bad

        ; Read the transfer service-table word published at API+93.
        clc
        lda REMMS_LOCATOR+8
        adc #REMMS_API_XFER_TABLE_PTR
        sta xfer_discovery_table_lo+1
        sta xfer_discovery_table_hi+1
        lda REMMS_LOCATOR+9
        adc #0
        sta xfer_discovery_table_lo+2
        sta xfer_discovery_table_hi+2
xfer_discovery_table_lo
        lda $FFFF
        sta xfer_table_ptr
        inc xfer_discovery_table_hi+1
        bne xfer_discovery_table_hi
        inc xfer_discovery_table_hi+2
xfer_discovery_table_hi
        lda $FFFF
        sta xfer_table_ptr+1

        ; The XFR1 control block begins 163 bytes into the resident session.
        clc
        lda REMMS_LOCATOR+12
        adc #<REMMS_XFR_BASE
        sta xfer_block_ptr
        lda REMMS_LOCATOR+13
        adc #>REMMS_XFR_BASE
        sta xfer_block_ptr+1
        rts
xfer_discovery_bad
        lda #0
        sta xfer_table_ptr
        sta xfer_table_ptr+1
        sta xfer_block_ptr
        sta xfer_block_ptr+1
        rts

xfer_seed_request_if_needed
        lda xfer_table_ptr
        ora xfer_table_ptr+1
        bne xfer_seed_table_ok
        jmp xfer_seed_bad
xfer_seed_table_ok
        lda xfer_block_ptr
        ora xfer_block_ptr+1
        bne xfer_seed_block_ok
        jmp xfer_seed_bad
xfer_seed_block_ok
        ldy #XFER_SIGNATURE
        jsr xfer_tcb_get
        cmp #'X'
        bne xfer_seed_new
        ldy #XFER_SIGNATURE+1
        jsr xfer_tcb_get
        cmp #'F'
        bne xfer_seed_new
        ldy #XFER_SIGNATURE+2
        jsr xfer_tcb_get
        cmp #'R'
        bne xfer_seed_new
        ldy #XFER_SIGNATURE+3
        jsr xfer_tcb_get
        cmp #'1'
        bne xfer_seed_new
        clc
        rts
xfer_seed_new
        lda #'X'
        ldy #XFER_SIGNATURE
        jsr xfer_tcb_put
        lda #'F'
        ldy #XFER_SIGNATURE+1
        jsr xfer_tcb_put
        lda #'R'
        ldy #XFER_SIGNATURE+2
        jsr xfer_tcb_put
        lda #'1'
        ldy #XFER_SIGNATURE+3
        jsr xfer_tcb_put
        lda #1
        ldy #XFER_VERSION
        jsr xfer_tcb_put
        lda #PROTO_DIRECTION
        ldy #XFER_OPERATION
        jsr xfer_tcb_put
        lda #PROTO_ID
        ldy #XFER_PROTOCOL
        jsr xfer_tcb_put
        lda #XFER_STATE_TRANSFERRING
        ldy #XFER_STATE
        jsr xfer_tcb_put
        lda #XFER_RESULT_OK
        ldy #XFER_RESULT
        jsr xfer_tcb_put
        lda #0
        ldy #XFER_DETAIL
        jsr xfer_tcb_put
        ldy #XFER_DOS
        jsr xfer_tcb_put
        ldy #XFER_PATH_LEN
        jsr xfer_tcb_put
        lda #<PROTO_BLOCK_SIZE
        ldy #XFER_BLOCK_SIZE
        jsr xfer_tcb_put
        lda #>PROTO_BLOCK_SIZE
        ldy #XFER_BLOCK_SIZE+1
        jsr xfer_tcb_put
        clc
        rts
xfer_seed_bad
        jmp xfer_fail_bad

xfer_parse_sdx_args
        lda DOSVEC
        sta ZP_CMD
        lda DOSVEC+1
        sta ZP_CMD+1
        lda ZP_CMD
        ora ZP_CMD+1
        beq xfer_parse_done
        clc
        lda ZP_CMD
        adc #COMTAB_LBUF
        sta ZP_CMD
        lda ZP_CMD+1
        adc #0
        sta ZP_CMD+1
        lda #0
        sta cmd_index
xfer_parse_loop
        jsr cmd_load_current
        bcs xfer_parse_done
        jsr cmd_upper
        cmp #'-'
        beq xfer_parse_switch
        cmp #'/'
        beq xfer_parse_switch
xfer_parse_next
        inc cmd_index
        jmp xfer_parse_loop
xfer_parse_switch
        inc cmd_index
        jsr cmd_load_current
        bcs xfer_parse_done
        jsr cmd_upper
        cmp #'P'
        bne xfer_parse_not_p
        jmp cmd_handle_p
xfer_parse_not_p
        cmp #'O'
        bne xfer_parse_not_o
        jmp cmd_handle_o
xfer_parse_not_o
        cmp #'B'
        bne xfer_parse_not_b
        jmp cmd_handle_b
xfer_parse_not_b
        cmp #'F'
        bne xfer_parse_not_f
        jmp cmd_handle_f
xfer_parse_not_f
        cmp #'R'
        bne xfer_parse_no_switch
        jmp cmd_handle_r
xfer_parse_no_switch
        jmp xfer_parse_next
xfer_parse_done
        rts

cmd_load_current
        ldy cmd_index
        cpy #64
        bcs cmd_load_term
        lda (ZP_CMD),y
        beq cmd_load_term
        cmp #EOL
        beq cmd_load_term
        clc
        rts
cmd_load_term
        sec
        rts

cmd_upper
        cmp #'a'
        bcc cmd_upper_done
        cmp #'z'+1
        bcs cmd_upper_done
        and #$DF
cmd_upper_done
        rts

cmd_value_start
        inc cmd_index
cmd_value_skip
        jsr cmd_load_current
        bcs cmd_value_done
        cmp #' '
        beq cmd_value_skip_next
        cmp #'='
        beq cmd_value_skip_next
        cmp #':'
        beq cmd_value_skip_next
        clc
        rts
cmd_value_skip_next
        inc cmd_index
        jmp cmd_value_skip
cmd_value_done
        sec
        rts

cmd_handle_p
        jsr cmd_value_start
        bcs xfer_parse_done
        jsr cmd_upper
        sec
        sbc #'0'
        beq cmd_handle_p_done
        cmp #5
        bcs cmd_handle_p_done
        ldy #XFER_PROTOCOL
        jsr xfer_tcb_put
cmd_handle_p_done
        jmp xfer_parse_loop

cmd_handle_o
        jsr cmd_value_start
        bcs xfer_parse_done
        jsr cmd_upper
        cmp #'S'
        beq cmd_handle_o_send
        cmp #'D'
        beq cmd_handle_o_send
        cmp #'1'
        beq cmd_handle_o_send
        cmp #'R'
        beq cmd_handle_o_recv
        cmp #'U'
        beq cmd_handle_o_recv
        cmp #'2'
        beq cmd_handle_o_recv
        jmp xfer_parse_loop
cmd_handle_o_send
        ldy #XFER_OPERATION
        jsr xfer_tcb_get
        cmp #3
        beq cmd_handle_o_store
        lda #1
        bne cmd_handle_o_store
cmd_handle_o_recv
        ldy #XFER_OPERATION
        jsr xfer_tcb_get
        cmp #4
        beq cmd_handle_o_store
        lda #2
cmd_handle_o_store
        ldy #XFER_OPERATION
        jsr xfer_tcb_put
        jmp xfer_parse_loop

cmd_handle_b
        jsr cmd_value_start
        bcc cmd_handle_b_value
        jmp xfer_parse_done
cmd_handle_b_value
        cmp #'1'
        bne cmd_handle_b_done
        inc cmd_index
        jsr cmd_load_current
        bcs cmd_handle_b_128
        cmp #'0'
        beq cmd_handle_b_1024
cmd_handle_b_128
        lda #128
        ldy #XFER_BLOCK_SIZE
        jsr xfer_tcb_put
        lda #0
        ldy #XFER_BLOCK_SIZE+1
        jsr xfer_tcb_put
        jmp xfer_parse_loop
cmd_handle_b_1024
        lda #0
        ldy #XFER_BLOCK_SIZE
        jsr xfer_tcb_put
        lda #4
        ldy #XFER_BLOCK_SIZE+1
        jsr xfer_tcb_put
cmd_handle_b_done
        jmp xfer_parse_loop

cmd_handle_f
        jsr cmd_value_start
        bcc cmd_handle_f_value
        jmp xfer_parse_done
cmd_handle_f_value
        lda #XFER_PATH
        sta cmd_copy_base
        lda #64
        sta cmd_copy_max
        lda #XFER_PATH_LEN
        sta cmd_copy_len_offset
        jsr cmd_copy_token_to_tcb
        jmp xfer_parse_loop

cmd_handle_r
        jsr cmd_value_start
        bcc cmd_handle_r_value
        jmp xfer_parse_done
cmd_handle_r_value
        lda #XFER_REMOTE
        sta cmd_copy_base
        lda #32
        sta cmd_copy_max
        lda #XFER_REMOTE_LEN
        sta cmd_copy_len_offset
        jsr cmd_copy_token_to_tcb
        jmp xfer_parse_loop

cmd_copy_token_to_tcb
        lda #0
        sta cmd_copy_len
cmd_copy_loop
        jsr cmd_load_current
        bcs cmd_copy_done
        cmp #' '
        beq cmd_copy_done
        sta cmd_char
        lda cmd_copy_len
        cmp cmd_copy_max
        bcs cmd_copy_done
        clc
        adc cmd_copy_base
        tay
        lda cmd_char
        jsr xfer_tcb_put
        inc cmd_copy_len
        inc cmd_index
        jmp cmd_copy_loop
cmd_copy_done
        lda cmd_copy_len
        ldy cmd_copy_len_offset
        jsr xfer_tcb_put
        rts

; A serial backend's R: stream may still be released after disk CIO (see
; disk_ciov). Rebuild it before any REMMS service, so GET/PUT/STATUS always
; see a live stream; one release/resume pair then covers a whole block.
xfer_call_service_y
        bit xfer_suspended
        bpl xfer_call_active
        pha
        tya
        pha
        lda #0
        sta xfer_suspended
        ldy #XFER_SERVICE_RESUME
        jsr xfer_call_active
        pla
        tay
        pla
xfer_call_active
        pha
        clc
        tya
        adc xfer_table_ptr
        sta xfer_call_target+1
        lda xfer_table_ptr+1
        adc #0
        sta xfer_call_target+2
        pla
xfer_call_target
        jmp $FFFF

xfer_set_phase
        ldy #XFER_SERVICE_PHASE
        jmp xfer_call_service_y

xfer_set_error
        sta temp0
        sty temp1
        stx temp2
        ldy #XFER_SERVICE_ERROR
        clc
        tya
        adc xfer_table_ptr
        sta xfer_error_target+1
        lda xfer_table_ptr+1
        adc #0
        sta xfer_error_target+2
        lda temp0
        ldy temp1
        ldx temp2
xfer_error_target
        jmp $FFFF

xfer_fail_retry
        lda #XFER_RESULT_RETRY
        ldy #1
        ldx #0
        jmp xfer_fail_set
xfer_fail_cancel
        lda #XFER_RESULT_CANCELED
        ldy #1
        ldx #0
        jmp xfer_fail_set
xfer_fail_io
        lda #XFER_RESULT_IO
        ldy #1
        ldx disk_status
        jmp xfer_fail_set
xfer_fail_bad
        lda #XFER_RESULT_BAD_REQUEST
        ldy #1
        ldx #0
xfer_fail_set
        sta xfer_error_class
        sty xfer_error_detail
        stx xfer_error_dos
        sec
        rts

xfer_tcb_get
        sty xfer_offset
        clc
        lda xfer_block_ptr
        adc xfer_offset
        sta xfer_tcb_read+1
        lda xfer_block_ptr+1
        adc #0
        sta xfer_tcb_read+2
xfer_tcb_read
        lda $FFFF
        rts

xfer_tcb_put
        sty xfer_offset
        pha
        clc
        lda xfer_block_ptr
        adc xfer_offset
        sta xfer_tcb_write+1
        lda xfer_block_ptr+1
        adc #0
        sta xfer_tcb_write+2
        pla
xfer_tcb_write
        sta $FFFF
        rts

xfer_put_byte
        ldy #XFER_SERVICE_PUT
        jsr xfer_call_service_y
        rts

; Wait up to XFER_WAIT_JIFFIES (10 s, the XMODEM receive timeout) for one
; byte. The limit is real time from the OS jiffy clock: a poll count made a
; dead line (REMMS skips carrier sensing in binary mode) take minutes per retry.
xfer_get_wait
        jsr xfer_turnaround_settle
        lda #<XFER_WAIT_JIFFIES
        sta wait_lo
        lda #>XFER_WAIT_JIFFIES
        sta wait_hi
        lda RTCLOK_JIFFY
        sta wait_jiffy
xfer_get_wait_loop
        ldy #XFER_SERVICE_GET
        jsr xfer_call_service_y
        bcc xfer_get_wait_ok
        ldy #XFER_SERVICE_CANCEL
        jsr xfer_call_service_y
        bcs xfer_get_wait_cancel
        ldy #XFER_SERVICE_PUMP
        jsr xfer_call_service_y
        lda RTCLOK_JIFFY
        cmp wait_jiffy
        beq xfer_get_wait_loop
        sta wait_jiffy
        lda wait_lo
        bne xfer_get_wait_tick
        dec wait_hi
xfer_get_wait_tick
        dec wait_lo
        bne xfer_get_wait_loop
        lda wait_hi
        bne xfer_get_wait_loop
        sec
        rts
xfer_get_wait_cancel
        lda #CAN
        sec
        rts
xfer_get_wait_ok
        clc
        rts

; Wait for another byte within what is left of the last xfer_get_wait.
; Lead loops call this after a byte that is not protocol, so stray typing
; cannot hold the line open past the timeout.
xfer_get_wait_more
        lda wait_lo
        ora wait_hi
        bne xfer_get_wait_loop
        sec
        rts

; Concurrent character PUT writes directly to SEROUT. Altirra's full 850
; trace shows completion after about 17 scanlines at 9600 baud, so leave a
; bounded margin before STATUS reuses the serial bus.
xfer_turnaround_settle
        ;##TRACE "XFER settle begin v=%u" db(VCOUNT)
        ldx #24
        lda VCOUNT
xfer_turnaround_scanline
        cmp VCOUNT
        beq xfer_turnaround_scanline
        lda VCOUNT
        dex
        bne xfer_turnaround_scanline
        ;##TRACE "XFER settle end v=%u" db(VCOUNT)
        rts

; Disk CIO during a transfer. A serial backend (850, R-Verter) cannot share
; the SIO bus with its live stream: any SIO command frame ends the 850's
; concurrent mode, and disk SIO needs the serial vectors R-Verter owns. Those
; backends release R: through REMMS (as BASIC's CloseModem does) before the
; first disk CIO of a run and leave it released; xfer_call_service_y resumes
; it before the next modem service, and the handler re-arms POKEY. XMODEM is
; half duplex, so the peer is silent while we read or write a block.
; A network backend (NHAND, REMMS_R_CAP_NETWORK) has no POKEY stream: every
; R: operation is an OS SIO call at the standard 19200-baud bus rate, so disk
; CIO needs no release and leaves nothing to restore. Read REMMS's copy of the
; backend's XIO 42 capability byte through the locator (bit 6 -> bit 7).
xfer_select_disk_mode
        clc
        lda REMMS_LOCATOR+12
        adc #REMMS_SESSION_R_CAPS
        sta xfer_mode_caps+1
        lda REMMS_LOCATOR+13
        adc #0
        sta xfer_mode_caps+2
xfer_mode_caps
        lda $FFFF
        asl
        sta xfer_network
; REMMS's D: wrapper may already have released the stream for the caller's
; own disk I/O before this transfer started. Treat that as our suspension so
; the first service call resumes it.
        clc
        lda REMMS_LOCATOR+12
        adc #REMMS_SESSION_PHYSICAL
        sta xfer_mode_phys+1
        lda REMMS_LOCATOR+13
        adc #0
        sta xfer_mode_phys+2
        ldx #0
xfer_mode_phys
        lda $FFFF
        cmp #REMMS_PHYS_RESUME_PENDING
        bne xfer_mode_live
        ldx #$80
xfer_mode_live
        stx xfer_suspended
        rts

; CIO's complete result (A, X, Y, flags) is returned unchanged.
disk_ciov
        bit xfer_network
        bmi disk_ciov_released
        bit xfer_suspended
        bmi disk_ciov_released
        pha
        txa
        pha
        ldy #XFER_SERVICE_SUSPEND
        jsr xfer_call_service_y
        lda #$80
        sta xfer_suspended
        pla
        tax
        pla
disk_ciov_released
        jmp CIOV

disk_copy_path
        ldy #XFER_PATH_LEN
        jsr xfer_tcb_get
        beq disk_copy_path_bad
        cmp #64
        bcs disk_copy_path_bad
        sta path_len
        ldy #0
disk_copy_path_loop
        cpy path_len
        beq disk_copy_path_term
        tya
        pha
        clc
        adc #XFER_PATH
        tay
        jsr xfer_tcb_get
        sta cmd_char
        pla
        tay
        lda cmd_char
        sta disk_path,y
        iny
        bne disk_copy_path_loop
disk_copy_path_term
        jsr disk_normalize_basic_path
        lda #EOL
        sta disk_path,y
        clc
        rts
disk_copy_path_bad
        jmp xfer_fail_bad

; Atari BASIC can corrupt a D1: prefix during string manipulation.
; Normalize the observed malformed prefixes before CIO sees the path.
disk_normalize_basic_path
        lda disk_path
        cmp #'1'
        bne disk_normalize_basic_done
        lda disk_path+1
        cmp #'1'
        beq disk_normalize_basic_check_11
        cmp #$0D
        bne disk_normalize_basic_done
        lda disk_path+2
        cmp #$0A
        bne disk_normalize_basic_done
        beq disk_normalize_basic_fix
disk_normalize_basic_check_11
        lda disk_path+2
        cmp #':'
        bne disk_normalize_basic_done
disk_normalize_basic_fix
        lda #'D'
        sta disk_path
        lda #'1'
        sta disk_path+1
        lda #':'
        sta disk_path+2
disk_normalize_basic_done
        rts

disk_close
        ldx #DISK_IOCB
        lda #CIO_CLOSE
        sta ICCOM,x
        jsr disk_ciov
        rts

disk_open_read
        jsr disk_close
        lda batch_mode
        bne disk_open_read_path
        jsr disk_copy_path
        bcs disk_open_read_done
disk_open_read_path
        ldx #DISK_IOCB
        lda #CIO_OPEN
        sta ICCOM,x
        lda #<disk_path
        sta ICBAL,x
        lda #>disk_path
        sta ICBAH,x
        lda #OPEN_READ
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        jsr disk_ciov
        sty disk_status
        tya
        bmi disk_open_read_fail
        clc
disk_open_read_done
        rts
disk_open_read_fail
        jmp xfer_fail_io

disk_open_write
        jsr disk_close
        lda batch_mode
        bne disk_open_write_path
        jsr disk_copy_path
        bcs disk_open_write_done
disk_open_write_path
        ldx #DISK_IOCB
        lda #CIO_OPEN
        sta ICCOM,x
        lda #<disk_path
        sta ICBAL,x
        lda #>disk_path
        sta ICBAH,x
        lda #OPEN_WRITE
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        jsr disk_ciov
        sty disk_status
        tya
        bmi disk_open_write_fail
        clc
disk_open_write_done
        rts
disk_open_write_fail
        jmp xfer_fail_io

disk_open_append
        jsr disk_close
        ldx #DISK_IOCB
        lda #CIO_OPEN
        sta ICCOM,x
        lda #<disk_path
        sta ICBAL,x
        lda #>disk_path
        sta ICBAH,x
        lda #OPEN_APPEND
        sta ICAX1,x
        lda #0
        sta ICAX2,x
        jsr disk_ciov
        sty disk_status
        tya
        bmi disk_open_append_fail
        clc
        rts
disk_open_append_fail
        jmp xfer_fail_io

disk_get_byte
        txa
        pha
        tya
        pha
        ldx #DISK_IOCB
        lda #CIO_GETCHR
        sta ICCOM,x
        ; A prior BGET/BPUT leaves a nonzero IOCB length behind even after
        ; CLOSE/OPEN. Character CIO returns its byte in A only with length 0.
        lda #0
        sta ICBLL,x
        sta ICBLH,x
        jsr disk_ciov
        sta disk_byte
        sty disk_status
        pla
        tay
        pla
        tax
        lda disk_status
        bmi disk_get_eof
        lda disk_byte
        clc
        rts
disk_get_eof
        sec
        rts

disk_put_byte
        sta disk_byte
        txa
        pha
        tya
        pha
        ldx #DISK_IOCB
        lda #CIO_PUTCHR
        sta ICCOM,x
        lda #0
        sta ICBLL,x
        sta ICBLH,x
        lda disk_byte
        jsr disk_ciov
        sty disk_status
        tya
        bmi disk_put_fail
        lda #1
        ldy #XFER_SERVICE_ADD_BYTES
        jsr xfer_call_service_y
        pla
        tay
        pla
        tax
        clc
        rts
disk_put_fail
        pla
        tay
        pla
        tax
        sec
        rts

xfer_add_sent_byte
        lda #1
        ldy #XFER_SERVICE_ADD_BYTES
        jmp xfer_call_service_y

xfer_choose_block_size
        lda #0
        sta block_size_hi
        lda #128
        sta block_size_lo
        ldy #XFER_PROTOCOL
        jsr xfer_tcb_get
        cmp #3
        beq xfer_choose_1k
        cmp #4
        beq xfer_choose_1k
        rts
xfer_choose_1k
        lda #0
        sta block_size_lo
        lda #4
        sta block_size_hi
        rts

xfer_zero_counts
        lda #0
        sta byte_count0
        sta byte_count1
        sta byte_count2
        sta byte_count3
        rts

xfer_store_count
        lda byte_count0
        ldy #XFER_BYTES
        jsr xfer_tcb_put
        lda byte_count1
        ldy #XFER_BYTES+1
        jsr xfer_tcb_put
        lda byte_count2
        ldy #XFER_BYTES+2
        jsr xfer_tcb_put
        lda byte_count3
        ldy #XFER_BYTES+3
        jsr xfer_tcb_put
        rts

xfer_inc_count
        inc byte_count0
        bne xfer_inc_count_done
        inc byte_count1
        bne xfer_inc_count_done
        inc byte_count2
        bne xfer_inc_count_done
        inc byte_count3
xfer_inc_count_done
        rts

; ---------------------------------------------------------------------------
; XMODEM
; ---------------------------------------------------------------------------

.if PROTO_ID = 1
.if PROTO_DIRECTION = 1
xmodem_send_main
        lda #0
        sta batch_mode
        jsr xfer_choose_block_size
        jsr disk_open_read
        bcc xmodem_send_open_ok
        jmp xmodem_send_done
xmodem_send_open_ok
        lda #1
        sta block_no
        jsr xfer_zero_counts
        jsr xmodem_wait_receiver
        bcs xmodem_send_close
xmodem_send_next
        jsr xmodem_read_block
        bcs xmodem_send_eot
        lda #0
        sta retry_count
xmodem_send_retry
        jsr xmodem_send_packet
        bcs xmodem_send_close
        lda #XFER_STATE_WAIT_ACK
        jsr xfer_set_phase
        jsr xfer_get_wait
        bcs xmodem_send_retry_timeout
        cmp #ACK
        beq xmodem_send_ack
        cmp #NAK
        beq xmodem_send_retry_timeout
        cmp #CAN
        beq xmodem_send_cancel
        jmp xmodem_send_retry_timeout
xmodem_send_ack
        inc block_no
        lda #XFER_STATE_TRANSFERRING
        jsr xfer_set_phase
        jmp xmodem_send_next
xmodem_send_retry_timeout
        inc retry_count
        lda retry_count
        cmp #10
        bcc xmodem_send_retry
        jsr xfer_fail_retry
        jmp xmodem_send_close
xmodem_send_cancel
        jsr xfer_fail_cancel
        jmp xmodem_send_close
xmodem_send_eot
        lda #0
        sta retry_count
xmodem_send_eot_loop
        lda #EOT
        jsr xfer_put_byte
        bcs xmodem_send_close
        jsr xfer_get_wait
        bcs xmodem_send_eot_retry
        cmp #ACK
        beq xmodem_send_ok
xmodem_send_eot_retry
        inc retry_count
        lda retry_count
        cmp #10
        bcc xmodem_send_eot_loop
        jsr xfer_fail_retry
        jmp xmodem_send_close
xmodem_send_ok
        jsr xfer_store_count
        clc
xmodem_send_close
        php
        jsr disk_close
        plp
xmodem_send_done
        rts

xmodem_wait_receiver
        jsr xfer_get_wait
xmodem_wait_receiver_got
        bcs xmodem_wait_receiver_timeout
        cmp #NAK
        beq xmodem_wait_checksum
        cmp #CRC_C
        beq xmodem_wait_crc
        cmp #CAN
        beq xmodem_wait_cancel
        cmp #REMOTE_ABORT
        beq xmodem_wait_cancel
        jsr xfer_get_wait_more
        jmp xmodem_wait_receiver_got
xmodem_wait_checksum
        lda #0
        sta use_crc
        clc
        rts
xmodem_wait_crc
        lda #1
        sta use_crc
        clc
        rts
xmodem_wait_cancel
        jmp xfer_fail_cancel
xmodem_wait_receiver_timeout
        jmp xfer_fail_retry
.endif
.endif

.if PROTO_DIRECTION = 1
xmodem_read_block
        lda #0
        sta block_count_lo
        sta block_count_hi
        sta eof_flag
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
xmodem_read_loop
        jsr xmodem_count_reached_block
        bcs xmodem_read_full
        jsr disk_get_byte
        bcs xmodem_read_eof
        ldy #0
        sta (ZP_PTR),y
        jsr xfer_inc_count
        inc ZP_PTR
        bne xmodem_read_inc_ok
        inc ZP_PTR+1
xmodem_read_inc_ok
        inc block_count_lo
        bne xmodem_read_loop
        inc block_count_hi
        jmp xmodem_read_loop
xmodem_read_eof
        lda block_count_lo
        ora block_count_hi
        beq xmodem_read_no_data
xmodem_read_pad
        jsr xmodem_count_reached_block
        bcs xmodem_read_full
        lda #CPMEOF
        ldy #0
        sta (ZP_PTR),y
        inc ZP_PTR
        bne xmodem_read_pad_inc
        inc ZP_PTR+1
xmodem_read_pad_inc
        inc block_count_lo
        bne xmodem_read_pad
        inc block_count_hi
        jmp xmodem_read_pad
xmodem_read_full
        clc
        rts
xmodem_read_no_data
        sec
        rts
.endif

xmodem_count_reached_block
        lda block_count_hi
        cmp block_size_hi
        bne xmodem_count_not
        lda block_count_lo
        cmp block_size_lo
        bne xmodem_count_not
        sec
        rts
xmodem_count_not
        clc
        rts

.if PROTO_DIRECTION = 1
xmodem_send_packet
        lda block_size_hi
        beq xmodem_send_soh
        lda #STX
        bne xmodem_send_header
xmodem_send_soh
        lda #SOH
xmodem_send_header
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        lda block_no
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        lda block_no
        eor #$FF
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
        lda #0
        sta block_count_lo
        sta block_count_hi
        sta checksum_byte
xmodem_send_data_loop
        jsr xmodem_count_reached_block
        bcs xmodem_send_data_done
        ldy #0
        lda (ZP_PTR),y
        pha
        clc
        adc checksum_byte
        sta checksum_byte
        pla
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        jsr xfer_add_sent_byte
        inc ZP_PTR
        bne xmodem_send_data_inc
        inc ZP_PTR+1
xmodem_send_data_inc
        inc block_count_lo
        bne xmodem_send_data_loop
        inc block_count_hi
        jmp xmodem_send_data_loop
xmodem_send_data_done
        lda use_crc
        beq xmodem_send_checksum
        jsr crc_packet_buffer
        lda crc_hi
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        lda crc_lo
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        clc
        rts
xmodem_send_checksum
        lda checksum_byte
        jsr xfer_put_byte
        bcs xmodem_send_packet_fail
        clc
        rts
xmodem_send_packet_fail
        jmp xfer_fail_io
.endif

.if PROTO_ID = 1
.if PROTO_DIRECTION = 2
xmodem_recv_main
        lda #0
        sta batch_mode
        jsr xfer_choose_block_size
        jsr disk_open_write
        bcc xmodem_recv_open_ok
        jmp xmodem_recv_done
xmodem_recv_open_ok
        lda #1
        sta block_no
        jsr xfer_zero_counts
        ldy #XFER_PROTOCOL
        jsr xfer_tcb_get
        cmp #1
        beq xmodem_recv_checksum_mode
        lda #1
        sta use_crc
        lda #CRC_C
        bne xmodem_recv_request_ready
xmodem_recv_checksum_mode
        lda #0
        sta use_crc
        lda #NAK
xmodem_recv_request_ready
        sta request_byte
xmodem_recv_request
        lda request_byte
        jsr xfer_put_byte
        bcc xmodem_recv_lead
        jmp xmodem_recv_fail_io
xmodem_recv_lead
        jsr xfer_get_wait
xmodem_recv_lead_waited
        bcc xmodem_recv_got_lead
        jmp xmodem_recv_timeout
xmodem_recv_got_lead
        cmp #EOT
        beq xmodem_recv_eot
        cmp #CAN
        beq xmodem_recv_is_cancel
        cmp #REMOTE_ABORT
        bne xmodem_recv_not_cancel
xmodem_recv_is_cancel
        jmp xmodem_recv_cancel
xmodem_recv_not_cancel
        cmp #SOH
        beq xmodem_recv_128
        cmp #STX
        beq xmodem_recv_1k
        jsr xfer_get_wait_more
        jmp xmodem_recv_lead_waited
xmodem_recv_128
        lda #128
        sta block_size_lo
        lda #0
        sta block_size_hi
        jmp xmodem_recv_packet
xmodem_recv_1k
        lda #0
        sta block_size_lo
        lda #4
        sta block_size_hi
xmodem_recv_packet
        jsr xmodem_read_packet_payload
        bcs xmodem_recv_nak
        lda packet_block
        cmp block_no
        beq xmodem_recv_write
        lda block_no
        sec
        sbc #1
        cmp packet_block
        beq xmodem_recv_dup
        jmp xmodem_recv_nak
xmodem_recv_dup
        lda #ACK
        jsr xfer_put_byte
        bcs xmodem_recv_fail_io
        jmp xmodem_recv_lead
xmodem_recv_write
        jsr xmodem_write_buffer
        bcs xmodem_recv_fail_io
        inc block_no
        lda #ACK
        jsr xfer_put_byte
        bcs xmodem_recv_fail_io
        jmp xmodem_recv_lead
xmodem_recv_nak
        inc retry_count
        lda retry_count
        cmp #10
        bcs xmodem_recv_retry_exhausted
        lda request_byte
        jsr xfer_put_byte
        bcs xmodem_recv_fail_io
        jmp xmodem_recv_lead
xmodem_recv_eot
        lda #ACK
        jsr xfer_put_byte
        bcs xmodem_recv_fail_io
        jsr xfer_store_count
        clc
        jmp xmodem_recv_close
xmodem_recv_timeout
        jmp xmodem_recv_nak
xmodem_recv_retry_exhausted
        jsr xfer_fail_retry
        jmp xmodem_recv_close
xmodem_recv_cancel
        jsr xfer_fail_cancel
        jmp xmodem_recv_close
xmodem_recv_fail_io
        jsr xfer_fail_io
xmodem_recv_close
        php
        jsr disk_close
        plp
xmodem_recv_done
        rts
.endif
.endif

.if PROTO_DIRECTION = 2
xmodem_read_packet_payload
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        sta packet_block
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        clc
        adc packet_block
        cmp #$FF
        bne xmodem_read_packet_bad
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
        lda #0
        sta block_count_lo
        sta block_count_hi
        sta checksum_byte
xmodem_read_packet_loop
        jsr xmodem_count_reached_block
        bcs xmodem_read_packet_check
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        ldy #0
        sta (ZP_PTR),y
        clc
        adc checksum_byte
        sta checksum_byte
        inc ZP_PTR
        bne xmodem_read_packet_inc
        inc ZP_PTR+1
xmodem_read_packet_inc
        inc block_count_lo
        bne xmodem_read_packet_loop
        inc block_count_hi
        jmp xmodem_read_packet_loop
xmodem_read_packet_check
        lda use_crc
        beq xmodem_read_packet_checksum
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        sta recv_crc_hi
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        sta recv_crc_lo
        jsr crc_packet_buffer
        lda recv_crc_hi
        cmp crc_hi
        bne xmodem_read_packet_bad
        lda recv_crc_lo
        cmp crc_lo
        bne xmodem_read_packet_bad
        clc
        rts
xmodem_read_packet_checksum
        jsr xfer_get_wait
        bcs xmodem_read_packet_bad
        cmp checksum_byte
        bne xmodem_read_packet_bad
        clc
        rts
xmodem_read_packet_bad
        sec
        rts

xmodem_write_buffer
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
        lda #0
        sta block_count_lo
        sta block_count_hi
xmodem_write_loop
        jsr xmodem_count_reached_block
        bcs xmodem_write_done
        ldy #0
        lda (ZP_PTR),y
        jsr disk_put_byte
        bcs xmodem_write_fail
        jsr xfer_inc_count
        inc ZP_PTR
        bne xmodem_write_inc
        inc ZP_PTR+1
xmodem_write_inc
        inc block_count_lo
        bne xmodem_write_loop
        inc block_count_hi
        jmp xmodem_write_loop
xmodem_write_done
        clc
        rts
xmodem_write_fail
        sec
        rts
.endif

; ---------------------------------------------------------------------------
; YMODEM batch, backed by the same packet routines.
; ---------------------------------------------------------------------------

.if PROTO_ID = 4
.if PROTO_DIRECTION = 2
ymodem_recv_main
        lda #1
        sta use_crc
        lda #0
        sta batch_mode
        sta batch_index
        sta retry_count
        ldy #XFER_OPERATION
        jsr xfer_tcb_get
        cmp #4
        bne ymodem_recv_mode_ready
        lda #2
        sta batch_mode
        jsr ymodem_report_init
        jcs ymodem_recv_fail_io
ymodem_recv_mode_ready
        lda #128
        sta block_size_lo
        lda #0
        sta block_size_hi
        lda #0
        sta block_no
        lda #CRC_C
        jsr xfer_put_byte
        bcc ymodem_recv_header_lead
        jmp ymodem_recv_fail_io
ymodem_recv_header_lead
        jsr xfer_get_wait
ymodem_recv_header_waited
        bcc ymodem_recv_header_got
        jmp ymodem_recv_retry
ymodem_recv_header_got
        cmp #SOH
        beq ymodem_recv_header
        cmp #EOT
        bne ymodem_recv_not_empty_eot
        jmp ymodem_recv_empty_eot
ymodem_recv_not_empty_eot
        cmp #CAN
        beq ymodem_recv_is_cancel
        cmp #REMOTE_ABORT
        bne ymodem_recv_not_cancel
ymodem_recv_is_cancel
        jmp ymodem_recv_cancel
ymodem_recv_not_cancel
        jsr xfer_get_wait_more
        jmp ymodem_recv_header_waited
ymodem_recv_header
        jsr xmodem_read_packet_payload
        bcc ymodem_recv_header_ok
        jmp ymodem_recv_retry
ymodem_recv_header_ok
        lda packet_block
        jne ymodem_recv_retry
        lda packet_buffer
        jeq ymodem_recv_empty_batch
        jsr ymodem_parse_header_name
        jcs ymodem_recv_retry
        jsr ymodem_parse_size
        jcs ymodem_recv_retry
        lda remaining0
        sta declared0
        lda remaining1
        sta declared1
        lda remaining2
        sta declared2
        lda batch_mode
        cmp #2
        bne ymodem_recv_path_ready
        jsr ymodem_build_temp_path
        jcs ymodem_recv_retry
ymodem_recv_path_ready
        jsr disk_open_write
        bcc ymodem_recv_open_ok
        jmp ymodem_recv_done
ymodem_recv_open_ok
        lda #ACK
        jsr xfer_put_byte
        bcc ymodem_recv_sent_header_ack
        jmp ymodem_recv_fail_close
ymodem_recv_sent_header_ack
        lda #CRC_C
        jsr xfer_put_byte
        bcc ymodem_recv_data_start
        jmp ymodem_recv_fail_close
ymodem_recv_data_start
        lda #1
        sta block_no
        lda #0
        sta retry_count
        jsr xfer_zero_counts
ymodem_recv_data_lead
        jsr xfer_get_wait
ymodem_recv_data_waited
        jcs ymodem_recv_data_retry
        cmp #EOT
        jeq ymodem_recv_data_eot
        cmp #SOH
        beq ymodem_recv_data_128
        cmp #STX
        beq ymodem_recv_data_1k
        cmp #CAN
        jeq ymodem_recv_cancel_close
        cmp #REMOTE_ABORT
        jeq ymodem_recv_cancel_close
        jsr xfer_get_wait_more
        jmp ymodem_recv_data_waited
ymodem_recv_data_128
        lda #128
        sta block_size_lo
        lda #0
        sta block_size_hi
        jmp ymodem_recv_data_packet
ymodem_recv_data_1k
        lda #0
        sta block_size_lo
        lda #4
        sta block_size_hi
ymodem_recv_data_packet
        jsr xmodem_read_packet_payload
        jcs ymodem_recv_data_retry
        lda packet_block
        cmp block_no
        beq ymodem_recv_data_write
        lda block_no
        sec
        sbc #1
        cmp packet_block
        beq ymodem_recv_data_dup
        jmp ymodem_recv_data_retry
ymodem_recv_data_dup
        lda #0
        sta retry_count
        lda #ACK
        jsr xfer_put_byte
        jcs ymodem_recv_fail_close
        jmp ymodem_recv_data_lead
ymodem_recv_data_write
        lda remaining0
        ora remaining1
        ora remaining2
        jeq ymodem_recv_oversize
        jsr ymodem_write_limited
        jcs ymodem_recv_fail_close
        lda #0
        sta retry_count
        inc block_no
        lda #ACK
        jsr xfer_put_byte
        jcs ymodem_recv_fail_close
        jmp ymodem_recv_data_lead
ymodem_recv_data_eot
        lda #NAK
        jsr xfer_put_byte
        jcs ymodem_recv_fail_close
        jsr xfer_get_wait
        jcs ymodem_recv_fail_close
        cmp #EOT
        bne ymodem_recv_data_retry
        lda remaining0
        ora remaining1
        ora remaining2
        bne ymodem_recv_partial_close
        jsr disk_close
        lda batch_mode
        cmp #2
        bne ymodem_recv_report_done
        jsr ymodem_report_append
        bcs ymodem_recv_fail_io
        inc batch_index
ymodem_recv_report_done
        lda #ACK
        jsr xfer_put_byte
        bcs ymodem_recv_fail_io
        jsr xfer_store_count
        lda #CRC_C
        jsr xfer_put_byte
        bcs ymodem_recv_fail_io
        lda #0
        sta block_no
        jmp ymodem_recv_header_lead
ymodem_recv_partial_close
        jsr xfer_fail_retry
        jmp ymodem_recv_close
ymodem_recv_empty_batch
        lda #ACK
        jsr xfer_put_byte
        bcs ymodem_recv_fail_io
        clc
        rts
ymodem_recv_empty_eot
        lda #ACK
        jsr xfer_put_byte
        clc
        rts
ymodem_recv_retry
        inc retry_count
        lda retry_count
        cmp #10
        bcs ymodem_recv_retry_exhausted
        ; YMODEM senders start only on "C": repeat it, not NAK, so a sender
        ; started after the first request still begins (as lrzsz rb does).
        lda #CRC_C
        jsr xfer_put_byte
        bcs ymodem_recv_fail_io
        jmp ymodem_recv_header_lead
ymodem_recv_data_retry
        inc retry_count
        lda retry_count
        cmp #10
        bcs ymodem_recv_data_exhausted
        lda #NAK
        jsr xfer_put_byte
        bcs ymodem_recv_fail_close
        jmp ymodem_recv_data_lead
ymodem_recv_retry_exhausted
        jmp xfer_fail_retry
ymodem_recv_data_exhausted
        jsr xfer_fail_retry
        jmp ymodem_recv_close
ymodem_recv_oversize
        jsr xfer_fail_bad
        jmp ymodem_recv_close
ymodem_recv_cancel_close
        jsr xfer_fail_cancel
        jmp ymodem_recv_close
ymodem_recv_cancel
        jmp xfer_fail_cancel
ymodem_recv_fail_io
        jmp xfer_fail_io
ymodem_recv_fail_close
        jsr xfer_fail_io
ymodem_recv_close
        php
        jsr disk_close
        plp
ymodem_recv_done
        rts

ymodem_write_limited
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
        lda #0
        sta block_count_lo
        sta block_count_hi
ymodem_write_limited_loop
        jsr xmodem_count_reached_block
        bcs ymodem_write_limited_done
        lda remaining0
        ora remaining1
        ora remaining2
        beq ymodem_write_limited_skip
        ldy #0
        lda (ZP_PTR),y
        jsr disk_put_byte
        bcs ymodem_write_limited_fail
        jsr xfer_inc_count
        jsr ymodem_dec_remaining
ymodem_write_limited_skip
        inc ZP_PTR
        bne ymodem_write_limited_inc
        inc ZP_PTR+1
ymodem_write_limited_inc
        inc block_count_lo
        bne ymodem_write_limited_loop
        inc block_count_hi
        jmp ymodem_write_limited_loop
ymodem_write_limited_done
        clc
        rts
ymodem_write_limited_fail
        sec
        rts

ymodem_parse_size
        lda #0
        sta remaining0
        sta remaining1
        sta remaining2
        ldy #0
ymodem_parse_name
        lda packet_buffer,y
        beq ymodem_parse_size_digits
        iny
        cpy #127
        bcc ymodem_parse_name
        sec
        rts
ymodem_parse_size_digits
        iny
        cpy #128
        bcs ymodem_parse_size_bad
        lda packet_buffer,y
        cmp #'0'
        bcc ymodem_parse_size_bad
        cmp #'9'+1
        bcs ymodem_parse_size_bad
ymodem_parse_size_digit_loop
        lda packet_buffer,y
        beq ymodem_parse_size_done
        cmp #'0'
        bcc ymodem_parse_size_bad
        cmp #'9'+1
        bcs ymodem_parse_size_bad
        sec
        sbc #'0'
        sta digit_value
        jsr ymodem_mul_remaining_10
        bcs ymodem_parse_size_bad
        clc
        lda remaining0
        adc digit_value
        sta remaining0
        lda remaining1
        adc #0
        sta remaining1
        lda remaining2
        adc #0
        sta remaining2
        bcs ymodem_parse_size_bad
        iny
        cpy #128
        bcc ymodem_parse_size_digit_loop
ymodem_parse_size_done
        clc
        rts
ymodem_parse_size_bad
        sec
        rts

ymodem_parse_header_name
        ldx #0
        lda #0
        sta temp0
        sta temp1
ymodem_header_name_byte
        lda packet_buffer,x
        beq ymodem_header_name_done
        cmp #'.'
        beq ymodem_header_name_dot
        cmp #'-'
        beq ymodem_header_name_valid
        cmp #'_'
        beq ymodem_header_name_valid
        cmp #'0'
        bcc ymodem_header_name_bad
        cmp #'9'+1
        bcc ymodem_header_name_valid
        cmp #'A'
        bcc ymodem_header_name_bad
        cmp #'Z'+1
        bcs ymodem_header_name_bad
ymodem_header_name_valid
        inc temp1
        lda temp0
        beq ymodem_header_name_stem
        lda temp1
        cmp #4
        bcs ymodem_header_name_bad
        bcc ymodem_header_name_store
ymodem_header_name_stem
        lda temp1
        cmp #9
        bcs ymodem_header_name_bad
ymodem_header_name_store
        lda packet_buffer,x
        sta batch_name,x
        inx
        cpx #12
        bcc ymodem_header_name_byte
        bcs ymodem_header_name_bad
ymodem_header_name_dot
        lda temp0
        bne ymodem_header_name_bad
        lda temp1
        beq ymodem_header_name_bad
        lda #1
        sta temp0
        lda #0
        sta temp1
        lda #'.'
        sta batch_name,x
        inx
        jmp ymodem_header_name_byte
ymodem_header_name_done
        cpx #0
        beq ymodem_header_name_bad
        lda temp0
        beq ymodem_header_name_finish
        lda temp1
        beq ymodem_header_name_bad
ymodem_header_name_finish
        lda #0
        sta batch_name,x
        clc
        rts
ymodem_header_name_bad
        sec
        rts

ymodem_build_temp_path
        lda batch_index
        cmp #32
        bcs ymodem_temp_path_bad
        ldx #0
ymodem_temp_path_copy
        lda batch_temp_template,x
        sta disk_path,x
        cmp #EOL
        beq ymodem_temp_path_digits
        inx
        bne ymodem_temp_path_copy
ymodem_temp_path_digits
        lda batch_index
        ldx #'0'
ymodem_temp_tens
        cmp #10
        bcc ymodem_temp_ones
        sec
        sbc #10
        inx
        bne ymodem_temp_tens
ymodem_temp_ones
        stx disk_path+11
        clc
        adc #'0'
        sta disk_path+12
        ldx #0
ymodem_temp_save_path
        lda disk_path,x
        cmp #EOL
        beq ymodem_temp_save_end
        sta batch_path,x
        inx
        cpx #64
        bcc ymodem_temp_save_path
ymodem_temp_path_bad
        sec
        rts
ymodem_temp_save_end
        lda #0
        sta batch_path,x
        clc
        rts
.endif
.endif

.if PROTO_ID = 4
ymodem_report_init
        ldx #0
ymodem_report_init_path
        lda batch_report_path,x
        sta disk_path,x
        inx
        cmp #EOL
        bne ymodem_report_init_path
        jsr disk_open_write
        bcs ymodem_report_init_fail
        lda #<batch_report_header
        sta ZP_PTR
        lda #>batch_report_header
        sta ZP_PTR+1
        jsr ymodem_disk_put_string
        php
        jsr disk_close
        plp
ymodem_report_init_fail
        rts

ymodem_report_append
        ldx #0
ymodem_report_append_path
        lda batch_report_path,x
        sta disk_path,x
        inx
        cmp #EOL
        bne ymodem_report_append_path
        jsr disk_open_append
        bcs ymodem_report_fail
        lda #<batch_name
        sta ZP_PTR
        lda #>batch_name
        sta ZP_PTR+1
        jsr ymodem_disk_put_line
        bcs ymodem_report_close_fail
        lda #<batch_path
        sta ZP_PTR
        lda #>batch_path
        sta ZP_PTR+1
        jsr ymodem_disk_put_line
        bcs ymodem_report_close_fail
        lda declared0
        sta file_size0
        lda declared1
        sta file_size1
        lda declared2
        sta file_size2
        jsr ymodem_disk_put_decimal
        bcs ymodem_report_close_fail
        jsr disk_close
        clc
        rts
ymodem_report_close_fail
        jsr disk_close
ymodem_report_fail
        sec
        rts

ymodem_disk_put_string
        ldy #0
ymodem_disk_string_byte
        lda (ZP_PTR),y
        beq ymodem_disk_string_done
        jsr disk_put_byte
        bcs ymodem_disk_string_done
        inc ZP_PTR
        bne ymodem_disk_string_byte
        inc ZP_PTR+1
        bne ymodem_disk_string_byte
ymodem_disk_string_done
        rts

ymodem_disk_put_line
        jsr ymodem_disk_put_string
        bcs ymodem_disk_line_done
        lda #EOL
        jsr disk_put_byte
ymodem_disk_line_done
        rts

ymodem_disk_put_decimal
        lda #0
        sta decimal_digits
ymodem_disk_decimal_div
        lda file_size0
        ora file_size1
        ora file_size2
        beq ymodem_disk_decimal_emit
        jsr ymodem_divide_size_10
        lda decimal_remainder
        pha
        inc decimal_digits
        jmp ymodem_disk_decimal_div
ymodem_disk_decimal_emit
        lda decimal_digits
        bne ymodem_disk_decimal_loop
        lda #'0'
        jsr disk_put_byte
        bcs ymodem_disk_decimal_done
        jmp ymodem_disk_decimal_eol
ymodem_disk_decimal_loop
        pla
        clc
        adc #'0'
        jsr disk_put_byte
        bcs ymodem_disk_decimal_done
        dec decimal_digits
        bne ymodem_disk_decimal_loop
ymodem_disk_decimal_eol
        lda #EOL
        jsr disk_put_byte
ymodem_disk_decimal_done
        rts
.endif

.if PROTO_ID = 4
.if PROTO_DIRECTION = 2
ymodem_mul_remaining_10
        lda remaining0
        sta temp0
        lda remaining1
        sta temp1
        lda remaining2
        sta temp2
        asl remaining0
        rol remaining1
        rol remaining2
        bcs ymodem_mul_overflow
        asl remaining0
        rol remaining1
        rol remaining2
        bcs ymodem_mul_overflow
        asl remaining0
        rol remaining1
        rol remaining2
        bcs ymodem_mul_overflow
        clc
        lda remaining0
        adc temp0
        sta remaining0
        lda remaining1
        adc temp1
        sta remaining1
        lda remaining2
        adc temp2
        sta remaining2
        bcs ymodem_mul_overflow
        clc
        lda remaining0
        adc temp0
        sta remaining0
        lda remaining1
        adc temp1
        sta remaining1
        lda remaining2
        adc temp2
        sta remaining2
        bcs ymodem_mul_overflow
        clc
        rts
ymodem_mul_overflow
        sec
        rts

ymodem_dec_remaining
        lda remaining0
        bne ymodem_dec_remaining_lo
        lda remaining1
        bne ymodem_dec_remaining_mid
        dec remaining2
ymodem_dec_remaining_mid
        dec remaining1
ymodem_dec_remaining_lo
        dec remaining0
        rts
.endif
.endif

.if PROTO_ID = 4
; Shared by receive-side report formatting and send-side header formatting.
ymodem_divide_size_10
        lda #0
        sta decimal_remainder
        ldx #24
ymodem_divide_size_bit
        asl file_size0
        rol file_size1
        rol file_size2
        rol decimal_remainder
        lda decimal_remainder
        cmp #10
        bcc ymodem_divide_size_next
        sbc #10
        sta decimal_remainder
        inc file_size0
ymodem_divide_size_next
        dex
        bne ymodem_divide_size_bit
        rts
.endif

.if PROTO_ID = 4
.if PROTO_DIRECTION = 1
ymodem_send_main
        jsr xfer_choose_block_size
        lda #0
        sta batch_mode
        sta batch_index
        ldy #XFER_OPERATION
        jsr xfer_tcb_get
        cmp #3
        bne ymodem_send_have_path
        lda #1
        sta batch_mode
        jsr ymodem_report_init
        jcs ymodem_send_fail_io
        jsr ymodem_batch_load_next
        bcc ymodem_send_have_path
        jmp ymodem_send_done
ymodem_send_have_path
        jsr ymodem_count_file
        bcc ymodem_send_count_ok
        jmp ymodem_send_done
ymodem_send_count_ok
        lda file_size0
        sta declared0
        lda file_size1
        sta declared1
        lda file_size2
        sta declared2
        jsr disk_open_read
        bcc ymodem_send_open_ok
        jmp ymodem_send_done
ymodem_send_open_ok
        lda #1
        sta use_crc
        jsr xfer_zero_counts
        jsr ymodem_wait_c
        bcc ymodem_send_ready
        jmp ymodem_send_close
ymodem_send_ready
        jsr ymodem_build_header
        lda #0
        sta block_no
        lda #128
        sta block_size_lo
        lda #0
        sta block_size_hi
        jsr xmodem_send_packet
        jcs ymodem_send_close
        jsr xfer_get_wait
        jcs ymodem_send_close
        cmp #ACK
        jne ymodem_send_retry_fail
        jsr xfer_get_wait
        jcs ymodem_send_close
        cmp #CRC_C
        jne ymodem_send_retry_fail
        lda #0
        sta block_size_lo
        lda #4
        sta block_size_hi
        lda #1
        sta block_no
ymodem_send_data_next
        jsr xmodem_read_block
        bcs ymodem_send_data_eot
        jsr xmodem_send_packet
        jcs ymodem_send_close
        jsr xfer_get_wait
        jcs ymodem_send_retry_fail
        cmp #ACK
        jne ymodem_send_retry_fail
        inc block_no
        jmp ymodem_send_data_next
ymodem_send_data_eot
        lda #EOT
        jsr xfer_put_byte
        jcs ymodem_send_close
        jsr xfer_get_wait
        bcs ymodem_send_retry_fail
        cmp #NAK
        bne ymodem_send_retry_fail
        lda #EOT
        jsr xfer_put_byte
        bcs ymodem_send_close
        jsr xfer_get_wait
        bcs ymodem_send_retry_fail
        cmp #ACK
        bne ymodem_send_retry_fail
        jsr xfer_get_wait
        bcs ymodem_send_retry_fail
        cmp #CRC_C
        bne ymodem_send_retry_fail
        jsr disk_close
        lda batch_mode
        beq ymodem_send_empty_header
        jsr ymodem_report_append
        bcs ymodem_send_fail_io
        inc batch_index
        jsr ymodem_batch_load_next
        bcs ymodem_send_empty_header
        jsr ymodem_count_file
        bcs ymodem_send_retry_fail
        lda file_size0
        sta declared0
        lda file_size1
        sta declared1
        lda file_size2
        sta declared2
        jsr disk_open_read
        bcs ymodem_send_retry_fail
        lda #1
        sta use_crc
        jmp ymodem_send_ready
ymodem_send_empty_header
        jsr ymodem_clear_packet
        lda #0
        sta block_no
        lda #128
        sta block_size_lo
        lda #0
        sta block_size_hi
        jsr xmodem_send_packet
        bcs ymodem_send_close
        jsr xfer_get_wait
        bcs ymodem_send_retry_fail
        cmp #ACK
        bne ymodem_send_retry_fail
        jsr xfer_store_count
        clc
        jmp ymodem_send_close
ymodem_send_retry_fail
        jsr xfer_fail_retry
        jmp ymodem_send_close
ymodem_send_fail_io
        jsr xfer_fail_io
ymodem_send_close
        php
        jsr disk_close
        plp
ymodem_send_done
        rts

ymodem_wait_c
        jsr xfer_get_wait
        bcs ymodem_wait_c_fail
        cmp #CRC_C
        beq ymodem_wait_c_ok
        cmp #CAN
        beq ymodem_wait_cancel
        jmp ymodem_wait_c
ymodem_wait_c_ok
        clc
        rts
ymodem_wait_cancel
        jmp xfer_fail_cancel
ymodem_wait_c_fail
        jmp xfer_fail_retry

ymodem_count_file
        jsr disk_open_read
        bcs ymodem_count_done
        lda #0
        sta file_size0
        sta file_size1
        sta file_size2
ymodem_count_loop
        jsr disk_get_byte
        bcs ymodem_count_eof
        inc file_size0
        bne ymodem_count_loop
        inc file_size1
        bne ymodem_count_loop
        inc file_size2
        jmp ymodem_count_loop
ymodem_count_eof
        jsr disk_close
        clc
ymodem_count_done
        rts

ymodem_batch_load_next
        ldx #0
ymodem_batch_spool_path
        lda batch_spool_path,x
        sta disk_path,x
        inx
        cmp #EOL
        bne ymodem_batch_spool_path
        jsr disk_open_read
        jcs ymodem_batch_load_fail
        lda #3
        jsr ymodem_spool_skip_lines
        jcs ymodem_batch_load_close_fail
        lda #<batch_line
        sta ZP_PTR
        lda #>batch_line
        sta ZP_PTR+1
        ldx #7
        jsr ymodem_spool_read_line
        bcs ymodem_batch_load_close_fail
        jsr ymodem_parse_batch_count
        bcs ymodem_batch_load_close_fail
        lda #1
        jsr ymodem_spool_skip_lines
        bcs ymodem_batch_load_close_fail
        lda batch_index
        cmp batch_count
        bcs ymodem_batch_no_more
        tax
ymodem_batch_skip_entry
        cpx #0
        beq ymodem_batch_read_entry
        txa
        pha
        lda #5
        jsr ymodem_spool_skip_lines
        pla
        tax
        bcs ymodem_batch_load_close_fail
        dex
        bne ymodem_batch_skip_entry
ymodem_batch_read_entry
        lda #2
        jsr ymodem_spool_skip_lines
        bcs ymodem_batch_load_close_fail
        lda #<batch_path
        sta ZP_PTR
        lda #>batch_path
        sta ZP_PTR+1
        ldx #64
        jsr ymodem_spool_read_line
        bcs ymodem_batch_load_close_fail
        lda #<batch_name
        sta ZP_PTR
        lda #>batch_name
        sta ZP_PTR+1
        ldx #12
        jsr ymodem_spool_read_line
        bcs ymodem_batch_load_close_fail
        lda #1
        jsr ymodem_spool_skip_lines
        bcs ymodem_batch_load_close_fail
        jsr disk_close
        jsr ymodem_validate_batch_path
        bcs ymodem_batch_load_fail
        jsr ymodem_validate_batch_name
        bcs ymodem_batch_load_fail
        ldx #0
ymodem_batch_copy_path
        lda batch_path,x
        beq ymodem_batch_copy_end
        sta disk_path,x
        inx
        cpx #64
        bcc ymodem_batch_copy_path
        bcs ymodem_batch_load_fail
ymodem_batch_copy_end
        lda #EOL
        sta disk_path,x
        clc
        rts
ymodem_batch_no_more
        jsr disk_close
        sec
        rts
ymodem_batch_load_close_fail
        jsr disk_close
ymodem_batch_load_fail
        sec
        rts

ymodem_spool_skip_lines
        sta spool_lines
ymodem_spool_skip_byte
        jsr disk_get_byte
        bcs ymodem_spool_skip_fail
        cmp #EOL
        bne ymodem_spool_skip_byte
        dec spool_lines
        bne ymodem_spool_skip_byte
        clc
        rts
ymodem_spool_skip_fail
        sec
        rts

ymodem_spool_read_line
        stx spool_capacity
        ldy #0
ymodem_spool_line_byte
        jsr disk_get_byte
        bcs ymodem_spool_line_fail
        cmp #EOL
        beq ymodem_spool_line_done
        cpy spool_capacity
        bcs ymodem_spool_line_fail
        sta (ZP_PTR),y
        iny
        bne ymodem_spool_line_byte
ymodem_spool_line_done
        lda #0
        sta (ZP_PTR),y
        clc
        rts
ymodem_spool_line_fail
        sec
        rts

ymodem_parse_batch_count
        lda #0
        sta batch_count
        ldx #0
ymodem_batch_count_digit
        lda batch_line,x
        beq ymodem_batch_count_done
        cmp #'0'
        bcc ymodem_batch_count_bad
        cmp #'9'+1
        bcs ymodem_batch_count_bad
        sec
        sbc #'0'
        sta digit_value
        lda batch_count
        asl
        sta temp0
        asl
        asl
        clc
        adc temp0
        clc
        adc digit_value
        sta batch_count
        inx
        cpx #3
        bcc ymodem_batch_count_digit
ymodem_batch_count_done
        lda batch_count
        beq ymodem_batch_count_bad
        cmp #33
        bcs ymodem_batch_count_bad
        clc
        rts
ymodem_batch_count_bad
        lda #0
        sta batch_count
        sec
        rts

ymodem_validate_batch_path
        lda batch_path
        cmp #'D'
        bne ymodem_batch_value_bad
        lda batch_path+1
        cmp #'1'
        bne ymodem_batch_value_bad
        lda batch_path+2
        cmp #':'
        bne ymodem_batch_value_bad
        lda batch_path+3
        cmp #'>'
        bne ymodem_batch_value_bad
        ldx #4
        lda #0
        sta temp0
ymodem_batch_path_byte
        lda batch_path,x
        beq ymodem_batch_value_ok
        cmp #32
        bcc ymodem_batch_value_bad
        cmp #127
        bcs ymodem_batch_value_bad
        cmp #','
        beq ymodem_batch_value_bad
        cmp #'<'
        beq ymodem_batch_value_bad
        cmp #'.'
        bne ymodem_batch_path_store
        lda temp0
        cmp #'.'
        beq ymodem_batch_value_bad
        lda #'.'
ymodem_batch_path_store
        sta temp0
        inx
        cpx #64
        bcc ymodem_batch_path_byte
ymodem_batch_value_bad
        sec
        rts
ymodem_batch_value_ok
        clc
        rts

ymodem_validate_batch_name
        ldx #0
        lda #0
        sta temp0
        sta temp1
ymodem_batch_name_byte
        lda batch_name,x
        beq ymodem_batch_name_done
        cmp #'.'
        beq ymodem_batch_name_dot
        cmp #'-'
        beq ymodem_batch_name_valid
        cmp #'_'
        beq ymodem_batch_name_valid
        cmp #'0'
        bcc ymodem_batch_value_bad
        cmp #'9'+1
        bcc ymodem_batch_name_valid
        cmp #'A'
        bcc ymodem_batch_value_bad
        cmp #'Z'+1
        bcs ymodem_batch_value_bad
ymodem_batch_name_valid
        inc temp1
        lda temp0
        beq ymodem_batch_name_stem
        lda temp1
        cmp #4
        bcs ymodem_batch_value_bad
        bcc ymodem_batch_name_next
ymodem_batch_name_stem
        lda temp1
        cmp #9
        bcs ymodem_batch_value_bad
ymodem_batch_name_next
        inx
        cpx #12
        bcc ymodem_batch_name_byte
        bcs ymodem_batch_value_bad
ymodem_batch_name_dot
        lda temp0
        bne ymodem_batch_value_bad
        lda temp1
        beq ymodem_batch_value_bad
        lda #1
        sta temp0
        lda #0
        sta temp1
        jmp ymodem_batch_name_next
ymodem_batch_name_done
        cpx #0
        beq ymodem_batch_value_bad
        lda temp0
        beq ymodem_batch_value_ok
        lda temp1
        beq ymodem_batch_value_bad
        clc
        rts

ymodem_clear_packet
        lda #<packet_buffer
        sta ZP_PTR
        lda #>packet_buffer
        sta ZP_PTR+1
        lda #0
        sta block_count_lo
ymodem_clear_loop
        ldy #0
        lda #0
        sta (ZP_PTR),y
        inc ZP_PTR
        bne ymodem_clear_inc
        inc ZP_PTR+1
ymodem_clear_inc
        inc block_count_lo
        bpl ymodem_clear_loop
        rts

ymodem_build_header
        jsr ymodem_clear_packet
        jsr ymodem_copy_name
        iny
        jsr ymodem_write_decimal_size
        rts

ymodem_copy_name
        lda batch_mode
        beq ymodem_copy_request_name
        ldy #0
ymodem_copy_batch_name
        lda batch_name,y
        beq ymodem_copy_batch_name_end
        sta packet_buffer,y
        iny
        cpy #12
        bcc ymodem_copy_batch_name
ymodem_copy_batch_name_end
        ; name_copy_done terminates at packet_index, so record the batch name length.
        sty packet_index
        jmp ymodem_name_copy_done
ymodem_copy_request_name
        ldy #XFER_PATH_LEN
        jsr xfer_tcb_get
        sta path_len
        lda #0
        sta name_start
        ldy #0
ymodem_name_scan
        cpy path_len
        beq ymodem_name_copy
        tya
        pha
        clc
        adc #XFER_PATH
        tay
        jsr xfer_tcb_get
        cmp #'>'
        beq ymodem_name_delim
        cmp #':'
        beq ymodem_name_delim
        pla
        tay
        iny
        bne ymodem_name_scan
ymodem_name_delim
        pla
        tay
        iny
        sty name_start
        jmp ymodem_name_scan
ymodem_name_copy
        ldy #0
        sty packet_index
        ldy name_start
ymodem_name_copy_loop
        cpy path_len
        beq ymodem_name_copy_done
        cpy #64
        bcs ymodem_name_copy_done
        tya
        pha
        clc
        adc #XFER_PATH
        tay
        jsr xfer_tcb_get
        ldy packet_index
        sta packet_buffer,y
        inc packet_index
        pla
        tay
        iny
        jmp ymodem_name_copy_loop
ymodem_name_copy_done
        ldy packet_index
        lda #0
        sta packet_buffer,y
        rts

ymodem_write_decimal_size
        lda #0
        sta decimal_digits
ymodem_size_div_loop
        lda file_size0
        ora file_size1
        ora file_size2
        beq ymodem_size_emit
        jsr ymodem_divide_size_10
        lda decimal_remainder
        pha
        inc decimal_digits
        jmp ymodem_size_div_loop
ymodem_size_emit
        lda decimal_digits
        bne ymodem_size_emit_loop
        lda #'0'
        sta packet_buffer,y
        iny
        rts
ymodem_size_emit_loop
        pla
        clc
        adc #'0'
        sta packet_buffer,y
        iny
        dec decimal_digits
        bne ymodem_size_emit_loop
        rts

ymodem_write_byte_decimal
        sta decimal_value
        lda #'0'
        sta digit_started
        lda decimal_value
        ldx #'0'
ymodem_decimal_hundreds
        cmp #100
        bcc ymodem_decimal_tens
        sec
        sbc #100
        inx
        jmp ymodem_decimal_hundreds
ymodem_decimal_tens
        stx digit_char
        cpx #'0'
        beq ymodem_decimal_tens_prepare
        txa
        jsr ymodem_put_decimal_char
ymodem_decimal_tens_prepare
        ldx #'0'
ymodem_decimal_tens_loop
        cmp #10
        bcc ymodem_decimal_ones
        sec
        sbc #10
        inx
        jmp ymodem_decimal_tens_loop
ymodem_decimal_ones
        stx digit_char
        cpx #'0'
        bne ymodem_decimal_write_tens
        lda digit_started
        cmp #'1'
        bne ymodem_decimal_write_ones
ymodem_decimal_write_tens
        txa
        jsr ymodem_put_decimal_char
ymodem_decimal_write_ones
        clc
        adc #'0'
        jsr ymodem_put_decimal_char
        rts

ymodem_write_three_digits
        sta decimal_value
        lda decimal_value
        ldx #'0'
ymodem_three_hundreds
        cmp #100
        bcc ymodem_three_tens
        sec
        sbc #100
        inx
        jmp ymodem_three_hundreds
ymodem_three_tens
        txa
        jsr ymodem_put_decimal_char
        ldx #'0'
ymodem_three_tens_loop
        cmp #10
        bcc ymodem_three_ones
        sec
        sbc #10
        inx
        jmp ymodem_three_tens_loop
ymodem_three_ones
        txa
        jsr ymodem_put_decimal_char
        clc
        adc #'0'
        jsr ymodem_put_decimal_char
        rts

ymodem_put_decimal_char
        sta packet_buffer,y
        iny
        lda #'1'
        sta digit_started
        rts
.endif
.endif

; ---------------------------------------------------------------------------
; CRC-16/XMODEM
; ---------------------------------------------------------------------------

crc_packet_buffer
        lda #0
        sta crc_hi
        sta crc_lo
        lda #<packet_buffer
        sta ZP_PTR2
        lda #>packet_buffer
        sta ZP_PTR2+1
        lda #0
        sta block_count_lo
        sta block_count_hi
crc_packet_loop
        jsr xmodem_count_reached_block
        bcs crc_packet_done
        ldy #0
        lda (ZP_PTR2),y
        jsr crc_update_byte
        inc ZP_PTR2
        bne crc_packet_inc
        inc ZP_PTR2+1
crc_packet_inc
        inc block_count_lo
        bne crc_packet_loop
        inc block_count_hi
        jmp crc_packet_loop
crc_packet_done
        rts

crc_update_byte
        eor crc_hi
        sta crc_hi
        ldx #8
crc_update_bit
        asl crc_lo
        rol crc_hi
        bcc crc_update_next
        lda crc_hi
        eor #$10
        sta crc_hi
        lda crc_lo
        eor #$21
        sta crc_lo
crc_update_next
        dex
        bne crc_update_bit
        rts

xfer_table_ptr dta a(0)
xfer_block_ptr dta a(0)
xfer_saved_zero_page dta b(0,0,0,0,0,0)
xfer_network dta b(0)
xfer_suspended dta b(0)
cmd_index dta b(0)
cmd_char dta b(0)
cmd_copy_base dta b(0)
cmd_copy_max dta b(0)
cmd_copy_len_offset dta b(0)
cmd_copy_len dta b(0)
xfer_offset dta b(0)
xfer_error_class dta b(0)
xfer_error_detail dta b(0)
xfer_error_dos dta b(0)
wait_lo dta b(0)
wait_hi dta b(0)
wait_jiffy dta b(0)
path_len dta b(0)
disk_status dta b(0)
disk_byte dta b(0)
block_size_lo dta b(0)
block_size_hi dta b(0)
block_count_lo dta b(0)
block_count_hi dta b(0)
block_no dta b(0)
packet_block dta b(0)
retry_count dta b(0)
use_crc dta b(0)
request_byte dta b(0)
checksum_byte dta b(0)
recv_crc_hi dta b(0)
recv_crc_lo dta b(0)
crc_hi dta b(0)
crc_lo dta b(0)
eof_flag dta b(0)
byte_count0 dta b(0)
byte_count1 dta b(0)
byte_count2 dta b(0)
byte_count3 dta b(0)
remaining0 dta b(0)
remaining1 dta b(0)
remaining2 dta b(0)
declared0 dta b(0)
declared1 dta b(0)
declared2 dta b(0)
temp0 dta b(0)
temp1 dta b(0)
temp2 dta b(0)
digit_value dta b(0)
file_size0 dta b(0)
file_size1 dta b(0)
file_size2 dta b(0)
name_start dta b(0)
packet_index dta b(0)
decimal_value dta b(0)
digit_started dta b(0)
digit_char dta b(0)
decimal_digits dta b(0)
decimal_remainder dta b(0)
batch_mode dta b(0)
batch_index dta b(0)
batch_count dta b(0)
spool_lines dta b(0)
spool_capacity dta b(0)
batch_line .ds 8
batch_name .ds 13
batch_path .ds 65
batch_spool_path dta c'D1:>DATA>XFERBAT.DAT',$9B
batch_report_path dta c'D1:>DATA>XFERRPT.DAT',$9B
batch_report_header dta c'FRPT,1',$9B,0
batch_temp_template dta c'D1:>DATA>YB00.TMP',$9B
disk_path dta b(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
          dta b(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
          dta b(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
          dta b(0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0)
          dta b(0,0)
packet_buffer
          :1024 dta b(0)

        org RUNAD
        dta a(xfer_protocol_entry)

        end
