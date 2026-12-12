;; ========================================================
;;  Handles the workers
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

;; ----------------------SUBROUTINES-----------------------

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.export workers_size, current_worker_x, current_worker_y, current_worker_deposit, current_worker_brain
.export InitWorkers, AddWorker, FillOAM, UpdateWorkers

.import oam_copy, food, ppu_ctrl_copy, HandleGameOver, SetHudUpdateFlag
.import Deposit_x, Deposit_y, TakeDepositInput, ResourceNodeTable

.segment "ZEROPAGE"

.segment "WRAM"
WORKER_ATTRIBUTE    = $02
WORKER_SPRITE       = WORKER_TILE

SIZE_OF_WORKER = 4

worker_temp:        .res 1
workers_size:       .res 1              ; amount of workers currently stored
workers_x:          .res MAX_WORKERS    ; every workers x position
workers_y:          .res MAX_WORKERS    ; every workers y position
workers_assignment: .res MAX_WORKERS    ; locations of resource and deposit, and if the worker has a resource
workers_brain:      .res MAX_WORKERS    ; every workers brain flags + resource index

current_worker:                     ; start of the current worker to handle
    current_worker_x:           .res 1  ; x pos of worker to handle
    current_worker_y:           .res 1  ; y pos of worker to handle

    current_worker_deposit:             ; alias name for assignment byte => used when adding a worker to give the caller an easier time =)
    current_worker_assignment:  .res 1  ; what the worker is supposed to do and where to go.
        DEPOSIT_MASK    = %00001111     ; mask to get deposit bits. max amount of deposits is 16
        RESOURCE_MASK   = %00110000     ; mask to get resource bits. max amount of resources is 4
        HAS_RESOURCE    = %10000000     ; flag to know if the worker has a resource or not

    current_worker_resource:        ; alias name for brain byte => used when adding a worker to give the caller an easier time =)
    current_worker_brain:   .res 1  ; worker flags and index of resource
        FLIP_SPRITE     = %01000000 ; must be bit 6 as this corresponds to flip horizontally in OAM

destination_x:  .res 1          ; x location the worker that is being proccessed needs to move to
destination_y:  .res 1          ; y location the worker that is being proccessed needs to move to
render_offset:  .res 1          ; first worker to write to oam gets incremented every frame
worker_tick:    .res 1          ; internal timer for syncronizing worker behavior
    UPDATE_WORKERS  = %00000011 ; every odd frame, update all workers
    SPRITE_TABLE    = %00001000 ; every 16 frames, the sprites swap
    CONSUME_FOOD    = %10000000 ; after 128 frames, every worker should consume food

.segment "CODE"

resources: .word $18E0

;; initialises all variables in worker
;; registers used: A, X
.proc InitWorkers
    LDA #$00                        ; load init value in A
    STA workers_size                ; set amount of workers to 0
    STA current_worker_x            ; initialise worker x
    STA current_worker_y            ; initialise worker y
    STA current_worker_deposit      ; initialise worker deposit index
    STA current_worker_brain        ; initialises the brain of the worker
    STA render_offset       ; load 0 in render offset

    TAX ; load 0 as index in X
@loop:
    STA workers_x, X            ; store in worker x position
    STA workers_y, X            ; store in worker y position
    STA workers_assignment, X   ; store in worker assignment
    STA workers_brain, X        ; store in worker brain flags

    INX                 ; increment byte index
    CPX #MAX_WORKERS    ; check if end is reached
    BNE @loop           ; if not, continue looping

    RTS
.endproc

;; adds a worker to the list if there is enough space
;; @param current_worker_x: x position to load
;; @param current_worker_y: y position to load
;; @param current_worker_deposit: index of the deposit in the deposit list
;; @param current_worker_brain: index of the resource to get
;; registers used: A, X
.proc AddWorker
    LDX workers_size    ; load amount of worker workers stored in X (use as index later)
    CPX #MAX_WORKERS    ; compare to max amount of workers that can be stored
    BEQ end             ; if they are equal, dont add worker and to to end

copyWorker:
    LDA current_worker_x    ; load x position of worker to add
    STA workers_x, X        ; store it in workers_x at the end

    LDA current_worker_y    ; load y position of worker to add
    STA workers_y, X        ; store it in workers_y at the end

    LDA current_worker_resource ; load resource index in A
    ASL
    ASL
    ASL
    ASL                         ; shift 4 times to align resource index to RESOURCE_MASK
    ORA current_worker_deposit  ; or in the deposit position
    STA workers_assignment, X   ; store this in the workers assignment byte

    LDA #$00                ; reset the worker brain
    STA workers_brain, X    ; store it in workers_brain at the end

    INC workers_size    ; increment amount of workers stored

    LDA #HUD_UPDATE_WORKERS
    JMP SetHudUpdateFlag

end:
    RTS
.endproc

;; removes a worker at a byte offset in the worker list
;; @param A: byte offset of the worker
;; registers used: A, X, Y
.proc RemoveWorker
    TAY ; transfer to y to use as index

    LDX workers_size    ; get end byte of list
    DEX                 ; decrement to get last used byte in list

    ;; now copy the components of the last worker to the worker to remove
swapComponents:
    ;; copy x component
    LDA workers_x, X
    STA workers_x, Y

    ;; copy y component
    LDA workers_y, X
    STA workers_y, Y

    ;; copy deposit component
    LDA workers_assignment, X
    STA workers_assignment, Y

    ;; copy brain component
    LDA workers_brain, X
    STA workers_brain, Y

    ;; decrement amount of workers stored
    DEC workers_size

    ;; check if render offset is still valid
    LDA workers_size
    CMP render_offset
    BNE end

    ;; reset render offset to 0
    LDA #$00
    STA render_offset

end:
    RTS
.endproc

;; removes all workers that have a link to
;; @param A: index of deposit
;; registers used A, X, Y
.proc RemoveWorkersAtDeposit
    STA current_worker_deposit  ; keep track of deposit index in current_worker_deposit
    LDX #$00                    ; load index of worker

loop:
    CPX workers_size    ; compare worker index to amount of workers
    BEQ end             ; if they are equal, stop removing and go to end

    LDA workers_assignment, X   ; load worker assignment in A
    AND #DEPOSIT_MASK           ; keep only deposit index
    CMP current_worker_deposit  ; compare to the deposit that will be removed
    BNE loopTail                ; if not, check next worker

    STX worker_temp     ; keep track of byte index in temp variable
    TXA                 ; transfer byte index into A for function parameter
    JSR RemoveWorker    ; call remove worker
    LDX worker_temp     ; load byte index back into X

    ;; dont increment byte index because removing a worker causes another worker
    ;; to be loaded in this slot that hasnt been checked yet so recheck this index
    JMP loop

loopTail:
    ;; increment X by 4
    INX

    ;; keep looping, valid check is done at the beginning of loop
    JMP loop

end:
    RTS
.endproc

.proc UpdateWorkers
    ;; check if there are any workers to update
    LDA workers_size
    BEQ end

    LDA worker_tick     ; load the worker tick flags in A
    AND #SPRITE_TABLE   ; keep only the bit that determines the sprite table (this is the same bit in the ppu control)

    ORA ppu_ctrl_copy   ; or with the other flags
    STA ppu_ctrl_copy   ; store it back into the copy
    STA PPU_CTRL        ; store into the ppu control

    ;; check if the workers need to consume food this frame
    LDA worker_tick
    AND #CONSUME_FOOD
    BEQ checkUpdate

    JSR ConsumeFood

    ;; reset the tick timer after consuming food
    LDA #$00
    STA worker_tick

    ;; check if all food is gone
    LDA food    ; load food in A
    BEQ end     ; check if its 0, if so, dont fill oam and just go to the end

    ;; since timer got reset to 0, skip ticking the timer
    JMP FillOAM

    ;; check if the workers need to update this frame
checkUpdate:
    LDA worker_tick
    AND #UPDATE_WORKERS
    CMP #UPDATE_WORKERS
    BEQ setupUpdate

    JMP nextTick

setupUpdate:
    LDX #$00    ; load worker index to use as index

updateWorker:
    CPX workers_size
    BEQ nextTick

    JSR UpdateSingleWorker

    INX
    JMP updateWorker

nextTick:
    ;; tick count gets automatically reset when consume food bit is set
    INC worker_tick ; increment tick of worker

updateOAM:
    JMP FillOAM

end:
    RTS
.endproc

.proc ConsumeFood
    LDA food
    SEC
    SBC workers_size
    BPL end

    JSR HandleGameOver

    LDA #$00

end:
    STA food

    LDA #HUD_UPDATE_FOOD
    JSR SetHudUpdateFlag

    RTS
.endproc

.proc UpdateSingleWorker
    ;; setup worker components
    LDA workers_x, X
    STA current_worker_x
    LDA workers_y, X
    STA current_worker_y
    LDA workers_brain, X
    STA current_worker_brain

checkResource:
    LDA workers_assignment
    STA current_worker_assignment
    AND #HAS_RESOURCE       ; check if the worker has a resource
    BEQ getResourcePosition ; if so, move to deposit

    getDepositPosition:
        LDA current_worker_assignment
        AND #DEPOSIT_MASK
        TAY

        LDA Deposit_x, Y
        ASL
        ASL
        ASL
        STA destination_x
        
        LDA Deposit_y, Y
        ASL
        ASL
        ASL
        STA destination_y
    
        JMP checkDestReached

    getResourcePosition:
        LDA current_worker_assignment   ; load the assingment in A
        AND #RESOURCE_MASK              ; only keep the resource index bits

        ;; shift right 4 times to get actual index
        LSR
        LSR
        LSR
        LSR

        ;; multiply by 3 to get index byte offset for resource node
        STA worker_temp ; keep track of index to add to A  
        ASL             ; *2
        CLC             ; clear carry for arithmetic
        ADC worker_temp ; add the worker index to get * 3
        TAY             ; transfer to y to use as index

        LDA ResourceNodeTable, Y    ; load x position of resource node in A
        ASL 
        ASL
        ASL                 ; *8 to get pixel position
        STA destination_x   ; store in worker x destination
        
        LDA ResourceNodeTable, Y    ; load y position of resource node in A
        ASL
        ASL
        ASL                 ; *8 to get pixel position
        STA destination_y   ; store in worker y destination

checkDestReached:
    LDA destination_x
    CMP current_worker_x
    BNE moveWorkerX

    LDA destination_y
    CMP current_worker_y
    BNE moveWorkerY
    
    handleDestReached:
        LDA current_worker_assignment
        AND #HAS_RESOURCE
        BEQ toggleHasResource

        TXA
        PHA

        ;; get deposit index and store it in X
    getDepositIndex:
        LDA current_worker_assignment   ; get worker assignment in A
        AND #DEPOSIT_MASK               ; only keep index of deposit
        TAX                             ; transfer to x to use as argument
        
        ;; get resource type and store it in A
    getResourceType:
        LDA current_worker_assignment
        AND #RESOURCE_MASK
        STA worker_temp
        
        ;; shift 4 times to get proper index
        LSR
        LSR
        LSR 
        LSR

        ;; multiply by 3 to get byte offset
        ASL             ; *2
        CLC             ; clear carry for arithmetic
        ADC worker_temp ; add index to get *3

        TAY                             ; transfer to y to use as index
        LDA ResourceNodeTable + 2, Y    ; load resource id in A (+2 to skip x and y position)
    
    putResourceInDeposit:
        JSR TakeDepositInput            ; put the resource into the deposit
        BCC end                         ; if input was not accepted, stop the update

        PLA
        TAX

    toggleHasResource:
        ToggleFlag HAS_RESOURCE, current_worker_assignment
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
    STA workers_x, X
    LDA current_worker_y
    STA workers_y, X
    LDA current_worker_assignment
    STA workers_assignment, X
    LDA current_worker_brain
    STA workers_brain, X

end:
    RTS
.endproc

.proc FillOAM
    LDA render_offset       ; load first worker index to draw in A
    TAY                     ; save in Y for later
    INC render_offset       ; increment for next frame

    LDA workers_size    ; load amount of workers in A
    STA worker_temp     ; keep that in an extra register for decrementing the loop later
    CMP render_offset   ; compare to the render offset of next frame
    BNE setupLoop       ; if they are not equal just start with the sprite loading

    ;; next render offset became too large so loop back to 0
    LDA #$00
    STA render_offset

setupLoop:
    LDX #OAM_WORKERS_START  ; load start index of oam copy

loop:
    LDA workers_x, Y    ; load x component in A
    STA oam_copy + 3, X ; store x component in x byte of oam
    
    LDA workers_y, Y  ; load y component in A
    STA oam_copy, X     ; store y component in y byte of oam

    LDA #WORKER_SPRITE  ; load sprite of the worker in A
    STA oam_copy + 1, X ; store sprite in tile index byte of oam

    LDA workers_brain, Y    ; load worker brain in A
    AND #FLIP_SPRITE        ; only keep the flip sprite bit (same bit as flip horizontal in OAM)
    ORA #WORKER_ATTRIBUTE   ; or with worker attribute to potentially set the flip horizontal flag
    STA oam_copy + 2, X     ; store attributes in attribute byte of oam

    ;; increment oam copy index to get next oam sprite
    INX
    INX
    INX
    INX

    INY ; increment worker index

    CPY workers_size    ; check if workers is at the end
    BNE checkLoop       ; if not, check if there are still workers to load

    LDY #$00    ; reset the worker byte index

checkLoop:
    DEC worker_temp ; decrement amount to load
    BNE loop        ; if that did not reach zero, keep looping

end:
    RTS
.endproc