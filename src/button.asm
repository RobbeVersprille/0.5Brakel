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

.export Check_A_Pressed,      Check_A_Hold
.export Check_B_Pressed,      Check_B_Hold
.export Check_SELECT_Pressed, Check_SELECT_Hold
.export Check_START_Pressed,  Check_START_Hold
.export Check_UP_Pressed,     Check_UP_Hold
.export Check_DOWN_Pressed,   Check_DOWN_Hold
.export Check_LEFT_Pressed,   Check_LEFT_Hold
.export Check_RIGHT_Pressed,  Check_RIGHT_Hold

.exportzp buttons, old_buttons

.include "constants.asm"

.segment "ZEROPAGE"
    buttons:          .res 1         ; New button input from current frame (A, B, Select, Start, Up, Down, Left, Right)
    old_buttons:      .res 1         ; Old button input from previous frame (A, B, Select, Start, Up, Down, Left, Right)

.segment "BSS"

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

;; Checks if A was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_A_Pressed
    JSR Check_A_Hold       ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #A_BUTTON          ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if A is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_A_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #A_BUTTON          ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if B was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_B_Pressed
    JSR Check_B_Hold       ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #B_BUTTON          ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if B is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_B_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #B_BUTTON          ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if SELECT was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_SELECT_Pressed
    JSR Check_SELECT_Hold  ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #SELECT_BUTTON     ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if SELECT is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_SELECT_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #SELECT_BUTTON     ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if START was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_START_Pressed
    JSR Check_START_Hold   ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #START_BUTTON      ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if START is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_START_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #START_BUTTON      ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if UP was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_UP_Pressed
    JSR Check_UP_Hold      ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #UP_BUTTON         ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if UP is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_UP_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #UP_BUTTON         ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if DOWN was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_DOWN_Pressed
    JSR Check_DOWN_Hold       ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #DOWN_BUTTON       ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if DOWN is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_DOWN_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #DOWN_BUTTON       ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if LEFT was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_LEFT_Pressed
    JSR Check_LEFT_Hold    ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #LEFT_BUTTON          ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if LEFT is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_LEFT_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #LEFT_BUTTON       ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc

;; Checks if RIGHT was pressed this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_RIGHT_Pressed
    JSR Check_RIGHT_Hold   ; Checks if the button was held previous frame 
    BCC @end               ; Carry not set so btn is not pressed/hold

    LDA old_buttons        ; Load old button input
    AND #RIGHT_BUTTON      ; Compare with btn bit-mask
    BEQ @end               ; Btn not pressed previous frame (carry still set)

    CLC                    ; Not a new press so clear CARRY flag

    @end:
        RTS                ; Return
.endproc

;; Checks if RIGHT is beeing hold this frame
;; Registers used: A
;; Sets the CARRY flag if true
.proc Check_RIGHT_Hold
    CLC                    ; Clear the CARRY flag
   
    LDA buttons            ; Load button input
    AND #RIGHT_BUTTON      ; Compare with btn bit-mask
    BEQ @end               ; If btn not pressed, end (CARRY not set)
   
    SEC                    ; Btn pressed so set CARRY flag
   
    @end:
        RTS                ; Return
.endproc