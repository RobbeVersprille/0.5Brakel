;---------------------------------------------------------------------
; SUBROUTINES:
; 
;   InitSellingPoint:   Resets all the variables with value 0, call once in reset 
;                       IN: none.
;                       OUT: none.
;
;   FindSellingPoint:   Checks if there is a selling point on the given tile
;                       IN: A = x of tile, X = y of tile
;                       OUT: carry set = yes, with X it's index 
;                            carry clear = no, 
;                       Changes A and X
;
;   PlaceSellingPoint:  Places a selling point on the screen
;                       IN: A = low byte, X = high byte
;                       OUT: carry set = no free slot to place
;                            carry clear = placed
;                       Changes A, X and Y
;
;   RotateSellingPoint: Rotates the selling point's rotation when placing
;                       IN: none.
;                       OUT: none, changes selling_point_dir
;                       Changes A
;
;   RemoveSellingPoint: Removes the selling point from the tile
;                       IN: A = x position, X = y position, Y = selling point index (you can get this from FindSellingPoint)
;                       OUT: carry set = there was no selling point to remove
;                            carry clear = removed
;
;   SellItem:           Sell the incoming item instantly as well as delete the incoming sprite
;                       IN: A = Item_ID
;                       OUT: carry set = item could not be sold and was voided
;                            carry clear = item was sold and coins/food was added to the player
;
;---------------------------------------------------------------------


.include "constants.asm"
.import QueueTileWrite
.import AddMoney
.import SetHudUpdateFlag
.import current_nametable

.import food

.export InitSellingPoint, FindSellingPoint, PlaceSellingPoint, RotateSellingPoint, RemoveSellingPoint, DrawAllSellingPoints
.export SellItem, SellingPointAccepts
.exportzp selling_point_dir

.segment "ZEROPAGE"

selling_point_index: .res 1
selling_point_tile_x: .res 1
selling_point_tile_y: .res 1
selling_point_dir: .res 1
selling_point_temp_dir: .res 1
selling_point_find_x: .res 1
selling_point_find_y: .res 1

.segment "BSS"

selling_point_x: .res MAX_SELLING_POINTS
selling_point_y: .res MAX_SELLING_POINTS
selling_point_state: .res MAX_SELLING_POINTS
    DIRECTION_MASK = %00000011
    IS_PLACED = %10000000
.segment "CODE"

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
        BPL found                       ; if IS_PLACED is clear, slot is free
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
        AND #BUILDING_DIRECTION_MASK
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
    AND #BUILDING_DIRECTION_MASK             ; wrap 3 -> 0
    STA selling_point_dir           ; save new direction

    RTS
.endproc

;----------------------------------------------------------------------
; RemoveSellingPoint - Remove the selling point from the tile (and the PPU)
; IN: A = x (tile column), X = y (tile row), Y = selling point index (you can get this from FindSellingPoint)
; OUT: carry clear = removed, carry set = there was no selling point there (or the PPU queue was full: nothing changed)
;----------------------------------------------------------------------
.proc RemoveSellingPoint
    STA selling_point_tile_x
    STX selling_point_tile_y
    STY selling_point_index

    JSR FindSellingPoint        
    BCC noSellingPoint          ; no selling point here, skip

    STX selling_point_index

    LDY #EMPTY_TILE             ; empty tile to write
    JSR PositionToAddress       ; A = low byte, X = high byte
    JSR QueueTileWrite
    BCS noSellingPoint          ; queue was full

    LDA #$00                    ; value to reset selling point state 
    LDY selling_point_index
    STA selling_point_state, Y     
    CLC                         ; removed, set carry
    RTS                         ; return

    noSellingPoint:
        SEC             ; fail, indicated by set carry
        RTS             ; return
.endproc

.proc PositionToAddress
    LDA selling_point_tile_y               ; row
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8: which block of 8 rows
    CLC                               ; clear carry before adding
    ADC current_nametable             ; + $20, the high byte of nametable 0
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

;----------------------------------------------------------------------
; SellItem - sell the incoming item and add the coins/food to the player
; IN: A = Item_ID
; OUT: carry clear = item sold and coins/food added to player
;      carry set = item could not be sold and was voided
;----------------------------------------------------------------------
.proc SellItem
;compare with the items in constants to check if it matches a real item that can be sold
    CMP #ITEM_PLANK
    BEQ sellPlanks
    LDX #$00
    
    CMP #ITEM_SAND
    BEQ sellSand

    CMP #ITEM_POTION
    BEQ sellPotion

    CMP #ITEM_WOOD
    BEQ sellWood

    CMP #ITEM_STONE
    BEQ sellStone

    CMP #ITEM_WHEAT
    BEQ sellWheat

    CMP #ITEM_FOOD
    BEQ sellFood

    CLC                 ; clear carry: failed, item ID is invalid
    RTS                 ; return
    sellPlanks:
        LDX #$01
        LDA #ITEM_PLANK_PRICE
        JSR AddMoney                    ; add amount stored in constants
        JMP done
    sellSand:
        LDX #$01
        LDA #ITEM_SAND_PRICE
        JSR AddMoney                    ; add amount stored in constants
        JMP done
    sellFood:
        LDA food                        ; load the food variable imported from HUD

        CMP #MAX_FOOD                   ; if already max amount of food
        BEQ sellFoodForCoins            ; sell the food for money

        CLC                             ; clear carry before adding
        ADC #ITEM_FOOD_ADD_AMOUNT       ; add the amount of food to the variable
        CMP #MAX_FOOD                   ; check if new amount exceeds limit
        BCS limitFood                   ; yes: go to limit food

        STA food                        ; no: store new amount
        JMP done

        limitFood:
            LDA #MAX_FOOD                   ; get max amount
            STA food                        ; store max amount in food
            JMP done                        
        
        sellFoodForCoins:
            LDA #ITEM_FOOD_PRICE
            JSR AddMoney                ; add amount stored in constants
            JMP done

    sellPotion:
        LDX #$01
        LDA #ITEM_POTION_PRICE
        JSR AddMoney                    ; add amount stored in constants
        JMP done
    sellWood:
        LDX #$01
        LDA #ITEM_WOOD_PRICE
        JSR AddMoney                    ; add amount stored in constants
        JMP done
    sellStone:
        LDX #$01
        LDA #ITEM_STONE_PRICE
        JSR AddMoney                    ; add amount stored in constants
        JMP done
    sellWheat:
        LDX #$01
        LDA #ITEM_WHEAT_PRICE
        JSR AddMoney                    ; add amount stored in constants
                                        
    done:
        LDA #HUD_UPDATE_MONEY
        JSR SetHudUpdateFlag            ; update money in hud

        LDA #HUD_UPDATE_FOOD
        JSR SetHudUpdateFlag            ; update food in hud
        
        SEC                             ; set carry: success
        RTS     ; return
.endproc

;; draws all selling points
;; registers used: A, X, Y
.proc DrawAllSellingPoints
    LDY #$00    ; load 0 in Y to use as index

loopSellingPoints:
    LDA selling_point_state, Y  ; load selling point state at index Y in A
    AND #IS_PLACED              ; check if is placed flag is set
    BEQ end                     ; if not, all selling points have been checked so go to end

    LDA selling_point_x, Y      ; load x position in A
    STA selling_point_tile_x    ; store in selling point tile x variable
    LDA selling_point_y, Y      ; load y position in A
    STA selling_point_tile_y    ; store in selling point tile y variable
    JSR PositionToAddress       ; get the position of the tile in vram

    STX PPU_ADDR    ; store high byte of address
    STA PPU_ADDR    ; store low byte of address

    LDA selling_point_state, Y      ; load selling point state in A
    AND #DIRECTION_MASK
    CLC                             ; clear carry
    ADC #SELLING_POINT_TILE_RIGHT   ; add the default rotation tile to get actual rotation

    STA PPU_DATA    ; store this in ppu data

    INY                     ; increment selling point index
    CPY #MAX_SELLING_POINTS ; compare to max selling points
    BNE loopSellingPoints   ; if they are not equal, keep looping

end:
    RTS

.endproc

.proc SellingPointAccepts
    STA selling_point_temp_dir             
    LDA selling_point_state, X
    AND #BUILDING_DIRECTION_MASK      ; bits 0-1 = the direction of the selling point
    CMP selling_point_temp_dir             ; the same direction as the item moves in?
    BEQ accepted
    CLC                               ; no: side or front
    RTS

    accepted:
        SEC                               ; yes: it comes in at the back
        RTS
.endproc