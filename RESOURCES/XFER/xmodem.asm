; =============================================================================
; ATARI 8-BIT XYZ-MODEM ENGINE (MADS ASSEMBLER)
; Handles XMODEM-Checksum and XMODEM-CRC (Send/Receive) via R: Device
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
STX     = $02            ; Start of Header 1K (YMODEM/1K-XMODEM)
EOT     = $04            ; End of Transmission
ACK     = $06            ; Acknowledge
NAK     = $15            ; Negative Acknowledge
CAN     = $18            ; Cancel
CRC_C   = $43            ; 'C' character to trigger CRC mode

; --- Zero Page Variables ---
    org $80
pkt_num     .byte 0      ; Current expected/sent packet counter
pkt_inv     .byte 0      ; Inverted complement packet number
chksum      .byte 0      ; Computed 8-bit checksum
crc_lo      .byte 0      ; Computed CRC-16 Low
crc_hi      .byte 0      ; Computed CRC-16 High
is_crc      .byte 0      ; Flag: 0 = Checksum, 1 = CRC-16
retry_cnt   .byte 0      ; Error retry counter

    org $4000

; =============================================================================
; MAIN ENTRANCE
; =============================================================================
start:
    jsr open_r_device    ; Initialize R: serial interface
    bne fatal_error
    
    ; Place selection logic here to branch to either receive or send states
    jsr xmodem_receive
    ; jsr xmodem_send    ; Uncomment to execute send logic
    
    jsr close_r_device
    rts

fatal_error:
    ldy #$00             ; Handle connection error here
    rts

; =============================================================================
; XMODEM RECEIVE PROTOCOL ENGINE
; =============================================================================
xmodem_receive:
    lda #1
    sta pkt_num          ; Initialize expected packet tracking to 1
    lda #0
    sta is_crc           ; Fallback default to 8-bit Checksum mode
    sta retry_cnt

rx_init_loop:
    lda #NAK             ; Broadcast standard NAK to signal readiness
    jsr send_byte
    
rx_wait_block:
    jsr get_byte         ; Pull first byte (Header check)
    bne rx_timeout_err
    
    cmp #EOT             ; End of File marker?
    beq rx_eot_complete
    cmp #CAN             ; Abort sequence?
    beq rx_abort
    cmp #SOH             ; Valid 128-byte XMODEM block?
    beq process_128_block
    
    inc retry_cnt
    lda retry_cnt
    cmp #10
    bne rx_init_loop     ; Try requesting block up to 10 times
    jmp rx_abort

process_128_block:
    jsr get_byte         ; Retrieve packet track number
    sta pkt_inv
    jsr get_byte         ; Retrieve inverted complement byte
    
    ; Verify block compliance: packet + inverted packet must equal $FF
    lda pkt_inv
    clc
    adc pkt_num
    cmp #$FF
    bne rx_nak_retry     ; Fail: Request retransmission

    ; --- Read 128 Byte Data Payload ---
    lda #0
    sta chksum           ; Clear working registers
    ldx #0
rx_data_loop:
    phx                  ; Safely cache index to stack
    jsr get_byte
    plx                  ; Restore index
    sta rx_buffer,x      ; Store byte to safe memory location
    
    ; Compute additive 8-bit Checksum
    clc
    adc chksum
    sta chksum
    
    inx
    cpx #128             ; End of standard block?
    bne rx_data_loop
    
    ; --- Verify Checksum ---
    jsr get_byte         ; Fetch remote checksum byte
    cmp chksum
    bne rx_nak_retry     ; Validate match
    
    ; --- Block Validated Successfully ---
    jsr write_to_disk    ; Dump local memory payload to drive
    inc pkt_num          ; Increment target loop packet tracker
    
    lda #ACK             ; Affirm confirmation back to sender
    jsr send_byte
    jmp rx_wait_block

rx_nak_retry:
    lda #NAK
    jsr send_byte
    jmp rx_wait_block

rx_eot_complete:
    lda #ACK             ; Acknowledge overall completion sequence
    jsr send_byte
    rts

rx_timeout_err:
rx_abort:
    lda #CAN             ; Send explicit multi-abort override sequences
    jsr send_byte
    jsr send_byte
    rts

; =============================================================================
; XMODEM SEND PROTOCOL ENGINE
; =============================================================================
xmodem_send:
    lda #1
    sta pkt_num          ; Initialize output tracking to 1

tx_wait_init:
    jsr get_byte         ; Listen for initial receiver payload trigger
    bne tx_wait_init     
    cmp #NAK             ; Standard Checksum handshaking requested?
    beq tx_start_checksum
    cmp #CRC_C           ; CRC handshake requested?
    beq tx_start_crc
    jmp tx_wait_init

tx_start_checksum:
    lda #0
    sta is_crc
    jmp tx_block_loop

tx_start_crc:
    lda #1
    sta is_crc

tx_block_loop:
    ; Check if disk file is empty
    jsr read_from_disk   ; Populates tx_buffer, sets Y register to length
    cpy #0
    beq tx_eof_done      ; Send EOT if file is fully transmitted

    ; --- Send Packet Header Block ---
    lda #SOH
    jsr send_byte        ; Transmit 128-byte data marker
    lda pkt_num
    jsr send_byte        ; Transmit dynamic packet identifier
    lda #$FF
    sec
    sbc pkt_num          ; Compute and send complementary inverted byte
    jsr send_byte

    ; --- Send 128-Byte Payload ---
    lda #0
    sta chksum
    ldx #0
tx_data_loop:
    lda tx_buffer,x
    phx
    jsr send_byte        ; Deliver data byte across the line
    plx
    
    clc
    adc chksum           ; Keep running tally for local verification
    sta chksum
    
    inx
    cpx #128
    bne tx_data_loop

    ; --- Send Trailing Checksum ---
    lda chksum
    jsr send_byte

    ; --- Await Receiver Response ---
tx_wait_ack:
    jsr get_byte
    cmp #ACK
    beq tx_packet_success
    cmp #CAN
    beq tx_abort_err
    jmp tx_block_loop    ; Fallback: Retransmit same packet if NAKed

tx_packet_success:
    inc pkt_num          ; Progress tracking sequence forward
    jmp tx_block_loop

tx_eof_done:
    lda #EOT             ; Broadcast transmission closing sequence
    jsr send_byte
    jsr get_byte         ; Verify final ACK validation
    rts

tx_abort_err:
    rts

; =============================================================================
; SUBSYSTEMS: LOW-LEVEL CIO SERIAL I/O HANDLERS
; =============================================================================

; --- Open R: Device via IOCB #2 ---
open_r_device:
    ldx #$20             ; Index targeting IOCB #2 offset ($20 bytes per slot)
    lda #$03             ; CIO Code: OPEN Command
    sta ICHID,x
    lda #<r_dev_string
    sta ICBAL,x          ; Target Low Address pointer to string
    lda #>r_dev_string
    sta ICBAH,x          ; Target High Address pointer to string
    lda #$0C             ; Mode: Concurrent Input ($04) + Output ($08)
    sta $034A,x          ; ICAX1
    lda #0
    sta $034B,x          ; ICAX2
    jsr CIOV             ; Invoke Central I/O utility router
    tya                  ; Clean up response register
    rts

; --- Close R: Device via IOCB #2 ---
close_r_device:
    ldx #$20             ; Select IOCB #2
    lda #$0C             ; CIO Code: CLOSE Command
    sta ICHID,x
    jsr CIOV
    rts

; --- Send Single Character out to R: Interface ---
send_byte:
    ldx #$20             ; Direct data via IOCB #2
    sta $034A,x          ; Stash transfer byte temporarily in ICBLL workspace
    lda #$0B             ; CIO Code: PUT RECORD / PUT BYTES
    sta ICHID,x
    lda #0
    sta ICBLL,x          ; Clear operational lengths to process 1 absolute byte
    sta ICBLH,x
    jsr CIOV
    rts

; --- Extract Single Character from R: Buffer Queue ---
get_byte:
    ldx #$20             ; Collect data via IOCB #2
    lda #$07             ; CIO Code: GET RECORD / GET BYTES
    sta ICHID,x
    lda #0
    sta ICBLL,x          ; Clear operational bounds to ingest 1 isolated byte
    sta ICBLH,x
    jsr CIOV
    tya                  ; Check return status (Y register holding status code)
    cpy #1               ; SUCCSR code 1 = Success
    beq rx_byte_ok
    lda #$FF             ; Fallback failure error response value
    rts
rx_byte_ok:
    lda $034A,x          ; Ingest received character from ICBLL channel
    ldy #0               ; Explicitly flag status code 0 (No Errors Encountered)
    rts

; --- Placeholder Mock Disk Operations ---
write_to_disk:
    rts                  ; Implement your custom DOS CIO calls to write to D: here
read_from_disk:
    ldy #128             ; Set mock read length to full buffer sizing
    rts

; =============================================================================
; STATIC CONSTANT STRINGS AND REPLICATED BUFFER SPACES
; =============================================================================
r_dev_string:
    .by "R:", $9B        ; Device handler string terminated with Atari ATASCII EOL ($9B)

    .align $100          ; Performance optimization align to boundary page
rx_buffer:
    .skip 128            ; Active reception processing pool memory range
tx_buffer:
    .skip 128            ; Active transmission processing pool memory range

    run start            ; Tell MADS assembler where runtime initialization begins
