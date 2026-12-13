;; ========================================================
;;  Displaying a pause screen
;; ========================================================

;; ========================EXPORTS=========================

;; ----------------------SUBROUTINES-----------------------
;; InitPopupScreen
;;  initialises pause screen variables
;;  registers used: A

;; SetupPopupScreen
;;  Sets everything up so UpdatePopupScreen can be called
;;  @param A: popup type
;;  registers used: A, X, Y

;; UpdatePopupScreen
;;  handles the state that was set
;;  This needs to be called inside of each NMI
;;  registers used A, X, Y

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.export InitPopupScreen, UpdatePopupScreen, SetupPopupScreen
.export SelectablePauseItemTable, SelectableGameoverItemTable

.importzp string_table_ptr
.import string_table_size, nametable_offset
.import rect1_pos, rect1_dims
.import DrawTextTable, ClearOAM
.import DrawAllConveyors, DrawAllRefineries, DrawAllFactoriesInRect, DrawAllDeposits, DrawAllSellingPoints, PlaceResourceNodes

POPUP_COLOR_PALETTE = %10101010

POPUP_ATTR_POS_X    = POPUP_POS_X / ATTR_DIM
POPUP_ATTR_POS_Y    = POPUP_POS_Y / ATTR_DIM
POPUP_ATTR_WIDTH    = POPUP_WIDTH / ATTR_DIM
POPUP_ATTR_HEIGHT   = POPUP_HEIGHT / ATTR_DIM

POPUP_ATTRTABLE_OFFSET  = (POPUP_ATTR_POS_Y * SCREEN_ATTR_WIDTH) + POPUP_ATTR_POS_X
POPUP_ATTRTABLE_POS     = ATTRIBUTE_0 + POPUP_ATTRTABLE_OFFSET

.segment "BSS"
popup_state:    .res 1  ; byte containing flags for pause screen
write_address:  .res 2  ; address to write to in ppu

.segment "CODE"

;; initialises pause screen variables
;; registers used: A
.proc InitPopupScreen
    LDA #$00                ; load init value in A

    STA popup_state
    STA write_address
    STA write_address + 1

    RTS
.endproc

;; Sets everything up so UpdatePopupScreen can be called
;; @param A: popup flags
;; registers used: A, X, Y
.proc SetupPopupScreen
    ORA popup_state ; or other flags into new flags
    STA popup_state ; store new flags into popup_state

    ;; check if gameover screen needs to be shown
checkGameoverShow:
    AND #SHOW_GAMEOVER_SCREEN   ; check if SHOW_GAMEOVER_SCREEN flag is set
    BEQ checkPauseShow          ; check next state if the flag is not set

    LDA popup_state             ; load current state in A
    ORA #SHOW_POPUP_BACKGROUND  ; or with show background flag
    STA popup_state             ; store new flags

    JSR SetupGameoverScreen     ; setup text table variables to show
    JMP end                     ; immediatly go to the end of subroutine

    ;; check if pause screen needs to be shown
checkPauseShow:
    LDA popup_state         ; load flags into A
    AND #SHOW_PAUSE_SCREEN  ; check if SHOW_PAUSE_SCREEN flags are set
    BEQ end                 ; go to end if flag is not set
    
    LDA popup_state             ; load current state in A
    ORA #SHOW_POPUP_BACKGROUND  ; or with show background flag
    STA popup_state             ; store new flags

    JSR SetupPauseScreen ; setup text table variables to show

end:
    JSR ClearSprites

    LDA popup_state         ; load popup state flags in A
    ORA #IS_VALID_UPDATE    ; set valid update flag to signal an update next nmi
    STA popup_state         ; store flags again

    RTS
.endproc

;; handles the flags that were set
;; This needs to be called inside of each NMI
;; registers used A, X, Y
.proc UpdatePopupScreen
    LDA popup_state         ; load flags in A
    AND #IS_VALID_UPDATE    ; check if the update is valid
    BEQ end                 ; if update is not valid, go to end (happens if either no flags were set or setup was interrupted)

checkClosePopup:
    LDA popup_state                 ; load popup state flags
    AND #CLOSE_POPUP                ; check if close popup flag is set
    BEQ checkShowPopupBackground    ; if not, check next flag

    JSR ClosePopupScreen    ; close the popup screen
    JMP end                 ; go to the end of subroutine

checkShowPopupBackground:
    LDA popup_state             ; load flags in A
    AND #SHOW_POPUP_BACKGROUND  ; check if show popup background flag is set
    BEQ checkShowItems          ; if not check next flag

    ;; disable show background flag
    LDA popup_state                     ; load flags in A
    AND #(SHOW_POPUP_BACKGROUND ^ $FF)  ; disable show background flag
    STA popup_state                     ; store flags back

    LDA #EMPTY_HUD_TILE ; load backdrop tile
    JSR DrawBackdrop    ; draw backdrop

    LDA #POPUP_COLOR_PALETTE
    JSR FillAttributeTable

checkShowItems:
    LDA popup_state                                 ; load flags in A
    AND #(SHOW_GAMEOVER_SCREEN | SHOW_PAUSE_SCREEN) ; check if any of the item update flags are set
    BEQ end                                         ; if not, go to end

    JSR DrawTextTable   ; draw the text that was set up by SetupPopupScreen

end:
    ;; clear all update flags
    LDA #$00        ; load 0 in A
    STA popup_state ; store in flags to clear

    RTS
.endproc

;; clears all sprites except for the cursor sprites
;; regisers used: A, X, Y
.proc ClearSprites
    LDX #$20            ; load first oam byte after all the cursor sprites in X
    LDY #($ff - $20)
    JMP ClearOAM        ; clear all sprites in oam starting from X
.endproc

;; sets up the pause popup screen
;; and puts the necessary text in it
;; registers used: A
.proc SetupPauseScreen

    ;; setup variables for displaying pause item table
    SetupTextTable PauseItemTable, PAUSE_ITEM_TABLE_SIZE, POPUP_NAMETABLE_OFFSET
    RTS
.endproc

;; sets up the game over popup screen
;; and puts the necessary text in it
;; registers used: A
.proc SetupGameoverScreen

    ;; setup variables for displaying gamover item table
    SetupTextTable GameoverItemTable, GAMEOVER_ITEM_TABLE_SIZE, POPUP_NAMETABLE_OFFSET
    RTS
.endproc

;; clears the vram positions of the popup
;; registers used: A, X, Y
.proc ClosePopupScreen
    LDA #EMPTY_TILE
    JSR DrawBackdrop

    LDA #START_COLOR_PALETTE_CLEAR
    JSR FillAttributeTable

    JMP RefillRect
.endproc

;; draws a backdrop color to ppu vram
;; @param A: tile index of backdrop
;; registers used: X, Y
.proc DrawBackdrop
    PHA ; push tile index to stack

    ;; setup ppu address in variable
    LDA #<POPUP_NAMETABLE_OFFSET
    STA write_address
    LDA #>POPUP_NAMETABLE_OFFSET
    STA write_address + 1

    LDY #POPUP_HEIGHT       ; load amount of rows to write
drawRow:
    ;; setup ppu
    LDA write_address + 1   ; load high byte of address into A
    STA PPU_ADDR            ; store high byte in PPU_ADDR low byte
    LDA write_address       ; load low byte of address into A
    STA PPU_ADDR            ; store low byte in PPU_ADDR high byte

    LDX #POPUP_WIDTH        ; load amount of columns to write

    PLA ; pop tile index from stack
    PHA ; push tile index back onto stack to save

drawColumn:
    STA PPU_DATA    ; store empty tile in ppu data
    DEX             ; decrement amount of cols to write
    BNE drawColumn  ; if amount did not reach 0, keep looping

    ;; load next row into write address
    CLC                     ; clear carry for next arithmetic
    LDA write_address       ; load low byte of address to write
    ADC #SCREEN_WIDTH       ; add the screen with to get next row
    STA write_address       ; store value back into lower byte of variable
    LDA write_address + 1   ; load high byte to write into A
    ADC #$00                ; add the carry from previous addition
    STA write_address + 1   ; store value back into high byte of variable

    DEY         ; decrement amount of rows to write
    BNE drawRow ; if amount of rows did not reach 0, keep looping

    PLA ; pop tile index from stack
    RTS
.endproc

.proc RefillRect

    ;; setup rect1 with popup rectangle
    LDA #POPUP_POS_X
    STA rect1_pos
    LDA #POPUP_POS_Y
    STA rect1_pos + 1
    LDA #POPUP_WIDTH
    STA rect1_dims
    LDA #POPUP_HEIGHT
    STA rect1_dims + 1

    ;; draw all buildings that got overwritten by the popup screen
    JSR DrawAllFactoriesInRect
    JSR DrawAllConveyors
    JSR DrawAllRefineries
    JSR DrawAllDeposits
    JSR DrawAllSellingPoints

    JSR PlaceResourceNodes

end:
    RTS
.endproc

;; fills the attribute table with a specific tile
;; @param A: palette quad
;; registers used: A, X, Y
.proc FillAttributeTable
    ;; load start address of popup attributes in ppu addr
    LDX #>POPUP_ATTRTABLE_POS
    STX PPU_ADDR
    LDX #<POPUP_ATTRTABLE_POS
    STX PPU_ADDR
    STX write_address   ; keep low byte for easily incrementing the rows

    LDY #POPUP_ATTR_HEIGHT  ; load amount of rows to write

loopRow:
    LDX #POPUP_ATTR_WIDTH   ; load amount of cols to write

loopCol:
    STA PPU_DATA    ; store the palette quad in ppu data
    DEX             ; decrement amount of cols to write
    BNE loopCol     ; keep looping if its greater than 0

    DEY     ; decrement amount of rows to write
    BEQ end ; go to the end of the subroutine if all rows were written to

    TAX ; save palette quad in X

    LDA #>POPUP_ATTRTABLE_POS   ; load high byte of attribute position
    STA PPU_ADDR                ; store in ppu addr
    LDA #SCREEN_ATTR_WIDTH      ; load attribute screen width in A
    CLC                         ; clear carry for arithmetic
    ADC write_address           ; add the low byte of the address to write to
    STA write_address           ; store it back into the variable
    STA PPU_ADDR                ; store it in the ppu addr

    TXA         ; transfer palette quad back into A
    JMP loopRow ; loop the row again

end:
    RTS
.endproc

;; strings for popups
PAUSE_TEXT_SIZE = pause_text_end - pause_text
pause_text:     .byte "paused" 
pause_text_end:

GAMEOVER_TEXT_SIZE = gameover_text_end - gameover_text
gameover_text:  .byte "game over"
gameover_text_end:

CONTINUE_TEXT_SIZE = continue_text_end - continue_text
continue_text:  .byte "continue"
continue_text_end:

QUIT_TEXT_SIZE = quit_text_end - quit_text
quit_text:      .byte "quit"
quit_text_end:

;; tables containing items on the pause popup
;; Byte 1: position
;;      bit 0-4: X position in popup
;;      bit 5-7: Y position in popup
;; Byte 2:
;;      low byte of string address
;; Byte 3:
;;      high byte of string address
;; Byte 4:
;;      size of string

;; table for pause items
PAUSE_ITEM_TABLE_SIZE = PauseItemTableEnd - PauseItemTable
PauseItemTable:
    .byte ((1 << 5) | 5), <pause_text, >pause_text, PAUSE_TEXT_SIZE
SelectablePauseItemTable:
    .byte ((4 << 5) | 1), <continue_text, >continue_text, CONTINUE_TEXT_SIZE
    .byte ((6 << 5) | 1), <quit_text, >quit_text, QUIT_TEXT_SIZE
PauseItemTableEnd:

;; table for game over items
GAMEOVER_ITEM_TABLE_SIZE = GameoverItemTableEnd - GameoverItemTable
GameoverItemTable:
    .byte ((1 << 5) | 4), <gameover_text, >gameover_text, GAMEOVER_TEXT_SIZE
SelectableGameoverItemTable:
    .byte ((4 << 5) | 1), <quit_text, >quit_text, QUIT_TEXT_SIZE
GameoverItemTableEnd: