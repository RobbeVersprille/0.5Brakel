.include "constants.asm"
.import TransferOamData, oam_copy ; importing OAM
.import QueueTileWrite
.import SpawnItem
.import rect2_pos, rect2_dims, IsOverlappingRect
.import current_nametable

.import FindConveyor

.export InitRefinery, PlaceRefinery, RotateRefinery, FindRefinery, RemoveRefinery, TakeRefineryInput, DrawAllRefineries, UpdateRefinery, RefineryAccepts
.exportzp refinery_dir

;lookup tables for the x and y step per direction (right, down, left, up)
;used for the output tile position of the refinery
RefineryOutDx:
    .byte $01, $00, $FF, $00          ; x step per direction (right, down, left, up)
RefineryOutDy:
    .byte $00, $01, $00, $FF          ; y step per direction

.segment "ZEROPAGE"          ; Zero page variables

refinery_index: .res 1                    ; Reserve 1 byte for refinery index
refinery_tile_x: .res 1                 ; x position of the refinery tile
refinery_tile_y: .res 1                 ; y position of the refinery tile
refinery_dir: .res 1                      ; the direction of the refinery
refinery_find_x: .res 1
refinery_find_y: .res 1
refinery_out_x: .res 1
refinery_out_y: .res 1
refinery_out_item: .res 1
refinery_slot: .res 1
incoming_item: .res 1

refinery_temp_dir: .res 1
.segment "BSS"              ; BSS variables

refinery_wheat: .res MAX_REFINERIES       ; Reserve 1 byte for wheat ingredient
refinery_wood: .res MAX_REFINERIES        ; Reserve 1 byte for wood ingredient
refinery_stone: .res MAX_REFINERIES       ; Reserve 1 byte for stone ingredient
refinery_x: .res MAX_REFINERIES             ; x position
refinery_y: .res MAX_REFINERIES             ; y position
refinery_state: .res MAX_REFINERIES         ; the state of the refinery
    IS_PLACED = %10000000                   ; is the refinery placed? bit 0
refinery_pending: .res MAX_REFINERIES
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
    STA refinery_index
    STA refinery_tile_x
    STA refinery_tile_y
    STA refinery_find_x
    STA refinery_find_y
    STA refinery_out_x
    STA refinery_out_y
    STA refinery_out_item
    STA incoming_item

refineryInitLoop:                    ; Loop through all refinery slots
    STA refinery_wheat, X                ; Reset wheat inventory
    STA refinery_wood, X                 ; Reset wood inventory
    STA refinery_stone, X                ; Reset stone inventory
    STA refinery_x, X
    STA refinery_y, X
    STA refinery_state, X

    LDA #REFINERY_NO_PENDING
    STA refinery_pending, X           ; nothing is waiting
    LDA #$00                          ; back to zero for the next slot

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
    ADC current_nametable             ; + $20, the high byte of nametable 0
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
    LDA refinery_dir                  ; the direction it is placed with
    AND #BUILDING_DIRECTION_MASK               ; keep bits 0-1
    ORA #IS_PLACED                    ; + bit 7: the slot is in use
    STA refinery_state, X             ; save state (placed + direction)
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
    AND #BUILDING_DIRECTION_MASK               ; wrap 3 -> 0
    STA refinery_dir                  ; save new direction

    RTS                               ; return
.endproc

;; draws all refineries
;; registers used: A, X, Y
.proc DrawAllRefineries
    LDY #$00            ; load 0 in A

    ;; check if there are any refineries in the list by looking at the first refinery
loopRefinery:
    LDA refinery_state, Y   ; load state of refinery in A
    AND #IS_PLACED          ; check if refinery is placed
    BEQ end                 ; if not, all refineries are checked so go to end

    LDA refinery_x, Y   ; load refinery x position in A
    STA refinery_tile_x ; store it in refinery tile for getting address later
    LDA refinery_y, Y   ; load refinery y position in A
    STA refinery_tile_y ; store it in refinery tile for getting address later

    JSR PositionToAddress   ; get address of refinery in vram
    STX PPU_ADDR            ; store high byte of vram addr
    STA PPU_ADDR            ; store low byte of vram addr

    LDA refinery_state, Y           ; get refinery state
    AND #BUILDING_DIRECTION_MASK    ; keep only direction bits
    CLC                             ; clear carry for arithmetic
    ADC #REFINERY_TILE_RIGHT        ; add the first refinery tile to the direction

    STA PPU_DATA    ; store refinery tile in vram

    INY                 ; increment refinery index
    CPY #MAX_REFINERIES ; compare to max amount of refineries
    BNE loopRefinery    ; if they are not equal, keep looping

end:
    RTS
.endproc

;----------------------------------------------------------------------
; TakeRefineryInput - Add the incoming item to the refinery's inventory
; IN: A = incoming item ID, X = refinery index (you can get this from FindRefinery)
; OUT: carry clear = item added, carry set = item not added (invalid item)
; Does not touch the PPU. Changes A and X.
;----------------------------------------------------------------------
.proc TakeRefineryInput
    LDY refinery_pending, X           ; is a product still waiting for room on the conveyor?
    CPY #REFINERY_NO_PENDING          ; ...
    BNE refused                       ; yes: take no input, the item waits on the belt

    CMP #ITEM_WHEAT
    BEQ addWheat

    CMP #ITEM_WOOD
    BEQ addWood

    CMP #ITEM_STONE
    BEQ addStone

    refused:
        ;item can't be used in refinery, or the refinery is busy / full.
        CLC                           ; carry clear = item NOT taken, it stays on the belt
        RTS

    addWheat:
        LDA refinery_wheat, X
        CMP #MAX_INVENTORY
        BCS refused
        INC refinery_wheat, X
        LDA #ITEM_FOOD                ; the product of wheat
        JMP done

    addWood:
        LDA refinery_wood, X
        CMP #MAX_INVENTORY
        BCS refused
        INC refinery_wood, X
        LDA #ITEM_PLANK               ; the product of wood
        JMP done

    addStone:
        LDA refinery_stone, X
        CMP #MAX_INVENTORY
        BCS refused
        INC refinery_stone, X
        LDA #ITEM_SAND                ; the product of stone

    done:                             ; A = the product
        STA refinery_pending, X       ; the product is made, now it needs room on the conveyor
        JSR RefineryTryOutput         ; try right away (X = slot), UpdateRefinery retries every frame
        SEC                           ; carry set = item taken, the conveyor removes it from the belt
        RTS
.endproc

.proc RefineryTryOutput
    STX refinery_slot                 ; keep the slot (FindConveyor and SpawnItem change X)
    LDA refinery_pending, X           ; is there a product?
    CMP #REFINERY_NO_PENDING
    BEQ nothingWaiting                ; no
    STA refinery_out_item             ; keep the item id

    LDA refinery_state, X
    AND #BUILDING_DIRECTION_MASK               ; bits 0-1 = its direction
    TAY                               ; Y = index in the step tables

    LDA refinery_x, X                 ; x of the refinery
    CLC
    ADC RefineryOutDx, Y              ; one tile further in its direction ($FF = -1)
    STA refinery_out_x                ; x of the tile in front of it
    LDA refinery_y, X                 ; y of the refinery
    CLC
    ADC RefineryOutDy, Y              ; one tile further in its direction
    STA refinery_out_y                ; y of the tile in front of it

    LDA refinery_out_x                ; is there a conveyor on that tile?
    LDX refinery_out_y
    JSR FindConveyor                  ; carry set = yes
    BCC waiting                       ; no: keep holding the product

    LDA refinery_out_x                ; the conveyor tile (FindConveyor changed A and X)
    LDX refinery_out_y
    LDY refinery_out_item             ; the item id
    JSR SpawnItem                     ; carry clear = spawned, carry set = refused
    BCS waiting                       ; belt busy or no free item slot: keep holding the product

    LDX refinery_slot                 ; spawned: use up the ingredient of this product
    LDA refinery_pending, X
    CMP #ITEM_FOOD
    BNE notFood
    DEC refinery_wheat, X             ; food is made of wheat
    JMP released
notFood:
    CMP #ITEM_PLANK
    BNE isSand
    DEC refinery_wood, X              ; planks are made of wood
    JMP released
isSand:
    DEC refinery_stone, X             ; sand is made of stone
released:
    LDA #REFINERY_NO_PENDING
    STA refinery_pending, X           ; the refinery takes input again
nothingWaiting:
    CLC
    RTS
waiting:
    SEC                               ; still holding the product
    RTS
.endproc

.proc UpdateRefinery
    LDX #$00                          ; start at slot zero
loop:
    LDA refinery_state, X
    BPL next                          ; bit 7 clear = free slot
    LDA refinery_pending, X
    CMP #REFINERY_NO_PENDING
    BEQ next                          ; nothing is waiting
    JSR RefineryTryOutput             ; X = slot
    LDX refinery_slot                 ; RefineryTryOutput changed X
next:
    INX                               ; next slot
    CPX #MAX_REFINERIES
    BNE loop
    RTS
.endproc

.proc DeleteSprite
    LDA #$00
    STA oam_copy, Y ; Delete the sprite from OAM
    RTS
.endproc

.proc CreateOutputItem
    
    STY refinery_out_item             ; keep the item id (Y is needed as table index)
    LDA refinery_state, X             ; state of this refinery
    AND #BUILDING_DIRECTION_MASK               ; bits 0-1 = its direction
    TAY                               ; Y = index in the step tables

    LDA refinery_x, X                 ; x of the refinery
    CLC                               ; clear carry before adding
    ADC RefineryOutDx, Y              ; one tile further in its direction ($FF = -1)
    STA refinery_out_x                ; x of the tile in front of it
    LDA refinery_y, X                 ; y of the refinery
    CLC                               ; clear carry before adding
    ADC RefineryOutDy, Y              ; one tile further in its direction
    STA refinery_out_y                ; y of the tile in front of it

    LDA refinery_out_x                ; is there a conveyor on that tile?
    LDX refinery_out_y                ; ...
    JSR FindConveyor                  ; carry set = yes
    BCC noConveyor                    ; no: nothing to spawn on

    LDA refinery_out_x                ; x position
    LDX refinery_out_y                ; y position
    LDY refinery_out_item             ; the item id
    JSR SpawnItem                     ; carry clear = spawned, carry set = refused
    BCC useMaterials

    RTS                               ; return to caller
    noConveyor:
        SEC                               ; carry set = refused
        RTS                               ; return to caller

    useMaterials:
        
        LDA incoming_item
        CMP #ITEM_WOOD
        BNE checkStone
        DEC refinery_wood
        RTS

        checkStone:
            LDA incoming_item
            CMP #ITEM_STONE
            BNE checkWheat
            DEC refinery_stone 
            RTS
        
        checkWheat:
            LDA incoming_item
            CMP #ITEM_WHEAT
            BNE done
            DEC refinery_wheat

    done:
        RTS

.endproc

;----------------------------------------------------------------------
;RemoveRefinery - Remove the refinery from the tile (and the PPU)
; IN: A = x (tile column), X = y (tile row), Y = refinery index (you can get this from FindRefinery)
; OUT: carry clear = removed, carry set = there was no refinery there (or the PPU queue was full: nothing changed)
;----------------------------------------------------------------------
.proc RemoveRefinery
    STA refinery_tile_x
    STX refinery_tile_y

    JSR FindRefinery
    BCC noRefinery ; no refinery found, nothing to remove
    STX refinery_index
    
    LDY #EMPTY_TILE                   ; Y = the tile to write: the empty tile
    JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    JSR QueueTileWrite                ; the NMI will write it
    BCS noRefinery                    ; queue full: nothing was changed

    JSR ResetRefinery                 ; reset the refinery's inventory and state
    CLC                               ; carry clear = removed
    RTS                               ; return to caller
    noRefinery:
        SEC ; carry set = no refinery found
        RTS ; return to caller
.endproc

.proc ResetRefinery
    LDY refinery_index
    LDA #$00                     ; reset value

    STA refinery_wheat, Y                ; Reset wheat inventory
    STA refinery_wood, Y                 ; Reset wood inventory
    STA refinery_stone, Y                ; Reset stone inventory
    STA refinery_dir, Y                  ; Reset direction
    STA refinery_state, Y                ; Reset state

    LDA #REFINERY_NO_PENDING
    STA refinery_pending, Y              ; nothing is waiting any more

    LDA #$FF

    STA refinery_x, Y
    STA refinery_y, Y       
    RTS
.endproc

.proc RefineryAccepts
    STA refinery_temp_dir             
    LDA refinery_state, X
    AND #BUILDING_DIRECTION_MASK      ; bits 0-1 = the direction of the factory
    CMP refinery_temp_dir             ; the same direction as the item moves in?
    BEQ accepted
    CLC                               ; no: side or front
    RTS

    accepted:
        SEC                               ; yes: it comes in at the back
        RTS
.endproc