;; ---------------------------------------------------------------------
;; PPU write queue
;;
;; The PPU may only be written during VBlank, which is the NMI. Code that runs in
;; the main loop puts its writes in this queue instead, and the NMI sends them.
;; That keeps slow work (searching lists, checking positions) out of VBlank.
;;
;; Public subroutines:
;;   InitPpuQueue   - IN: none; call once in reset
;;   QueueTileWrite - IN: A = low byte, X = high byte of the PPU address, Y = byte (tile) to write
;;                    OUT: carry clear = queued, carry set = queue full (nothing was queued)
;;                    Call it from the MAIN LOOP only. The queue has one writer (the main
;;                    loop) and one reader (the NMI); that is what makes it safe without
;;                    disabling interrupts. Changes A, X and Y.
;;   FlushPpuQueue  - IN: none; call from the NMI while VBlank is running, BEFORE the
;;                    scroll registers are written (it changes the PPU address).
;;                    Changes A, X and Y.
;;   QueueHasRoom   - IN: A = number of tile writes you are about to queue
;;                    OUT: carry clear = they all fit, carry set = they do not (queue nothing then)
;;                    Changes A and Y.
;; The queue is a ring buffer of 3 byte entries: PPU address high, PPU address low, value.
;; ppu_queue_head is only written by QueueTileWrite, ppu_queue_tail only by FlushPpuQueue.
;; ---------------------------------------------------------------------

.include "constants.asm"

.setcpu "6502"                        ; target CPU of this file

.export InitPpuQueue                  ; make visible to other files
.export QueueTileWrite                ; make visible to other files
.export FlushPpuQueue                 ; make visible to other files

.export QueueHasRoom

PPU_QUEUE_BYTES = PPU_QUEUE_ENTRIES * PPU_QUEUE_ENTRY_SIZE ; size of the ring buffer

.segment "ZEROPAGE"                   ; variables private to this file
    ppu_queue_head: .res 1            ; offset where the main loop adds the next entry (written by QueueTileWrite only)
    ppu_queue_tail: .res 1            ; offset of the oldest entry the NMI has not sent yet (written by FlushPpuQueue only)
    ppu_queue_lo: .res 1              ; QueueTileWrite: address low byte that was passed in
    ppu_queue_hi: .res 1              ; QueueTileWrite: address high byte that was passed in
    ppu_queue_value: .res 1           ; QueueTileWrite: value that was passed in
    ppu_queue_next: .res 1            ; QueueTileWrite: the head after this entry

.segment "BSS"                        ; RAM variables
    ppu_queue: .res PPU_QUEUE_BYTES   ; the ring buffer

.segment "CODE"                       ; code goes into PRG-ROM

.proc InitPpuQueue
    LDA #$00                          ; empty queue: head and tail on the same entry
    STA ppu_queue_head                ; nothing added yet
    STA ppu_queue_tail                ; nothing sent yet

    RTS                               ; return to caller
.endproc

.proc QueueTileWrite
    STA ppu_queue_lo                  ; keep the address low byte
    STX ppu_queue_hi                  ; keep the address high byte
    STY ppu_queue_value               ; keep the value (tile)

    LDA ppu_queue_head                ; offset of the free entry
    CLC                               ; clear carry before adding
    ADC #PPU_QUEUE_ENTRY_SIZE         ; the head after this entry
    CMP #PPU_QUEUE_BYTES              ; past the end of the ring buffer?
    BCC checkFull                     ; no: keep it
    LDA #$00                          ; yes: wrap around to the start
checkFull:
    CMP ppu_queue_tail                ; would the head catch up with the tail?
    BEQ full                          ; yes: the queue is full
    STA ppu_queue_next                ; keep the new head

    LDX ppu_queue_head                ; X = offset of the free entry
    LDA ppu_queue_hi                  ; address high byte
    STA ppu_queue,X                   ; entry byte 1
    LDA ppu_queue_lo                  ; address low byte
    STA ppu_queue + 1,X               ; entry byte 2
    LDA ppu_queue_value               ; value (tile)
    STA ppu_queue + 2,X               ; entry byte 3
    LDA ppu_queue_next                ; the new head
    STA ppu_queue_head                ; publish LAST: the NMI only sees complete entries

    CLC                               ; carry clear = queued
    RTS                               ; return to caller
full:
    SEC                               ; carry set = full, nothing was queued
    RTS                               ; return to caller
.endproc

.proc FlushPpuQueue
    LDX ppu_queue_tail                ; X = offset of the oldest entry
    CPX ppu_queue_head                ; anything queued?
    BEQ done                          ; no: nothing to send

    BIT PPU_STATUS                    ; reset the PPU address latch (every entry writes a full address pair)
flushLoop:
    LDA ppu_queue,X                   ; address high byte
    STA PPU_ADDR                      ; first address write
    LDA ppu_queue + 1,X               ; address low byte
    STA PPU_ADDR                      ; second address write
    LDA ppu_queue + 2,X               ; value
    STA PPU_DATA                      ; write it
    INX                               ; next entry
    INX                               ; ...
    INX                               ; ...
    CPX #PPU_QUEUE_BYTES              ; past the end of the ring buffer?
    BCC checkEnd                      ; no: keep going
    LDX #$00                          ; yes: wrap around to the start
checkEnd:
    CPX ppu_queue_head                ; sent everything that was queued?
    BNE flushLoop                     ; no: next entry
    STX ppu_queue_tail                ; everything is sent
done:
    RTS                               ; return to caller
.endproc

.proc QueueHasRoom
        TAY                               ; Y = entries wanted - no longer a variable

        LDA ppu_queue_head                ; where the next entry goes
        SEC                               ; set carry before subtracting
        SBC ppu_queue_tail                ; head - tail = bytes in use
        BCS usedKnown                     ; no borrow: that is the number
        ADC #PPU_QUEUE_BYTES              ; borrow: the head wrapped, add the buffer size (carry is clear)
    usedKnown:
        CPY #$00                          ; nothing wanted?
        BEQ check                         ; then it always fits (also stops Y wrapping to 255 below)
    addEntry:
        CLC                               ; clear carry before adding
        ADC #$03                          ; + 3 bytes for each entry wanted
        BCS done                          ; went past 255: it can't fit (carry stays set)
        DEY                               ; one entry less to count
        BNE addEntry                      ; repeat until all wanted entries are added
    check:
        CMP #PPU_QUEUE_BYTES              ; bytes in use + bytes wanted must stay below the buffer size
                                          ; (the head may never reach the tail)
                                          ; carry clear = fits, carry set = does not fit
    done:
        RTS                               ; return to caller
.endproc