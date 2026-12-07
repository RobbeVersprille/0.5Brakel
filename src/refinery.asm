.include "constants.asm"
.import TransferOamData, oam_copy ; importing OAM
.import QueueTileWrite
.export InitRefinery, PlaceRefinery, RotateRefinery, FindRefinery
.exportzp refinery_dir
;macros
DIRECTION_MASK = %00000011      ;direction mask to make the rotation wrap 3 -> 0
.segment "ZEROPAGE"          ; Zero page variables

refinery_index: .res 1                    ; Reserve 1 byte for refinery index
refinery_tile_x: .res 1                 ; x position of the refinery tile
refinery_tile_y: .res 1                 ; y position of the refinery tile
refinery_dir: .res 1                      ; the direction of the refinery
refinery_find_x: .res 1
refinery_find_y: .res 1

.segment "BSS"              ; BSS variables

refinery_wheat: .res MAX_REFINERIES       ; Reserve 1 byte for wheat ingredient
refinery_wood: .res MAX_REFINERIES        ; Reserve 1 byte for wood ingredient
refinery_stone: .res MAX_REFINERIES       ; Reserve 1 byte for stone ingredient
refinery_output: .res MAX_REFINERIES      ; Reserve 1 byte for output
refinery_x: .res MAX_REFINERIES             ; x position
refinery_y: .res MAX_REFINERIES             ; y position
refinery_state: .res MAX_REFINERIES         ; the state of the refinery
    IS_PLACED = %10000000                   ; is the refinery placed? bit 0
    
.segment "CODE"              ; Code segment (hence the name)

;---------------------------------------------------------------------
; FindRefinery - is there a refinery on this tile?
; IN:  A = x (tile column), X = y (tile row)
; OUT: carry set = yes, X = its slot
;      carry clear = no
; Does not touch the PPU. Changes A and X.
;---------------------------------------------------------------------
.proc FindRefinery
    STA refinery_find_x               ; remember the column we look for
    STX refinery_find_y               ; remember the row we look for
    LDX #$00                          ; start at slot zero
searchLoop:
    LDA refinery_state, X             ; is this slot in use?
    BPL next                          ; bit 7 (IS_PLACED) clear = free slot, skip it
    LDA refinery_x, X                 ; x position of this refinery
    CMP refinery_find_x               ; same column?
    BNE next                          ; no: next slot
    LDA refinery_y, X                 ; y position of this refinery
    CMP refinery_find_y               ; same row?
    BEQ found                         ; yes: found it
next:
    INX                               ; move to the next slot
    CPX #MAX_REFINERIES               ; checked every slot?
    BNE searchLoop                    ; no: keep searching
    CLC                               ; carry clear = no refinery here
    RTS                               ; return to caller
found:
    SEC                               ; carry set = there is a refinery, X = its slot
    RTS                               ; return to caller
.endproc

.proc InitRefinery          ; Initialize refinery
    LDX #$00                     ; Start at index zero
    LDA #$00                     ; Set everything to zero with this value

    STA refinery_dir
    
refineryInitLoop:                    ; Loop through all refinery slots
    STA refinery_wheat, X                ; Reset wheat inventory
    STA refinery_wood, X                 ; Reset wood inventory
    STA refinery_stone, X                ; Reset stone inventory
    STA refinery_output, X               ; Reset output potion
    STA refinery_x, X
    STA refinery_y, X

    INX                          ; Move to next refinery
    CPX #MAX_REFINERIES          ; Check if all refineries were initialized
    BNE refineryInitLoop           ; If not, continue the loop

    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

.proc PositionToAddress
    LDA refinery_tile_y               ; row
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8: which block of 8 rows
    CLC                               ; clear carry before adding
    ADC #>NAMETABLE_0                 ; + $20, the high byte of nametable 0
    TAX                               ; X = high byte

    LDA refinery_tile_y               ; row
    AND #%00000111                    ; the row inside its block of 8 rows
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8
    ASL A                             ; * 16
    ASL A                             ; * 32
    ORA refinery_tile_x               ; + the column = low byte

    RTS                               ; return to caller
.endproc

;------------------------------------------------------------------------
; IN: A = low byte, X = high byte of the PPU tile address (nametable 0)
; OUT: carry clear = placed (X = slot), carry set = no free slot
; Writes to the PPU, so call it with rendering off or during VBlank.
;------------------------------------------------------------------------
.proc PlaceRefinery
    STA refinery_tile_x               ; remember the column
    STX refinery_tile_y               ; remember the row

    LDX #$00                          ; start at slot zero
findFree:
    LDA refinery_state, X             ; is this slot in use?
    BPL found                         ; bit 7 (IS_PLACED) clear = free
    INX                               ; next slot
    CPX #MAX_REFINERIES               ; checked every slot?
    BNE findFree                      ; no: keep looking
    SEC                               ; carry set = no free slot
    RTS                               ; return to caller

found:                                ; X = the free slot
    TXA                               ; PositionToAddress and QueueTileWrite change X,
    PHA                               ; so keep the slot on the stack
    LDA refinery_dir                  ; direction 0..3
    CLC                               ; clear carry before adding
    ADC #REFINERY_TILE_RIGHT                ; tile index = first refinery tile + direction
    TAY                               ; Y = the tile to write (PositionToAddress does not change Y)
    JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    JSR QueueTileWrite                ; the NMI will write it
    BCS queueFull                     ; queue full: do not touch the slot either

    PLA                               ; get the slot back
    TAX                               ; X = slot
    LDA refinery_tile_x
    STA refinery_x, X                 ; save the refinery's X position
    LDA refinery_tile_y
    STA refinery_y, X                 ; save the refinery's Y position
    LDA #IS_PLACED
    STA refinery_state, X             ; the slot is in use now
    CLC                               ; carry clear = placed
    RTS                               ; return to caller
queueFull:
    PLA                               ; throw the slot away
    SEC                               ; carry set = not placed, nothing was changed
    RTS                               ; return to caller
.endproc

.proc RotateRefinery ; CURRENTLY, THE REFINERY DOES NOT ROTATE. THIS WOULD CAUSE IT TO GO TO THE NEXT TILE, WHICH IS THE CURSOR SPRITE.
    LDA refinery_dir                  ; load current direction
    CLC                               ; clear carry before adding
    ADC #$01                          ; next direction
    AND #DIRECTION_MASK               ; wrap 3 -> 0
    STA refinery_dir                  ; save new direction

    RTS                               ; return
.endproc

; .proc DrawRefinery
;     LDA #REFINERY_TILE
;     LDA refinery_y, X                 
;     LSR A                            ; divide by 2
;     LSR A                            ; divide by 4
;     LSR A                            ; divide by 8
;     CLC                              ; clear carry
;     ADC #$20                         ; Add the nametable 0 base address ($2000)
;     STA refinery_draw_hi             ; Save the high byte

;     LDA refinery_y, X                 
;     AND #%00000111                   ; Keep the row inside this block of 8 rows (0-7)
;     ASL A                            ; multiply by 2
;     ASL A                            ; multiply by 4
;     ASL A                            ; multiply by 8
;     ASL A                            ; multiply by 16
;     ASL A                            ; multiply by 32 
;     ORA refinery_x, X                 ; Add the column (0-31)
;     STA refinery_draw_lo              ; Save the low byte

;     STA refinery_dir
;     BEQ drawTile

;     drawTile:
;     LDA #REFINERY_TILE                   ; Load refinery tile ID
;     STA PPU_DATA                        ; Write tile to PPU

;     LDA refinery_draw_lo                 ; Load current low address
;     CLC                                 ; Clear carry
;     ADC #$20                            ; Move down one nametable row
;     STA refinery_draw_lo                 ; Store updated low address
;     LDA refinery_draw_hi                 ; Load current high address
;     ADC #$00                            ; Add carry if necessary
;     STA refinery_draw_hi                 ; Store updated high address

;     RTS
; .endproc