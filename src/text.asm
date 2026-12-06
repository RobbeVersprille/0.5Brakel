;; ========================================================
;;  Contains code for drawing string to the screen
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------
;; string_ptr: location of first string character
;; string_size: amount of characters in string

;; ----------------------SUBROUTINES-----------------------

;; InitText
;;  initialises variables of string
;;  registers used: A, X

;; DrawText
;;  Draw Text copied to string_copy with size string_size to the nametable
;;  This subroutine expects PPU_ADDR to be set already
;;  @param string_ptr: location of first string character
;;  @param string_size: amount of characters in string
;;  registers used: A, X

;; =========================================================

.include "constants.asm"

.exportzp string_ptr, string_table_ptr
.export string_size, string_table_size, nametable_offset
.export InitText, DrawText, DrawTextTable

.segment "ZEROPAGE"
    string_table_ptr:   .res 2  ; address of item table to use in ShowPopupScreen
    string_ptr:         .res 2  ; reserves 2 bytes to store a pointer to the start of the string

.segment "BSS"
    nametable_offset:   .res 2
    string_table_size:  .res 1  ; amount of strings in the table
    string_size:        .res 1  ; amount of chars in string

.segment "CODE"

;; initialises variables of string
;; registers used: A, X
.proc InitText

    ;; reset all variable bytes to 0
    LDA #$00
    STA string_ptr
    STA string_ptr + 1
    STA string_size

    RTS
.endproc

;; Draw Text copied to string_copy with size string_size to the nametable
;; This subroutine expects PPU_ADDR to be set already
;; @param string_ptr: location of first string character
;; @param string_size: amount of characters in string
;; registers used: A, Y
.proc DrawText
    LDY #0  ; load index of first character in y

@loop:
    LDA (string_ptr), Y   ; get character at index y in pointer (*(ptr + Y))
    STA PPU_DATA        ; write character to screen

    INY             ; increment character index
    CPY string_size   ; compare to total characters
    BNE @loop       ; keep looping while character index is less that total characters

    RTS
.endproc

.proc DrawTextTable

    ;; draw the items on the screen
    LDY #$00    ; load byte index in item table (one item has 4 bytes)

loopTable:

    ;; set ppu addres to item position
    CLC
    LDA (string_table_ptr), Y       ; load position in A
    ADC nametable_offset            ; add low byte of offset to position
    TAX                             ; save new position in X for later
    LDA nametable_offset + 1        ; load high byte of offset into A
    ADC #$00                        ; add carry from previous addition into high byte

    STA PPU_ADDR    ; store high byte into ppu address
    TXA             ; transfer low byte saved in X into A
    STA PPU_ADDR    ; store low byte into ppu address

checkTitleText:
    CPY #0          ; compare current index to title index of popup
    BEQ showText    ; if they are equal, just draw the text

    ;; draw a bullet indicator first
handleBulletItem:
    LDA #OPTION_INDICATOR_TILE  ; load indicator tile in A
    STA PPU_DATA                ; store indicator tile in ppu data

showText:
    ;; store text into string_ptr
    INY                         ; increment byte index (2nd byte)
    LDA (string_table_ptr), Y   ; load low byte of text into A
    STA string_ptr              ; store low byte into string_ptr
    INY                         ; increment byte index (3rd byte)
    LDA (string_table_ptr), Y   ; load high byte of pause text into A
    STA string_ptr + 1          ; store high byte into string_ptr

    ;; store string size into variable string_size
    INY                         ; increment byte index (4th byte)
    LDA (string_table_ptr), Y   ; load size of text in a
    STA string_size             ; store size in string_size

    TYA             ; save byte index in A (gets modified in DrawText)
    TAX             ; save byte index in X (A also gets modified in DrawText)

    JSR DrawText    ; draw the text to the screen

    TXA             ; load byte index into A
    TAY             ; load byte index back into Y

loopEnd:
    INY                     ; increment table index (all bytes in 1 table entry have been processed)
    CPY string_table_size   ; compare current index to total entries
    BNE loopTable           ; keep looping while current index is less than total entries

    RTS

.endproc