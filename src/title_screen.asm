;; ========================================================
;;  Showing the title screen
;; ========================================================

;; ========================EXPORTS=========================

;; ----------------------SUBROUTINES-----------------------

;; InitTitleScreen:
;;  initialise title screen variables
;;  registers used: A

;; SetupTitleScreen:
;;  setup title screen for use
;;  registers used: A, X

;; ShowTitleScreen:
;;  draw title screen to the screen => HAS TO BE DONE IN VBLANK
;;  registers used: A, X, Y

;; UpdateTitleScreen:
;;  updates the state of the title screen
;;  registers used: A

;; HandleTitleStartPress
;;  handles a start press on the title screen
;;  return C: carry is set when
;;  registers used: A

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.importzp string_table_ptr
.import string_table_size, nametable_offset, scroll_y
.import DrawTextTable

.export SetupTitleScreen, ShowTitleScreen, UpdateTitleScreen, InitTitleScreen, HandleTitleStartPress

;; ========================================================
;;  CONSTANTS
;; ========================================================
TITLE_SCREEN_WIDTH = SCREEN_WIDTH
TITLE_SCREEN_HEIGHT = 16

;; position in tilemap
TITLE_POS_X = 0
TITLE_POS_Y = 3

;; position in attribute map
TITLE_ATTR_POS_X = TITLE_POS_X / ATTR_DIM
TITLE_ATTR_POS_Y = TITLE_POS_Y / ATTR_DIM

;; absolute index in nametable
TITLE_NAMETABLE_OFFSET  = (TITLE_POS_Y * SCREEN_WIDTH) + TITLE_POS_X
TITLE_NAMETABLE_POS     = NAMETABLE_0 + TITLE_NAMETABLE_OFFSET

;; absolute index in attribute map
TITLE_ATTRIBUTE_OFFSET  = (TITLE_ATTR_POS_Y * SCREEN_ATTR_WIDTH) + TITLE_ATTR_POS_X
TITLE_ATTRIBUTE_POS     = ATTRIBUTE_0 + TITLE_ATTRIBUTE_OFFSET

;; ------------------- LOGO CONSTANST ---------------------
LOGO_WIDTH = 9
LOGO_HEIGHT = 3

;; logo position in tilemap
LOGO_POS_X = TITLE_POS_X + (TITLE_SCREEN_WIDTH - LOGO_WIDTH) / 2
LOGO_POS_Y = TITLE_POS_Y

;; logo position in attribute map
LOGO_ATTR_POS_X = (TITLE_POS_X + LOGO_POS_X) / ATTR_DIM
LOGO_ATTR_POS_Y = (TITLE_POS_Y + LOGO_POS_Y) / ATTR_DIM

;; absolute index in nametable
LOGO_NAMETABLE_OFFSET = (LOGO_POS_Y * SCREEN_WIDTH) + LOGO_POS_X
LOGO_NAMETABLE_POS = NAMETABLE_0 + LOGO_NAMETABLE_OFFSET

;; absolute index in attribute table
LOGO_ATTRIBUTE_OFFSET = (LOGO_ATTR_POS_Y * SCREEN_ATTR_WIDTH) + LOGO_ATTR_POS_X
LOGO_ATTRIBUTE_POS = ATTRIBUTE_0 + LOGO_ATTRIBUTE_OFFSET

;; ------------------- CREDITS CONSTANTS ------------------

;; only used for setting the color palettes
CREDITS_WIDTH   = 20
CREDITS_HEIGHT  = 8

;; position of credits in tilemap
CREDITS_POS_X = TITLE_POS_X + 9
CREDITS_POS_Y = TITLE_POS_Y + 5

;; position of credits in attribute map
CREDITS_ATTR_POS_X = (TITLE_POS_X + CREDITS_POS_X) / ATTR_DIM
CREDITS_ATTR_POS_Y = (TITLE_POS_Y + CREDITS_POS_Y) / ATTR_DIM

;; absolute position in nametable
CREDITS_NAMETABLE_OFFSET    = (CREDITS_POS_Y * SCREEN_WIDTH) + CREDITS_POS_X
CREDITS_NAMETABLE_POS       = NAMETABLE_0 + CREDITS_NAMETABLE_OFFSET

;; data for loading and looping the attribute table
CREDITS_PALLETTE    = %00000000
CREDITS_ATTR_WIDTH  = CREDITS_WIDTH / ATTR_DIM
CREDITS_ATTR_HEIGHT = CREDITS_HEIGHT / ATTR_DIM

;; absolute position in attribute table
CREDITS_ATTRIBUTE_OFFSET = (CREDITS_ATTR_POS_Y * SCREEN_ATTR_WIDTH) + CREDITS_ATTR_POS_X
CREDITS_ATTRIBUTE_POS    = ATTRIBUTE_0 + CREDITS_ATTRIBUTE_OFFSET

;; ========================================================
;;  CODE
;; ========================================================

.segment "ZEROPAGE"

.segment "BSS"
write_address:  .res 2
state:          .res 1
    WAIT_FOR_SCROLL = $00
    DO_SCROLL       = $01
    WAIT_IN_SCROLL  = $02
    SKIP_SCROLL     = $03
    END_SCROLL      = $04

wait_time:      .res 1
    INITIAL_WAIT = 128
    SCROLL_WAIT = 1

.segment "CODE"

;; initialise title screen variables
;; registers used: A
.proc InitTitleScreen
    LDA #$00
    STA write_address
    STA write_address + 1
    STA state
    STA wait_time

    RTS

.endproc

;; setup title screen for use
;; registers used: A, X
.proc SetupTitleScreen

    ;; set state to 0
    LDA #$00
    STA state

    ;; load initial wait value in A
    LDA #INITIAL_WAIT
    STA wait_time

setupScroll:
    LDA #239        ; load last vertical pixel in 1 nametable in A
    STA scroll_y    ; store in y scroll position

setupPalettes:
    LDX #$00    ; load index of color in color palettes to write
    
    BIT PPU_STATUS  ; reset ppu address latch
    LDA #$3F        ; load high byte of first palette address
    STA PPU_ADDR    ; store high byte in ppu address
    LDA #$00        ; load low byte of first palette address
    STA PPU_ADDR    ; store low byte in ppu address

    ;; load data block of color palettes for the title screen in ppu memory
@loop:
    LDA TitleScreenPalettes, X  ; load value of color at index X in A
    STA PPU_DATA                ; store color value in ppu data (color palette)

    INX                             ; increment index
    CPX #TITLE_SCREEN_PALETTES_SIZE ; compare to size of data to load
    BNE @loop                       ; if index is smaller than total size, keep looping

    RTS
.endproc

;; draw title screen to the screen => HAS TO BE DONE IN VBLANK
;; registers used: A, X, Y
.proc ShowTitleScreen
    JSR LoadNametable
    JMP LoadAttributeTable
.endproc

;; updates the state of the title screen
;; registers used: A
.proc UpdateTitleScreen

    LDA state   ; load current state of the title screen in A

    ;; check if no update needs to happen
checkEndScroll:
    CMP #END_SCROLL ; compare to END_SCROLL state
    BEQ end         ; if state is the same, jump to the end

    ;; check we need to wait to start scrolling
checkWaitForScroll:
    CMP #WAIT_FOR_SCROLL    ; compare to WAIT_FOR_SCROLL state
    BNE checkDoScroll       ; if state is not the same, check next state

    DEC wait_time   ; decrement wait time
    BNE end         ; if wait time was not 0, go to the end

    INC state   ; set next state
    
    RTS

    ;; check if we need to scroll
checkDoScroll:
    CMP #DO_SCROLL          ; compare to DO_SCROLL state
    BNE checkWaitInScroll   ; if state is not DO_SCROLL check next state
    
    INC state   ; set state to WAIT_IN_SCROLL
    
    ;; update scrolling
    DEC scroll_y            ; decrement y scroll
    BNE handleWaitInScroll  ; if y scroll did not reach 0, setup a wait for the next scroll decrement
    
    ;; increment state 2 times to get end of scroll state
    INC state   ; SKIP_SCROLL state
    INC state   ; increment state again to get end scroll

    RTS

handleWaitInScroll:
    LDA #SCROLL_WAIT    ; load amount of frames to wait between scrolls
    STA wait_time       ; store it in wait_time variable

    RTS

checkWaitInScroll:
    CMP #WAIT_IN_SCROLL ; compare to WAIT_IN_SCROLL state
    BNE checkSkipScroll ; if state is not the same check next state

    DEC wait_time   ; decrement amount of frames to wait
    BNE end         ; if amount of frames to wait did not reach 0, go to the end

    ;; now the wait_time ended so go back to DO_SCROLL state
    DEC state   ; decrement state to get DO_SCROLL state
    RTS

    ;; check if we need to skip the scrolling (when start is pressed before finishing the scroll)
checkSkipScroll:
    CMP #SKIP_SCROLL    ; compare to SKIP_SCROLL state
    BNE end             ; if state is not equal, go to the end

    ;; skip to final y scroll position
    LDA #$00        ; load 0 in a to set as y scroll position
    STA scroll_y    ; store 0 in y scroll position

    INC state   ; set next state

end:
    RTS
.endproc

;; handles a start press in the title screen
;; return C: carry is set when
;; registers used: A
.proc HandleTitleStartPress
    LDA state       ; load current state in A
    CMP #END_SCROLL ; check if current state is the end state
    BCS end         ; if the carry is set then the state is end so just return

    LDA #SKIP_SCROLL    ; load skip scroll state in A
    STA state           ; store the new state in state

end:
    RTS
.endproc

;; load the title screen tiles in the nametable
;; registers used: A, X, Y
.proc LoadNametable
    ;; load nametable position in variable
    LDA #>LOGO_NAMETABLE_POS
    STA write_address + 1
    STA PPU_ADDR
    LDA #<LOGO_NAMETABLE_POS
    STA write_address
    STA PPU_ADDR

drawLogo:
    LDX #(LOGO_WIDTH - 3)   ; load logo width in X (-3 because first row has 2 empty tiles)

;; the first row contains an empty tile at the beginning and end
drawFirstRow:

    ;; first tile is empty in first row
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

    ;; last tile is empty in first row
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
    SetupTextTable CreditItemTable, CREDIT_ITEM_TABLE_SIZE, CREDITS_NAMETABLE_POS
    JMP DrawTextTable
.endproc

;; set color palletes of the title screen in attribute table
;; registers used: A, X, Y
.proc LoadAttributeTable
    ;; load first address of attribute table to write to
    LDA #>CREDITS_ATTRIBUTE_POS  ; load high byte of first attribute address in A
    STA write_address + 1           ; store high byte for later in variable
    STA PPU_ADDR                    ; set high byte of ppu write address
    LDA #<CREDITS_ATTRIBUTE_POS  ; load low byte of first attribute address in A
    STA write_address               ; store low byte for later in variable
    STA PPU_ADDR                    ; set low byte of ppu write address

    LDY #<CREDITS_NAMETABLE_OFFSET
    LDY #CREDITS_ATTR_HEIGHT   ; amount of rows to fill in Y

loopRow:
    LDA #CREDITS_PALLETTE           ; load color paletter for credits in A
    LDX #CREDITS_ATTR_WIDTH    ; load amount of columns to fill in X

loopCol:
    STA PPU_DATA    ; store color palette in vram
    DEX             ; decrement amount of columns to fill
    BNE loopCol     ; if amount of columns to fill did not reach 0, keep looping

    DEY     ; decrement amount of rows to fill
    BEQ end ; if amount of rows to fill reached 0, go to the end

    ;; set write_address variable to next row in attribute table
    CLC                     ; clear carry for arithmetic
    LDA write_address       ; low byte of address to add
    ADC #SCREEN_ATTR_WIDTH  ; add low byte with total screen size in attributes to get next row
    STA write_address       ; store low byte back in variable
    TAX                     ; save low byte in X to set ppu addr later
    LDA write_address + 1   ; load high byte of address in A
    ADC #$00                ; add potential previous carry
    STA write_address + 1   ; store value back in variable
    
    ;; set ppu address
    STA PPU_ADDR    ; store high byte in ppu address
    TXA             ; transfer low byte to A
    STA PPU_ADDR    ; store low byte in ppu address

    JMP loopRow     ; keep looping

end:
    RTS

.endproc


;; =====================Color Palettes=====================

TITLE_SCREEN_PALETTES_SIZE = TitleScreenPalettesEnd - TitleScreenPalettes
TitleScreenPalettes:
    .byte $1A, $1A, $00, $00
    .byte $00, $00, $00, $00
    .byte $00, $00, $00, $00
    .byte $00, $00, $00, $00
TitleScreenPalettesEnd:

;; ======================= Text ===========================

CREDITS_TEXT_SIZE = credits_text_end - credits_text
credits_text: .byte "by 50%brakel"
credits_text_end:

START_TEXT_SIZE = start_text_end - start_text
start_text: .byte "press start-"
start_text_end:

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
    .byte (0 << 5 | 0), <credits_text, >credits_text, CREDITS_TEXT_SIZE
    .byte (2 << 5 | 1), <thibe_credit, >thibe_credit, THIBE_CREDIT_SIZE
    .byte (3 << 5 | 1), <robbe_credit, >robbe_credit, ROBBE_CREDIT_SIZE
    .byte (4 << 5 | 1), <milan_credit, >milan_credit, MILAN_CREDIT_SIZE
    .byte (5 << 5 | 1), <viktor_credit, >viktor_credit, VIKTOR_CREDIT_SIZE
    .byte (7 << 5 | 0), <start_text, >start_text, START_TEXT_SIZE
CreditItemTableEnd:
