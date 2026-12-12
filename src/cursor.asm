;; --------------------------------------------------
;
;   EXPORTS
;
;   IMPORTS
;
;   INCLUDES
;
;; --------------------------------------------------

.export InitCursor
.export UpdateCursor
.export UpdateCursorInHud
.export UpdateCursorInPausedMenu
.export MoveCursorInWorld
.export MoveCursorInPauzeMenu
.export MoveCursorToGameOver
.export ResetCursorPos
.export TileYToOamY, TileXToPixelX
.export ResetCursorAdons
.export GetCornerPos

.exportzp cursor_x
.exportzp cursor_y


.include "constants.asm"

.import SelectableItemTable             ; From HUD
.import SelectablePauseItemTable        ; From popup
.import SelectableGameoverItemTable     ; From gameover
.import oam_copy
.importzp deposit_dir                   ; zp variable for deposit direction
.importzp conveyor_dir                  ; zp variable for conveyor direction
.importzp refinery_dir                  ; zp variable for refinary direction
.importzp factory_dir                   ; zp variable for factory direction
.importzp selling_point_dir             ; zp variable for selling point direction


.importzp selected_building_mode, flags ; vars from ram

.import corner1_x
.import corner1_y   
.import temp

;; ------------------
;; | BUTTON IMPORTS |
;; ------------------
.import CheckButtonPressed          ; Register used: A and temp variable


.segment "ZEROPAGE"
    cursor_x:         .res 1        ; x position of the cursor
    cursor_y:         .res 1        ; y position of the cursor

.segment "CODE"

.proc InitCursor                    ; Init the cursor attribute and pallet in the OAM_copy and sets its location to the center of the screen
    JSR ResetCursorPos              ; start in the center of the tile grid
    JSR UpdateCursor                ; fills in sprite bytes in oam_copy
    RTS                             ; Return
.endproc

.proc UpdateCursor                  ; Updates the cursor x an y pos in the oam copy for its position on the grid
    LDX #OAM_CURSOR                 ; Load the start index in oam_copy
    LDA cursor_y                    ; y index of cursor location
    JSR TileYToOamY                 ; Convert index to coord
    STA oam_copy, X                 ; Store the Y pos in oam_copy
    INX                             ; Increment index

    JSR SelectCursorSpriteAndPallet ; setting byte 1 and 2
    INX                             ; Increment index
    
    LDA cursor_x                    ; x index of cursor location
    JSR TileXToPixelX               ; Convert index to coord 
    STA oam_copy, X                 ; Store the x pos in oam_copy
    RTS                             ; Return
.endproc

.proc UpdateCursorInHud             ; Updates the cursor x an y pos in the oam copy for its position on in the HUD
    LDA selected_building_mode      ; Get current seltected index in HUD
    ASL                             ; Multiply by 2
    CLC                             ; Clear the carry flag
    ADC selected_building_mode      ; Add original index value to make it multiply by 3 (this to have the correct ofset for the SelectableItemTable which stores items in increments of 3 bytes)
    TAX                             ; Transfer A to X to be used as an adress ofset
    LDA SelectableItemTable, X      ; Select the data from the HUD SelectableItemTable
    TAY                             ; Store the data in Y register

    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; Shift out x pos only keeping y pos (3 high bits)     
    
    CLC                             ; Clear the carry
    ADC #HUD_POS_Y                  ; Add the Hud Y Pos

    STA cursor_y                    ; Store Y pos in the cursor_y
    TYA                             ; reload the data from the HUD SelectableItemTable stored in Y
    AND #%00011111                  ; AND to keep only the lower 5 bits

    STA cursor_x                    ; Store the new X pos
    JSR UpdateCursor                ; Update the cursor
    RTS                             ; Return
.endproc    

.proc UpdateCursorInPausedMenu
    LDX #$00                        ; Load default offset 0 into X for the selectable item table (continue)

    LDA flags                       ; Load the flags
    AND #PAUSE_MENU_SELECTION       ; Check the bit for pause menu selection
    BEQ calcCursorPos               ; If bit is not set keep teh default offset otherwise do change the offset 

    LDX #$04                        ; Load offset of 4 into X for the selectable item table (Quit)

    calcCursorPos:                  
    LDA SelectablePauseItemTable, X ; Select the data from the popup SelectableItemTable
    TAY                             ; Store the data in Y register

    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; Shift out x pos only keeping y pos (3 high bits)     
    
    CLC                             ; Clear the carry
    ADC #POPUP_POS_Y                ; Add the popup Y Pos

    STA cursor_y                    ; Store Y pos in the cursor_y
    TYA                             ; reload the data from the HUD SelectableItemTable stored in Y
    AND #%00011111                  ; AND to keep only the lower 5 bits
    CLC                             ; Clear the carry
    ADC #POPUP_POS_X                ; Add the popup x pos

    STA cursor_x                    ; Store the new X pos
    JSR UpdateCursor                ; Update the cursor
    RTS                             ; Return
.endproc

.proc MoveCursorInWorld             ; Checks the button inputs to move the cursor on the world grid
    LDA #UP_BUTTON                  ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC checkDown                   ; Carry clear so skip and check DOWN button

    DEC cursor_y                          ; Move up one tile
    BPL checkDown                         ; Branch if not 0 - 1 happend(cursor_y still >= 0)
    LDA #(SCREEN_HEIGHT - HUD_HEIGHT - 1) ; Went below 0, wrap to the last grid row
    STA cursor_y                          ; Store new Cursor_y Pos

checkDown:                          ; Checks DOWN button
    LDA #DOWN_BUTTON                ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC checkLeft                   ; Carry clear so skip and check Left button

    INC cursor_y                          ; Move down one tile
    LDA cursor_y                          ; Store the new position
    CMP #(SCREEN_HEIGHT - HUD_HEIGHT)     ; First HUD row
    BCC checkLeft                         ; Still inside the grid, no wrap needed (carry = clear)
    LDA #$00                              ; Past the last grid row, wrap to the top
    STA cursor_y                          ; Store the new position

checkLeft:                          ; Checks LEFT button
    LDA #LEFT_BUTTON
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC checkRight                  ; If LEFT not pressed, skip LEFT-Button code and check RIGHT-Button

    DEC cursor_x                    ; Move left one tile
    BPL checkRight                  ; cursor_x >= 0, no wrap needed
    LDA #(SCREEN_WIDTH - 1)         ; Went below 0, wrap to the last column
    STA cursor_x                    ; Store new value of cursor_x

checkRight:                         ; Checks RIGHT button
    LDA #RIGHT_BUTTON               ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC endMoveInWorld              ; Carry clear so skip 
   
    INC cursor_x                    ; Move right one tile
    LDA cursor_x                    ; Store the new x pos
    CMP #SCREEN_WIDTH               ; First column outside the screen
    BCC endMoveInWorld              ; Still inside the screen, no wrap needed
    LDA #$00                        ; Past the last column, wrap to the left
    STA cursor_x                    ; Store the new x pos

endMoveInWorld:
    JSR UpdateCursor                ; Update the cursor in the OAM_Copy
    RTS                             ; Return    
.endproc

.proc MoveCursorInPauzeMenu
    LDA #UP_BUTTON
    JSR CheckButtonPressed
    BCS update

    checkDown:
        LDA #DOWN_BUTTON
        JSR CheckButtonPressed
        BCC end


    update:
        LDA flags                       ; Load flags
        EOR #PAUSE_MENU_SELECTION       ; Flip (Paused MENU Selection flag)
        STA flags                       ; Save new state

        JMP UpdateCursorInPausedMenu  
    
    end: 
        RTS                         ; Return
.endproc

.proc MoveCursorToGameOver
    JSR ResetCursorAdons
    LDA SelectableGameoverItemTable ; Select the data from the popup SelectableItemTable
    TAY                             ; Store the data in Y register

    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; left shift
    LSR                             ; Shift out x pos only keeping y pos (3 high bits)     
    
    CLC                             ; Clear the carry
    ADC #POPUP_POS_Y                ; Add the popup Y Pos

    STA cursor_y                    ; Store Y pos in the cursor_y
    TYA                             ; reload the data from the HUD SelectableItemTable stored in Y
    AND #%00011111                  ; AND to keep only the lower 5 bits
    CLC                             ; Clear the carry
    ADC #POPUP_POS_X                ; Add the popup x pos

    STA cursor_x                    ; Store the new X pos
    JSR UpdateCursor                ; Update the cursor
    RTS
.endproc

.proc ResetCursorPos                ; Resets the cursor position
    LDA #CURSOR_START_POS_Y         ; Load the default value for the cursor Y Index
    STA cursor_y                    ; Reset cursor_y to center ich of screen
    LDA #CURSOR_START_POS_X         ; Load the default value for the cursor X Index
    STA cursor_x                    ; Reset cursor_x to center ich of screen
    
    JMP ResetCursorAdons
.endproc

;; expects the X register to be at byte 1 of the oam_copy index for cursor
.proc SelectCursorSpriteAndPallet   ; Select the correct cursor sprite and pallet based on current game flags
    ; if not IS_BUILDING_FLAG set sprite to cursor sprite skip al others
    ; if IS_BUILDING_FLAG mode check which item is selected 
    ; if IS_BUILDING_FLAG check cursor Rotation
    LDA flags                         ; Save new state
    AND #PAUSED_FLAG                  ; test the flag we just stored
    BNE skipBuild                     ; currently paused so skip the cursor building sprite
    
    LDA flags                         ; Save new state
    AND #GAME_OVER_FLAG               ; test the flag we just stored
    BNE skipBuild                     ; currently game over so skip the cursor building sprite

    LDA flags                       ; Load flags
    AND #IS_BUILDING_FLAG           ; Check if building
    BNE checkBuildModes             ; is building so check which sprite to use 
    
    skipBuild:

    LDA #CURSOR_TILE                ; Load the cursor sprite
    STA oam_copy, X                 ; Store the sprite
    INX                             ; increment x
    LDA #CURSOR_PALETTE             ; load the cursor pallet
    STA oam_copy, X                 ; Store the pallet
    JMP end                         ; Jump to end no need to check the others

    checkBuildModes:
        LDA selected_building_mode  ; Load the selected building mode
   
        CMP #DEPOSIT_STATE          
        BEQ SetSpriteAsDeposit      

        CMP #CONVEYOR_STATE       
        BEQ SetSpriteAsConveyor

        CMP #REFINERY_STATE
        BEQ SetSpriteAsRefinery

        CMP #FACTORY_STATE
        BEQ SetSpriteAsFactory

        CMP #COLLECTION_STATE
        BEQ SetSpriteAsCollection
        
        CMP #WORKER_STATE
        BEQ SetSpriteAsWorker

        CMP #DESTROY_STATE
        BEQ SetSpriteAsDeleting

        LDA #PLACEHOLDER_TILE
        STA oam_copy, X
        JMP endBuildModes           ; No valid Mode


        SetSpriteAsDeposit:         ; Set Sprite as Deposit
            LDA #DEPOSIT_TILE_RIGHT
            CLC
            ADC deposit_dir
            STA oam_copy, X
            JMP endBuildModes      
        SetSpriteAsConveyor:        ; Set Sprite as conveyors
            LDA #CONVEYER_RIGHT
            CLC
            ADC conveyor_dir
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsFactory:         ; Set Sprite as factory
            JMP UpdateCursorAddons
        SetSpriteAsRefinery:        ; Set Sprite as refinery
            LDA #REFINERY_TILE_RIGHT
            CLC
            ADC refinery_dir
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsCollection:      ; Set Sprite as collection
            LDA #SELLING_POINT_TILE_RIGHT
            CLC
            ADC selling_point_dir
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsWorker:          ; Set Sprite as worker
            LDA #WORKER_TILE
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsDeleting:            ; Set Sprite as area select
            LDA #AREA_SELECT_CURSOR_TILE
            STA oam_copy, X
            JMP UpdateCursorAddons  ; Update the extra sprites for cursor selection

    endBuildModes:    
        INX                         ; Increment X
    setPallet:
        LDA #GHOST_PALLETTE         ; Set cursor palet to ghost pallet
        STA oam_copy, X             ; Store that pallet
    end:
        RTS                         ; Return
.endproc

FactoryCursorTable:
    ; 0 deg
    .byte FACTORY_0_TOP0_TILE,    FACTORY_0_TOP1_TILE
    .byte FACTORY_0_TOP2_TILE,    FACTORY_0_BOTTOM0_TILE
    .byte FACTORY_0_BOTTOM1_TILE, FACTORY_0_BOTTOM2_TILE

    ; 90 deg 
    .byte FACTORY_90_TOP0_TILE,    FACTORY_90_TOP1_TILE,    FACTORY_90_TOP2_TILE
    .byte FACTORY_90_BOTTOM0_TILE, FACTORY_90_BOTTOM1_TILE, FACTORY_90_BOTTOM2_TILE

    ; 180 deg 
    .byte FACTORY_180_TOP0_TILE,    FACTORY_180_TOP1_TILE
    .byte FACTORY_180_TOP2_TILE,    FACTORY_180_BOTTOM0_TILE
    .byte FACTORY_180_BOTTOM1_TILE, FACTORY_180_BOTTOM2_TILE

    ; 270 deg 
    .byte FACTORY_270_TOP0_TILE,    FACTORY_270_TOP1_TILE,    FACTORY_270_TOP2_TILE
    .byte FACTORY_270_BOTTOM0_TILE, FACTORY_270_BOTTOM1_TILE, FACTORY_270_BOTTOM2_TILE

; Writes the 6 factory ghost sprites into oam_copy, starting at OAM_CURSOR.
; The tiles come from FactoryCursorTable (6 per rotation, reading order); the position
; of every sprite is walked: x += 8 per column, and after the last column x is reset

; Uses: temp + 0 (width), temp + 1 (columns left in this row), temp + 2 (base pixel x),
;       temp + 3 (current OAM y), temp + 4 (current pixel x), temp + 5 (end index / helper)
.proc SetCursorAsFactory
    LDA cursor_x                ; tile x
    JSR TileXToPixelX           ; A = pixel x
    STA temp + 2                ; base pixel x (start of every row)
    STA temp + 4                ; current pixel x
    LDA cursor_y                ; tile y
    JSR TileYToOamY             ; A = OAM y (pixel y - 1)
    STA temp + 3                ; current OAM y

    LDA factory_dir             ; rotation 0-3
    AND #$01                    ; 0 for 0 / 180 deg, 1 for 90 / 270 deg
    CLC                         ; clear carry before ADC
    ADC #$02                    ; width = 2 or 3 columns
    STA temp                    ; store the width
    STA temp + 1                ; columns left in the first row

    LDA factory_dir             ; rotation 0-3
    ASL                         ; * 2
    STA temp + 5                ; keep dir * 2
    ASL                         ; * 4
    CLC                         ; clear carry before ADC
    ADC temp + 5                ; * 6 = first tile of this rotation
    TAY                         ; Y = index into FactoryCursorTable
    CLC                         ; clear carry before ADC
    ADC #$06                    ; + 6 sprites
    STA temp + 5                ; end index

    LDX #OAM_CURSOR             ; X = offset into oam_copy
@loop:
    LDA temp + 3                ; current OAM y
    STA oam_copy, X             ; OAM byte 0: y
    INX                         ; next OAM byte
    LDA FactoryCursorTable, Y   ; tile id
    STA oam_copy, X             ; OAM byte 1: tile
    INX                         ; next OAM byte
    LDA #GHOST_PALLETTE         ; every factory ghost sprite uses the ghost palette
    STA oam_copy, X             ; OAM byte 2: attributes
    INX                         ; next OAM byte
    LDA temp + 4                ; current pixel x
    STA oam_copy, X             ; OAM byte 3: x
    INX                         ; next OAM sprite
    INY                         ; next tile in the table

    DEC temp + 1                ; one column less in this row
    BEQ @newRow                 ; row is full, go to the next row
    LDA temp + 4                ; current pixel x
    CLC                         ; clear carry before ADC
    ADC #$08                    ; next column (8 pixels)
    STA temp + 4                ; store it
    JMP @next                   ; check if all sprites are done
@newRow:
    LDA temp + 2                ; base pixel x
    STA temp + 4                ; x back to the first column
    LDA temp + 3                ; current OAM y
    CLC                         ; clear carry before ADC
    ADC #$08                    ; next row (8 pixels)
    STA temp + 3                ; store it
    LDA temp                    ; width
    STA temp + 1                ; reset the column counter
@next:
    CPY temp + 5                ; reached the end index?
    BCC @loop                   ; no, write the next sprite
    RTS                         ; done
.endproc

.proc SetCursorAsArea
    LDA oam_copy + OAM_CORNER1
    CMP #$FF
    BNE show                        ; corner 1 placed

    JSR ResetCursorAdons            ; nothing placed: hide sprites 1-6
    LDA #CURSOR_PALETTE
    STA oam_copy + OAM_CURSOR + 2   ; plain cursor, clears old flips
    JMP done

show:
    LDY #0
    JSR GetCornerPos                ; A = corner 1 tile x, X = corner 1 tile y
    STA temp+0
    STX temp+1
    LDA cursor_x
    STA temp+2
    LDA cursor_y
    STA temp+3

    LDX #OAM_CORNER1                ; sprite 1: corner 1, opposite = cursor
    JSR WriteCornerSprite

    JSR SwapTempY                   ; sprite 2: (c1x, cury), opposite = (curx, c1y)
    LDX #(OAM_CURSOR + OAM_SLOT_SIZE * 2)
    JSR WriteCornerSprite

    JSR SwapTempX                   ; sprite 3: (curx, c1y), opposite = (c1x, cury)
    JSR SwapTempY
    LDX #(OAM_CURSOR + OAM_SLOT_SIZE * 3)
    JSR WriteCornerSprite

    JSR SwapTempY                   ; sprite 0 (cursor): (curx, cury), opposite = corner 1
    LDX #OAM_CURSOR
    JSR WriteCornerSprite
    done:
    RTS
.endproc

.proc UpdateCursorAddons            ; entered with JMP, X = byte 1; ends with X = byte 2
    TXA
    PHA

    LDA selected_building_mode  ; Load the selected building mode
    CMP #FACTORY_STATE
    BEQ SetFactoryCursor

    CMP #DESTROY_STATE
    BEQ SetDestroyCursor
    JMP done

    SetFactoryCursor:
        JSR SetCursorAsFactory
        JMP done

    SetDestroyCursor:
        JSR SetCursorAsArea
done:
    PLA
    TAX
    INX
    RTS
.endproc

.proc SwapTempX                     ; swaps temp+0 and temp+2
    LDA temp+0
    LDX temp+2
    STX temp+0
    STA temp+2
    RTS
.endproc

.proc SwapTempY                     ; swaps temp+1 and temp+3
    LDA temp+1
    LDX temp+3
    STX temp+1
    STA temp+3
    RTS
.endproc

;; IN: Y = corner index (0-3)
;; OUT: X = tile Y
;;      A = tile X

.proc GetCornerPos
    TYA
    ASL
    ASL
    TAX

    LDA oam_copy + OAM_CORNER1, X
    JSR PixelYToTileY
    PHA

    LDA oam_copy + OAM_CORNER1 + 3, X
    JSR PixelXToTileX

    TAY             ; save tile X
    PLA
    TAX             ; X = tile Y
    TYA             ; A = tile X
    RTS
.endproc

;; Writes one corner sprite of the selection rectangle.
;; IN:  X = OAM offset of the sprite (byte 0)
;;      temp+0 = corner tile x     temp+1 = corner tile y
;;      temp+2 = opposite tile x   temp+3 = opposite tile y
;; registers used: A, X, Y (Y holds the attribute byte while building it)
.proc WriteCornerSprite
    LDY #CURSOR_PALETTE             ; Y = attributes, flips get OR'd in below

    LDA temp+2                      ; opposite x
    CMP temp+0                      ; carry set when opposite x >= our x
    BCS checkVertical               ; opposite is right of (or level with) us: no horizontal flip
    TYA
    ORA #OAM_FLIP_H                 ; opposite is left of us: we are the right side
    TAY

checkVertical:
    LDA temp+3                      ; opposite y
    CMP temp+1                      ; carry set when opposite y >= our y
    BCS write                       ; opposite is below (or level with) us: no vertical flip
    TYA
    ORA #OAM_FLIP_V                 ; opposite is above us: we are the bottom side
    TAY

write:
    LDA temp+1
    JSR TileYToOamY
    STA oam_copy, X                 ; byte 0: y
    INX
    LDA #AREA_CORNER_TOP
    STA oam_copy, X                 ; byte 1: tile
    INX
    TYA
    STA oam_copy, X                 ; byte 2: attributes
    INX
    LDA temp+0
    JSR TileXToPixelX
    STA oam_copy, X                 ; byte 3: x
    RTS
.endproc

.proc ResetCursorAdons
    LDX #OAM_CORNER1                ; sprite 1
    LDA #$FF
hideLoop:
    STA oam_copy, X                 ; y = $FF hides sprites 1-5
    INX
    INX
    INX
    INX
    CPX #(OAM_CORNER1 + OAM_SLOT_SIZE * 6)
    BNE hideLoop
    RTS
.endproc

;; Converts a tile column to a pixel x position 
;; IN:  A = tile x 
;; OUT: A = pixel x
;; registers used: A
.proc TileXToPixelX
    ASL                             ; * 2
    ASL                             ; * 4
    ASL                             ; * 8 (tile size = 8 pixels)
    RTS
.endproc

;; Converts a pixel column to a tile x position 
;; IN:  A = pixel x 
;; OUT: A = tile x
;; registers used: A
.proc PixelXToTileX
    LSR                             ; / 2
    LSR                             ; / 4
    LSR                             ; / 8 (tile size = 8 pixels)
    RTS
.endproc

;; Converts a tile row to an OAM y value
;; IN:  A = tile y (0-29)
;; OUT: A = OAM y (pixel y - 1, clamped to 0 for row 0)
;; registers used: A
.proc TileYToOamY
    ASL                             ; * 2
    ASL                             ; * 4
    ASL                             ; * 8 (tile size = 8 pixels)
    SEC
    SBC #$01                        ; sprites are drawn 1 scanline lower than their OAM y
    BCS end                         ; no borrow: value is valid
    LDA #$00                        ; row 0 -> scanline 1
end:
    RTS
.endproc

;; Converts an Pixel Y value to a tile row
;; IN:  A = Pixel Y (pixel y - 1)
;; OUT: A = tile y (0-29)
;; registers used: A
.proc PixelYToTileY
    CLC
    ADC #$01                        ; compensate for OAM Y offset
    LSR                             ; / 2
    LSR                             ; / 4
    LSR                             ; / 8
    RTS
.endproc