;; --------------------------------------------------
;
;   EXPORTS
;
;   IMPORTS
;
;   INCLUDES
;
;; --------------------------------------------------

.export InitButtonData, ReadController

.export CheckButtonPressed, CheckButtonHold

.exportzp buttons, old_buttons

.importzp temp ; var from ram.asm

.include "constants.asm"

.segment "ZEROPAGE"
    buttons:          .res 1         ; New button input from current frame (A, B, Select, Start, Up, Down, Left, Right)
    old_buttons:      .res 1         ; Old button input from previous frame (A, B, Select, Start, Up, Down, Left, Right)

.segment "CODE"
;; Sets the button data to 0 (no button pressed)
;; IN: A = 0 
.proc InitButtonData
    STA buttons            ; reset to 0
    STA old_buttons        ; reset to 0
    RTS                    ; Return
.endproc 

;; Read the controller state of controller 1
;; Registers used: A, X
.proc ReadController          
    LDA #$01              
    STA JOYPAD1            ; Ping controller 1 to latch it's input

    LDA #$00               
    STA JOYPAD1            ; Ping controller 1 to stop latching input so reading can start

    LDX #$08               ; Loop counter (8 buttons)

    LDA buttons            
    STA old_buttons        ; Saving "old" input

    LDA #$00               
    STA buttons            ; Clearing old input

    readLoop:              ; Loops 8 times to cover all input bits
        LDA JOYPAD1        ; Read next bit (controller shifts bits internaly every read)
        LSR A              ; Put A in carry-flag
        ROL buttons        ; Put carry-flag in buttons

        DEX                ; Decrement the loop counter
        BNE readLoop       ; Loop until X = 0
    RTS                    ; Return
.endproc

;; Checks if button was pressed this frame
;; Registers used: A
;; temp also gets used
;; Sets the CARRY flag if true
;; IN: A = Bitmask for button
.proc CheckButtonPressed
    JSR CheckButtonHold    ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND temp              ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if button is beeing hold this frame
;; Registers used: A
;; temp also gets used
;; Sets the CARRY flag if true
;; IN: A = Bitmask for button
.proc CheckButtonHold
    STA temp               ; Store the bitmask in temp 

    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND temp              ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc
