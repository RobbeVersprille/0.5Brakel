; PUBLIC FUNCTIONS:
;   InitFactory - call once on reset to initialize factory variables
;   UpdateFactory - call from main loop
;   PlaceFactory - IN:  A = tile x , X = tile y , the same as PlaceConveyor.
;                  OUT: carry clear = placed, X = the factory's slot
;                  carry set   = refused, nothing was changed.
;                  Changes A, X, Y.
;   DestroyFactory - 
;   RotateFactory - IN: none. 
;                   OUT: none. 
;                   Changes A.
;   TakeFactoryInput - IN: A = item ID, incoming sprites are deleted and added to inventory.
; 

.include "constants.asm"

.import oam_copy ; importing OAM
.import QueueTileWrite, QueueHasRoom ; PPU write queue (ppuqueue.asm): the NMI sends what we queue

.import rect2_pos, rect2_dims, IsOverlappingRect
.import SpawnItem

.import FindRefinery
.import FindConveyor

.export PlaceFactory, RemoveFactory, RotateFactory, InitFactory, UpdateFactory, TakeFactoryInput, FindFactory
.export factory_state       ;
.export FactoryDraw, DrawAllFactoriesInRect

.segment "ZEROPAGE"          ; Zero page variables

factory_index: .res 1                        ; Reserve 1 byte for factory index
factory_input_item: .res 1                   ; Reserve 1 byte for input item ID (what item is being input into the factory)
factory_draw_hi: .res 1
factory_draw_lo: .res 1
factory_rows_left: .res 1
factory_cursor_hi: .res 1                    ; FactoryDraw: PPU address of the next tile to queue (high byte)
factory_cursor_lo: .res 1                    ; FactoryDraw: PPU address of the next tile to queue (low byte)
position_column: .res 1                      ; PositionToAddress: the column while the row is calculated

factory_tile_x: .res 1                       ; Reserve 1 byte for factory tile X position
factory_tile_y: .res 1                       ; Reserve 1 byte for factory tile Y position

factory_check_tile_x: .res 1                       ; Reserve 1 byte for factory tile X position
factory_check_tile_y: .res 1                       ; Reserve 1 byte for factory tile Y position

factory_dir: .res 1                          ; Direction of the factory

factory_find_x: .res 1
factory_find_y: .res 1

placed_factories: .res 1                       ; Reserve 1 byte for the number of placed factories

.segment "BSS"

factory_wheat: .res MAX_FACTORIES
factory_plank: .res MAX_FACTORIES
factory_sand: .res MAX_FACTORIES
factory_output: .res MAX_FACTORIES
factory_crafting_timer: .res MAX_FACTORIES
factory_output_connected: .res MAX_FACTORIES
factory_x: .res MAX_FACTORIES
factory_y: .res MAX_FACTORIES
;used for draw, is changed depending on the rotation
factory_width: .res MAX_FACTORIES            ; Number of tiles per row
factory_height: .res MAX_FACTORIES           ; Number of rows

factory_state: .res MAX_FACTORIES ; Reserve 1 byte for factory state (placed, paused, crafting, rotation)
    IS_PLACED = %10000000 ;factory placed bit 0
    CRAFTING = %01000000  ;factory is crafting a potion (cooldown) bit 2
    ROTATION_MASK = %00000011 ;lowest 2 bits contain the rotation
        ROT_0 = %00000000              ; 0 degrees
        ROT_90 = %00000001             ; 90 degrees
        ROT_180 = %00000010            ; 180 degrees
        ROT_270 = %00000011            ; 270 degrees


.segment "CODE"              ; Code segment (hence the name)

.proc InitFactory           ; Initialize factory

    BIT $2002                   ; Reset PPU address latch
    LDA #$3F                    ; Palette RAM high byte
    STA PPU_ADDR                   ; Set PPU address high byte
    LDA #$00                    ; Palette RAM low byte
    STA PPU_ADDR                   ; Set PPU address low byte

    LDX #$00                    ; Start at palette byte 0

    LDX #$00                     ; Start at index zero
    LDA #$00                     ; Set everything to zero with this value

    STA factory_input_item, X            ; Reset input item ID
    STA factory_index, X                 ; Reset factory index
    STA factory_draw_hi, X                ; Reset factory draw high byte
    STA factory_draw_lo, X                ; Reset factory draw low byte
    STA factory_tile_x, X                ; Reset factory tile X position
    STA factory_tile_y, X                ; Reset factory tile Y position
    STA factory_dir
    STA factory_find_x
    STA factory_find_y
    STA placed_factories, X                ; Reset number of placed factories
    
    factoryInitLoop:                        ; Loop through all factory slots
    STA factory_wheat, X                ; Reset wheat inventory
    STA factory_plank, X                ; Reset plank inventory
    STA factory_sand, X                 ; Reset sand inventory
    STA factory_crafting_timer, X       ; Reset crafting timer
    STA factory_output_connected, X     ; Reset output connection
    STA factory_output, X               ; Reset output potion
    STA factory_x, X                    ; Reset X position
    STA factory_y, X                    ; Reset Y position
    STA factory_state, X                ; Reset factory state
    STA factory_width, X                ; Reset factory width
    STA factory_height, X               ; Reset factory height

    INX                          ; Move to next factory
    CPX #MAX_FACTORIES           ; Check if all factories were initialized
    BNE factoryInitLoop          ; Repeat if more factories remain

    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

.proc UpdateFactory         ; Update factory
    LDX #$00                     ; Start at index zero

    factoryUpdateLoop:           ; Loop through all factory slots
    JSR FactoryCheckRecipe       ; Check if the factory has a valid recipe

    INX                          ; Move to next factory
    CPX #MAX_FACTORIES           ; Check if all factories were updated
    BNE factoryUpdateLoop        ; Repeat if more factories remain

    RTS                          ; Return from subroutine (factory update)
.endproc                     ; End subroutine

.proc FactoryCheckRecipe    ; Check factory recipe
    LDA factory_plank, X         ; Check for planks
    BNE checkSand                ; If found check sand
    BEQ invalidRecipe            ; Invalid if it doesn't exists

    checkSand:                   ; Check sand category
    LDA factory_sand, X          ; Check for sand
    BNE checkWheat               ; If found check for wheat
    BEQ invalidRecipe            ; Invalid if neither exists

    checkWheat:                  ; Check wheat category
    LDA factory_wheat, X         ; Check for wheat
    BNE recipeComplete           ; If found, recipe is complete
    BEQ invalidRecipe            ; Invalid if neither exists

    recipeComplete:              ; All three categories satisfied
    ;TODO: MAKE POTIONS
    JSR FactoryCreatePotion      ; Create potion sprite if recipe is valid

    invalidRecipe:               ; If any ingredient is zero, the recipe is invalid
    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

.proc FactoryCreatePotion   ; Create potion sprite
    LDY #$00                     ; Start looking for an empty slot in OAM to place the potion sprite
    findEmptyOAMSlot:            ; Loop to find an empty OAM slot
    LDA oam_copy, Y             ; load the Y position of the sprite at offset Y
    BEQ foundEmptySlot          ; zero means this OAM slot is empty

    INY                         ; step to the next sprite (4 bytes per sprite)
    INY                         ; ...
    INY                         ; ...
    INY                         ; ...

    BNE findEmptyOAMSlot        ; Y wraps to 0 after 64 sprites, so we stop when OAM is full
    RTS                         ; OAM is full, so no potion can be created!


    foundEmptySlot:            ; Found an empty OAM slot
    LDA factory_y, X          ; Load the Y position of the factory
    STA oam_copy, Y           ; make the potion sprite appear at the factory's Y position
                              ; This also prevents the sprite from being deleted
    JSR UseMaterials          ; Call the UseMaterials subroutine to decrement the factory's inventory
    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

.proc FactoryDeleteMaterials   ; Delete the used materials
    LDA #$00                          ; clear the materials
    ; this slot can now be overwritten by another sprite
    STA oam_copy, Y                     ; Hide the sprite by setting its Y position off-screen

    RTS                             ; Return from subroutine
.endproc

.proc UseMaterials ; TODO: get this out of a subroutine 
    DEC factory_plank, X         ; Decrement the plank count
    DEC factory_sand, X          ; Decrement the sand count
    DEC factory_wheat, X         ; Decrement the wheat count
    RTS                     ; Return from subroutine
.endproc

;------------------------------------------------------------------------
; Tile position -> PPU nametable 0 address (what QueueTileWrite wants)
; IN: A = tile x (0-31), Y = tile y (0-29)
; OUT: A = address low byte, X = address high byte. Changes A, X.
;------------------------------------------------------------------------
.proc PositionToAddress     
    STA position_column             ; keep the column (A is needed for the row maths)
    TYA                             ; A = row
    LSR A                           ; / 2
    LSR A                           ; / 4
    LSR A                           ; / 8: which block of 8 rows
    CLC                             ; clear carry before adding
    ADC #>NAMETABLE_0               ; + $20, the high byte of nametable 0
    TAX                             ; X = high byte

    TYA                             ; A = row again
    AND #%00000111                  ; the row inside its block of 8 rows
    ASL A                           ; * 2
    ASL A                           ; * 4
    ASL A                           ; * 8
    ASL A                           ; * 16
    ASL A                           ; * 32
    ORA position_column             ; + the column = low byte
    RTS                             ; return to caller
.endproc

;------------------------------------------------------------------------
; FactoryDraw: Draw the factory's tiles (background) on the screen.
; Queue the factory's tiles (background); 
; IN: X = factory index. 
; Changes A, X, Y.
;------------------------------------------------------------------------
.proc FactoryDraw           

    LDY factory_y, X                 ; Y = tile row of this factory
    LDA factory_x, X                 ; A = tile column of this factory
    JSR PositionToAddress            ; A = low byte, X = high byte
    STA factory_draw_lo              ; Save the low byte
    STX factory_draw_hi              ; Save the high byte

    LDA factory_dir
    AND #FACTORY_DIRECTION_MASK

    CMP #ROT_0                   ; Is the factory at 0 degrees?
    BEQ drawRotation0            ; Draw normal orientation

    CMP #ROT_90                  ; Is the factory at 90 degrees?
    BEQ drawRotation90           ; Draw rotated orientation

    CMP #ROT_180                 ; Is the factory at 180 degrees?
    BEQ drawRotation180          ; Draw rotated orientation

    JMP drawRotation270          ; Otherwise draw at 270 degrees

    drawRotation0:              ; Draw factory at 0 degrees
        JSR newRow
        LDA #FACTORY_0_TOP0_TILE
        JSR queueTile
        LDA #FACTORY_0_TOP1_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_0_TOP2_TILE
        JSR queueTile
        LDA #FACTORY_0_BOTTOM0_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_0_BOTTOM1_TILE
        JSR queueTile
        LDA #FACTORY_0_BOTTOM2_TILE
        JSR queueTile
        RTS

    drawRotation90:             ; Draw factory at 90 degrees
        JSR newRow
        LDA #FACTORY_90_TOP0_TILE
        JSR queueTile
        LDA #FACTORY_90_TOP1_TILE
        JSR queueTile
        LDA #FACTORY_90_TOP2_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_90_BOTTOM0_TILE
        JSR queueTile
        LDA #FACTORY_90_BOTTOM1_TILE
        JSR queueTile
        LDA #FACTORY_90_BOTTOM2_TILE
        JSR queueTile
        RTS

    drawRotation180:            ; Draw factory at 180 degrees
        JSR newRow
        LDA #FACTORY_180_TOP0_TILE
        JSR queueTile
        LDA #FACTORY_180_TOP1_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_180_TOP2_TILE
        JSR queueTile
        LDA #FACTORY_180_BOTTOM0_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_180_BOTTOM1_TILE
        JSR queueTile
        LDA #FACTORY_180_BOTTOM2_TILE
        JSR queueTile
        RTS

    drawRotation270:            ; Draw factory at 270 degrees
        JSR newRow
        LDA #FACTORY_270_TOP0_TILE
        JSR queueTile
        LDA #FACTORY_270_TOP1_TILE
        JSR queueTile
        LDA #FACTORY_270_TOP2_TILE
        JSR queueTile
        JSR newRow
        LDA #FACTORY_270_BOTTOM0_TILE
        JSR queueTile
        LDA #FACTORY_270_BOTTOM1_TILE
        JSR queueTile
        LDA #FACTORY_270_BOTTOM2_TILE
        JSR queueTile
        RTS

    newRow:                         ; start a row: cursor = start of the row, then move the row start down
        LDA factory_draw_hi
        STA factory_cursor_hi       ; the next tile goes at the start of this row
        LDA factory_draw_lo
        STA factory_cursor_lo

        CLC                                 ; Clear carry
        ADC #$20                            ; Move down one nametable row (A = factory_draw_lo)
        STA factory_draw_lo                 ; Store updated low address
        LDA factory_draw_hi                 ; Load current high address
        ADC #$00                            ; Add carry if necessary
        STA factory_draw_hi                 ; Store updated high address
        RTS

    queueTile:                      ; IN: A = tile. Queue it at the cursor, then move the cursor 1 tile right
        TAY                         ; QueueTileWrite wants the tile in Y
        LDA factory_cursor_lo       ; A = address low byte
        LDX factory_cursor_hi       ; X = address high byte
        INC factory_cursor_lo       ; next tile (a row never crosses a 256 byte boundary while it is on screen)
        JSR QueueTileWrite          ; carry is ignored: PlaceFactory checked the room first
        RTS
.endproc                     ; End subroutine

.proc CheckTileAvailability
    LDA factory_check_tile_x
    LDX factory_check_tile_y
    JSR FindConveyor             ; is there already a conveyor on this tile?
    BCS noSpace

    LDA factory_check_tile_x
    LDX factory_check_tile_y
    JSR FindRefinery              ; is there already a refinery on this tile?

    noSpace:
    RTS
.endproc                     ; End subroutine

.proc NextTileX
    LDA factory_check_tile_x
    CLC
    ADC #$01                   ; add 1 to the column (A = factory_tile_x)
    STA factory_check_tile_x          ; save the new column
    JSR CheckTileAvailability    ; check if the tile is free for a factory
    RTS
.endproc                     ; End subroutine

.proc NextTileY
    LDA factory_check_tile_y
    CLC
    ADC #$01                   ; add 1 to the row (X = factory_tile_y)
    STX factory_check_tile_y          ; save the new row
    JSR CheckTileAvailability    ; check if the tile is free for a factory
    RTS
.endproc                     ; End subroutine

;------------------------------------------------------------------------
; PlaceFactory: place a factory with its top-left tile on a tile position.
;
; IN:  A = tile x , X = tile y , the same as PlaceConveyor.
; OUT: carry clear = placed, X = the factory's slot
;      carry set   = refused, nothing was changed (no free slot, or the
;                    PPU queue has no room for all 6 tiles of the factory)
; Changes A, X, Y.
;
; Call it from the MAIN LOOP only.
;------------------------------------------------------------------------
.proc PlaceFactory         ; Place factory
    STA factory_tile_x          ; column (a position, not a PPU address)
    STX factory_tile_y          ; row

    STA factory_check_tile_x
    STX factory_check_tile_y

    JSR CheckTileAvailability    ; check if the tile is free for a factory
    BCS noSpace2
    LDA factory_dir
    CMP #ROT_0                   ; Is the factory at 0 degrees?
    BEQ checkVertical            ; Place normal orientation
    CMP #ROT_180                  ; Is the factory at 180 degrees?
    BEQ checkVertical            ; Place rotated orientation

    ; 90 / 270 degrees: 3 wide, 2 tall
    checkHorizontal:
        JSR NextTileX
        BCS noSpace

        JSR NextTileX
        BCS noSpace

        LDA factory_check_tile_x
        SEC
        SBC #$02                   ; subtract 2 from the column (A = factory_tile_x
        STA factory_check_tile_x          ; save the new column

        JSR NextTileY
        BCS noSpace

        JSR NextTileX
        BCS noSpace

        JSR NextTileX
        BCS noSpace
        JMP findFree
        
    checkVertical:
    ; check if the factory can be placed vertically (2 wide, 3 tall)
        JSR NextTileX
        BCS noSpace

        LDA factory_check_tile_x
        SEC
        SBC #$01                   ; subtract 2 from the column (A = factory_tile_x
        STA factory_check_tile_x          ; save the new column

        JSR NextTileY
        BCS noSpace

        JSR NextTileX
        BCS noSpace

        LDA factory_check_tile_x
        SEC
        SBC #$01                   ; subtract 2 from the column (A = factory_tile_x
        STA factory_check_tile_x          ; save the new column

        JSR NextTileY
        BCS noSpace

        JSR NextTileX
        BCS noSpace
        JMP findFree

        noSpace2:
        SEC                         ; carry set = refused, nothing was changed
        RTS                         ; Return from subroutine
    ; find a free slot in array of factories (depending on how many factories have been placed)
    LDX #$00                    ; start at index zero
    findFree:
    LDA factory_state, X
    BPL found                   ; bit 7 (IS_PLACED) clear = free
    INX
    CPX #MAX_FACTORIES          ; check if we have reached the maximum number of factories
    BNE findFree                ; slot not free and under max amount, search next slot
    SEC                         ; no free slot
    RTS                         ; return and carry is set to indicate failure

    ; YAYYYY WE FOUND A FREE SLOT YIIPPEEEEEEEE
    ; now we save the position and state so the factory doesn't get overwritten by next place
    found:
    LDA #FACTORY_QUEUE_ENTRIES  ; the whole factory must fit in the PPU queue, or nothing is placed
    JSR QueueHasRoom            ; changes A only, X is still the slot
    BCS queueFull               ; no room: leave the slot free

    LDA factory_tile_x
    STA factory_x, X            ; save the factory's X position
    LDA factory_tile_y
    STA factory_y, X            ; save the factory's Y position
    LDA #IS_PLACED
    STA factory_state, X        ; save the factory's state (placed)
    INC placed_factories        ; increment the number of placed factories
    TXA                         ; QueueTileWrite changes X, so keep the slot on the stack
    PHA                         ; ...
    JSR FactoryDraw             ; X = slot; queues the tiles using the x/y/state just set
    PLA                         ; get the slot back
    TAX                         ; X = slot
    CLC                         ; clear carry
    RTS                         ; Return from subroutine
    queueFull:
    noSpace:
    SEC                         ; carry set = refused, nothing was changed
    RTS                         ; Return from subroutine
.endproc                     ; End subroutine

;---------------------------------------------------------------------
; FindFactory - does the factory intersect with the building?
; IN:  A = x (tile column), X = y (tile row)
; OUT: carry set = yes, X = offset of its entry in the list of factories
;      carry clear = no
; Does not touch the PPU. Changes A and X.
;---------------------------------------------------------------------
.proc FindFactory
    STA factory_find_x                ; remember the column we look for
    STX factory_find_y                ; remember the row we look for
    LDX #$00                          ; X = slot that is being checked
    searchLoop:
        LDA factory_state, X              ; state of this slot
        BPL nextSlot                      ; bit 7 (IS_PLACED) clear = free slot, skip it
        AND #%00000001                    ; bit 0 of the rotation: 0 = 2 wide 3 tall, 1 = 3 wide 2 tall
        BNE checkWide                     ; 90 / 270 degrees

        ; 0 / 180 degrees: 2 wide, 3 tall
        LDA factory_find_x                ; the column we look for
        SEC                               ; set carry before subtracting
        SBC factory_x, X                  ; A = how many tiles right of the factory's left edge
        BCC nextSlot                      ; negative: it is left of the factory
        CMP #$02                          ; inside the width of 2?
        BCS nextSlot                      ; no: it is right of the factory
        LDA factory_find_y                ; the row we look for
        SEC                               ; set carry before subtracting
        SBC factory_y, X                  ; A = how many tiles below the factory's top edge
        BCC nextSlot                      ; negative: it is above the factory
        CMP #$03                          ; inside the height of 3?
        BCS nextSlot                      ; no: it is below the factory
        BCC found                         ; carry is clear here: inside, found it

    checkWide:                            ; 90 / 270 degrees: 3 wide, 2 tall
        LDA factory_find_x                ; the column we look for
        SEC                               ; set carry before subtracting
        SBC factory_x, X                  ; A = how many tiles right of the factory's left edge
        BCC nextSlot                      ; negative: it is left of the factory
        CMP #$03                          ; inside the width of 3?
        BCS nextSlot                      ; no: it is right of the factory
        LDA factory_find_y                ; the row we look for
        SEC                               ; set carry before subtracting
        SBC factory_y, X                  ; A = how many tiles below the factory's top edge
        BCC nextSlot                      ; negative: it is above the factory
        CMP #$02                          ; inside the height of 2?
        BCS nextSlot                      ; no: it is below the factory

    found:
        SEC                               ; carry set = there is a factory, X = its slot
        RTS                               ; return to caller
    nextSlot:
        INX                               ; next slot
        CPX #MAX_FACTORIES                ; checked every slot?
        BNE searchLoop                    ; no: check the next one
        CLC                               ; carry clear = no factory here
        RTS                               ; return to caller

.endproc

;----------------------------------------------------------------------
; RemoveFactory - Remove the factory from the tile (and the PPU)
; IN: A = x (tile column), X = y (tile row), Y = factory index (you can get this from FindFactory)
; OUT: carry clear = removed, carry set = there was no factory there (or the PPU queue was full: nothing changed)
;----------------------------------------------------------------------
.proc RemoveFactory        ; Remove factory
    
    ; STA factory_tile_x                ; Save the x position of the factory to remove
    ; STX factory_tile_y                ; Save the y position of the factory to remove

    ; JSR FindFactory                   ; Find the factory at the given position
    ; BCC noFactory                     ; no factory found, nothing to remove

   

    ; removeTile:
    ;     LDA #$00                          ; clear the factory state
    ;     STA factory_state, X              ; remove the factory from the list
    ;     DEC placed_factories              ; decrement the number of placed factories
    ;     LDY #EMPTY_TILE                   ; Y = the tile to write: the empty tile
    ;     JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    ;     JSR QueueTileWrite                ; the NMI will write it
    ;     BCS noFactory                    ; queue full: nothing was changed
    ;     BCC nextSlot                     ; queue not full: continue to remove the rest of the factory tiles
    ;     CLC                               ; carry clear = removed
    ;     RTS                               ; return to caller
    ; noFactory:
    ;     SEC ; carry set = no factory found
    ;     RTS ; return to caller

    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

.proc RotateFactory        ; Rotate factory 
    LDA factory_dir                  ; load current direction
    CLC                               ; clear carry before adding
    ADC #$01                          ; next direction  
    AND #FACTORY_DIRECTION_MASK       ; wrap 3 -> 0
    STA factory_dir                  ; save new direction
.endproc                     ; End subroutine

.proc TakeFactoryInput        ; Take input from conveyor belt and add to factory inventory
    STA factory_input_item          ; Save the incoming item ID to the factory input item variable
    LDX factory_index               ; Load the current factory index

    ;ADD TO INVENTORY
    CMP #ITEM_PLANK                  ; Check if the item is plank
    BEQ addPlank                     ; If it is, branch to add plank

    CMP #ITEM_SAND                   ; Check if the item is sand
    BEQ addSand                      ; If it is, branch to add sand

    CMP #ITEM_WHEAT                  ; Check if the item is wheat
    BEQ addWheat                     ; If it is, branch to add wheat

    CMP #ITEM_WOOD                   ; Check if the item is wood
    JMP deleteSprite                 ; If it is, delete the sprite (not used in factory)

    CMP #ITEM_STONE                  ; Check if the item is stone
    JMP deleteSprite                 ; If it is, delete the sprite (not used in factory)

    CMP #ITEM_FOOD                   ; Check if the item is food
    JMP deleteSprite                 ; If it is, delete the sprite (not used in factory)

    addPlank:                        ; Add plank to factory inventory
    LDA factory_plank, X
    CMP #MAX_INVENTORY
    BCS deleteSprite                 ; If carry flag set, skip the increment (inventory full)
    INC factory_plank, X             ; Increment the plank count for the current factory
    JMP deleteSprite                 ; Delete the sprite
    
    addSand:                         ; Add sand to factory inventory
    LDA factory_sand, X
    CMP #MAX_INVENTORY
    BCS deleteSprite                 ; If carry flag set, skip the increment (inventory full)
    INC factory_sand, X              ; Increment the sand count for the current factory
    JMP deleteSprite                 ; Delete the sprite 

    addWheat:                        ; Add wheat to factory inventory
    LDA factory_wheat, X
    CMP #MAX_INVENTORY
    BCS deleteSprite                 ; If carry flag set, skip the increment (inventory full)
    INC factory_wheat, X             ; Increment the wheat count for the current factory
    JMP deleteSprite                 ; Delete the sprite 

    ; DELETE SPRITE
    deleteSprite:                        ; Delete the sprite coming into the factory
    JSR FactoryDeleteMaterials       ; Call the FactoryDeleteMaterials subroutine to remove the sprite

    RTS                          ; Return from subroutine
.endproc                     ; End subroutine

;; draws all factories that overlap with a rectangle again
;; @param rect1_pos: position of the rectangle to compare with
;; @param rect2_dims: dimensions of the rectangle to compare with
;; registers used: A, X, Y
.proc DrawAllFactoriesInRect
    LDX #$00    ; load first factory index

loopFactories:
    LDA factory_x, X    ; load x pos of factory in A
    STA rect2_pos       ; store in x postition of second rect
    LDA factory_y, X    ; load y pos of factory in A
    STA rect2_pos + 1   ; store in y position of second rect

    LDA factory_width, X    ; load width of factory in A
    STA rect2_dims          ; store in x dimension of second rect
    LDA factory_height, X   ; load height of factory in A
    STA rect2_dims + 1      ; store in y dimension of second rect

    JSR IsOverlappingRect   ; check if the factory is overlapping the rectangle
    BCC skipFactory         ; if carry clear, its not overlapping so skip this factory

    TXA ; transfer X to A
    PHA ; push current factory index

    JSR ForceDrawFactory    ; draw this factory
    
    PLA ; pop current factory index
    TAX ; transfer to X

skipFactory:
    INX                 ; increment factory index
    CPX #MAX_FACTORIES  ; compare to total amount of factories
    BNE loopFactories   ; keep looping if they are not equal

    RTS
.endproc

;; TODO:
;; This is identical to FactoryDraw except it draws to vram immediatly
;; instead of to ppu queue, this is used in DrawAllFactoriesInRect since
;; rendering is disabled so we are not limited to vblank cycles
.proc ForceDrawFactory
    LDY factory_y, X                 ; Y = tile row of this factory
    LDA factory_x, X                 ; A = tile column of this factory
    JSR PositionToAddress            ; A = low byte, X = high byte
    STA factory_draw_lo              ; Save the low byte
    STX factory_draw_hi              ; Save the high byte

    ; LDA factory_state, X         ; Get the selected factory's state
    ; AND #ROTATION_MASK           ; Keep only the rotation bits

    LDA factory_dir
    AND #FACTORY_DIRECTION_MASK

    CMP #ROT_0                   ; Is the factory at 0 degrees?
    BEQ drawRotation0            ; Draw normal orientation

    CMP #ROT_90                  ; Is the factory at 90 degrees?
    BEQ drawRotation90           ; Draw rotated orientation

    CMP #ROT_180                 ; Is the factory at 180 degrees?
    BEQ drawRotation180          ; Draw rotated orientation

    JMP drawRotation270          ; Otherwise draw at 270 degrees

    drawRotation0:              ; Draw factory at 0 degrees
        JSR newRow
        LDA #FACTORY_0_TOP0_TILE
        JSR drawTile
        LDA #FACTORY_0_TOP1_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_0_TOP2_TILE
        JSR drawTile
        LDA #FACTORY_0_BOTTOM0_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_0_BOTTOM1_TILE
        JSR drawTile
        LDA #FACTORY_0_BOTTOM2_TILE
        JSR drawTile
        RTS

    drawRotation90:             ; Draw factory at 90 degrees
        JSR newRow
        LDA #FACTORY_90_TOP0_TILE
        JSR drawTile
        LDA #FACTORY_90_TOP1_TILE
        JSR drawTile
        LDA #FACTORY_90_TOP2_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_90_BOTTOM0_TILE
        JSR drawTile
        LDA #FACTORY_90_BOTTOM1_TILE
        JSR drawTile
        LDA #FACTORY_90_BOTTOM2_TILE
        JSR drawTile
        RTS

    drawRotation180:            ; Draw factory at 180 degrees
        JSR newRow
        LDA #FACTORY_180_TOP0_TILE
        JSR drawTile
        LDA #FACTORY_180_TOP1_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_180_TOP2_TILE
        JSR drawTile
        LDA #FACTORY_180_BOTTOM0_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_180_BOTTOM1_TILE
        JSR drawTile
        LDA #FACTORY_180_BOTTOM2_TILE
        JSR drawTile
        RTS

    drawRotation270:            ; Draw factory at 270 degrees
        JSR newRow
        LDA #FACTORY_270_TOP0_TILE
        JSR drawTile
        LDA #FACTORY_270_TOP1_TILE
        JSR drawTile
        LDA #FACTORY_270_TOP2_TILE
        JSR drawTile
        JSR newRow
        LDA #FACTORY_270_BOTTOM0_TILE
        JSR drawTile
        LDA #FACTORY_270_BOTTOM1_TILE
        JSR drawTile
        LDA #FACTORY_270_BOTTOM2_TILE
        JSR drawTile
        RTS

    newRow:                         ; start a row: cursor = start of the row, then move the row start down
        LDA factory_draw_hi
        STA factory_cursor_hi       ; the next tile goes at the start of this row
        LDA factory_draw_lo
        STA factory_cursor_lo

        CLC                                 ; Clear carry
        ADC #$20                            ; Move down one nametable row (A = factory_draw_lo)
        STA factory_draw_lo                 ; Store updated low address
        LDA factory_draw_hi                 ; Load current high address
        ADC #$00                            ; Add carry if necessary
        STA factory_draw_hi                 ; Store updated high address
        RTS

    drawTile:                      ; IN: A = tile. Queue it at the cursor, then move the cursor 1 tile right
        TAY                         ; QueueTileWrite wants the tile in Y
        LDA factory_cursor_lo       ; A = address low byte
        LDX factory_cursor_hi       ; X = address high byte
        INC factory_cursor_lo       ; next tile (a row never crosses a 256 byte boundary while it is on screen)
        STX PPU_ADDR
        STA PPU_ADDR
        STY PPU_DATA
        RTS
.endproc