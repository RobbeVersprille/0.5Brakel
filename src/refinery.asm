.include "constants.asm"
.import TransferOamData, oam_copy ; importing OAM
.export InitRefinery, PlaceRefinery, RotateRefinery, FindRefinery
;macros
DIRECTION_MASK = %00000011      ;direction mask to make the rotation wrap 3 -> 0
.segment "ZEROPAGE"          ; Zero page variables

refinery_index: .res 1                    ; Reserve 1 byte for refinery index
refinery_tile_ptr: .res 2                 ; address of the refinery tile
refinery_dir: .res 1                      ; the direction of the refinery
refinery_draw_hi: .res 1
refinery_draw_lo: .res 1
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

.proc FindRefinery
    STA refinery_find_x
    STX refinery_find_y

    searchloop:
        LDX #$00                     ; Start at index zero
        LDA refinery_x, X             ; Load the x position of the refinery
        CMP refinery_find_x           ; Compare with the target x position
        BNE next                      ; If not equal, go to next

        LDA refinery_y, X             ; Load the y position of the refinery
        CMP refinery_find_y           ; Compare with the target y position
        BEQ found                     ; If equal, we found it
    next:
        INX                           ; Move to the next refinery
        CPX #MAX_REFINERIES           ; Check if we have checked all refineries
        BNE searchloop                ; If not, continue searching
    notFound:
        CLC
        RTS                           ; Return with carry clear (not found)
    found:
        SEC
        RTS                           ; Return with carry set (found)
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
    LDA refinery_y                    ; row
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8: which block of 8 rows
    CLC                               ; clear carry before adding
    ADC #>NAMETABLE_0                 ; + $20, the high byte of nametable 0
    TAX                               ; X = high byte

    LDA refinery_y                    ; row
    AND #%00000111                    ; the row inside its block of 8 rows
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8
    ASL A                             ; * 16
    ASL A                             ; * 32
    ORA refinery_x                    ; + the column = low byte

    RTS                               ; return to caller
.endproc

;------------------------------------------------------------------------
; IN: A = low byte, X = high byte of the PPU tile address (nametable 0)
; OUT: carry clear = placed (X = slot), carry set = no free slot
; Writes to the PPU, so call it with rendering off or during VBlank.
;------------------------------------------------------------------------
.proc PlaceRefinery
    STA refinery_tile_ptr                  ; store low byte of the address
    STX refinery_tile_ptr + 1              ; store high byte of the address


    LDX conveyor_list_end             ; offset of the first free entry
    CPX #CONVEYOR_LIST_SIZE           ; is the list full?
    BEQ refused                       ; yes: no room for another conveyor

    LDA refinery_dir                  ; direction 0..3
    CLC                               ; clear carry before adding
    ADC #REFINERY_FIRST_TILE          ; tile index = first refinery tile + direction
    TAY                               ; Y = the tile to write
    JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    JSR QueueTileWrite                ; the NMI will write it
    BCS refused                       ; queue full: do not touch the list either

    LDX refinery_list_end             ; offset of the first free entry
    LDA refinery_x                    ; byte 1: x position
    ; STA refinery_list + REFINERY_ENTRY_X,X ; store it
    ; LDA refinery_y                    ; byte 2: y position  
    ; STA refinery_list + REFINERY_ENTRY_Y,X ; store it
    ; LDA refinery_dir                  ; byte 3: direction
    ; STA refinery_list + REFINERY_ENTRY_DIR,X ; store it
    INX                               ; the list is one entry longer
    INX                               ; ...
    INX                               ; ...
    STX refinery_list_end             ; save the new end of the list

    CLC                               ; carry clear = placed
    RTS                               ; return to caller
    refused:
        SEC                               ; carry set = not placed, nothing was changed
        RTS                               ; return to caller
.endproc

.proc RotateRefinery ; CURRENTLY, THE REFINERY DOES NOT ROTATE. THIS WOULD CAUSE IT TO GO TO THE NEXT TILE, WHICH IS THE CURSOR SPRITE.
    LDA refinery_dir                  ; load current direction
    CLC                               ; clear carry before adding
    ADC #$00                          ; next direction, currently disabled (from ADC #$01 to ADC #$00)
    AND #DIRECTION_MASK               ; wrap 3 -> 0
    STA refinery_dir                  ; save new direction

    RTS                               ; return
.endproc

.proc DrawRefinery
    LDA #REFINERY_TILE
    LDA refinery_y, X                 
    LSR A                            ; divide by 2
    LSR A                            ; divide by 4
    LSR A                            ; divide by 8
    CLC                              ; clear carry
    ADC #$20                         ; Add the nametable 0 base address ($2000)
    STA refinery_draw_hi             ; Save the high byte

    LDA refinery_y, X                 
    AND #%00000111                   ; Keep the row inside this block of 8 rows (0-7)
    ASL A                            ; multiply by 2
    ASL A                            ; multiply by 4
    ASL A                            ; multiply by 8
    ASL A                            ; multiply by 16
    ASL A                            ; multiply by 32 
    ORA refinery_x, X                 ; Add the column (0-31)
    STA refinery_draw_lo              ; Save the low byte

    STA refinery_dir
    BEQ drawTile

    drawTile:
    LDA #REFINERY_TILE                   ; Load refinery tile ID
    STA PPU_DATA                        ; Write tile to PPU

    LDA refinery_draw_lo                 ; Load current low address
    CLC                                 ; Clear carry
    ADC #$20                            ; Move down one nametable row
    STA refinery_draw_lo                 ; Store updated low address
    LDA refinery_draw_hi                 ; Load current high address
    ADC #$00                            ; Add carry if necessary
    STA refinery_draw_hi                 ; Store updated high address

    RTS
.endproc