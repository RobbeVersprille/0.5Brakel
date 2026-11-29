;; ========================================================
;;  Showing the title screen
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

;; ----------------------SUBROUTINES-----------------------

;; =========================================================

.include "constants.asm"

.importzp string_ptr
.import string_size
.import DrawText

.export ShowTitleScreen

TITLE_SCREEN_WIDTH = SCREEN_WIDTH
TITLE_SCREEN_HEIGHT = 16

TITLE_POS_X = 0
TITLE_POS_Y = 6

TITLE_NAMETABLE_OFFSET = NAMETABLE_0 + (TITLE_POS_Y * SCREEN_WIDTH) + TITLE_POS_X

LOGO_WIDTH = 9
LOGO_HEIGHT = 3

LOGO_POS_X = (TITLE_SCREEN_WIDTH - LOGO_WIDTH) / 2
LOGO_POS_Y = 0

LOGO_NAMETABLE_OFFSET = TITLE_NAMETABLE_OFFSET + (LOGO_POS_Y * SCREEN_WIDTH) + LOGO_POS_X

CREDITS_POS_X = 0
CREDITS_POS_Y = 6
CREDITS_NAMETABLE_OFFSET = TITLE_NAMETABLE_OFFSET + (CREDITS_POS_Y * SCREEN_WIDTH) + CREDITS_POS_X

.segment "ZEROPAGE"

.segment "BSS"
write_address: .res 2

.segment "CODE"

.proc InitTitleScreen

.endproc

.proc ShowTitleScreen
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
    LDA #EMPTY_TILE
    STA PPU_DATA

    LDA #LOGO_TILE_0

    ;; load first row of logo tiles
@loop:
    STA PPU_DATA
    CLC
    ADC #$01
    DEX
    BNE @loop

    ;; last tile is empty
    TAX
    LDA #EMPTY_TILE
    STA PPU_DATA
    TXA

drawOtherRows:
    LDY #LOGO_HEIGHT

loopRow:
    TAX

    ;; set ppu write to next row
    CLC
    LDA write_address
    ADC #SCREEN_WIDTH
    STA write_address
    LDA write_address + 1
    ADC #$00
    STA write_address + 1

    ;; set ppu address
    STA PPU_ADDR
    LDA write_address
    STA PPU_ADDR

    TXA
    LDX #LOGO_WIDTH

    ;; write a tile
loopCol:
    STA PPU_DATA
    CLC
    ADC #$01

    ;; decrement amount of tiles to draw in row
    DEX
    BNE loopCol

    ;; decrement amount of rows to draw
    DEY
    BNE loopRow

    ;; RTS

showCredits:

    ;; draw the items on the popup
    LDY #$00    ; load byte index in item table (one item has 4 bytes)

loopTable:

    ;; set ppu addres to item position
    CLC
    LDA CreditItemTable, Y          ; load position in A
    ADC #<CREDITS_NAMETABLE_OFFSET  ; add low byte of offset to position
    TAX                             ; save new position in X for later
    LDA #>CREDITS_NAMETABLE_OFFSET  ; load high byte of offset into A
    ADC #$00                        ; add carry from previous addition into high byte

    STA PPU_ADDR    ; store high byte into ppu address
    TXA             ; transfer low byte saved in X into A
    STA PPU_ADDR    ; store low byte into ppu address

showText:
    ;; store pause text into string_ptr
    INY                     ; increment byte index (2nd byte)
    LDA CreditItemTable, Y  ; load low byte of text into A
    STA string_ptr          ; store low byte into string_ptr
    INY                     ; increment byte index (3rd byte)
    LDA CreditItemTable, Y  ; load high byte of pause text into A
    STA string_ptr + 1      ; store high byte into string_ptr

    ;; store string size into variable string_size
    INY                     ; increment byte index (4th byte)
    LDA CreditItemTable, Y  ; load size of text in a
    STA string_size         ; store size in string_size

    TYA             ; save byte index in A (gets modified in DrawText)
    TAX             ; save byte index in X (A also gets modified in DrawText)

    JSR DrawText    ; draw the pause text to the screen

    TXA             ; load byte index into A
    TAY             ; load byte index back into Y

loopEnd:
    INY                         ; increment table index (all bytes in 1 table entry have been processed)
    CPY #CREDIT_ITEM_TABLE_SIZE ; compare current index to total entries
    BNE loopTable               ; keep looping while current index is less than total entries

end:
    RTS

.endproc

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

CREDIT_ITEM_TABLE_SIZE = CreditItemTableEnd - CreditItemTable
CreditItemTable:
    .byte (0 << 5 | 9), <credits_text, >credits_text, CREDITS_TEXT_SIZE
    .byte (2 << 5 | 9), <thibe_credit, >thibe_credit, THIBE_CREDIT_SIZE
    .byte (3 << 5 | 9), <robbe_credit, >robbe_credit, ROBBE_CREDIT_SIZE
    .byte (4 << 5 | 9), <milan_credit, >milan_credit, MILAN_CREDIT_SIZE
    .byte (5 << 5 | 9), <viktor_credit, >viktor_credit, VIKTOR_CREDIT_SIZE
CreditItemTableEnd:
