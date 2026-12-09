;; ========================================================
;;  Handles the workers
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

;; ----------------------SUBROUTINES-----------------------

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.export InitWorkers, AddWorker, FillOAM, UpdateWorkers

.import oam_copy, temp

.segment "ZEROPAGE"

.segment "BSS"
WORKER_ATTRIBUTE    = $02
WORKER_SPRITE       = WORKER_TILE

SIZE_OF_WORKER = 4
SIZE_OF_WORKER_LIST = MAX_WORKERS * SIZE_OF_WORKER

worker_list_end:    .res 1  ; byte offset of next free worker slot
worker_list:        .res SIZE_OF_WORKER_LIST

render_offset:  .res 1

worker_to_handle:           ; start of the worker to handle
current_worker_x:           .res 1  ; x pos of worker to handle
current_worker_y:           .res 1  ; y pos of worker to handle
current_worker_deposit:     .res 1  ; index of deposit
current_worker_brain:       .res 1  ; worker flags and index of resource
    RESOURCE_MASK   = %00000011
    HAS_RESOURCE    = %00100000
    FLIP_SPRITE     = %01000000 ; must be bit 6 as this corresponds to flip horizontally in OAM
    UPDATE_WORKER   = %10000000

destination_x:  .res 1
destination_y:  .res 1

.segment "CODE"

deposits: .word $E020
resources: .word $18E0

;; initialises all variables in worker
;; registers used: A, X
.proc InitWorkers
    LDA #$00                ; load init value in A
    STA worker_list_end     ; set size of list to 0
    STA current_worker_x            ; initialise worker x
    STA current_worker_y            ; initialise worker y
    STA current_worker_deposit      ; initialise worker deposit index
    STA current_worker_brain        ; initialises the brain of the worker
    STA render_offset       ; load 0 in render offset

    TAX ; load 0 as index in X
@loop:
    STA worker_list, X          ; initialise byte at index X in list
    INX                         ; increment byte index
    CPX #SIZE_OF_WORKER_LIST    ; check if end is reached
    BNE @loop                   ; if not, continue looping

    LDA #$00
    STA current_worker_x
    LDA #$80
    STA current_worker_y
    LDA #$01
    STA current_worker_deposit
    JSR AddWorker

    LDA #$16
    STA current_worker_x
    LDA #$23
    STA current_worker_y
    LDA #$01
    STA current_worker_deposit
    JSR AddWorker

    LDA #$69
    STA current_worker_x
    LDA #$67
    STA current_worker_y
    LDA #$02
    STA current_worker_deposit
    JSR AddWorker

    LDA #$00
    STA current_worker_x
    LDA #$00
    STA current_worker_y
    LDA #$01
    STA current_worker_deposit
    JSR AddWorker

    LDA #$01
    JSR RemoveWorkersAtDeposit

    RTS
.endproc

;; adds a worker to the list if there is enough space
;; @param current_worker_x: x position to load
;; @param current_worker_y: y position to load
;; @param current_worker_deposit: index of the deposit in the deposit list
;; @param current_worker_brain: index of the resource to get
;; registers used: A, X, Y
.proc AddWorker
    LDA worker_list_end
    CMP #SIZE_OF_WORKER_LIST
    BEQ end

    LDX #$00     ; load amount of bytes to copy in X

@loop:
    LDA worker_to_handle, X ; load byte at offset X from worker to handle
    LDY worker_list_end     ; load index of first free byte in worker list in Y

    STA worker_list, Y      ; store it in worker list at the end
    
    INC worker_list_end     ; increment the end of the list
    INX                     ; decrement amount of bytes to copy
    CPX #SIZE_OF_WORKER     ; check if there are still bytes to copy
    BNE @loop               ; if amount is still less, keep copying

end:
    RTS
.endproc

;; removes a worker at a byte offset in the worker list
;; @param A: byte offset of the worker
;; registers used: A, X, Y
.proc RemoveWorker
    TAY ; transfer to y to use as index

    LDX worker_list_end ; get end byte of list
    DEX                 ; decrement to get last used byte in list

    ;; copy brain component
    LDA worker_list, X
    STA worker_list + 3, Y
    DEX

    ;; copy deposit component
    LDA worker_list, X
    STA worker_list + 2, Y
    DEX

    ;; copy y component
    LDA worker_list, X
    STA worker_list + 1, Y
    DEX

    ;; copy x component
    LDA worker_list, X
    STA worker_list, Y

    ;; reduce the end of the worker list
    LDA worker_list_end
    SEC
    SBC #$04
    STA worker_list_end

    ;; check if render offset is still valid
    CMP render_offset
    BNE end

    LDA #$00
    STA render_offset

end:
    RTS
.endproc

;; removes a worker at an index
;; @param A: index of the worker to remove
;; registers used: A, X, Y
.proc RemoveWorkerAtIndex
    ;; *4 to get byte index of first component of worker
    ASL
    ASL
    JMP RemoveWorker
.endproc

;; removes all workers that have a link to
;; @param A: index of deposit
;; registers used A, X, Y
.proc RemoveWorkersAtDeposit
    STA current_worker_deposit      ; keep track of deposit index in current_worker_deposit
    LDX #$00                ; load deposit byte in X

loop:
    CPX worker_list_end     ; check if list is long enough
    BEQ end                 ; if not, go to the end

    LDA worker_list + 2, X  ; load worker deposit in A
    CMP current_worker_deposit      ; compare to the deposit that will be removed
    BNE loopTail            ; if not, check next worker

    STX temp            ; keep track of byte index in temp variable
    TXA                 ; transfer byte index into A for function parameter
    JSR RemoveWorker    ; call remove worker
    LDX temp            ; load byte index back into X

    ;; dont increment byte index because removing a worker causes another worker
    ;; to be loaded in this slot that hasnt been checked yet so recheck this index
    JMP loop

loopTail:
    ;; increment X by 4
    INX
    INX
    INX
    INX

    ;; keep looping, valid check is done at the beginning of loop
    JMP loop

end:
    RTS
.endproc

.proc UpdateWorkers
    LDX #$00    ; load worker index to use as index

updateWorker:
    JSR UpdateSingleWorker

    INX
    INX
    INX
    INX
    CPX worker_list_end
    BNE updateWorker

updateOAM:
    JMP FillOAM

end:
    ; RTS
.endproc

.proc UpdateSingleWorker
    LDA worker_list + 3, X  ; load worker brain in Y
    STA current_worker_brain
    TAY
    AND #UPDATE_WORKER
    BNE disableUpdateFlag

    enableUpdateFlag:
        TYA
        ORA #UPDATE_WORKER      ; disable update worker flag for next frame
        TAY
        STA worker_list + 3, X

        JMP end

    disableUpdateFlag:
        TYA
        AND #(UPDATE_WORKER ^ $FF)
        TAY
        STA current_worker_brain

SetupUpdate:
    ;; setup worker components
    LDA worker_list, X
    STA current_worker_x
    LDA worker_list + 1, X
    STA current_worker_y
    LDA worker_list + 2, X
    STA current_worker_deposit

    TYA                     ; load worker brain from Y into A
    AND #HAS_RESOURCE       ; check if the worker has a resource
    BEQ getResourcePosition ; if so, move to deposit

    getDepositPosition:
        LDA deposits
        LDY deposits + 1
    
        JMP setupDestination

    getResourcePosition:
        LDA resources
        LDY resources + 1

setupDestination:
    STA destination_x
    STY destination_y

checkDestReached:
    LDA destination_x
    CMP current_worker_x
    BNE moveWorkerX
    TYA
    CMP current_worker_y
    BNE moveWorkerY
    
handleDestReached:
    ToggleFlag HAS_RESOURCE, current_worker_brain
    JMP updateComponents

moveWorkerX:
    LDA destination_x
    CMP current_worker_x
    BCC subMovementX
    BEQ moveWorkerY

    addMovementX:
        INC current_worker_x
        
        ;; set flip sprite flag
        LDA current_worker_brain
        ORA #FLIP_SPRITE
        STA current_worker_brain

        JMP moveWorkerY

    subMovementX:
        DEC current_worker_x

        ;; disable flip sprite flag
        LDA current_worker_brain
        AND #(FLIP_SPRITE ^ $FF)
        STA current_worker_brain

moveWorkerY:
    LDY destination_y
    CPY current_worker_y
    BCC subMovementY
    BEQ updateComponents

    addMovementY:
        INC current_worker_y
        JMP updateComponents

    subMovementY:
        DEC current_worker_y

updateComponents:
    LDA current_worker_x
    STA worker_list, X
    LDA current_worker_y
    STA worker_list + 1, X
    LDA current_worker_deposit
    STA worker_list + 2, X
    LDA current_worker_brain
    STA worker_list + 3, X

end:
    RTS
.endproc

.proc FillOAM
    LDA render_offset       ; load first worker index to draw in A
    TAY                     ; save in Y for later
    INC render_offset       ; increment for next frame

    LDA worker_list_end     ; load amount of bytes to load in A
    LSR                     ; /2
    LSR                     ; /2
    STA temp                ; keep that in an extra register
    CMP render_offset       ; compare to the render offset of next frame
    BNE setupLoop           ; if they are not equal just start with the sprite loading

    ;; next render offset became too large so loop back to 0
    LDA #$00
    STA render_offset

setupLoop:
    TYA ; transfer render offset of this frame

    ;; multiply render offset to get byte offset in worker list
    ASL ; *2
    ASL ; *4

    TAY ; transfer to y to use as index

    LDX #OAM_WORKERS_START  ; load start index of oam copy

loop:
    LDA worker_list, Y  ; load x component in A
    STA oam_copy + 3, X ; store x component in x byte of oam
    
    INY                 ; increment worker list byte index
    LDA worker_list, Y  ; load y component in A
    STA oam_copy, X     ; store y component in y byte of oam

    INY
    LDA #WORKER_SPRITE  ; load sprite of the worker in A
    STA oam_copy + 1, X ; store sprite in tile index byte of oam

    INY
    LDA worker_list, Y      ; load worker brain in A
    AND #FLIP_SPRITE        ; only keep the flip sprite bit (same bit as flip horizontal in OAM)
    ORA #WORKER_ATTRIBUTE   ; or with worker attribute to potentially set the flip horizontal flag
    STA oam_copy + 2, X     ; store attributes in attribute byte of oam

    ;; increment oam copy index to get next oam sprite
    INX
    INX
    INX
    INX

    INY ; increment worker list byte index

    CPY worker_list_end ; check if workers is at the end
    BNE checkLoop      ; if not, check if there are still workers to load

    LDY #$00    ; reset the worker byte index

checkLoop:
    DEC temp    ; decrement amount to load
    BNE loop    ; if that did not reach zero, keep looping

end:
    RTS
.endproc