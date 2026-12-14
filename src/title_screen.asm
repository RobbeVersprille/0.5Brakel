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

.importzp string_table_ptr, string_ptr
.import string_table_size, string_size, nametable_offset, scroll_y
.import DrawTextTable, DrawText, UpdateScroll, FlushPpuQueue

.importzp refinery_dir, factory_dir, selling_point_dir

.import conveyor_dir, PlaceConveyor
.import PlaceRefinery
.import deposit_dir, PlaceDeposit
.import PlaceSellingPoint
.import PlaceFactory
.import current_nametable

.export SetupTitleScreen, ShowTitleScreen, UpdateTitleScreen, InitTitleScreen, HandleTitleStartPress
.export UpdateTitleScreenTick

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
LOGO_WIDTH = 5
LOGO_HEIGHT = 4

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
CREDITS_POS_Y = TITLE_POS_Y + 6

;; position of credits in attribute map
CREDITS_ATTR_POS_X = (CREDITS_POS_X) / ATTR_DIM
CREDITS_ATTR_POS_Y = (CREDITS_POS_Y) / ATTR_DIM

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

PALETTE_TO_SWAP = 2

START_TEXT_X = CREDITS_POS_X
START_TEXT_Y = CREDITS_POS_Y + 7

START_TEXT_NAMETABLE_OFFSET = (START_TEXT_Y * SCREEN_WIDTH) + START_TEXT_X
START_TEXT_NAMETABLE_POS    = NAMETABLE_0 + START_TEXT_NAMETABLE_OFFSET

;; ========================================================
;;  CODE
;; ========================================================

.segment "ZEROPAGE"
place_subroutine: .res 2

.segment "BSS"
write_address:  .res 2
state:          .res 1
    WAIT_FOR_SCROLL = $00
    DO_SCROLL       = $01
    WAIT_IN_SCROLL  = $02
    SKIP_SCROLL     = $03
    END_SCROLL      = $04
    DONE            = $05
    START_PRESSED   = $05

wait_time:      .res 1
    INITIAL_WAIT = 128
    SCROLL_WAIT = 1

title_screen_tick:  .res 1
    COLOR_SWAP_TICK = %00100000 ; every 64 frames the color gets swapped
    SWAP_FLAG       = %10000000 ; flag what direction to swap

.segment "CODE"

;; initialise title screen variables
;; registers used: A
.proc InitTitleScreen
    LDA #$00
    STA write_address
    STA write_address + 1
    STA state
    STA wait_time
    STA title_screen_tick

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

    LDA #>NAMETABLE_2
    STA current_nametable

    JSR DrawPreviewFactory

    LDA #>NAMETABLE_0
    STA current_nametable

    JSR LoadNametable
    JMP LoadAttributeTable
.endproc

;; updates the state of the title screen
;; registers used: A
.proc UpdateTitleScreen

    LDA state   ; load current state of the title screen in A

    ;; check if no update needs to happen
checkEndScroll:
    CMP #END_SCROLL ; compare to END_SCROLL state which is the first state where no scrolling needs to happen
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

;; updates the title screen tick
.proc UpdateTitleScreenTick
    LDA state       ; load state in A
    CMP #END_SCROLL ; check if the scroll has ended
    BNE doTick      ; if not equal, do a tick

    ;; handle the on scroll end state
    JSR OnScrollEnd

doTick:
    INC title_screen_tick   ; increment screen tick
    LDA title_screen_tick   ; load screen tick in A
    AND #COLOR_SWAP_TICK    ; check if color swap bit was set
    BEQ end                 ; if not, go to the end

    LDA title_screen_tick   ; load title screen tick in A
    EOR #COLOR_SWAP_TICK    ; toggle color swap flag
    STA title_screen_tick   ; store back in screen tick

    LDA #PALETTE_TO_SWAP            ; load index of color palette to swap
    ASL                             ; *2
    ASL                             ; *4 to get first byte of color palette
    TAX                             ; transfer to A to use as index

    LDA #>PALETTE_ADDR  ; load high byte of palette address in A
    STA PPU_ADDR        ; store it in ppu address
    TXA                 ; transfer byte index to a
    STA PPU_ADDR        ; store in ppu address

    LDA title_screen_tick   ; load the title screen tick value in A
    EOR #SWAP_FLAG          ; toggle the swap flag
    STA title_screen_tick   ; store it back in  screen tick
    AND #SWAP_FLAG          ; check if swap flag was set
    BEQ swapOdd             ; if not, swap the odd frame

    ;; swap 2 colors in the palette
swapEven:
    LDY TitleScreenPalettes, X
    STY PPU_DATA
    LDY TitleScreenPalettes + 1, X
    STY PPU_DATA
    LDY TitleScreenPalettes + 2, X
    STY PPU_DATA
    LDY TitleScreenPalettes + 3, X
    STY PPU_DATA

    JMP end

    ;; swap 2 colors in the palette
swapOdd:
    LDY TitleScreenPalettes + 3, X  ; load first color of the color palette in Y
    STY PPU_DATA
    LDY TitleScreenPalettes + 1, X
    STY PPU_DATA
    LDY TitleScreenPalettes + 2, X
    STY PPU_DATA
    LDY TitleScreenPalettes, X
    STY PPU_DATA

end:
    RTS
.endproc

.proc OnScrollEnd
    LDA #DONE   ; load the done state of the title screen in A
    STA state   ; store it in the state
    
    LDA #<start_text    ; load the start text low byte in A
    STA string_ptr      ; store it in string ptr low byte
    LDA #>start_text    ; load the high byte in A
    STA string_ptr + 1  ; store the high byte in in string ptr high byte

    LDA #START_TEXT_SIZE    ; load the start text size in A
    STA string_size         ; store it in the string size

    LDA #>START_TEXT_NAMETABLE_POS  ; load the high byte of the nametable position in A
    STA PPU_ADDR                    ; store it in ppu address
    LDA #<START_TEXT_NAMETABLE_POS  ; load the low byte of the nametable position in A
    STA PPU_ADDR                    ; store it in ppu address

    JMP DrawText                    ; go to draw text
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

    LDY #LOGO_HEIGHT    ; load the logo height in Y
    LDA #LOGO_TILE_0    ; load the first logo tile in A

loopRow:
    LDX #LOGO_WIDTH ; load the logo width in X

loopCol:
    STA PPU_DATA    ; store the current logo tile in vram
    CLC             ; clear carry
    ADC #$01        ; increment A

    DEX             ; decrement amount of cols to write
    BNE loopCol     ; if amount of cols to write is >0, keep looping

    DEY             ; decrement amount of rows to write
    BEQ showCredits ; if amount of rows to write is <= 0, stop looping go to show credits

    PHA ; push current logo tile onto stack

    ;; set ppu write to next row
    CLC                     ; clear carry for arithmetic
    LDA write_address       ; load low byte of start address of prev row to write in A
    ADC #SCREEN_WIDTH       ; increment with screen width to get next row
    STA write_address       ; store low byte of start address of current row to write in variable
    TAX
    LDA write_address + 1   ; load high byte of start address of prev row to write in A
    ADC #$00                ; add potential previous carry
    STA write_address + 1   ; store high byte of start address of current row to write in variable
    
    STA PPU_ADDR    ; store high byte of position in ppu address
    STX PPU_ADDR    ; store low byte of position in ppu address

    PLA ; pop the current logo tile from the stack

    JMP loopRow ; keep looping the row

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

.macro DrawPreviewList list_start, direction, place_subroutine, total_amount
.scope
    LDY #$00    ; load 0 for list byte index

@loop:
    LDA list_start + 2, Y    ; load building direction in A
    STA direction            ; keep it in direction

    TYA ; transfer byte index into A
    PHA ; push A

    LDA list_start, Y       ; load x position of building in A 
    LDX list_start + 1, Y   ; load y position of building in A

    JSR place_subroutine    ; call the place building subroutine
    JSR FlushPpuQueue       ; flush the ppu queue

    PLA ; popp the byte index in A
    TAY ; transfer byte index back into Y

    ;; increment with 3 to get next building
    INY
    INY
    INY

    CPY #total_amount   ; check if byte index is still valid
    BNE @loop
.endscope
.endmacro

.proc DrawPreviewFactory
    DrawPreviewList Conveyors, conveyor_dir, PlaceConveyor, TOTAL_CONVEYORS
    DrawPreviewList Refineries, refinery_dir, PlaceRefinery, TOTAL_REFINERIES
    DrawPreviewList Deposits, deposit_dir, PlaceDeposit, TOTAL_DEPOSITS
    DrawPreviewList SellingPoints, selling_point_dir, PlaceSellingPoint, TOTAL_SELLING_POINTS
    DrawPreviewList Factories, factory_dir, PlaceFactory, TOTAL_FACTORIES

end:
    RTS
.endproc

;; =====================Color Palettes=====================

TITLE_SCREEN_PALETTES_SIZE = TitleScreenPalettesEnd - TitleScreenPalettes
TitleScreenPalettes:
    .byte $1A, $1A, $00, $0F
    .byte $00, $00, $10, $0F
    .byte $1A, $1A, $3C, $0F
    .byte $00, $00, $00, $00
TitleScreenPalettesEnd:

;; ======================= Text ===========================

CREDITS_TEXT_SIZE = credits_text_end - credits_text
credits_text: .byte "by 50%brakel"
credits_text_end:

START_TEXT_SIZE = start_text_end - start_text
start_text: .byte "-press start-"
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
CreditItemTableEnd:

.byte (7 << 5 | 1), <start_text, >start_text, START_TEXT_SIZE

PreviewFactory:
TOTAL_CONVEYORS = ConveyorsEnd - Conveyors
Conveyors:
.byte $06, $05, $00
.byte $07, $05, $00
.byte $08, $05, $00
.byte $0A, $05, $00
.byte $0B, $05, $00
.byte $06, $06, $00
.byte $07, $06, $00
.byte $08, $06, $00
.byte $0A, $06, $00
.byte $0B, $06, $00
.byte $06, $07, $00
.byte $07, $07, $00
.byte $08, $07, $00
.byte $09, $07, $01
.byte $09, $08, $01
.byte $09, $09, $00
.byte $0A, $09, $00
.byte $0B, $09, $00
.byte $0C, $09, $00
.byte $0D, $09, $00
.byte $0E, $09, $01
.byte $16, $02, $01
.byte $16, $03, $02
.byte $15, $03, $02
.byte $14, $03, $02
.byte $16, $08, $02
.byte $15, $08, $02
.byte $13, $08, $02
.byte $12, $08, $02
.byte $11, $08, $02
.byte $10, $08, $01
.byte $10, $09, $01
.byte $0F, $07, $01
.byte $0F, $08, $01
.byte $0F, $09, $01
.byte $0E, $0C, $01
.byte $0E, $0D, $01
.byte $1B, $0B, $02
.byte $18, $0B, $02
.byte $1B, $0C, $02
.byte $1B, $0D, $02
.byte $19, $11, $02
.byte $18, $11, $02
.byte $16, $11, $02
.byte $15, $11, $02
.byte $19, $13, $02
.byte $18, $13, $02
.byte $16, $13, $02
.byte $15, $13, $02
.byte $07, $0F, $00
.byte $06, $0F, $00
.byte $06, $10, $03
.byte $02, $11, $01
.byte $02, $12, $01
.byte $02, $13, $00
.byte $03, $13, $00
.byte $04, $13, $03
.byte $05, $13, $03
.byte $06, $13, $03
.byte $07, $13, $02
.byte $05, $15, $03
.byte $06, $15, $02
.byte $07, $15, $02
.byte $08, $15, $02
ConveyorsEnd:

TOTAL_REFINERIES = RefineriesEnd - Refineries
Refineries:
.byte $09, $05, $00
.byte $09, $06, $00
.byte $14, $08, $02
.byte $17, $11, $02
.byte $17, $13, $02
.byte $05, $14, $03
RefineriesEnd:

TOTAL_DEPOSITS = DepositsEnd - Deposits
Deposits:
.byte $16, $01, $01
.byte $05, $05, $00
.byte $05, $06, $00
.byte $05, $07, $00
.byte $0F, $06, $01
.byte $17, $08, $02
.byte $1C, $0B, $02
.byte $1C, $0C, $02
.byte $1C, $0D, $02
.byte $1A, $11, $02
.byte $1A, $13, $02
.byte $09, $15, $02
.byte $08, $13, $02
.byte $02, $10, $01
DepositsEnd:

TOTAL_SELLING_POINTS = SellingPointsEnd - SellingPoints
SellingPoints:
.byte $13, $03, $02
.byte $0C, $05, $00
.byte $0C, $06, $00
.byte $0E, $0E, $01
.byte $08, $0F, $00
.byte $14, $11, $02
.byte $14, $13, $02
.byte $17, $0B, $02
SellingPointsEnd:

TOTAL_FACTORIES = FactoriesEnd - Factories
Factories:
.byte $0E, $0A, $01
.byte $19, $0B, $02
.byte $04, $11, $03
FactoriesEnd: