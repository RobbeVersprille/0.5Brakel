;; ========================================================
;;  Displaying a pause screen
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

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

.importzp string_ptr
.import string_size
.import rect1_pos, rect1_dims
.import DrawText, DrawAllConveyorsInRect

POPUP_YPOS_OFFSET = 3

POPUP_WIDTH  = 16
POPUP_HEIGHT = 8

POPUP_POS_X = (SCREEN_WIDTH - POPUP_WIDTH) / 2
POPUP_POS_Y = ((SCREEN_HEIGHT - POPUP_HEIGHT) / 2) - POPUP_YPOS_OFFSET

POPUP_NAMETABLE_OFFSET = NAMETABLE_0 + (POPUP_POS_Y * SCREEN_WIDTH) + POPUP_POS_X

.segment "ZEROPAGE"
table_address:  .res 2  ; address of item table to use in ShowPopupScreen

.segment "BSS"
popup_state:    .res 1  ; byte containing flags for pause screen
write_address:  .res 2  ; address to write to in ppu
table_size:     .res 1  ; size of the table to use in ShowPopupScreen

.segment "CODE"

;; initialises pause screen variables
;; registers used: A
.proc InitPopupScreen
    LDA #$00                ; load init value in A

    STA popup_state
    STA write_address
    STA write_address + 1
    STA table_address
    STA table_address + 1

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

    LDA popup_state
    ORA #SHOW_POPUP_BACKGROUND
    STA popup_state

    JSR SetupGameoverScreen  ; setup text table variables to show
    JMP end

    ;; check if pause screen needs to be shown
checkPauseShow:
    LDA popup_state         ; load flags into A
    AND #SHOW_PAUSE_SCREEN  ; check if SHOW_PAUSE_SCREEN flags are set
    BEQ end                 ; go to end if flag is not set
    
    LDA popup_state
    ORA #SHOW_POPUP_BACKGROUND
    STA popup_state

    JSR SetupPauseScreen ; setup text table variables to show

end:
    LDA popup_state
    ORA #IS_VALID_UPDATE
    STA popup_state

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
    LDA popup_state
    AND #CLOSE_POPUP
    BEQ checkShowPopupBackground

    JSR ClosePopupScreen
    JMP end

checkShowPopupBackground:
    LDA popup_state
    AND #SHOW_POPUP_BACKGROUND
    BEQ checkShowItems

    LDA popup_state
    AND #(SHOW_POPUP_BACKGROUND ^ $FF)
    STA popup_state

    LDA #EMPTY_HUD_TILE
    JMP DrawBackdrop

checkShowItems:
    LDA popup_state
    AND #(SHOW_GAMEOVER_SCREEN | SHOW_PAUSE_SCREEN)
    BEQ end

    JSR ShowPopupItems

end:
    LDA #$00
    STA popup_state

    RTS
.endproc

;; sets up the pause popup screen
;; and puts the necessary text in it
;; registers used: A, X, Y
.proc SetupPauseScreen

    ;; set item table to use in ShowPopupScreen
    LDA #<PauseItemTable
    STA table_address
    LDA #>PauseItemTable
    STA table_address + 1

    ;; set size of item table to use in ShowPopupScreen
    LDA #PAUSE_ITEM_TABLE_SIZE
    STA table_size

    RTS
.endproc

;; sets up the game over popup screen
;; and puts the necessary text in it
;; registers used: A, X, Y
.proc SetupGameoverScreen

    ;; set item table to use in ShowPopupScreen
    LDA #<GameoverItemTable
    STA table_address
    LDA #>GameoverItemTable
    STA table_address + 1

    ;; set size of item table to use in ShowPopupScreen
    LDA #GAMEOVER_ITEM_TABLE_SIZE
    STA table_size

    RTS
.endproc

;; shows a popup screen
;; @param table_address: address of table where it should get its items from
;; @param table_size: size of the table
;; registers_used: A, X, Y
.proc ShowPopupItems
    ;; draw the items on the popup
    LDY #$00    ; load byte index in item table (one item has 4 bytes)

loopTable:

    ;; set ppu addres to item position
    CLC
    LDA (table_address), Y          ; load position in A
    ADC #<POPUP_NAMETABLE_OFFSET    ; add low byte of offset to position
    TAX                             ; save new position in X for later
    LDA #>POPUP_NAMETABLE_OFFSET    ; load high byte of offset into A
    ADC #$00                        ; add carry from previous addition into high byte

    STA PPU_ADDR    ; store high byte into ppu address
    TXA             ; transfer low byte saved in X into A
    STA PPU_ADDR    ; store low byte into ppu address

checkPauseText:
    CPY #0          ; compare current index to title index of popup
    BEQ showText    ; if they are equal, just draw the text

    ;; draw a option indicator first
handleSelectableItem:
    LDA #OPTION_INDICATOR_TILE  ; load indicator tile in A
    STA PPU_DATA                ; store indicator tile in ppu data

showText:
    ;; store pause text into string_ptr
    INY                     ; increment byte index (2nd byte)
    LDA (table_address), Y  ; load low byte of text into A
    STA string_ptr          ; store low byte into string_ptr
    INY                     ; increment byte index (3rd byte)
    LDA (table_address), Y  ; load high byte of pause text into A
    STA string_ptr + 1      ; store high byte into string_ptr

    ;; store string size into variable string_size
    INY                     ; increment byte index (4th byte)
    LDA (table_address), Y  ; load size of text in a
    STA string_size         ; store size in string_size

    TYA             ; save byte index in A (gets modified in DrawText)
    TAX             ; save byte index in X (A also gets modified in DrawText)

    JSR DrawText    ; draw the pause text to the screen

    TXA             ; load byte index into A
    TAY             ; load byte index back into Y

loopEnd:
    INY             ; increment table index (all bytes in 1 table entry have been processed)
    CPY table_size  ; compare current index to total entries
    BNE loopTable   ; keep looping while current index is less than total entries

end:
    RTS
.endproc

;; clears the vram positions of the popup
;; registers used: A, X, Y
.proc ClosePopupScreen
    LDA #EMPTY_TILE
    JSR DrawBackdrop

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

    JSR DrawAllConveyorsInRect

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