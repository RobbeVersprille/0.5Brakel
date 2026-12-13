;; ========================================================
;;  Handeling resetting the full game and initialising
;;  values between gamestates e.g. title screen => gameplay
;; ========================================================

;; =====================EXPORTS============================

;; --------------------SUBROUTINES-------------------------

;; ResetGame:
;;  resets everything to the state as if the game just turned on
;;  registers used: A, X, Y

;; StartGame:
;;  resets everything so the gameplay can start
;;  registesr used: A, X, Y

;; ========================================================

.include "constants.asm"

.export ResetGame, StartGame, reset_flags

.import InitOamData, InitPpuQueue, InitScroll, InitButtonData
.import InitConveyor, InitFactory, InitRefinery, InitDeposit, InitSellingPoint
.import InitText, InitNumbers, InitPopupScreen, InitHud, InitTitleScreen, InitCursor
.import InitMoney, InitWorkers

.import current_nametable

.import InitPseudoRandom

.import famistudio_music_play

.import ShowHud, ShowTitleScreen, SetupTitleScreen, LoadPalette
.import ppu_mask_copy, ppu_ctrl_copy

.importzp selected_building_mode, flags

.import InitResourceNodes


.segment "BSS"
temp:   .res 1
reset_flags: .res 1

.segment "CODE"

;; resets everything to the state as if the game just turned on
;; registers used: A, X, Y
.proc ResetGame
    LDA reset_flags
    ORA #RESET_WAIT
    STA reset_flags

    LDA #EMPTY_TILE
    JSR ClearNametables

    LDA #RESET_COLOR_PALETTE_CLEAR
    LDY #%01010101
    JSR ClearAttributeTables

initialiseReset:
    LDA #>NAMETABLE_0
    STA current_nametable

    LDA #$00        
    JSR InitButtonData          ; Expects A = 0
    STA selected_building_mode
    STA flags
    LDA #TITLE_SCREEN
    STA flags

    ;; special inits for game
    JSR InitOamData
    JSR InitPpuQueue            ; empty queue for the PPU writes of the main loop

    ;; initialising specific buildables for title screen preview
    JSR InitConveyor            ; conveyor animation and items start from step 0
    JSR InitFactory
    JSR InitRefinery
    JSR InitDeposit
    JSR InitSellingPoint

    ;; initialise specific title screen data
    JSR InitText
    JSR InitScroll

    JSR InitTitleScreen
    JSR SetupTitleScreen
    JSR ShowTitleScreen

    LDA reset_flags
    ORA #RESET_FINISH
    AND #(RESET_WAIT ^ $FF)
    STA reset_flags
    
    LDA #0  ;; TODO: Load the title screen song here
    JSR famistudio_music_play

    RTS

.endproc



;; resets everything so the gameplay can start
;; registesr used: A, X, Y
.proc StartGame

    LDA reset_flags
    ORA #START_WAIT
    STA reset_flags

    LDA #EMPTY_TILE
    JSR ClearNametables

    LDA #START_COLOR_PALETTE_CLEAR
    LDY #START_COLOR_PALETTE_CLEAR
    JSR ClearAttributeTables

initialiseGame:
    LDA #>NAMETABLE_0
    STA current_nametable

    JSR InitOamData
    JSR InitPpuQueue            ; empty queue for the PPU writes of the main loop
    JSR LoadPalette

    JSR InitPseudoRandom        ; Set the random seed based on the frames spend on the start menu

    ;; initialise the rest of the game
    JSR InitCursor
    JSR InitHud
    JSR InitPopupScreen
    JSR InitMoney
    JSR InitNumbers
    JSR InitWorkers

    ;; reinitialise for resetting
    JSR InitConveyor            ; conveyor animation and items start from step 0
    JSR InitFactory
    JSR InitRefinery
    JSR InitDeposit
    JSR InitSellingPoint

    ; reset scroll
    JSR InitScroll
    JSR ShowHud
    JSR InitResourceNodes       ; Init the resource nodes

    LDA reset_flags
    ORA #START_FINISH
    AND #(START_WAIT ^ $FF)
    STA reset_flags
    
    LDA #0
    JSR famistudio_music_play

    RTS
.endproc

;; clears nametable 0 and 2
;; @param A: tile to clear with
;; registers used: X, Y
.proc ClearNametables
    LDX #>NAMETABLE_0   ; load high byte of nametable in X as argument
    LDY #<NAMETABLE_0   ; load low byte of nametable in Y as argument
    JSR ClearNametable  ; clear namtable 0 with value provided in A

    LDX #>NAMETABLE_2   ; load high byte of nametable in X as argument
    LDY #<NAMETABLE_2   ; load low byte of nametable in Y as argument
    JMP ClearNametable
.endproc

;; clears a nametable specified in X, Y
;; @param A: tile to clear with
;; @param X: high byte of nametable address
;; @param Y: low byte of nametable address
;; registers used: X, Y
.proc ClearNametable
    STX PPU_ADDR    ; store high byte of nametable address in ppuaddr
    STY PPU_ADDR    ; store low byte of nametable address in ppuaddr

    LDX #SCREEN_WIDTH   ; load amount of cols to clear
    LDY #SCREEN_HEIGHT  ; load amount of rows to clear
    JMP ClearVRAM       ; clear entire nametable with tile in A
.endproc

;; clears attribute tables 0 and 2 with specified palette
;; @param A: palette to clear attribute 0 with
;; @param Y: palette to clear attribute 2 with
;; registers used: X, Y
.proc ClearAttributeTables
    PHA
    
    TYA
    LDX #>ATTRIBUTE_2           ; load high byte of attribute table 1 as param
    JSR ClearAttributeTable     ; clear attribute table 1

    PLA

    LDX #>ATTRIBUTE_0           ; load high byte of attribute table 0 as param
    JMP ClearAttributeTable     ; clear attribute table 0
.endproc

;; clears a specified attribute table with specified value
;; @param A: palette to clear with
;; @param X: high byte of attribute table address
;; registers used: X, Y
.proc ClearAttributeTable
    STX PPU_ADDR    ; store high byte of attribute table in ppuaddr
    LDY #$C0
    STY PPU_ADDR

    LDX #SCREEN_ATTR_WIDTH  ; load amount of cols to clear
    LDY #SCREEN_ATTR_HEIGHT ; load amount of rows to clear
    JMP ClearVRAM           ; clear entire attribute table with tile in A
.endproc

;; loads a specified value in all CONSECUTIVE registers
;; this subroutine expects the PPU_ADDR to already be set correctly
;; @param A: tile to clear registers with
;; @param X: amount of cols to clear    => this gets converted to 1D index
;; @param Y: amount of rows to clear    => this gets converted to 1D index
;; registers used: X, Y
.proc ClearVRAM
    STX temp    ; save amount of cols to clear in temp var

loopRows:
    LDX temp    ; load amount of columns to clear in X

loopCols:
    STA PPU_DATA    ; store tile to clear with in ppudata
    DEX             ; decrement amount of cols to clear
    BNE loopCols    ; if amount of cols to clear is not 0, keep looping

    DEY             ; decrement amount of rows to clear
    BNE loopRows    ; if amount of rows to clear is not 0, keep looping

    RTS
.endproc