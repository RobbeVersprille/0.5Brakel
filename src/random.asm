.export InitPseudoRandom
.export RandomByte
.export r_seed

.segment "BSS"
r_seed: .res 1


.segment "CODE"

.proc InitPseudoRandom
    LDA r_seed      ; Load the seed 
    BNE done        ; Check if seed is 0 if not 0 => done else set default seed

    LDA #$A7        ; Load a default seed value if r_seed = 0 (if the seed is 0 the generator won't work)

    done:
    STA r_seed      ; Store the seed
    RTS             ; return
.endproc

; Returns a pseudo random byte in A
; Pseudo Random number generator using LFSR (Linear Feedback Shift Register)
; based on https://6502.org/users/mycorner/6502/code/prng.html 
.proc RandomByte
    LDA r_seed      ; Load the current seed
    ASL A           ; Shift the seed 
    BCC no_eor      ; Last bit got transferd to the carry if it is set do an EOR

    EOR #$CF        ; EOR with value of  $CF

no_eor:              
    STA r_seed      ; Store the generated number as a new seed
    RTS             ; return 
.endproc