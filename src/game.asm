; Tom's Favourite NES Game
.include "constants.asm"
.include "macros.asm"

.export LoadPalette, HandleGameOver

.import InitConveyor, UpdateConveyor, DrawConveyor 
.import FindConveyor                  ; is there a conveyor on this tile? (A = x, X = y)  CPU only, use it in the input
.import PlaceConveyor                 ; add a conveyor (A = x, X = y), its tile is queued for the NMI   CALL FROM THE MAIN LOOP
.import RotateConveyor                ; turn the direction that PlaceConveyor uses
.import RemoveConveyor                ; remove a conveyor (A = x, X = y), its tile is queued for the NMI   CALL FROM THE MAIN LOOP

.import InitPpuQueue, FlushPpuQueue   ; queue for PPU writes that are made outside the NMI

.import InitFactory, UpdateFactory                   
.import PlaceFactory                   ; write one factory tile (PPU address in A / X)      ONLY USE IN NMI
.import RotateFactory                  ; turn the direction that PlaceFactory uses
.import DestroyFactory                 ; remove one factory tile (PPU address in A / X)     ONLY USE IN NMI
.import FindFactory                    ; is there a factory on this tile? (A = x, X = y)  CPU only, use it in the input
.import RemoveFactory                  ; remove a factory (A = x, X = y), its tile is queued for the NMI   CALL FROM THE MAIN LOOP

.import InitRefinery
.import UpdateDeposit
.import UpdateRefinery
.import PlaceDeposit, RotateDeposit, RemoveDeposit, FindDeposit
.import PlaceRefinery
.import RotateRefinery
.import RemoveRefinery
.importzp refinery_dir
.import FindRefinery, FillOAM, UpdateWorkers

.import InitSellingPoint
.import PlaceSellingPoint
.import RotateSellingPoint
.import FindSellingPoint
.import RemoveSellingPoint
.importzp selling_point_dir

.import PaletteData ; import the pallete data from chr.asm
.import InitOamData, TransferOamData, oam_copy ; importing the OAMDMA logic
.import InitMoney, InitNumbers, AddMoney, SubMoney, SubCostFromMoney
.import cost, money
.import ShowHud, InitHud, SetHudUpdateFlag, UpdateHud
.import InitText
.import UpdatePopupScreen, SetupPopupScreen, UpdateTitleScreen, HandleTitleStartPress, UpdateTitleScreenTick
.import IsOverlappingRectTest
.import UpdateScroll

.import ResetGame, StartGame
.import DisableRendering, EnableRendering, ppu_mask_copy, reset_flags
.import DisableNMI, EnableNMI, ppu_ctrl_copy

.import current_worker_x, current_worker_y, current_worker_deposit, current_worker_resource
.import AddWorkerAtDeposit

;; ------------------
;; | BUTTON IMPORTS |
;; ------------------
.import InitButtonData        ; Expects A to = 0
.import ReadController        ; Registers used: A, X

.import CheckButtonPressed    ; Register used: A and temp byte 1

; Currently unused
; .import CheckButtonHold     ; Register used: A and temp byte 1

.importzp buttons, old_buttons
;; ------------------
;; | CURSOR IMPORTS |
;; ------------------
.import InitCursor
.import UpdateCursor
.import UpdateCursorInHud
.import UpdateCursorInPausedMenu
.import MoveCursorToGameOver

.import TileYToOamY, TileXToPixelX, GetCorner1


.import MoveCursorInWorld
.import MoveCursorInPauzeMenu
.import ResetCursorPos
.import ResetCursorAdons
.import GetCornerPos

.importzp cursor_x
.importzp cursor_y

.importzp selected_building_mode, flags
.import temp

.import r_seed
.import PlaceResourceNodes, FindResourceNode
.import selected_resource_index

.export nmi_flag
 

.setcpu "6502"


.segment "HEADER" ; Header is meestal 16 bytes        
    .byte "NES", $1A           ; Herkenningsbytes voor een NES-ROM
    .byte 2                    ; 2 PRG-ROM banken van 16 KB = 32 KB
    .byte 1                    ; 1 CHR-ROM bank van 8 KB = 8 KB
    .byte $00                  ; Mapper 0, horizontale mirroring
    .byte $00                  ; Overige headerinstellingen 
    .byte $00, $00, $00, $00   ; Ongebruikte headerbytes
    .byte $00, $00, $00, $00   ; Extra ongebruikte headerbytes

.segment "ZEROPAGE"   
    sfx_channel:      .res 1         ; sound effect channel to use  ;; Code from the book

    nmi_flag:    .res 1        ; set by the NMI, cleared by the main loop 
        HANDLE_FRAME        = %00000001 ; flag is set after nmi happened
        DISABLE_RENDERING   = %00000010 ; flag for disabling rendering
        ENABLE_RENDERING    = %00000100 ; flag for enabling rendering
        WAIT_RENDER_FRAME   = %00001000 ; flag that tells the main loop to wait a frame before enabling rendering
        SKIP_NMI            = %00010000 ; skip nmi

    big_update_flags: .res 1
        START_GAME      = %00000001
        RESET_GAME    = %00000010
        UPDATE_POPUP    = %00000100
    game_over_delay: .res 1


.segment "BSS"
    del_x:  .res 1          ; tile the scan continues from next frame
    del_y:  .res 1          ; tile the scan continues from next frame 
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
    STX ppu_ctrl_copy
    STX PPU_MASK    ; Disable rendering
    STX $4010       ; Disable DMC IRQ
    STX $4015       ; Disable APU channels

    LDA #$FF                    ; Y = $FF hides a sprite
    LDX #$00                    ; X = byte index in the OAM shadow page

    ; Initialize variables state
    LDA #$00
    STA sfx_channel
    STA nmi_flag                ; no NMI has happened yet
    STA big_update_flags

    ;; code from the book
    LDA #1
    LDX #.lobyte(music_data_untitled)
    LDY #.hibyte(music_data_untitled)
    JSR famistudio_init
    LDX #.lobyte(sounds)
    LDY #.hibyte(sounds)
    JSR famistudio_sfx_init
    ;;
    
    JSR ResetGame
    

wait_vblank:                       ; Wait for the PPU to start
    BIT PPU_STATUS        ; Reads the PPU-status; bit 7 = VBlank on/off
    BPL wait_vblank ; Loop util bit 7 = nul (negative bit)

vblank2:                           ; second vblank wait so the PPU is fully warmed up
    BIT PPU_STATUS
    BPL vblank2

reset_scroll:

    ;; code from book
    LDA #0           ; Select song 1
    JSR play_music
    ;;
    
enable_rendering:
    LDA #%10000000	; Enable NMI
    STA ppu_ctrl_copy
	STA PPU_CTRL
	LDA #%00011110	; Enable Sprites
    STA ppu_mask_copy
	STA PPU_MASK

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

checkWaitFrame:
    LDA nmi_flag                ; load nmi flags in A
    AND #WAIT_RENDER_FRAME      ; check if we need to wait a frame to enable rendering
    BEQ checkStartFinish        ; if not check if rendering needs to be enabled

    ;; disable wait frame flag
    LDA nmi_flag
    AND #(WAIT_RENDER_FRAME ^ $FF)
    STA nmi_flag

    ;; skip other to first update
    JMP earlyUpdate

checkStartFinish:
    LDA reset_flags
    AND #START_FINISH
    BEQ checkResetFinish

    ;; disable start finish flag
    LDA reset_flags
    AND #(START_FINISH ^ $FF)
    STA reset_flags

    JMP setEnableRenderingFlag

checkResetFinish:
    LDA reset_flags
    AND #RESET_FINISH
    BEQ earlyUpdate
    
    ;; disable reset finish flag
    LDA reset_flags
    AND #(RESET_FINISH ^ $FF)
    STA reset_flags

setEnableRenderingFlag:
    LDA nmi_flag
    ORA #ENABLE_RENDERING
    STA nmi_flag

earlyUpdate:
    
    JSR ReadController             ; Read controller input

    ;; check which update needs to be done
    handleSpecificUpdate:
        LDA flags
        AND #TITLE_SCREEN
        BNE updateTitleScreen
        
        LDA flags
        AND #GAME_OVER_FLAG
        BEQ updateGameplay

        JSR HandleGameOverInput
        JMP end
updateTitleScreen:
    JSR UpdateTitleScreen
    JSR HandleStartGame

    JMP lateUpdate

updateGameplay:
    JSR HandlePaused               ; Handles/Updates the paused state of the game

    LDA flags
    AND #PAUSED_FLAG               ; check bit 0 of the flags is set
    BNE end                        ; Game paused skip all other code

    JSR HandleDelete               ; Deletes shit in an area

    LDA flags                      ; Load the flags
    AND #DELETING_FLAG             ; Check if currently deleting shit
    BNE end                        ; Thing are beeing deleted fack al the other shit

    JSR HanldeWorldMovement        ; Handels the movement in the world
    JSR HandleBuild                ; Handels Build Logic
    JSR HandleHUD                  ; Handels the Update/logic of HUD
    JSR HandleCostDisplay       ; Handles the displaying of the cost indicator

    JSR UpdateWorkers

lateUpdate:
    LDA flags
    AND #GAME_OVER_FLAG
    BNE end

    JSR UpdateConveyor               ; once per frame
    JSR UpdateFactory
    JSR UpdateRefinery
    JSR UpdateDeposit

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
    LDA flags                       ; Load flags
    AND #BUILD_MENU_FLAG            ; Check if in the build menu
    BEQ move                        ; If not in the menu move

    LDA flags                       ; Load flags
    AND #IS_BUILDING_FLAG           ; Check if currently building
    BEQ endWorldMovement            ; if not building skip movement here because we are in the menu

    move:
    JSR MoveCursorInWorld           ; Checks the button inputs to move the cursor on the world grid
    
    endWorldMovement:
        RTS                         ; Return
.endproc

.proc HandleHUD                     ; Handels the button input and sets or calls the according flags/subroutines
    LDA #SELECT_BUTTON              ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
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

    LDA flags                       ; Load flags in A
    AND #IS_BUILDING_FLAG           ; Check if Is_Building
    BNE endHandleHud                ; Is building skip the HUD logic

    LDA #LEFT_BUTTON                ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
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

    LDA #RIGHT_BUTTON               ; Load bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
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

    LDA #A_BUTTON                   ; Load the bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC endHandleHud                ; Carry clear so no new press

    LDA selected_building_mode      ; Load the selected build mode
    CMP #DEBUG_COIN_STATE           ; Check if its current "item" is debug_coin
    BEQ AddDebugAmount              ; Add money instead of going to Is Build Mode
    
    LDA flags                       ; Load the flags
    AND #IS_BUILDING_FLAG           ; Check if IS Building is set
    BNE endHandleHud                ; If it is Skip the setting of this flag

    LDA flags                       ; Load the flags
    ORA #IS_BUILDING_FLAG           ; Set is building flag 
    STA flags                       ; Store the new flag
    JSR ResetCursorPos              ; Reset the cursor to the grid
    
    LDA selected_building_mode      ; Load the selected build mode
    CMP #WORKER_STATE               ; Check if its current "item" is worker
    BNE endHandleHud                ; no skip the reset of selected resource

    LDA #$FF
    STA selected_resource_index     ; reset selected resource

    JMP endHandleHud                ; Skip To end

    AddDebugAmount:                 ; Add the debug amount of coins to money 
       LDX #$00                     ; Set the offset to 0
       LDA #DEBUG_COIN_AMOUNT       ; Load the debug amount
       JSR AddMoney                 ; Subroutine from money

       LDA #HUD_UPDATE_MONEY
       JSR SetHudUpdateFlag

    endHandleHud:
        JSR UpdateCursor            ; Update the OAM_copy with new pos
        RTS                         ; Return
.endproc

.proc HandleBuild                   ; Handel the check and build logic
    LDA flags                       ; Load flags
    AND #IS_BUILDING_FLAG           ; Check if Is building flag is set
    BEQ endhandleBuild              ; Flag is not set so no build logic gets executed

    LDA #A_BUTTON                   ; Load the bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC CheckRotate                 ; No new press skip build logic

    ;; can we afford it?
    LDA money                       ; Load money (byte 0)
    SEC                             ; Set carry
    SBC cost                        ; Subtract cost from money (byte 0)
    LDA money + 1                   ; Load money (byte 1)
    SBC cost + 1                    ; Subtract cost from money (byte 1)
    LDA money + 2                   ; Load money (byte 2)
    SBC #0                          ; byte 2: cost has no byte here, so subtract 0 plus the borrow
    BCC failedBuild                 ; carry clear -> money < cost so we cant afford

    JSR Build                       ; Handel the specific build logic of the selected item 

    CheckRotate:
    LDA #B_BUTTON                   ; Load the bitmask in A
    JSR CheckButtonPressed          ; Check if button was pressed
    BCC endhandleBuild              ; No new press skip Rotate logic

    JSR Rotate                      ; Rotate teh selected item
    JMP endhandleBuild
    
    failedBuild:
        LDA #SFX_FAILED_INPUT       ; Select failed effect
        JMP play_sfx                ; play selected effect

    endhandleBuild:
        RTS                         ; Return
.endproc

.proc Build                         ; Handels the action of building
    
    LDA selected_building_mode      ; Load the selected building
    
    CMP #DEPOSIT_STATE              ; Check if this item is selected 
    BNE CheckConveyor               ; no: check next item
    JMP HandleDepositBuild          ; Handle the build logic for this item

    CheckConveyor: 
    CMP #CONVEYOR_STATE             ; Check if this item is selected 
    BNE CheckFactory                ; no: check next item
    JMP HandleConveyorBuild         ; Handle the build logic for this item

    CheckFactory:   
    CMP #FACTORY_STATE              ; Check if this item is selected 
    BNE CheckRefinery               ; no: check next item
    JMP HandleFactoryBuild          ; Handle the build logic for this item

    CheckRefinery:                    
    CMP #REFINERY_STATE             ; Check if this item is selected 
    BNE CheckCollection               ; no: check next item
    JMP HandleRefineryBuild         ; Handle the build logic for this item

    CheckCollection:     
    CMP #COLLECTION_STATE           ; Check if this item is selected 
    BNE CheckWorker                 ; no: check next item
    JMP HandleCollectionBuild       ; Handle the build logic for this item

    CheckWorker:
    CMP #WORKER_STATE               ; Check if this item is selected 
    BNE endBuild                    ; no: check next item
    JMP HandleWorkerAssignment      ; Handle the build logic for this item

    endBuild:
        RTS                         ; Return
.endproc

.proc HandleDelete
    LDA selected_building_mode      ; Load the selected building
    CMP #DESTROY_STATE              ; Check if this item is selected 
    BNE done                        ; Not In destroy state so skip the build/rotate logic
    
    LDA flags
    AND #IS_BUILDING_FLAG           ; only on the grid, not while browsing the HUD
    BEQ done                        ; Still in Hud so not yet deleting

    LDA flags                       ; Load the flags
    AND #DELETING_FLAG              ; Check the delete flag
    BNE delete                      ; Deleting flag set so start deleting

    JSR HandleAreaSelection         ; Handle the selection of the deletion area
    BCC done                        ; Carry clear so not the second corner set no deletion yet

    JSR InitDeleteArea

    LDA flags                       ; Load the flags
    ORA #DELETING_FLAG              ; Delete flag enablen
    STA flags                       ; Store the flags
delete:
    JMP DeleteStep                  ; Do the actual deletions of things
done:
    RTS                             ; Return
.endproc

.proc DeleteStep
    JSR LoadDeleteBounds            ; bounds again every frame (temp does not survive frames)

nextTile:
    LDA temp+3                      ; Load the Max Y
    CMP del_y                       ; Check if del y > max y
    BCC finished                    ; del_y > max y: whole area done

    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR FindConveyor                ; Check if tile is a conveyor
    BCS hitConveyor                 ; Convayor found go to delete it

    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR FindFactory                 ; Check if tile is factory
    BCS hitFactory                  ; Factory found go delete it

    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR FindRefinery                ; Check if tile is refinery
    BCS hitRefinery                 ; Refinery found go delete it

    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR FindDeposit                 ; Check if tile is a deposit
    BCS hitDeposit                  ; Deposit found: remove it

    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR FindSellingPoint            ; Check if tile is a selling point
    BCS hitSellingPoint             ; Selling point found go delete it

    JSR AdvanceDeleteTile           ; Go to next tile
    JMP nextTile                    ; Jump back to top because nothing got deleted

    finished:
    LDA flags                       ; load the flags
    AND #(DELETING_FLAG ^ $FF)      ; disable deleting flag
    AND #(IS_BUILDING_FLAG ^ $FF)   ; Disable the is building flag
    AND #(BUILD_MENU_FLAG ^ $FF)    ; Disable the build menu    
    STA flags                       ; Store the new flags
    JSR ResetCursorAdons            ; reset the OAM_COPY corner tiles
    JMP InitDeleteArea              ; Use init as a reset

hitConveyor:
    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR RemoveConveyor              ; carry clear = removed
    BCS retry                       ; PPU queue full: same tile again next frame
    JMP removed                     ; go to removed

hitFactory:
    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR RemoveFactory                ; carry clear = removed
    BCS retry                       ; PPU queue full: same tile again next frame
    JMP removed

hitRefinery:
    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR RemoveRefinery              ; carry clear = removed
    BCS retry                       ; PPU queue full: same tile again next frame
    JMP removed

hitDeposit:
    LDA del_x                       ; Load the X pos of delete tile
    LDX del_y                       ; Load the Y pos of the delete tile
    JSR RemoveDeposit               ; carry clear = removed
    BCS retry                       ; PPU queue full: same tile again next frame
    LDA #HUD_UPDATE_WORKERS
    JSR SetHudUpdateFlag            ; Update the workers in the hud
    JMP removed                     ; go to removed
hitSellingPoint:
    LDA del_x                       ; x position of delete tile
    LDX del_y                       ; y position of delete tile
    JSR RemoveSellingPoint          ; carry clear = removed
    BCS retry                       ; PPU queue full: same tile again next frame 
removed:
    JSR AdvanceDeleteTile           ; Somethng got removed advance to the next tile
retry:
    RTS                             ; Return

.endproc

.proc InitDeleteArea                ; Set the tile to delete in the top left corner
    JSR LoadDeleteBounds            ; Get min and max of x and y
    LDA temp+0                      ; load min x
    STA del_x                       ; store the min x
    LDA temp+2                      ; load the min y
    STA del_y                       ; Store the min y
    RTS                             ; Return
.endproc

;; Reads the selection rectangle from the corner sprites.
;; OUT: temp+0 = min x, temp+1 = max x, temp+2 = min y, temp+3 = max y
;; registers used: A, X, Y
.proc LoadDeleteBounds
    LDY #1                          ; sprite 1: (corner1 x, corner1 y)
    JSR GetCornerPos                ; A = tile x, X = tile y
    STA temp+0                      ; Store x
    STA temp+1                      ; Store x
    STX temp+2                      ; Store y
    STX temp+3                      ; Store y

    LDY #2                          ; sprite 2: (corner2 x, corner2y), the other diagonal
    JSR GetCornerPos                ; A = tile x, X = tile y
    CMP temp+0                      ; check if x > old x
    BCS newMaxX                     ; x >= first x: it is the right side
    STA temp+0                      ; otherwise it is the left side
    JMP doY
newMaxX:
    STA temp+1                      ; store the max x

doY:
    CPX temp+2                      ; Compare the y pos
    BCS newMaxY                     ; y >= first y: it is the bottom side
    STX temp+2                      ; otherwise it is the top side
    RTS                             ; Return
newMaxY:                        
    STX temp+3                      ; store the max y
    RTS                             ; return
.endproc

.proc AdvanceDeleteTile             ; uses the bounds that LoadDeleteBounds put in temp
    INC del_x                       ; Increment the tile to delete x pos
    LDA temp+1                      ; max x
    CMP del_x                       ; compare the max with the current x to delete
    BCS done                        ; max x >= del_x: still in this row
    LDA temp+0                      ; min x
    STA del_x                       ; back to the left edge
    INC del_y                       ; next row
done:
    RTS
.endproc

;; Returns Carry flag: 0 => not done, 1 => area has been selected
.proc HandleAreaSelection           ; Handles the selection of the area to be deleted
    LDA #A_BUTTON                   ; Load A bitmask
    JSR CheckButtonPressed          ; Check if a is pressed
    BCC notPressed                  ; Carry clear => not pressed 

    LDA oam_copy + OAM_CORNER1      ; Load the y pos of the first corner
    CMP #$FF                        ; check if it is #FF
    BNE confirm                     ; if it is not the first corner has been set so jump to confirm the area to delete

    LDA cursor_y                    ; Load the cursor y pos
    JSR TileYToOamY                 ; Convert the tile y to an adress
    STA oam_copy + OAM_CORNER1      ; Store the y address in the oam_copy at byte 1 of corner1
    LDA cursor_x                    ; Load the cursor x pos
    JSR TileXToPixelX               ; Convert the tile x pos to an adress 
    STA oam_copy + OAM_CORNER1 + 3  ; Store the x address in the oam_copy at byte 3 of corner1
    JSR UpdateCursor                ; Update the cursor to draw the corners te right way
notPressed:
    CLC                             ; Clear the carry because the second corner has not been set
    RTS                             ; Return

confirm:                            ; corner 2 = the cursor, nothing to store
    SEC                             ; Set de carry because second corner got set
    RTS                             ; Return
.endproc


;; check if the game needs to start
.proc HandleStartGame
    ;; check if the start button is pressed
    LDA #START_BUTTON       ; load start button mask in A
    JSR CheckButtonPressed  ; check if start is pressed
    BCS handlePress         ; if carry is set, handle the press

    RTS

handlePress:
    JSR HandleTitleStartPress   ; notify the title screen that start is pressed
    BCS startGame               ; if the carry is set, disable rendering and start the game
    
    RTS

startGame:
    ; JSR DisableRendering    ; disable rendering
    
    LDA big_update_flags
    ORA #START_GAME
    STA big_update_flags

    ;; disable title screen flag
    LDA flags                   ; load game flags in A
    AND #(TITLE_SCREEN ^ $FF)   ; disable TITLE_SCREEN flag
    STA flags                   ; store new flags in game flags

    RTS
.endproc

.proc HandlePaused                  ; Handles/Updates the paused state of the game
    ;; check if start button is pressed
    LDA #START_BUTTON       ; Load bitmask in A
    JSR CheckButtonPressed  ; Check for new press of start button
    BCC endPausedToggle           ; Carry clear so no new press

    ;; disable rendering for 1 frame
    ;JSR DisableRendering
    LDA big_update_flags
    ORA #UPDATE_POPUP
    STA big_update_flags

    ; Toggle paused flag
    LDA flags                         ; Load flags
    EOR #PAUSED_FLAG                  ; Flip (Paused flag)
    AND #(PAUSE_MENU_SELECTION ^ $FF) ; Set this flag to 0 to start at contiune
    STA flags                         ; Save new state

    AND #PAUSED_FLAG    ; test the flag we just stored
    BNE now_paused

    JMP closePopup       ; Jump to logic to close the popup

    now_paused:
        LDA #SHOW_PAUSE_SCREEN
        JSR SetupPopupScreen
        JSR ResetCursorAdons
        JSR UpdateCursorInPausedMenu ; Set the cursor in the popup   

        
        LDA #SFX_BUTTON_PRESSED      ; Load the SFX index
        JSR play_sfx                 ; Uses A to know witch SFX to play

    endPausedToggle:                 ; End of the HandlePaused toggle logic

    LDA flags                        
    AND #PAUSED_FLAG
    BEQ endPaused

    JSR MoveCursorInPauzeMenu
    LDA #A_BUTTON
    JSR CheckButtonPressed
    BCC endPaused                   

    LDA flags                       ; Load th flags
    AND #PAUSE_MENU_SELECTION       ; Check the PAUSE_MENU_SELECTION
    BNE backToStartLogic            ; Flag was set so QUIT

    LDA flags                       ; Load flags
    EOR #PAUSED_FLAG                ; Flip (Paused flag)
    STA flags                       ; Store the new state

    closePopup:
        LDA #CLOSE_POPUP
        JSR SetupPopupScreen
        
        LDA big_update_flags
        ORA #UPDATE_POPUP
        STA big_update_flags

        LDA #SFX_BUTTON_UNPRESSED   ; Load the SFX index
        JSR play_sfx                ; Uses A to know witch SFX to play

        JMP endPaused               ; Jump to the and of the toggle logic

    backToStartLogic: 
        LDA big_update_flags
        ORA #RESET_GAME
        STA big_update_flags
        PLA                       ; Remove last return adress
        PLA                       ; remove second part of last return address

    endPaused:                    ; and of pause menu
        RTS
.endproc

.proc HandleGameOverInput
    LDA game_over_delay             ; still waiting?
    BEQ @check                      ; no, the delay is over
    DEC game_over_delay             ; one frame less
    RTS                             ; ignore the A button for now

@check:
    LDA #A_BUTTON
    JSR CheckButtonPressed
    BCC done

    LDA big_update_flags
    ORA #RESET_GAME
    STA big_update_flags

    PLA                             ; Remove last return address
    PLA                             ; remove second part of last return address

done:
    RTS
.endproc

.proc HandleGameOver
    LDA flags
    ORA #GAME_OVER_FLAG
    STA flags

    JSR MoveCursorToGameOver

    LDA #GAME_OVER_DELAY            ; 64 frames
    STA game_over_delay             ; start the countdown

    JSR famistudio_music_stop
    LDA #SFX_DEATH
    JSR play_sfx

    LDA #SHOW_GAMEOVER_SCREEN
    JSR SetupPopupScreen

    LDA big_update_flags
    ORA #UPDATE_POPUP
    STA big_update_flags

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
    BNE @factory
    LDA #COST_CONVEYOR_BYTE1
    STA cost
    LDA #COST_CONVEYOR_BYTE2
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
        JSR RotateDeposit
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
        JSR RotateSellingPoint 
        JMP EndRotate

    EndRotate:
        LDA flags
        AND #(ROTATE_FLAG ^ $FF)
        STA flags                ;Disable Rotate Flag
        RTS
.endproc


;; IN: A => x index to check,  X => y index to check
.proc CheckCollision
    STA temp                        ; store x index
    STX temp+1                      ; store y index

    JSR FindConveyor                ; is there already a conveyor on this tile?
    BCS failed                        ; yes: can not build here

    LDA temp                    ; the tile column under the cursor
    LDX temp+1                      ; the tile row under the cursor
    JSR FindFactory                 ; is there already a factory on this tile?
    BCS failed                        ; yes: can not build here

    LDA temp                    ; the tile column under the cursor
    LDX temp+1                      ; the tile row under the cursor
    JSR FindRefinery                ; is there already a refinery on this tile?
    BCS failed                        ; yes: can not build here

    LDA temp                        ; the tile column under the cursor
    LDX temp+1                      ; the tile row under the cursor
    JSR FindDeposit                 ; is there already a deposit on this tile?
    BCS failed                      ; yes: can not build here

    LDA temp                    ; the tile column under the cursor
    LDX temp+1                      ; the tile row under the cursor
    JSR FindResourceNode            ; is there a resource node on this tile?
    BCS failed                        ; yes: can not build here

    LDA temp                    ; the tile column under the cursor
    LDX temp+1                    ; the tile row under the cursor
    JSR FindSellingPoint            ; is there already a selling point on this tile?
    BCS failed                       ; yes: can not build here
    
    RTS                             ; Return
    failed:
        LDA #SFX_FAILED_INPUT       ; Load the SFX index
        JSR play_sfx                ; Uses A to know witch SFX to play
        SEC
        RTS                         ; Retun
.endproc

.proc HandleDepositBuild            ; place a deposit on the selected tile
    LDA cursor_x                    ; load the tile column under the cursor
    LDX cursor_y                    ; load the tile row under the cursor
    JSR CheckCollision              ; Check for colisions
    BCS done                        ; check failed

    LDA cursor_x                    ; load deposit x coordinate
    LDX cursor_y                    ; load deposit y coordinate
    JSR PlaceDeposit                ; place the deposit and queue its tile graphic
    BCS failed                        ; no free deposit slot or PPU queue full
    JSR SubCostFromMoney            ; only charge after placement succeeded

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx

done:
    RTS                             ; return to caller
failed:
        LDA #SFX_FAILED_INPUT
        JMP play_sfx
.endproc

.proc HandleConveyorBuild           ; MAIN LOOP: builds a conveyor on the cursor tile when the build button was pressed
    LDA cursor_x
    LDX cursor_y
    JSR CheckCollision              ; Check for colisions
    BCS done                        ; check failed

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceConveyor               ; add it to the list, the NMI draws it
    BCS failed                        ; Max conveyors reached
    JSR SubCostFromMoney            ; Subtract the cost from money

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx

done:
    RTS                            ; return to Main
failed:
    LDA #SFX_FAILED_INPUT
    JMP play_sfx
.endproc

.proc HandleFactoryBuild            ; MAIN LOOP: builds a factory on the cursor tile when the build button was pressed
    LDA cursor_x
    LDX cursor_y
    JSR CheckCollision
    BCS done

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceFactory                ; add it to the list, the NMI draws it
    BCS failed
    JSR SubCostFromMoney            ; Subtract the cost from money

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx

    done:
        RTS                         ; return to Main

    failed:
        LDA #SFX_FAILED_INPUT       ; Load the SFX index
        JSR play_sfx                ; Uses A to know witch SFX to play
        RTS                         ; Retun
.endproc

.proc HandleRefineryBuild           ;TODO: Make place function that works outside NMI
    LDA cursor_x
    LDX cursor_y
    JSR CheckCollision              ; Check for colisions
    BCS done                        ; check failed

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceRefinery               ; TODO: FIX THIS FUNCTION
    BCS failed
    JSR SubCostFromMoney            ; Subtract the cost from money

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx

    done:
        RTS                         ; Return
    failed:
        LDA #SFX_FAILED_INPUT
        JMP play_sfx
.endproc

.proc HandleCollectionBuild         ;TODO: add the build logic of Collection here 
    LDA cursor_x
    LDX cursor_y
    JSR CheckCollision              ; Check for colisions
    BCS done                        ; check failed

    LDA cursor_x                    ; the tile column under the cursor
    LDX cursor_y                    ; the tile row under the cursor
    JSR PlaceSellingPoint           ; TODO: FIX THIS FUNCTION
    BCS failed
    JSR SubCostFromMoney

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx
    
    done:
        RTS                         ; Return
    failed:
        LDA #SFX_FAILED_INPUT
        JMP play_sfx
.endproc



.proc HandleWorkerAssignment
    LDA #A_BUTTON
    JSR CheckButtonPressed
    BCC end

    LDA selected_resource_index
    CMP #$FF                    ; Check for invalid index
    BNE assignDepo              ; Not invalid index assign a depo

    LDA cursor_x
    LDX cursor_y
    JSR FindResourceNode
    BCC failed                   ; no resource at this location

    STX selected_resource_index 
    LDA #SFX_BUTTON_PRESSED
    JMP play_sfx                 ; Returns to main for us
    
    assignDepo:

    LDA cursor_x
    LDX cursor_y
    JSR FindDeposit
    BCC failed                   ; no deposit on this location 

    STX current_worker_deposit
    LDA selected_resource_index
    STA current_worker_resource

    LDA cursor_x
    JSR TileXToPixelX
    STA current_worker_x
    
    LDA cursor_y
    JSR TileXToPixelX
    STA current_worker_y
    JSR AddWorkerAtDeposit
    BCS failed                      ; Max workers reached
    JSR SubCostFromMoney            ; Subtract the cost from money

    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag


    LDA #SFX_BUTTON_PRESSED
    JSR play_sfx
    end:
        RTS                         ; Return
    failed:
        LDA #SFX_FAILED_INPUT
        JMP play_sfx
.endproc

.proc HandleCostDisplay             ; Determens wheter the cost should be displayed or not    
    LDA flags
    AND #BUILD_MENU_FLAG
    BEQ unDisplayCost              ; Not in build menu mode so hide the cost

    LDA selected_building_mode
    CMP #DEBUG_COIN_STATE
    BEQ unDisplayCost              ; Debug coin is selected so hide the cost 

    LDA #HUD_UPDATE_COST
    JSR SetHudUpdateFlag

    RTS
    
    unDisplayCost:                 ; Hide the cost (no longer in Menu or on debug item)
        LDA #HUD_HIDE_COST
        JSR SetHudUpdateFlag
        RTS
.endproc



; INTERRUPTROUTINES
.proc nmi                       ; NMI INTERUPT
    PHA                         ; save A
    TXA                         ; save X
    PHA                         ; ...
    TYA                         ; save Y
    PHA                         ; ...

    ;; check if this nmi should be skipped
    LDA nmi_flag
    AND #SKIP_NMI
    BEQ checkEnableRendering    ; if not, check if rendering should be enabled

    DisableFlags SKIP_NMI, nmi_flag
    JMP skipNMI ; skip this nmi

checkEnableRendering:
    ;; check if rendering needs to be enabled
    LDA nmi_flag
    AND #ENABLE_RENDERING       ; check if ENABLE_RENDERING flag is set
    BEQ bigUpdate   ; if not, go to first update

    ;; disable enable frame flag
    DisableFlags ENABLE_RENDERING, nmi_flag

    ;; enable rendering
    JSR EnableRendering

    JMP lateUpdate

    ;; check if a big update needs to be done
bigUpdate:
    LDA big_update_flags    ; load big update flags in A
    BEQ earlyUpdate         ; if flags are all 0, no big update necessary

    ;; disable nmi and rendering for big update
    JSR DisableNMI
    JSR DisableRendering

    @checkStartGame:
        ;; check if game should start
        LDA big_update_flags
        AND #START_GAME
        BEQ @checkResetGame

        DisableFlags START_GAME, big_update_flags
        JSR StartGame

    @checkResetGame:
        ;; check if game should reset
        LDA big_update_flags
        AND #RESET_GAME
        BEQ @checkUpdatePopup

        DisableFlags RESET_GAME, big_update_flags
        JSR ResetGame
        
    @checkUpdatePopup:
        ;; check if popup should update
        LDA big_update_flags
        AND #UPDATE_POPUP
        BEQ endBigUpdate

        DisableFlags UPDATE_POPUP, big_update_flags
        JSR UpdatePopupScreen

endBigUpdate:
    ;; next nmi should be skipped to make sure its a proper nmi
    SetFlags (ENABLE_RENDERING | SKIP_NMI), nmi_flag

    JSR EnableNMI
    JMP skipNMI

earlyUpdate:
    JSR TransferOamData

handleUpdate:
    LDA flags
    AND #TITLE_SCREEN
    BEQ updateGameplay

    ;; updates that only need to happen during the title screen
updateTitleScreen:
    INC r_seed
    JSR UpdateTitleScreen
    JSR UpdateTitleScreenTick

    JMP lateUpdate

    ;; updates that only need to happen during gameplay
updateGameplay:
    JSR UpdatePopupScreen
    JSR UpdateHud

SkipHudUpdate:
    JSR FlushPpuQueue           ; send the PPU writes that the main loop queued (conveyor tiles)

    ;; all updates that needs to be done at the end
lateUpdate:

    ;; also needs to update when title screen is showing because color swapping is bound to this =(
    JSR DrawConveyor            ; palette writes, returns PPUCTRL bit 4 in A
    ORA #%10000000              ; PPUCTRL bit 7: keep NMI enabled (OR in your other PPUCTRL bits)
    STA ppu_ctrl_copy
    STA PPU_CTRL                ; must come after the palette writes

    JSR UpdateScroll
    JSR famistudio_update       ; code from the book

end:
    INC nmi_flag                ; sets the first bit

skipNMI:
    PLA                         ; restore Y
    TAY                         ; ...
    PLA                         ; restore X
    TAX                         ; ...
    PLA                         ; restore A
    RTI                         ; Return from NMI-interrupt

.endproc

irq:                               ; IRQ INTERUPT
    RTI                    ; Return from IRQ-interrupt



.segment "VECTORS" ; INTERRUPTVECTOR
    .word nmi                  ; NMI-vector
    .word reset                ; RESET-vector
    .word irq                  ; IRQ/BRK-vector