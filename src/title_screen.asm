;; ========================================================
;;  Showing the title screen
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

;; ----------------------SUBROUTINES-----------------------

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.importzp string_table_ptr
.import string_table_size, nametable_offset
.import DrawTextTable

.export ShowTitleScreen

TITLE_SCREEN_WIDTH = SCREEN_WIDTH
TITLE_SCREEN_HEIGHT = 16

TITLE_POS_X = 0
TITLE_POS_Y = 6

TITLE_NAMETABLE_OFFSET = NAMETABLE_0 + (TITLE_POS_Y * SCREEN_WIDTH) + TITLE_POS_X

LOGO_WIDTH = 9
LOGO_HEIGHT = 3

;; relative to the title screen position and dimensions
LOGO_POS_X = (TITLE_SCREEN_WIDTH - LOGO_WIDTH) / 2
LOGO_POS_Y = 0

LOGO_NAMETABLE_OFFSET = TITLE_NAMETABLE_OFFSET + (LOGO_POS_Y * SCREEN_WIDTH) + LOGO_POS_X

;; relative to the title screen position and dimensions
CREDITS_POS_X = 0
CREDITS_POS_Y = 6
CREDITS_NAMETABLE_OFFSET = TITLE_NAMETABLE_OFFSET + (CREDITS_POS_Y * SCREEN_WIDTH) + CREDITS_POS_X

.segment "ZEROPAGE"

.segment "BSS"
write_address: .res 2

.segment "CODE"

.proc InitTitleScreen

.endproc

.proc SetupTitleScreen
.endproc

.proc ShowTitleScreen
    ;; load nametable position in variable
    LDA #>LOGO_NAMETABLE_OFFSET
    STA write_address + 1
    STA PPU_ADDR
    LDA #<LOGO_NAMETABLE_OFFSET
    STA write_address
    STA PPU_ADDR

drawLogo:
    LDX #(LOGO_WIDTH - 3)   ; load logo width in X (-2 because first row has 2 empty tiles)

drawFirstRow:

    ;; first tile is empty
    LDA #EMPTY_TILE ; load emtpy tile in A
    STA PPU_DATA    ; store first empty tile

    LDA #LOGO_TILE_0    ; load the first logo tile in A

    ;; load first row of logo tiles
@loop:
    STA PPU_DATA    ; store current logo tile in vram
    CLC             ; clear carry for incrementing logo tile
    ADC #$01        ; increment logo tile in A
    DEX             ; decrement amount of tiles to write in current row
    BNE @loop       ; keep writing to row if amount did not reach 0

    ;; last tile is empty
    TAX             ; save current logo tile to draw in X
    LDA #EMPTY_TILE ; load empty tile in A
    STA PPU_DATA    ; store empty tile in vram
    TXA             ; load saved current logo tile back into A

drawOtherRows:
    LDY #LOGO_HEIGHT    ; load amount of rows in logo in Y

loopRow:
    TAX ; save current logo tile to draw in X

    ;; set ppu write to next row
    CLC                     ; clear carry for arithmetic
    LDA write_address       ; load low byte of start address of prev row to write in A
    ADC #SCREEN_WIDTH       ; increment with screen width to get next row
    STA write_address       ; store low byte of start address of current row to write in variable
    LDA write_address + 1   ; load high byte of start address of prev row to write in A
    ADC #$00                ; add potential previous carry
    STA write_address + 1   ; store high byte of start address of current row to write in variable

    ;; set ppu address
    STA PPU_ADDR        ; store high byte of current row to write in vram
    LDA write_address   ; load low byte of current row to write in A
    STA PPU_ADDR        ; store low byte in vram

    TXA             ; load current logo tile back into A
    LDX #LOGO_WIDTH ; load width of the logo in X to use as counter

    ;; write a tile
@loopCol:
    STA PPU_DATA    ; store current logo tile in vram
    CLC             ; clear carry for arithmetic
    ADC #$01        ; increment current logo tile

    DEX         ; decrement amount of tiles to draw
    BNE @loopCol ; if amount of cols to draw is bigger than 0, keep drawing

    DEY         ; decrement amount of rows to draw
    BNE loopRow ; if amount of rows to draw is bigger than 0, keep drawing lines

showCredits:

    ;; setup the params for drawing the strings in the credits table
    SetupTextTable CreditItemTable, CREDIT_ITEM_TABLE_SIZE, CREDITS_NAMETABLE_OFFSET
    JSR DrawTextTable

end:
    RTS

.endproc

;; ======================= Text ===========================

CREDITS_TEXT_SIZE = credits_text_end - credits_text
credits_text: .byte "by 50%brakel"
credits_text_end:

THIBE_CREDIT_SIZE = thibe_credit_end - thibe_credit
thibe_credit: .byte "thibe  provost"
thibe_credit_end:

ROBBE_CREDIT_SIZE = robbe_credit_end - robbe_credit
robbe_credit: .byte "robbe  versprille"
robbe_credit_end:

MILAN_CREDIT_SIZE = milan_credit_end - milan_credit
milan_credit: .byte "milan  vermeersch"
milan_credit_end:

VIKTOR_CREDIT_SIZE = viktor_credit_end - viktor_credit
viktor_credit: .byte "viktor kindt"
viktor_credit_end:

;; ===================== Text table =======================

CREDIT_ITEM_TABLE_SIZE = CreditItemTableEnd - CreditItemTable
CreditItemTable:
    .byte (0 << 5 | 9), <credits_text, >credits_text, CREDITS_TEXT_SIZE
    .byte (2 << 5 | 10), <thibe_credit, >thibe_credit, THIBE_CREDIT_SIZE
    .byte (3 << 5 | 10), <robbe_credit, >robbe_credit, ROBBE_CREDIT_SIZE
    .byte (4 << 5 | 10), <milan_credit, >milan_credit, MILAN_CREDIT_SIZE
    .byte (5 << 5 | 10), <viktor_credit, >viktor_credit, VIKTOR_CREDIT_SIZE
CreditItemTableEnd:
