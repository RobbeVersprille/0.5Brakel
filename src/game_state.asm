;; ========================================================
;;  Handeling resetting the full game and initialising
;;  values between gamestates e.g. title screen => gameplay
;; ========================================================

;; =====================EXPORTS============================

;; ---------------------VARIABLES--------------------------

;; --------------------SUBROUTINES-------------------------

;; ========================================================

.include "constants.asm"

.export ResetGame, StartGame

.segment "BSS"
temp:   .res 1

.segment "CODE"

;; resets everything to the state as if the game just turned on
.proc ResetGame
    LDA #EMPTY_TILE
    JSR ClearNametables

    LDA #RESET_COLOR_PALETTE_CLEAR
    JSR ClearAttributeTables
.endproc

;; resets everything so the gameplay can start
.proc StartGame
    LDA #EMPTY_TILE
    JSR ClearNametables

    LDA #START_COLOR_PALETTE_CLEAR
    JSR ClearAttributeTables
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
;; @param A: palette to clear with
;; registers used: X, Y
.proc ClearAttributeTables
    LDX #>ATTRIBUTE_0           ; load high byte of attribute table 0 as param
    LDY #<ATTRIBUTE_0           ; load low byte of attribute table 0 as param
    JSR ClearAttributeTable     ; clear attribute table 0

    LDX #>ATTRIBUTE_2           ; load high byte of attribute table 1 as param
    LDY #<ATTRIBUTE_2           ; load low byte of attribute table 1 as param
    JMP ClearAttributeTable     ; clear attribute table 1
.endproc

;; clears a specified attribute table with specified value
;; @param A: palette to clear with
;; @param X: high byte of attribute table address
;; @param Y: low byte of attribute table address
;; registers used: X, Y
.proc ClearAttributeTable
    STX PPU_ADDR    ; store high byte of attribute table in ppuaddr
    STY PPU_ADDR    ; store low byte of attribute table in ppuaddr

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