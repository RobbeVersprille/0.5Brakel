; Tom's Favourite NES Game
.include "constants.asm"

.import InitConveyor, UpdateConveyor, DrawConveyor 
.import FindConveyor                  ; is there a conveyor on this tile? (A = x, X = y)  CPU only, use it in the input
.import PlaceConveyor                 ; add a conveyor (A = x, X = y), its tile is queued for the NMI   CALL FROM THE MAIN LOOP
.import RotateConveyor                ; turn the direction that PlaceConveyor uses
.import RemoveConveyor                ; remove a conveyor (A = x, X = y), its tile is queued for the NMI   CALL FROM THE MAIN LOOP
.importzp conveyor_dir                ; zp variable for conveyor direction

.import InitPpuQueue, FlushPpuQueue   ; queue for PPU writes that are made outside the NMI

.import InitFactory, UpdateFactory                   
.import PlaceFactory                   ; write one factory tile (PPU address in A / X)      ONLY USE IN NMI
.import RotateFactory                  ; turn the direction that PlaceFactory uses
.import DestroyFactory                 ; remove one factory tile (PPU address in A / X)     ONLY USE IN NMI

.import InitRefinery
.import PlaceRefinery
.import RotateRefinery

.import PaletteData ; import the pallete data from chr.asm
.import InitOamData, TransferOamData, oam_copy ; importing the OAMDMA logic
.import InitMoney, InitNumbers, AddMoney, SubMoney, SubCostFromMoney
.import cost, money
.import ShowHud, InitHud, UpdateItemAmount, ShowCost, HideCost
.import SelectableItemTable
.import InitText
.import popup_state, InitPopupScreen, UpdatePopupScreen, SetupPopupScreen

;; ------------------
;; | BUTTON IMPORTS |
;; ------------------
.import InitButtonData        ; Expects A to = 0
.import ReadController        ; Registers used: A, X

.import Check_A_Pressed       ; Register used: A
.import Check_B_Pressed       ; Register used: A
.import Check_SELECT_Pressed  ; Register used: A
.import Check_START_Pressed   ; Register used: A
.import Check_UP_Pressed      ; Register used: A
.import Check_DOWN_Pressed    ; Register used: A
.import Check_LEFT_Pressed    ; Register used: A
.import Check_RIGHT_Pressed   ; Register used: A

.import Check_A_Hold          ; Register used: A
.import Check_B_Hold          ; Register used: A
.import Check_SELECT_Hold     ; Register used: A
.import Check_START_Hold      ; Register used: A
.import Check_UP_Hold         ; Register used: A
.import Check_DOWN_Hold       ; Register used: A
.import Check_LEFT_Hold       ; Register used: A
.import Check_RIGHT_Hold      ; Register used: A

.importzp buttons, old_buttons
;; ------------------
;; | CURSOR IMPORTS |
;; ------------------

.setcpu "6502"

; Macros
START_ADDRESS_CURSOR_OAM = $00;

.segment "HEADER" ; Header is meestal 16 bytes        
    .byte "NES", $1A           ; Herkenningsbytes voor een NES-ROM
    .byte 2                    ; 2 PRG-ROM banken van 16 KB = 32 KB
    .byte 1                    ; 1 CHR-ROM bank van 8 KB = 8 KB
    .byte $00                  ; Mapper 0, horizontale mirroring
    .byte $00                  ; Overige headerinstellingen 
    .byte $00, $00, $00, $00   ; Ongebruikte headerbytes
    .byte $00, $00, $00, $00   ; Extra ongebruikte headerbytes

.segment "ZEROPAGE"   
    cursor_x:         .res 1         ; x position of the cursor
    cursor_y:         .res 1         ; y position of the cursor
    temp:             .res 10        ; to store temperary shit for various functions
    sfx_channel:      .res 1         ; sound effect channel to use  ;; Code from the book

    nmi_flag:    .res 1        ; set by the NMI, cleared by the main loop 
        HANDLE_FRAME        = %00000001
        DISABLE_RENDERING   = %00000010

    selected_building_mode: .res 1   ; Keeps track of the selected HUD element (factory, depo, area, belt,....) 
        DEPOSIT_STATE     = $00      ; Deposit
        CONVEYOR_STATE    = $01      ; Conveyor
        AREA_SELECT_STATE = $02      ; Area Select
        FACTORY_STATE     = $03      ; Factory     
        REFINERY_STATE    = $04      ; Refinery      
        COLLECTION_STATE  = $05      ; Collection     
        WORKER_STATE      = $06      ; Worker 
        DESTROY_STATE     = $07      ; Destroy
        DEBUG_COIN_STATE  = $08      ; Debug (Add coins)

    flags: .res 1
        PAUSED_FLAG         = %00000001  ; bit 0 = paused
        BUILD_MENU_FLAG     = %00000010  ; bit 1 = build mode
        IS_BUILDING_FLAG    = %00000100  ; bit 2 = is building flag
        BUILD_FLAG          = %00001000  ; bit 3 = build selcted item
        ROTATE_FLAG         = %00010000  ; bit 4 = rotate selected item
        SELECTING_FLAG      = %00100000  ; bit 5 = selecting area

.segment "BSS"
    ppu_mask_copy: .res 1    ; copy of the ppu_mask register

.segment "CODE"
;;code from the book
; FamiStudio config.
    FAMISTUDIO_CFG_EXTERNAL = 1
    FAMISTUDIO_CFG_DPCM_SUPPORT = 1
    FAMISTUDIO_CFG_SFX_SUPPORT = 1
    FAMISTUDIO_CFG_SFX_STREAMS = 2
    FAMISTUDIO_CFG_EQUALIZER = 1
    FAMISTUDIO_USE_VOLUME_TRACK = 1
    FAMISTUDIO_USE_PITCH_TRACK = 1
    FAMISTUDIO_USE_SLIDE_NOTES = 1
    FAMISTUDIO_USE_VIBRATO = 1
    FAMISTUDIO_USE_ARPEGGIO = 1
    FAMISTUDIO_CFG_SMOOTH_VIBRATO = 1
    FAMISTUDIO_USE_RELEASE_NOTES = 1
    FAMISTUDIO_DPCM_OFF = $e000

    ; CA65-specifc config.
    .define FAMISTUDIO_CA65_ZP_SEGMENT ZEROPAGE
    .define FAMISTUDIO_CA65_RAM_SEGMENT BSS
    .define FAMISTUDIO_CA65_CODE_SEGMENT CODE
    
    .include "famistudio_ca65.s"
    .include "Songs/SoundEffects.s"
    .include "Songs/Thibe_Track.s"
;;

reset:                             ; Reset label
    SEI             ; Disable CPU interrupts
    CLD             ; Disable decimal mode

    LDX #$40        ; Value to disable the APU-frame-IRQ (audio)
    STX $4017       ; Disable APU frame IRQ

    LDX #$FF        ; X = #$FF
    TXS             ; Initialize stack pointer

    INX             ; X = 0 (FF + 1 = 0 )
    STX PPU_CTRL    ; Disable NMI
    STX ppu_mask_copy
    STX PPU_MASK    ; Disable rendering
    STX $4010       ; Disable DMC IRQ
    STX $4015       ; Disable APU channels

    LDA #$FF                    ; Y = $FF hides a sprite
    LDX #$00                    ; X = byte index in the OAM shadow page
clearOam:
    STA $0200,X                 ; hide this byte of the shadow OAM
    INX                         ; next byte
    BNE clearOam                ; until all 256 bytes are done

    ; Initialize variables state
    LDA #$00        
    JSR InitButtonData          ; Expects A = 0
    STA selected_building_mode
    STA flags     
    STA sfx_channel

    JSR InitOamData
    JSR InitCursor
    JSR InitConveyor            ; conveyor animation and items start from step 0
    JSR InitPpuQueue            ; empty queue for the PPU writes of the main loop
    JSR InitHud
    JSR InitFactory
    JSR InitRefinery
    JSR InitMoney
    JSR InitNumbers
    JSR InitText
    JSR InitPopupScreen

    ;; code from the book
    LDA #1
    LDX #.lobyte(music_data_untitled)
    LDY #.hibyte(music_data_untitled)
    JSR famistudio_init
    LDX #.lobyte(sounds)
    LDY #.hibyte(sounds)
    JSR famistudio_sfx_init
    ;;

wait_vblank:                       ; Wait for the PPU to start
    BIT PPU_STATUS        ; Reads the PPU-status; bit 7 = VBlank on/off
    BPL wait_vblank ; Loop util bit 7 = nul (negative bit)

vblank2:                           ; second vblank wait so the PPU is fully warmed up
    BIT PPU_STATUS
    BPL vblank2

    LDA #$00
    STA nmi_flag                ; no NMI has happened yet

    ; Rendering is still off, so the PPU may be written at any time
    JSR LoadPalette     ; Loading the pallet data into memory
    JSR ClearNametable  ; empty tiles + attribute table

    JSR ShowHud

enable_rendering:
	LDA #%10000000	; Enable NMI
	STA PPU_CTRL
	LDA #%00011110	; Enable Sprites
    STA ppu_mask_copy
	STA PPU_MASK

reset_scroll:
    LDA #$00
    STA PPU_SCROLL   ; set x-scroll to 0
    STA PPU_SCROLL   ; set y-scroll to 0

    ;; code from book
    LDA #0           ; Select song 1
    JSR play_music
    ;;

    ; FOREVER LOOP
    forever:
        waitNmi:
            LDA nmi_flag                ; did the NMI run since the last frame?
            AND #HANDLE_FRAME
            BEQ waitNmi                 ; no: wait
            DEC nmi_flag
        

        JSR Main ; Main loop | START YOUR ADVENTURE HERE !!!!!!!!! |
        JMP forever



.proc Main                         ; MAIN LOOP OF THE GAME
    JSR ReadController             ; Read controller input
    
    JSR HandlePaused               ; Handles/Updates the paused state of the game

    LDA flags
    AND #PAUSED_FLAG               ; check bit 0 of the flags is set
    BNE end                        ; Game paused skip all other code

    JSR UpdateConveyor             ; once per frame
    JSR UpdateFactory

    JSR HanldeWorldMovement        ; Handels the movement in the world
    JSR HandleHUD                  ; Handels the Update/logic of HUD
    JSR HandleBuild                ; Handels Build Logic

    ; TODO: implement these  
    ; JSR PlaceWorker
    ; JSR SelectArea
    ; JSR HandleDestroy

end:                               ; END of MAIN
    RTS
.endproc

.proc LoadPalette               ; Loading pallet data into memory
    BIT PPU_STATUS              ; reset the PPU address latch
    LDA #$3F                    ; high byte of the palette address
    STA PPU_ADDR                ; first address write
    LDA #$00                    ; low byte of the palette address
    STA PPU_ADDR                ; second address write
    LDX #$00                    ; X = palette byte index
@loop:
    LDA PaletteData, X
    STA PPU_DATA
    INX
    CPX #32                 ; 4 bg palettes + 4 sprite palettes
    BNE @loop

    LDA #$00                ; writing $2006 disturbs the scroll, so reset it
    STA PPU_SCROLL
    STA PPU_SCROLL
    RTS
.endproc

; ClearNametable: tile 0 everywhere, then every attribute byte = palette 1.
; Tile 0 only uses colour 0 (the backdrop), so the palette does not matter for it.
.proc ClearNametable
    BIT PPU_STATUS              ; reset the PPU address latch
    LDA #>NAMETABLE_0           ; high byte of the nametable
    STA PPU_ADDR                ; first address write
    LDA #<NAMETABLE_0           ; low byte of the nametable
    STA PPU_ADDR                ; second address write
    LDA #EMPTY_TILE             ; tile 0 = empty tile
    LDX #$04                    ; 4 pages of 256 bytes = 1024 bytes (tiles and attributes)
    LDY #$00                    ; Y = byte counter inside a page
clearLoop:
    STA PPU_DATA                ; write one tile
    INY                         ; next byte
    BNE clearLoop               ; until the page is done
    DEX                         ; next page
    BNE clearLoop               ; until all pages are done

    LDA #>ATTRIBUTE_0           ; high byte of the attribute table
    STA PPU_ADDR                ; first address write
    LDA #<ATTRIBUTE_0           ; low byte of the attribute table
    STA PPU_ADDR                ; second address write
    LDA #PALETTE_1_ALL          ; every 16x16 block uses palette 1 (the conveyor palette)
    LDX #$40                    ; 64 attribute bytes
attributeLoop:
    STA PPU_DATA                ; write one attribute byte
    DEX                         ; next byte
    BNE attributeLoop           ; until all are done
    RTS                         ; return to caller
.endproc

.proc HanldeWorldMovement           ; Handels the movement on the grid
    LDA flags
    AND #BUILD_MENU_FLAG
    BNE endWorldMovement

    JSR MoveCursorInWorld           ; Checks the button inputs to move the cursor on the world grid
    
    endWorldMovement:
        RTS                         ; Return
.endproc

.proc HandleHUD                     ; Handels the button input and sets or calls the according flags/subroutines
    JSR Check_SELECT_Pressed        ; Check for new press of select button
    BCC skipBuildMenuFlagToggle     ; Carry clear so no new press

    ; Toggle build flag
    LDA flags                       ; Load flags
    EOR #BUILD_MENU_FLAG            ; Flip bit 1 (Build flag)
    AND #(IS_BUILDING_FLAG ^ $FF)   ; disable is building flag 
    STA flags                       ; Save new state
    
    LDA #DEPOSIT_STATE              ; Set cursor to deposit
    STA selected_building_mode      ; Store the new flag 
    JSR ResetCursorPos              ; Rest the cursor position

    skipBuildMenuFlagToggle:

    LDA flags                       ; Load flags in A
    AND #BUILD_MENU_FLAG            ; Check if Build Menu flag is set
    BEQ endHandleHud                ; Not in menu

    JSR Check_LEFT_Pressed          ; Check for new press of Left button
    BCC skipLeft                    ; Carry clear so no new press

    LDA selected_building_mode      ; Left was a new press, load the value of selected_building_mode in A
    CMP #DEPOSIT_STATE              ; Check if the first option is selected
    BEQ loopToBack                  ; At the first option loop to back 
    DEC selected_building_mode      ; Otherwise selected_building_mode - 1 
    JMP skipLeft                    ; Jump to avoid the loopback code

    loopToBack:                     ; Reset the selected building mode to #DEBUG_COIN_STATE (8 -> back)
        LDA #DEBUG_COIN_STATE       ; Load the debug coin state value
        STA selected_building_mode  ; Store the new state

    skipLeft:

    JSR Check_RIGHT_Pressed         ; Check for new press of Left button
    BCC skipRight                   ; Carry clear so no new press

    LDA selected_building_mode      ; Load the selected state
    CMP #DEBUG_COIN_STATE           ; Checl if it is the last option
    BEQ loopToFront                 ; already at the last option 
    INC selected_building_mode      ; Otherwise selected_building_mode + 1
    JMP skipRight                   ; Jump to avoid the loopback code

    loopToFront:                    ; Reset the selected building mode to #DEPOSIT_STATE (0 -> front)
        LDA #DEPOSIT_STATE          ; Load the deposit state value
        STA selected_building_mode  ; Store the new state

    skipRight:
    JSR UpdateCursorInHud           ; Updates the cursor to be on the correct Hud Button
    JSR UpdateCostDisplay           ; Updates the Cost display to the correct selected "item"
    
    JSR Check_A_Pressed             ; Check for new press of A button
    BCC endHandleHud                ; Carry clear so no new press

    LDA selected_building_mode      ; Load the selected build mode
    CMP #DEBUG_COIN_STATE           ; Check if its current "item" is debug_coin
    BEQ AddDebugAmount              ; Add money instead of going to Is Build Mode
    
    LDA flags                       ; Load the flags
    AND #IS_BUILDING_FLAG           ; Check if IS Building is set
    BNE endHandleHud                ; If it is Skip the setting of this flag

    LDA flags                       ; Load the flags
    ORA #IS_BUILDING_FLAG           ; Set is building flag 
    AND #(BUILD_MENU_FLAG ^ $FF)    ; Disable is building flag 
    STA flags                       ; Store the new flag
    JSR ResetCursorPos              ; Reset the cursor to the grid
    JMP endHandleHud                ; Skip to end

    AddDebugAmount:                 ; Add the debug amount of coins to money 
       LDX #$00                     ; Set the offset to 0
       LDA #DEBUG_COIN_AMOUNT       ; Load the debug amount
       JSR AddMoney                 ; Subroutine from money

    endHandleHud:
        JSR UpdateCursor            ; Update the OAM_copy with new pos
        RTS                         ; Return
.endproc

.proc HandleBuild                   ; Handel the check and build logic
    LDA flags                       ; Load flags
    AND #IS_BUILDING_FLAG           ; Check if Is building flag is set
    BEQ endhandleBuild              ; Flag is not set so no build logic gets executed

    JSR Check_A_Pressed             ; Check if A was pressed
    BCC CheckRotate              ; No new press skip build logic

    ;; can we afford it?
    LDA money                       ; Load money (byte 0)
    SEC                             ; Set carry
    SBC cost                        ; Subtract cost from money (byte 0)
    LDA money + 1                   ; Load money (byte 1)
    SBC cost + 1                    ; Subtract cost from money (byte 1)
    LDA money + 2                   ; Load money (byte 2)
    SBC #0                          ; byte 2: cost has no byte here, so subtract 0 plus the borrow
    BCC endhandleBuild              ; carry clear -> money < cost so we cant afford

    JSR Build                       ; Handel the specific build logic of the selected item 

    CheckRotate:
    JSR Check_B_Pressed             ; Check if B was pressed
    BCC endhandleBuild              ; No new press skip Rotate logic

    JSR Rotate                      ; Rotate teh selected item

    endhandleBuild:
        RTS                         ; Return
.endproc

.proc Build                         ; Handels the action of building
    
    LDA selected_building_mode      ; Load the selected building
    
    CMP #DEPOSIT_STATE              ; Check if this item is selected 
    BNE CheckConveyor               ; no: check next item
    JSR HandleDepositBuild          ; Handle the build logic for this item
    JMP endBuild                    ; Jump to end of function

    CheckConveyor: 
    CMP #CONVEYOR_STATE             ; Check if this item is selected 
    BNE CheckFactory                ; no: check next item
    JSR HandleConveyorBuild         ; Handle the build logic for this item
    JMP endBuild                    ; Jump to end of function

    CheckFactory:   
    CMP #FACTORY_STATE              ; Check if this item is selected 
    BNE CheckRefinery               ; no: check next item
    JSR HandleFactoryBuild          ; Handle the build logic for this item
    JMP endBuild                    ; Jump to end of function

    CheckRefinery:                    
    CMP #REFINERY_STATE             ; Check if this item is selected 
    BNE CheckCollection               ; no: check next item
    JSR HandleRefineryBuild         ; Handle the build logic for this item
    JMP endBuild                    ; Jump to end of function

    CheckCollection:     
    CMP #COLLECTION_STATE           ; Check if this item is selected 
    BNE endBuild                    ; no: check next item
    JSR HandleCollectionBuild       ; Handle the build logic for this item
    JMP endBuild                    ; Jump to end of function

    endBuild:
        RTS                         ; Return
.endproc


.proc InitCursor                    ; Init the cursor attribute and pallet in the OAM_copy and sets its location to the center of the screen
    ; start in the center of the tile grid
    JSR ResetCursorPos

    LDX #START_ADDRESS_CURSOR_OAM
    INX
    LDA #CURSOR_TILE
    STA oam_copy, X              ; byte 1: tile index
    INX
    LDA #CURSOR_PALETTE
    STA oam_copy, X              ; byte 2: attributes

    JSR UpdateCursor             ; fills in Y (byte 0) and X (byte 3)
    RTS
.endproc

.proc UpdateCursor                  ; Updates the cursor x an y pos in the oam copy for its position on the grid
    LDX #START_ADDRESS_CURSOR_OAM
    LDA cursor_y ; y index of cursor location
    ASL  ; multiply by 2
    ASL  ; multiply by 4 
    ASL  ; multiply by 8 (sprite size = 8 pixels)
    SEC
    SBC #$01     ; minus 1 because yPos is delayed by 1 scan line
    BCS storeY  ; No carry so not scan line 0;
    LDA #$00     ; y index 0 gets drawn on scan line 1 
    storeY:
        STA oam_copy, X
    INX

    JSR SelectCursorSpriteAndPallet ; setting byte 1 and 2
    INX
    
    LDA cursor_x 
    ASL  ; multiply by 2
    ASL  ; multiply by 4 
    ASL  ; multiply by 8 (sprite size = 8 pixels)
    STA oam_copy, X
    INX
    RTS
.endproc

.proc UpdateCursorInHud             ; Updates the cursor x an y pos in the oam copy for its position on in the HUD
    LDA selected_building_mode     ; Get current seltected index in HUD
    ASL                            ; Multiply by 2
    CLC
    ADC selected_building_mode     ; Add original index value to make it multiply by 3 (this to have the correct ofset for the SelectableItemTable which stores items in increments of 3 bytes)
    TAX                            ; Transfer A to X to be used as an adress ofset
    LDA SelectableItemTable, X     ; Select the data from the HUD SelectableItemTable
    TAY                            ; Store the data in Y register

    LSR
    LSR
    LSR
    LSR
    LSR                             ; Shift out x pos only keeping y pos (3 high bits)     
    
    CLC
    ADC #HUD_POS_Y                   ; Add the Hud Y Pos

    STA cursor_y                    ; Store Y pos in the cursor_y
    TYA                             ; reload the data from the HUD SelectableItemTable stored in Y
    AND #%00011111                  ; AND to keep only the lower 5 bits

    STA cursor_x
    JSR UpdateCursor
    RTS
.endproc

.proc MoveCursorInWorld             ; Checks the button inputs to move the cursor on the world grid
    JSR Check_UP_Pressed            ; Check for new press of UP button
    BCC checkDown                   ; Carry clear so skip and check DOWN button

    DEC cursor_y                          ; Move up one tile
    BPL checkDown                         ; Branch if not 0 - 1 happend(cursor_y still >= 0)
    LDA #(SCREEN_HEIGHT - HUD_HEIGHT - 1) ; Went below 0, wrap to the last grid row
    STA cursor_y                          ; Store new Cursor_y Pos

checkDown:                          ; Checks DOWN button
    JSR Check_DOWN_Pressed          ; Check for new press of DOWN button
    BCC checkLeft                   ; Carry clear so skip and check Left button

    INC cursor_y                          ; Move down one tile
    LDA cursor_y                          ; Store the new position
    CMP #(SCREEN_HEIGHT - HUD_HEIGHT)     ; First HUD row
    BCC checkLeft                         ; Still inside the grid, no wrap needed (carry = clear)
    LDA #$00                              ; Past the last grid row, wrap to the top
    STA cursor_y                          ; Store the new position

checkLeft:                          ; Checks LEFT button
    JSR Check_LEFT_Pressed          ; Check for new press of LEFT button
    BCC checkRight                  ; If LEFT not pressed, skip LEFT-Button code and check RIGHT-Button

    DEC cursor_x                    ; Move left one tile
    BPL checkRight                  ; cursor_x >= 0, no wrap needed
    LDA #(SCREEN_WIDTH - 1)         ; Went below 0, wrap to the last column
    STA cursor_x                    ; Store new value of cursor_x

checkRight:                         ; Checks RIGHT button
    JSR Check_RIGHT_Pressed         ; Check for new press of Right button
    BCC endMoveInWorld              ; Carry clear so skip 
   
    INC cursor_x                    ; Move right one tile
    LDA cursor_x                    ; Store the new x pos
    CMP #SCREEN_WIDTH               ; First column outside the screen
    BCC endMoveInWorld                   ; Still inside the screen, no wrap needed
    LDA #$00                        ; Past the last column, wrap to the left
    STA cursor_x                    ; Store the new x pos


endMoveInWorld:
    JSR UpdateCursor               ; Update the cursor in the OAM_Copy
    RTS                            ; Return    
.endproc

.proc ResetCursorPos                  ; Resets the cursor position
    LDA #CURSOR_START_POS_Y
    STA cursor_y      ; Reset cursor_y to center ich of screen
    LDA #CURSOR_START_POS_X
    STA cursor_x      ; Reset cursor_x to center ich of screen
    RTS
.endproc

.proc SelectCursorSpriteAndPallet            ; Select the correct cursor sprite and pallet based on current game flags
    ; if not IS_BUILDING_FLAG set sprite to cursor sprite skip al others
    ; if build mode check which item is selected 
    ; if cursor check cursor direction

    LDA flags
    AND #IS_BUILDING_FLAG
    BNE checkBuildModes    ; is building so check which sprite to use 
    
    LDA #CURSOR_TILE
    STA oam_copy, X
    INX
    LDA #CURSOR_PALETTE
    STA oam_copy, X
    JMP end

    checkBuildModes:
        LDA selected_building_mode
   
        CMP #DEPOSIT_STATE
        BEQ SetSpriteAsDeposit

        CMP #CONVEYOR_STATE       
        BEQ SetSpriteAsConveyor

        CMP #FACTORY_STATE
        BEQ SetSpriteAsFactory

        CMP #REFINERY_STATE
        BEQ SetSpriteAsRefinery

        CMP #COLLECTION_STATE
        BEQ SetSpriteAsCollection

        LDA #PLACEHOLDER_TILE
        STA oam_copy, X
        JMP endBuildModes                ; No valid Mode


        SetSpriteAsDeposit:                   ; Set Sprite as Deposit
            LDA #PLACEHOLDER_TILE
            STA oam_copy, X
            JMP endBuildModes        
        SetSpriteAsConveyor:                  ; Set Sprite as conveyors
            LDA #CONVEYER_RIGHT
            CLC
            ADC conveyor_dir
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsFactory:                   ; Set Sprite as factory
            LDA #FACTORY_TILE
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsRefinery:                  ; Set Sprite as refinery
            LDA #REFINERY_TILE
            STA oam_copy, X
            JMP endBuildModes
        SetSpriteAsCollection:                ; Set Sprite as collection
            LDA #PLACEHOLDER_TILE
            STA oam_copy, X
            JMP endBuildModes

    endBuildModes:    
        INX
        LDA #GHOST_PALLETTE
        STA oam_copy, X
        JMP end
    end:
        RTS
.endproc

.proc HandlePaused                 ; Handles/Updates the paused state of the game
    JSR Check_START_Pressed        ; Check for new press of start button
    BCC endPaused                  ; Carry clear so no new press
   
    LDA nmi_flag
    ORA #DISABLE_RENDERING
    STA nmi_flag

    ; Toggle paused flag
    LDA flags        ; Load flags
    EOR #PAUSED_FLAG ; Flip (Paused flag)
    STA flags        ; Save new state

    AND #PAUSED_FLAG    ; test the flag we just stored
    BNE now_paused

    LDA #CLOSE_POPUP
    JSR SetupPopupScreen

    LDA #SFX_BUTTON_UNPRESSED   ; Load the SFX index
    JSR play_sfx              ; Uses A to know witch SFX to play
    JMP endPaused

    now_paused:
        LDA #SHOW_PAUSE_SCREEN
        JSR SetupPopupScreen
        
        LDA #SFX_BUTTON_PRESSED   ; Load the SFX index
        JSR play_sfx              ; Uses A to know witch SFX to play

    endPaused:                               ; End of the HandlePaused logic
        RTS
.endproc

;*********************************************************
; Play a sound effect
; a = sound effect to play
; sfx_channel = sound effects channel to use
;*********************************************************
.proc play_sfx
    STA temp+9                   ; Saves the sound effect number
    TYA                          ; Saves the current register values
    PHA                         
    TXA
    PHA
    LDA temp+9                    ; Gets the sound effect number
    LDX sfx_channel               ; Chooses the channel to play the sound effect on
    JSR famistudio_sfx_play
    PLA                           ; Restores the register values
    TAX
    PLA
    TAY
    RTS
.endproc

;*********************************************************
; Play a music track
; a = number of the music track to play
;*********************************************************
.proc play_music
    STA temp+9                    ; Saves the song number
    TYA                           ; Saves the current register values
    PHA
    TXA
    PHA
    LDA temp+9                    ; Gets the music number
    JSR famistudio_music_play
    PLA                           ; Restores the register values
    TAX
    PLA
    TAY
    RTS
.endproc

.proc UpdateCostDisplay            ; Set cost for the currently selected build item
    LDA selected_building_mode

    CMP #DEPOSIT_STATE
    BNE @conveyor
    LDA #COST_DEPOSIT_BYTE1
    STA cost
    LDA #COST_DEPOSIT_BYTE2
    STA cost + 1
    RTS

    @conveyor:
    CMP #CONVEYOR_STATE
    BNE @areaSelect
    LDA #COST_CONVEYOR_BYTE1
    STA cost
    LDA #COST_CONVEYOR_BYTE2
    STA cost + 1
    RTS

    @areaSelect:
    CMP #AREA_SELECT_STATE
    BNE @factory
    LDA #COST_AREA_SELECT_BYTE1
    STA cost
    LDA #COST_AREA_SELECT_BYTE2
    STA cost + 1
    RTS

    @factory:
    CMP #FACTORY_STATE
    BNE @refinery
    LDA #COST_FACTORY_BYTE1
    STA cost
    LDA #COST_FACTORY_BYTE2
    STA cost + 1
    RTS

    @refinery:
    CMP #REFINERY_STATE
    BNE @collection
    LDA #COST_REFINERY_BYTE1
    STA cost
    LDA #COST_REFINERY_BYTE2
    STA cost + 1
    RTS

    @collection:
    CMP #COLLECTION_STATE
    BNE @worker
    LDA #COST_COLLECTION_BYTE1
    STA cost
    LDA #COST_COLLECTION_BYTE2
    STA cost + 1
    RTS

    @worker:
    CMP #WORKER_STATE
    BNE @destroy
    LDA #COST_WORKER_BYTE1
    STA cost
    LDA #COST_WORKER_BYTE2
    STA cost + 1
    RTS

    @destroy:
    CMP #DESTROY_STATE
    BNE @done                   
    LDA #COST_DESTROY_BYTE1
    STA cost
    LDA #COST_DESTROY_BYTE2
    STA cost + 1
    RTS

    @done:                          ; Items with no cost set cost to 0 (TODO check if other things should have no cost)
    LDA #0
    STA cost
    STA cost + 1
    RTS
.endproc

.proc Rotate                       ; Rotate logic
    LDA selected_building_mode
   
    CMP #DEPOSIT_STATE
    BEQ RotDeposit

    CMP #CONVEYOR_STATE       
    BEQ RotConveyor

    CMP #FACTORY_STATE
    BEQ RotFactory

    CMP #REFINERY_STATE
    BEQ RotRefinery

    CMP #COLLECTION_STATE
    BEQ RotCollection

    JMP EndRotate                ; other modes: nothing to rotate

    RotDeposit:                   ; Rotate logic for Deposit
        JMP EndRotate
    RotConveyor:                  ; Rotate logic for conveyors
        JSR RotateConveyor
        JMP EndRotate
    RotFactory:                   ; Rotate logic for factory
        JSR RotateFactory
        JMP EndRotate
    RotRefinery:                  ; Rotate logic for refinery
        JSR RotateRefinery
        JMP EndRotate
    RotCollection:                ; Rotate logic for collection
        JMP EndRotate

    EndRotate:
        LDA flags
        AND #(ROTATE_FLAG ^ $FF)
        STA flags                ;Disable Rotate Flag
        RTS
.endproc

.proc AreaSelectMode               ; AreaSelectLogic(does nothing rn)
    RTS
.endproc



; .proc HandleButtonInput            ; Handles the general button input (sets states and updates cursor index) 
;     JSR Check_A_Pressed            ; Check for new press of start button
;     BCC checkB                  ; Carry clear so no new press

;     LDA flags
;     AND #BUILD_MENU_FLAG
;     BEQ checkB                ; Not in build menu jet
    
;     LDA selected_building_mode

;     CMP #DEBUG_COIN_STATE
;     BEQ AddDebugAmount        ; Add money instead of going 


;     LDA flags
;     AND #IS_BUILDING_FLAG
;     BEQ SetIsBuilding         ; set is building

;     LDA flags
;     AND #BUILD_FLAG
;     BNE checkB                ; Build already set

    
;     ;; can we afford it?
;     LDA money
;     SEC
;     SBC cost                ; byte 0
;     LDA money + 1
;     SBC cost + 1            ; byte 1
;     LDA money + 2
;     SBC #0                  ; byte 2: cost has no byte here, so subtract 0 plus the borrow
;     BCC checkB            ; carry clear -> money < cost

;     LDA flags
;     ORA #BUILD_FLAG           ; set build
;     STA flags
;     JMP checkB                ; Skip SetIsBuilding   

;     SetIsBuilding:
;         LDA flags
;         ORA #IS_BUILDING_FLAG      ; set is building 
;         STA flags
;         JSR ResetCursorPos         ; Reset the cursor to the grid
;         JMP checkB
    
;     AddDebugAmount:                ; Add the debug amount of coins to money 
;        LDX #$00
;        LDA #DEBUG_COIN_AMOUNT
;        JSR AddMoney                ; Subroutine from money

; checkB:                            ; Checks B button
;     LDA buttons         ; Load button input
;     AND #B_BUTTON      ; Isolate bit 6, B-Button
;     BEQ inputDone     ; If B not pressed, skip B-Button code and check Select-Button

;     ; B-BUTTON CODE HOLD:

;     LDA old_buttons     ; Load old button input
;     AND #B_BUTTON      ; Isolate bit 6, B-Button
;     BNE inputDone     ; If B was pressed, skip new B-Button press code and check Select-Button

;     ; B-BUTTON CODE NEW PRESS:

;     LDA flags
;     AND #IS_BUILDING_FLAG
;     BEQ inputDone         ; Is building not set

;     LDA flags
;     ORA #ROTATE_FLAG
;     STA flags

; inputDone:                         ; END of input checks
;     JSR UpdateCursor               ; Update the cursor in the OAM_Copy
;     RTS ; Return to Main
; .endproc


.proc HandleDepositBuild            ;TODO: add the build logic of deposit here 

    done:
        RTS                         ; Return
.endproc

.proc HandleConveyorBuild           ; MAIN LOOP: builds a conveyor on the cursor tile when the build button was pressed
    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR FindConveyor                ; is there already a conveyor on this tile?
    BCS done                        ; yes: can not build here

    ; TODO: also refuse when a factory or refinery is on this tile

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceConveyor               ; add it to the list, the NMI draws it
    JSR SubCostFromMoney            ; Subtract the cost from money

    done:
        RTS                         ; Return
.endproc

.proc HandleFactoryBuild            ; MAIN LOOP: builds a factory on the cursor tile when the build button was pressed
    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR FindConveyor                ; is there already a factory on this tile?
    
    BCS done                        ; yes: can not build here

    ; TODO: also refuse when a factory or refinery is on this tile

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceFactory                ; add it to the list, the NMI draws it
    JSR SubCostFromMoney            ; Subtract the cost from money
    done:
        RTS                         ; return to Main
.endproc

.proc HandleRefineryBuild           ;TODO: add the Check of Refinery here 
    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    CLC                             ; temp
    ; JSR FindRefinery              ; Is there already a refinery here
    
    BCS done

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceRefinery
    JSR SubCostFromMoney            ; Subtract the cost from money

    done:
        RTS                         ; Return
.endproc

.proc HandleCollectionBuild         ;TODO: add the build logic of Collection here 

    done:
        RTS                         ; Return
.endproc

; .proc HandleBuild
;     LDA flags
;     AND #BUILD_FLAG
;     BEQ SkipBuild               ; BUILD NOT SET

;     LDA selected_building_mode
   
;     CMP #DEPOSIT_STATE
;     BEQ BuildDeposit

;     CMP #CONVEYOR_STATE       
;     BEQ BuildConveyor

;     CMP #FACTORY_STATE
;     BEQ BuildFactory

;     CMP #REFINERY_STATE
;     BEQ BuildRefinery

;     CMP #COLLECTION_STATE
;     BEQ BuildCollection

;     JMP EndBuild                ; other modes: nothing to build

; BuildDeposit:                   ; Build logic for Deposit
;     JMP EndBuild

; BuildConveyor:                  ; Build logic for conveyors
;     JMP SkipBuild

; BuildFactory:                   ; Build logic for factory
;     JMP EndBuild

; BuildRefinery:                  ; Build logic for refinery
;     LDA cursor_y
;     LSR
;     LSR
;     LSR                         ; y / 8
;     CLC
;     ADC #>NAMETABLE_0           ; + $20 (high byte of NAMETABLE_0)
;     TAX                         ; X = high byte

;     LDA cursor_y
;     AND #%00000111              ; y mod 8
;     ASL
;     ASL
;     ASL
;     ASL
;     ASL                         ; * 32
;     ORA cursor_x                ; A = low byte
;     JSR PlaceRefinery

;     JMP EndBuild
; BuildCollection:                ; Build logic for collection

;     JMP EndBuild

; EndBuild:                       ; Clear the build flag
;     LDA flags
;     AND #(BUILD_FLAG ^ $FF)
;     STA flags
;     JSR SubCostFromMoney

; SkipBuild:
;     RTS
; .endproc


.proc HandleCostDisplay            ; Determens wheter the cost should be displayed or not
    LDA flags
    AND #BUILD_MENU_FLAG
    BEQ unDisplayCost              ; Not in build menu mode so hide the cost

    LDA selected_building_mode
    CMP #DEBUG_COIN_STATE
    BEQ unDisplayCost              ; Debug coin is selected so hide the cost 

    JSR ShowCost                   ; Show the cost (cost value gets set outside of NMI)
    RTS
    
    unDisplayCost:                 ; Hide the cost (no longer in Menu or on debug item)
        JSR HideCost
        RTS
.endproc


; INTERRUPTROUTINES
.proc nmi                       ; NMI INTERUPT
    PHA                         ; save A
    TXA                         ; save X
    PHA                         ; ...
    TYA                         ; save Y
    PHA                         ; ...

    LDA nmi_flag
    AND #DISABLE_RENDERING
    BEQ enable_rendering

disable_rendering:
    LDA ppu_mask_copy
    AND #%11100111
    STA ppu_mask_copy
    STA PPU_MASK

    LDA nmi_flag
    AND #(DISABLE_RENDERING ^ $FF)
    STA nmi_flag

    JMP update

enable_rendering:
    LDA ppu_mask_copy
    ORA #%00011000
    STA ppu_mask_copy
    STA PPU_MASK

update:
    JSR TransferOamData         ; Transfer the OAM_Copy to the PPU
    ; JSR HandleBuild             ; Handles the building of selected item
    JSR UpdatePopupScreen
    
    ;; TODO Check with viktor if this is needed and not the all hud update 
    LDA #MONEY_AMOUNT_ITEM
    JSR UpdateItemAmount
    

SkipHudUpdate:

    ; JSR HandleBuild             ; Handles the building of selected item
    JSR HandleCostDisplay       ; Handles the displaying of the cost indicator
    JSR FlushPpuQueue           ; send the PPU writes that the main loop queued (conveyor tiles)
    
    JSR DrawConveyor            ; palette writes, returns PPUCTRL bit 4 in A
    ORA #%10000000              ; PPUCTRL bit 7: keep NMI enabled (OR in your other PPUCTRL bits)
    STA PPU_CTRL                ; must come after the palette writes
    LDA #$00                    ; scroll 0, 0
    STA PPU_SCROLL              ; x scroll
    STA PPU_SCROLL              ; y scroll

end:
    jsr famistudio_update       ; code from the book
    inc nmi_flag                ; sets the first bit

    PLA                         ; restore Y
    TAY                         ; ...
    PLA                         ; restore X
    TAX                         ; ...
    PLA                         ; restore A
    RTI                            ; Return from NMI-interrupt

.endproc

irq:                               ; IRA INTERUPT
    RTI                    ; Return from IRQ-interrupt



.segment "VECTORS" ; INTERRUPTVECTOR
    .word nmi                  ; NMI-vector
    .word reset                ; RESET-vector
    .word irq                  ; IRQ/BRK-vector