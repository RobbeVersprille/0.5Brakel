;; ========================================================
;;  Contains general utility functions
;; ========================================================

.include "constants.asm"

.export IsOverlappingRect
.export math_register
.export rect1_pos, rect1_dims, rect2_pos, rect2_dims

;; checks if pos1 is greater than pos2
;; clears the carry flag if it is greater
;; @param pos1: position of rect 1 (NOT THE FULL POSITION BUT A SINGLE X/Y VALUE)
;; @param pos2: position of rect 2 (NOT THE FULL POSITION BUT A SINGLE X/Y VALUE)
;; @param dim2: dimensions of rect 2 (NOT THE FULL POSITION BUT A SINGLE X/Y VALUE)
;; registers used: A
.macro IsPosRectGreater pos1, pos2, dim2
.scope
    LDA pos1   ; load position byte in A

    SEC             ; set carry for subtraction
    SBC dim2        ; subtract the dimension of the first rectangle
    BMI @endFalse   ; if subtraction underflowed, return 

    CMP pos2        ; compare to the position of the first rect
    BCC @endFalse   ; if the carry is set, pos2 is strictly smaller
    BEQ @endFalse   ; if they are equal its also not greater

    @endTrue:
        CLC             ; clear carry because its greater
        JMP @endGreater ; jump to end of macro

    @endFalse:
        SEC             ; set carry because its not greater

    @endGreater:        ; label to determine the end of the subroutine
.endscope
.endmacro

;; fills rectangle with specified arguments
;; @param posX: x position of rect
;; @param posY: y position of rect
;; @param dimX: x dimension of rect
;; @param dimY: y dimension of rect
;; @param rectAddress: start address of rect. should be 4 consecutive bytes
;; registers used: A
.macro FillRect posX, posY, dimX, dimY, rectAddress
    LDA #posX
    STA rectAddress
    LDA #posY
    STA rectAddress + 1
    LDA #dimX
    STA rectAddress + 2
    LDA #dimY
    STA rectAddress + 3
.endmacro

.segment "BSS"

math_register:   .res 1  ; register used when you want to add a value from X, or Y with A

rect1_pos:     .res 2  ; position of rectangle 1
rect1_dims:    .res 2  ; dimensions of rectangle 1
rect2_pos:     .res 2  ; position of rectangle 2
rect2_dims:    .res 2  ; dimensions of rectangle 2

.segment "CODE"

;; checks if 2 rectangles are overlapping
;; @param rect1_pos: position of first rectangle
;; @param rect1_dims: dimensions of first rectangle
;; @param rect2_pos: position of second rectangle
;; @param rect2_dims: dimensions of second rectangle
;; @return C: carry is set when there is overlap
;; registers used: A
.proc IsOverlappingRect

checkUpperBoundX:
    IsPosRectGreater rect1_pos, rect2_pos, rect2_dims   ; clears carry if pos1 > pos2 + dims2
    BCC end                                             ; if carry is set, it is greater so no overlap is possible

checkLowerBoundX:
    IsPosRectGreater rect2_pos, rect1_pos, rect1_dims   ; clears carry if pos2 > pos1 + dims1
    BCC end                                             ; if carry is set, it is greater so no overlap is possible
checkUpperBoundY:
    IsPosRectGreater rect1_pos + 1, rect2_pos + 1, rect2_dims + 1 ; clears carry if pos1 > pos2 + dims2
    BCC end                                                             ; if carry is set, it is greater so no overlap is possible

checkLowerBoundY:
    IsPosRectGreater rect2_pos + 1, rect1_pos + 1, rect1_dims + 1 ; clears carry if pos2 > pos1 + dims1
end:
    RTS
.endproc