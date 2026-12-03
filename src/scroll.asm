;; ========================================================
;;  Handling the scrolling of the screen
;; ========================================================

;; =======================EXPORTS==========================

;; ----------------------VARIABLES-------------------------

;; scroll_y: y position of scroll window in nametable

;; ---------------------SUBROUTINES------------------------

;; InitScroll:
;; initialises the scroll variables
;; registers used: A

;; UpdateScroll:
;; updates the scroll register with the value in the variables
;; @param scroll_y: y position of scroll
;; registers used: A

;; =========================================================

.include "constants.asm"

.export scroll_y
.export InitScroll, UpdateScroll

.segment "BSS"
scroll_y:   .res 1

.segment "CODE"

;; initialises the scroll variables
;; registers used: A
.proc InitScroll
    LDA #$00
    STA scroll_y

    ;; set scroll to this position
    JMP UpdateScroll
.endproc

;; updates the scroll register with the value in the variables
;; @param scroll_y: y position of scroll
;; registers used: A
.proc UpdateScroll
    BIT PPU_CTRL    ; reset latch for scrolling
    LDA #$00        ; load 0 for x value of scroll in A
    STA PPU_SCROLL  ; store x value for scroll
    LDA scroll_y    ; load y value of scroll in A
    STA PPU_SCROLL  ; store y value of scroll

    RTS
.endproc