;; ========================================================
;;  Handles the money of the player
;; ========================================================

;; =====================EXPORTS============================

;; ---------------------VARIABLES--------------------------
;; money:   variable containing money value every
;;          byte should be between [0-99]
;; cost:    variable containing cost value, every
;;          byte should be between [0-99]

;; --------------------SUBROUTINES-------------------------
;; InitMoney
;;  Initialises money variable with all 0s
;;  registers used: A, X

;; AddMoney
;;  adds a decimal value to the money variable
;;  this keeps every byte between [0-99]
;;  @param A: value to add (THIS MUST BE A VALUE IN [0-99]!!!)
;;  @param X: add offset (if you want to add 1000 => A = 10, X = 1)
;;  registers used: A, X

;; SubMoney
;;  subtracts a value from money variable
;;  this keeps every byte between [0-99]
;;  @param A: value to sub (THIS MUST BE A VALUE IN [0-99]!!!)
;;  @param X: add offset (if you want to sub 1000 => A = 10, X = 1)
;;  registers used: A, X

;; SubCostFromMoney
;;  subtracts the cost value from the money value
;;  @params money: the amount of money the player has
;;  @params cost: the cost to pay
;;  registers used: A, X

;; ========================================================

.include "constants.asm"

.import SetHudUpdateFlag

.export money, cost
.export InitMoney, AddMoney, SubMoney, SubCostFromMoney

.segment "BSS"
MoneyVariables:
    money:  .res MONEY_BYTES    ; reserve an amount of bytes to store player money
    cost:   .res COST_BYTES     ; reserve an amount of bytes to store how much something costs

    money_requirement_index:    .res 1
MoneyVariablesEnd:
.segment "CODE"

;; Initialises money variable with all 0s
;; registers used: A, X
.proc InitMoney

    LDA #$00    ; load init value in A
    TAX         ; set X to 0 to use as index for money byte
@loop:
    STA money, X                                ; store init value into money byte at index X
    INX                                         ; increment index
    CPX #(MoneyVariablesEnd - MoneyVariables)   ; check if index < MONEY_BYTES
    BNE @loop                                   ; while index < MONEY_BYTES keep looping
    
    LDA #02
    LDX #1
    JSR AddMoney
    LDA #HUD_UPDATE_MONEY
    JSR SetHudUpdateFlag

    RTS
.endproc

;; adds a value to the money variable
;; this keeps every byte between [0-99]
;; @param A: value to add (THIS MUST BE A VALUE IN [0-99]!!!)
;; @param X: add offset (if you want to add 1000 => A = 10, X = 1)
;; registers used: A, X
.proc AddMoney
    CLC             ; clear carry
    ADC money, X    ; add value to byte at offset index X
    STA money, X    ; store added value back

checkValidValue:
    CMP #100        ; compare current value to 100
    BCC end         ; go to the end if byte is still less than 100

handleOverflow:
    ;; since previous byte was >= 100
    SEC             ; set carry for normal subtraction
    SBC #100        ; subtract 100 from the value
    STA money, X    ; store the new value back

    INX                 ; increment byte offset
    CPX #MONEY_BYTES    ; compare to total amount of bytes in money
    BEQ end             ; if byte offset its equal to the total amount of bytes, the end is reached

    INC money, X    ; increment byte at index X
    LDA money, X    ; load byte at index X into A for comparing to 100
    JMP checkValidValue ; keep looping this function until eiter overflow did not happen or all bytes have been checked
    
end:
    RTS

.endproc

;; subtracts a value from money variable
;; this keeps every byte between [0-99]
;; @param A: value to sub (THIS MUST BE A VALUE IN [0-99]!!!)
;; @param X: add offset (if you want to sub 1000 => A = 10, X = 1)
;; registers used: A, X
.proc SubMoney
    ;; swap value to subtract (money, X) and value to subtract with (A)
    LDY money, X    ; load money in Y
    STA money, X    ; store value to add in the money
    TYA             ; load money in Y

    ;; subtract A with value in (money, X)
    SEC             ; set carry for normal subtraction
    SBC money, X    ; subtract value at byte index X

    ;; store byte back and check if underflow happened
    STA money, X    ; store value back
    BCS end         ; if value did not go below 0, go to end

@handleUnderflow:
    ;; add 100 to the underflowed value to get it between [0, 99] again
    ADC #100        ; add 100 to the underflowed value (no need to clc as it is always cleared here)
    STA money, X    ; store value back into money

    ;; increment byte index and check if still valid
    INX                 ; increment byte index
    CPX #MONEY_BYTES    ; check if byte index is still valid (< MONEY_BYTES)
    BEQ end             ; if byte index is not valid, go to end

    ;; decrement next byte by 1
    LDA money, X    ; load next byte into A
    SEC             ; set carry for decrement
    SBC #$01        ; decrement A by 1

    STA money, X    ; load new value in money at index X

    BCC @handleUnderflow    ; if A underflowed, increment A with 100 and decrement next byte
 
end:
    RTS
.endproc

;; subtracts the cost value from the money value
;; @params money: the amount of money the player has
;; @params cost: the cost to pay
;; registers used: A, X
.proc SubCostFromMoney
    LDX #$00    ; load first byte index in cost

@loop:
    ;; push byte index X to the stack
    TXA ; transfer into A
    PHA ; push onto stack

    LDA cost, X     ; load value at index in cost
    JSR SubMoney    ; subtract cost byte

    ;; pop byte index X from the stack
    PLA ; pop into A
    TAX ; transfer into X

    INX             ; increment byte index
    CPX #COST_BYTES ; check if byte index is still less than total bytes
    BNE @loop       ; keep looping while index is less than total bytes

    RTS

.endproc

;; returns the last index where the money requirement is met
.proc GetMoneyRequirementIndex
    LDA #$ff
    STA money_requirement_index
    
    LDX #(MONEY_BYTES - 1)
    LDY #$00                ; money requirement byte index

@loop:
    LDA MoneyRequirement, Y
    CMP money, X
    BCS end                 ; if the money required is greater than the current money, go to end

    INY
    CPY MONEY_REQUIREMENT_SIZE
    BEQ end

    DEX
    BNE @loop

    INC money_requirement_index
    JMP @loop

end:
    RTS
.endproc

;; this table is in big endian so GetMoneyRequirementIndex could easily loop over the big values first
MONEY_REQUIREMENT_SIZE = MoneyRequirementEnd - MoneyRequirement
MoneyRequirement:
    .byte $00, $00, $00, $00, $00
    .byte $00, $00, $00, $49, $99
    .byte $00, $00, $04, $99, $99
    .byte $00, $00, $09, $99, $99
    .byte $00, $00, $99, $99, $99
    .byte $09, $99, $99, $99, $99
MoneyRequirementEnd: