; =============================================================================
; ATARI 8-BIT YMODEM-BATCH RECEIVER ENGINE (MADS ASSEMBLER)
; Supports dynamically switching between 128-byte (SOH) and 1024-byte (STX) blocks
; Implements CCITT CRC-16 error checking via R: Serial Handlers
; =============================================================================

    org $4000            ; Program execution start address

; --- Atari OS Equates ---
ICHID   = $0340          ; IOCB Command ID
ICBAL   = $0344          ; Buffer Address Low
ICBAH   = $0345          ; Buffer Address High
ICBLL   = $0348          ; Buffer Length Low
ICBLH   = $0349          ; Buffer Length High
CIOV    = $E456          ; CIO Vector Address

; --- Protocol Control Characters ---
SOH     = $01            ; Start of Header (128 bytes)
STX     = $02            ; Start of Header (1024 bytes / 1K)
EOT     = $04            ; End of Transmission
ACK     = $06            ; Acknowledge
NAK     = $15            ; Negative Acknowledge
CAN     = $18            ; Cancel
CRC_C   = $43            ; 'C' character to trigger CRC mode

; --- Zero Page Variables ---
    org $80
pkt_num     .byte 0      ; Target packet sequence pointer
pkt_inv     .byte 0      ; Complemented packet sequence tracker
crc_lo      .byte 0      ; CRC-16 Low byte accumulator
crc_hi      .byte 0      ; CRC-16 High byte accumulator
blk_len_lo  .byte 0      ; Dynamic block parsing length low
blk_len_hi  .byte 0      ; Dynamic block parsing length high
buf_ptr_lo  .byte 0      ; Indirect memory pointer low
buf_ptr_hi  .byte 0      ; Indirect memory pointer high
retry_cnt   .byte 0      ; Resend attempt threshold counter
is_file_0   .byte 0      ; Flag: 1 = Processing structural Packet 0

    org $4000

; =============================================================================
; MAIN ENTRANCE
; =============================================================================
start:
    jsr open_r_device    ; Fire up the R: handler 
    bne fatal_error
    
    jsr ymodem_receive_batch
    
    jsr close_r_device
    rts

fatal_error:
    rts

; =============================================================================
; YMODEM BATCH RECEIVER LOOP
; =============================================================================
ymodem_receive_batch:
    lda #1
    sta is_file_0        ; The transfer MUST begin with structural Packet 0

next_file_session:
    lda #0
    sta pkt_num          ; File sessions explicitly begin at Packet 0
    sta retry_cnt

ym_init_loop:
    lda #CRC_C           ; YMODEM explicitly demands CRC-16 by broadcasting 'C'
    jsr send_byte
    
ym_wait_block:
    jsr get_byte         ; Listen to the wire
    bne ym_timeout_err
    
    cmp #EOT             ; End of current file?
    beq ym_handle_eot
    cmp #CAN             ; Structural transmission abort?
    beq ym_abort
    cmp #SOH             ; Standard 128-byte block (Packet 0 uses this)
    beq set_len_128
    cmp #STX             ; Performance 1024-byte (1K) data block
    beq set_len_1024
    
    jmp ym_error_retry

set_len_128:
    lda #128
    sta blk_len_lo
    lda #0
    sta blk_len_hi
    jmp process_payload

set_len_1024:
    lda #0
    sta blk_len_lo
    lda #4               ; 4 * 256 = 1024 bytes
    sta blk_len_hi

process_payload:
    jsr get_byte         ; Pull packet number tracking index
    sta pkt_inv
    jsr get_byte         ; Pull inverted tracking byte
    
    ; Sanity check block validation
    lda pkt_inv
    clc
    adc pkt_num
    cmp #$FF
    bne ym_nak_retry

    ; --- Setup Data Destination Pointer ---
    lda #<big_buffer
    sta buf_ptr_lo
    lda #>big_buffer
    sta buf_ptr_hi

    ; --- Clear Working CRC-16 States ---
    lda #0
    sta crc_lo
    sta crc_hi

    ; --- Ingest Data Loop ---
    ldy #0               ; Indirect index initialization
rx_data_loop:
    phy                  ; Cache index registers safely onto stack
    jsr get_byte
    ply
    sta (buf_ptr_lo),y   ; Write directly out to memory layout
    
    jsr calc_crc16       ; Feed accumulator byte through CRC-16 routine
    
    iny
    bne check_page_done
    inc buf_ptr_hi       ; Bump tracking register page bounds if Y rolls over
    
check_page_done:
    ; Decrement block length trackers
    lda blk_len_lo
    bne dec_lo
    dec blk_len_hi
dec_lo:
    dec blk_len_lo

    lda blk_len_lo
    ora blk_len_hi
    bne rx_data_loop     ; Loop until 128 or 1024 bytes are fully read

    ; --- Validate Appended Transmit CRC Bytes ---
    jsr get_byte         ; Extract high byte from stream
    cmp crc_hi
    bne ym_nak_retry
    jsr get_byte         ; Extract low byte from stream
    cmp crc_lo
    bne ym_nak_retry

    ; --- Packet Integrous! Check context state ---
    lda is_file_0
    beq write_data_block

    ; If we are here, we parsed Packet 0. Look at first byte of payload
    lda big_buffer
    beq ym_all_done      ; If Packet 0 is completely empty, Batch is done!
    
    jsr parse_packet_zero ; Extracts file metadata & opens DOS handle D:
    lda #0
    sta is_file_0        ; Drop flag: next packets are raw sequential data
    
    lda #ACK             ; Acknowledge Packet 0
    jsr send_byte
    lda #CRC_C           ; Restart file stream pacing with a fresh 'C'
    jsr send_byte
    inc pkt_num          ; Jump tracking to Data Packet 1
    jmp ym_wait_block

write_data_block:
    jsr write_to_disk    ; Flush verified payload chunks out to DOS drive
    inc pkt_num          ; Advance targeted block numbers forward
    lda #ACK
    jsr send_byte
    jmp ym_wait_block

ym_nak_retry:
    lda #NAK
    jsr send_byte
    jmp ym_wait_block

ym_error_retry:
    inc retry_cnt
    lda retry_cnt
    cmp #10
    bne ym_init_loop
    jmp ym_abort

ym_handle_eot:
    lda #ACK             ; Ack the EOT to close current file handle
    jsr send_byte
    jsr close_disk_file  ; Close current D: file
    lda #1
    sta is_file_0        ; Flip context back to looking for next Packet 0
    jmp next_file_session ; Restart loop for next file in batch sequence

ym_all_done:
    lda #ACK             ; Final Ack to close the entire batch transfer session
    jsr send_byte
    rts

ym_timeout_err:
ym_abort:
    lda #CAN             ; Drop multi-abort override overrides onto wire
    jsr send_byte
    jsr send_byte
    rts

; =============================================================================
; SUBSYSTEMS: CCITT CRC-16 ENGINE
; =============================================================================
; Computes standard XMODEM/YMODEM CRC-16 (Polynomial $1021) on the fly.
; Input: Accumulator (A) contains byte to mix into crc_hi/crc_lo
; =============================================================================
calc_crc16:
    eor crc_hi           ; XOR byte into CRC top page
    sta crc_hi
    ldx #8               ; Run calculations across 8 internal bits
crc_bit_loop:
    asl crc_lo           ; Shift left overall sequence
    rol crc_hi
    bcc crc_no_poly      ; If bit dropped isn't set, bypass polynomial mixing
    lda crc_hi
    eor #$10             ; Apply standard CCITT polynomial mask high page
    sta crc_hi
    lda crc_lo
    eor #$21             ; Apply standard CCITT polynomial mask low page
    sta crc_lo
crc_no_poly:
    dex
    bne crc_bit_loop
    rts

; =============================================================================
; SUBSYSTEMS: LOW-LEVEL CIO SERIAL I/O HANDLERS
; =============================================================================
open_r_device:
    ldx #$20             ; IOCB #2 Target Offset
    lda #$03             ; CIO OPEN command
    sta ICHID,x
    lda #<r_dev_string
    sta ICBAL,x
    lda #>r_dev_string
    sta ICBAH,x
    lda #$0C             ; Concurrent Read/Write mode
    sta $034A,x
    jsr CIOV
    tya
    rts

close_r_device:
    ldx #$20
    lda #$0C             ; CIO CLOSE command
    sta ICHID,x
    jsr CIOV
    rts

send_byte:
    ldx #$20
    sta $034A,x          ; Store transfer byte temporarily in workspace area
    lda #$0B             ; CIO PUT BYTES command
    sta ICHID,x
    lda #0
    sta ICBLL,x
    sta ICBLH,x
    jsr CIOV
    rts

get_byte:
    ldx #$20
    lda #$07             ; CIO GET BYTES command
    sta ICHID,x
    lda #0
    sta ICBLL,x
    sta ICBLH,x
    jsr CIOV
    tya                  ; Check CIO response status code in Y
    cpy #1               ; Code 1 = Clean processing success
    beq rx_byte_ok
    lda #$FF             ; Error fallback state
    rts
rx_byte_ok:
    lda $034A,x          ; Pull raw register byte back to Accumulator
    ldy #0
    rts

; =============================================================================
; PLACEHOLDER DISK CIO MODULES
; =============================================================================
parse_packet_zero:
    ; In a production implementation, you loop through 'big_buffer' starting
    ; at index 0. The characters up to the first $00 byte form the file name string.
    ; Characters immediately after form the file size scalar.
    ; You use this name to construct a "D:FILENAME.EXT" string and execute a CIO Open.
    rts

write_to_disk:
    rts                  ; Issue a CIO PUT BYTES to the active D: IOCB slot

close_disk_file:
    rts                  ; Issue a CIO CLOSE to the active D: IOCB slot

; =============================================================================
; MEMORY STRUCTURE LAYOUTS AND STATIC BUFFERS
; =============================================================================
r_dev_string:
    .by "R:", $9B        ; Standard Atari ATASCII EOL terminator code ($9B)

    .align $100          ; Absolute cross-page execution boundary stabilization
big_buffer:
    .skip 1024           ; Full payload storage ring for 1K blocks

    run start
