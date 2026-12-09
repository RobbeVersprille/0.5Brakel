.include "constants.asm"
.import QueueTileWrite

.export InitSellingPoint, FindSellingPoint, PlaceSellingPoint, RotateSellingPoint, RemoveSellingPoint

DIRECTION_MASK = %00000011

.segment "ZEROPAGE"

selling_point_index: .res 1
selling_point_tile_x: .res 1
selling_point_tile_y: .res 1
selling_point_dir: .res 1

selling_point_find_x: .res 1
selling_point_find_y: .res 1

.segment "BSS"

selling_point_x: .res MAX_SELLING_POINTS
selling_point_y: .res MAX_SELLING_POINTS
selling_point_state: .res MAX_SELLING_POINTS
    IS_PLACED = %10000000
.segment "CODE"

;TODO: RemoveSellingPoint
;TODO: SellItem

.proc InitSellingPoint
    LDX #$00    ; index
    LDA #$00    ; value

    ; zero page variables
    STA selling_point_index
    STA selling_point_tile_x
    STA selling_point_tile_y
    STA selling_point_dir
    STA selling_point_find_x
    STA selling_point_find_y

    initLoop: ; BSS variables
        STA selling_point_x, X
        STA selling_point_y, X
        STA selling_point_state, X

        INX
        CPX #MAX_SELLING_POINTS     ; did all selling points get reset?
        BNE initLoop                ; no? go back to reset next selling point

    RTS     ;return
.endproc

;---------------------------------------------------------------------
; FindSellingPoint - is there a selling point on this tile?
; IN:  A = x (tile column), X = y (tile row)
; OUT: carry set = yes, X = its slot
;      carry clear = no
; Changes A and X.
;---------------------------------------------------------------------
.proc FindSellingPoint
    STA selling_point_find_x
    STX selling_point_find_y
    LDX #$00                    ; start at index 0
    searchLoop:
        LDA selling_point_state, X
        BPL next                    ; if not placed, skip this index
        LDA selling_point_x, X
        CMP selling_point_find_x    ; same x position?
        BNE next    
        LDA selling_point_y, X
        CMP selling_point_find_y    ; same y position?
        BEQ found                   ; yes? go to found

    next:
        INX                         ; next slot (index)
        CPX #MAX_SELLING_POINTS     ; were all selling points checked?
        BNE searchLoop              
        CLC                         ; no: there is no selling point on this tile, clear carry
        RTS                         ; return
    found:
        SEC                         ; yes: there is a selling point on this tile, set carry
        RTS                         ; return
    RTS     ; return
.endproc

;------------------------------------------------------------------------
; PlaceSellingPoint - place a selling point on the given tile
; IN: A = low byte, X = high byte of the PPU tile address (nametable 0)
; OUT: carry clear = placed (X = slot), carry set = no free slot
; Writes to the PPU, so call it with rendering off or during VBlank.
;------------------------------------------------------------------------
.proc PlaceSellingPoint
    STA selling_point_tile_x
    STX selling_point_tile_y
    LDX #$00                    ;start at index 0

    findFree:
        LDA selling_point_state, X      
        BPL found                       ; if empty, go to next
        INX
        CPX #MAX_SELLING_POINTS         ; reached end of list?
        BNE findFree
        SEC                             ; no slots free, set carry
        RTS                             ; return

    found:
        TXA                             ; the free slot 
        PHA                             ; keep it on the stack
        LDA selling_point_dir           ; get direction
        CLC
        ADC #SELLING_POINT_TILE_RIGHT   ; add the direction to get the right tile
        TAY
        JSR PositionToAddress
        JSR QueueTileWrite              ; try to add to queue
        BCS queueFull                   ; queue was full

        PLA                             ; get the slot back from stack (pop)
        TAX
        LDA selling_point_tile_x
        STA selling_point_x, X          ; save x position
        LDA selling_point_tile_y
        STA selling_point_y, X          ; save y position
        LDA selling_point_dir
        AND #DIRECTION_MASK
        ORA #IS_PLACED
        STA selling_point_state, X      ; save the state (direction and is_placed)
        CLC                             ; clear the carry (placed)
        RTS                             ; return
    queueFull:
        PLA                             ; pop the slot of the stack
        SEC                             ; set carry, was not placed
        RTS                             ; return
.endproc

.proc RotateSellingPoint
    LDA selling_point_dir           ; load direction
    CLC                             ; clear carry before adding
    ADC #$01                        ; next direction
    AND #DIRECTION_MASK             ; wrap 3 -> 0
    STA selling_point_dir           ; save new direction

    RTS
.endproc

.proc RemoveSellingPoint
    STA selling_point_tile_x
    STX selling_point_tile_y
    STY selling_point_index

    JSR FindSellingPoint
    BCC noSellingPoint

    LDY #EMPTY_TILE
    JSR PositionToAddress
    JSR QueueTileWrite
    BCS noSellingPoint

    LDA #$00
    STA selling_point_state
    LDA selling_point_tile_x
    CLC
    RTS

    noSellingPoint:
        SEC
        RTS
.endproc

.proc PositionToAddress
    LDA selling_point_tile_y               ; row
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8: which block of 8 rows
    CLC                               ; clear carry before adding
    ADC #>NAMETABLE_0                 ; + $20, the high byte of nametable 0
    TAX                               ; X = high byte

    LDA selling_point_tile_y               ; row
    AND #%00000111                    ; the row inside its block of 8 rows
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8
    ASL A                             ; * 16
    ASL A                             ; * 32
    ORA selling_point_tile_x               ; + the column = low byte

    RTS                               ; return to caller
.endproc