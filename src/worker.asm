;; ========================================================
;;  Handles the workers
;; ========================================================

;; ========================EXPORTS=========================

;; -----------------------VARIABLES------------------------

;; workers_size: amount of workers that are stored
;; current_worker_x: x position of the current worker
;; current_worker_y: y position of the current worker
;; current_worker_deposit: index of the workers deposit
;; current_worker_resource: index of the workers resource

;; ----------------------SUBROUTINES-----------------------

;; InitWorkers:
;;  initialises all variables in worker
;;  registers used: A, X

;; AddWorkerAtDeposit:
;;  adds a worker to the list if there is enough space
;;  @param current_worker_x: x position to load
;;  @param current_worker_y: y position to load
;;  @param current_worker_deposit: index of the deposit in the deposit list
;;  @param current_worker_brain: index of the resource to get
;;  registers used: A, X

;; RemoveWorkerAtDeposit:
;;  removes all workers that have a link to
;;  @param A: index of deposit
;;  registers used A, X, Y

;; UpdateWorkers:
;;  updates all the workers
;;  registers used: A, X, Y

;; =========================================================

.include "constants.asm"
.include "macros.asm"

.export workers_size, current_worker_x, current_worker_y, current_worker_deposit, current_worker_resource
.export InitWorkers, AddWorkerAtDeposit, RemoveWorkersAtDeposit, UpdateWorkers

.import math_register
.import oam_copy, food, ppu_ctrl_copy, HandleGameOver, SetHudUpdateFlag
.import deposit_x, deposit_y, TakeDepositInput, ResourceNodeTable
.import ClearOAM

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
    UPDATE_WORKERS  = %00000011 ; every 4 frames, update all workers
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
;; Sets carry on fail
.proc AddWorkerAtDeposit
    LDX workers_size    ; load amount of worker workers stored in X (use as index later)
    CPX #MAX_WORKERS    ; compare to max amount of workers that can be stored
    BEQ failed          ; if they are equal, dont add worker and to to end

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
    JSR SetHudUpdateFlag

end:
    CLC
    RTS
failed: 
    SEC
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

    LDA #HUD_UPDATE_WORKERS
    JMP SetHudUpdateFlag

end:
    RTS
.endproc

;; removes all workers that have a link to
;; @param A: index of deposit
;; registers used A, X, Y
.proc RemoveWorkersAtDeposit
    STA current_worker_deposit  ; keep track of deposit index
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

    ;; dont increment worker index because removing a worker causes another worker
    ;; to be loaded in this slot that hasnt been checked yet so recheck this index
    JMP loop

loopTail:
    INX ; increment worker index

    ;; keep looping, valid check is done at the beginning of loop
    JMP loop

end:
    LDX #$20
    LDY #$40
    JSR ClearOAM

    RTS
.endproc

;; updates all the workers
;; registers used: A, X, Y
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
    LDA worker_tick     ; load worker tick in A
    AND #CONSUME_FOOD   ; check if consume food flag is enabled
    BEQ setupUpdate     ; if not, go to update

    JSR ConsumeFood ; consume food

    ;; reset the tick timer after consuming food
    LDA #$00
    STA worker_tick

    ;; check if all food is gone
    LDA food    ; load food in A
    BEQ end     ; check if its 0, if so, dont fill oam and just go to the end

    ;; since timer got reset to 0, skip ticking the timer and updating the workers
    JMP FillOAM

setupUpdate:
    LDX #$00    ; load worker index to use as index

updateWorker:
    CPX workers_size    ; check if worker index is still a valid index
    BEQ nextTick        ; if not, stop updating the workers and tick the counter

    ;; check if the worker should update
    TXA                     ; transfer worker index to A
    AND #UPDATE_WORKERS     ; only keep the worker update bits
    STA math_register       ; store it in the math register for doing things with A
    LDA worker_tick         ; load the current worker tick in A
    AND #UPDATE_WORKERS     ; only keep the worker update bits
    CMP math_register       ; compare to the worker index (with only the worker update bits)
    BNE skipWorker          ; if its not equal, skip this worker

    JSR UpdateSingleWorker

skipWorker:
    INX                 ; increment the worker index
    JMP updateWorker    ; update loop update workers, valid index gets checked at the beginning of the loop

nextTick:
    ;; tick count gets automatically reset when consume food bit is set
    INC worker_tick ; increment tick of worker

updateOAM:
    JMP FillOAM

end:
    RTS
.endproc

.proc ConsumeFood
    LDA food            ; load amount of food left in storage
    SEC                 ; set the carry for decrementing food
    SBC workers_size    ; decrement with the amount of workers that exist
    BPL end             ; if the amount of food is still a positive value, go to end of subroutine

    JSR HandleGameOver  ; food is <= 0, so the player gameovered

    LDA #$00            ; load 0 in A to make food not display a negative number

end:
    STA food            ; store new food value in food

    LDA #HUD_UPDATE_FOOD    ; notify the hud to update its food amount
    JSR SetHudUpdateFlag    ; setup the update flag

    RTS
.endproc

.proc UpdateSingleWorker
    ;; setup worker components
    LDA workers_x, X            ; load x component in A
    STA current_worker_x        ; store x component in current worker
    LDA workers_y, X            ; load y component in A
    STA current_worker_y        ; store y component in current worker
    LDA workers_brain, X        ; load worker brain in A
    STA current_worker_brain    ; store worker brain in current worker

    ;; check if the worker already has a resource or not
checkResource:
    LDA workers_assignment, X       ; load the assignment of the worker
    STA current_worker_assignment   ; store it in the current worker assignment
    AND #HAS_RESOURCE               ; check if worker has a resource
    BEQ getResourcePosition         ; if not, move to the resource position

    getDepositPosition:
        LDA current_worker_assignment   ; load worker assignment in A
        AND #DEPOSIT_MASK               ; keep only the deposit index bits
        TAY                             ; transfer to Y to use as index

        LDA deposit_x, Y    ; load x position of deposit in A
        ASL
        ASL
        ASL                 ; *8 to get pixel index
        STA destination_x   ; store in x position of destination
        
        LDA deposit_y, Y    ; load y position of deposit in A
        ASL 
        ASL
        ASL                 ; *8 to get pixel index
        STA destination_y   ; store in x position of destination
    
        JMP checkDestReached    ; go to check if destination is reached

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
        ASL                 ; *2 since resources are locked to a 2x2 tile grid
        STA destination_x   ; store in worker x destination
        
        LDA ResourceNodeTable + 1, Y    ; load y position of resource node in A
        ASL
        ASL
        ASL                 ; *8 to get pixel position
        ASL                 ; *2 since resources are locked to a 2x2 tile grid
        STA destination_y   ; store in worker y destination

checkDestReached:
    LDA destination_x       ; load the x position of destination in A
    CMP current_worker_x    ; compare to the current x pos of the worker
    BNE moveWorkerX         ; if its not equal, update the x position of the worker

    LDA destination_y       ; load the y position of destination in A
    CMP current_worker_y    ; compare to the current x pos of the worker
    BNE moveWorkerY         ; if its not equal update the y position of the worker
    
    ;; the destination is reached
    handleDestReached:
        LDA current_worker_assignment   ; load the worker assgnment in A
        AND #HAS_RESOURCE               ; check if the worker has a resource
        BEQ toggleHasResource           ; if not, just toggle the has resource bit

        ;; save the worker index from X onto the stack
        TXA
        PHA

        ;; get deposit index and store it in X
    getDepositIndex:
        LDA current_worker_assignment   ; get worker assignment in A
        AND #DEPOSIT_MASK               ; keep only index of deposit
        TAX                             ; transfer to x to use as argument
        
        ;; get resource type and store it in A
    getResourceType:
        LDA current_worker_assignment   ; get worker assgnment in A
        AND #RESOURCE_MASK              ; keep only the resource index bits
        
        ;; shift 4 times to get proper resource index
        LSR
        LSR
        LSR 
        LSR

        STA worker_temp ; store the proper resource index in A

        ;; multiply by 3 to get byte offset
        ASL             ; *2
        CLC             ; clear carry for arithmetic
        ADC worker_temp ; add index to get *3

        TAY                             ; transfer to y to use as index
        LDA ResourceNodeTable + 2, Y    ; load resource id in A (+2 to skip x and y position)
    
    putResourceInDeposit:
        JSR TakeDepositInput            ; put the resource into the deposit

        ;; pop the worker index from the stack and store it in X
        PLA
        TAX

        BCC end ; if input was not accepted, stop the update

    ;; toggle the has resource flag for the current worker
    toggleHasResource:
        ToggleFlag HAS_RESOURCE, current_worker_assignment
        JMP updateComponents    ; skip updating the position for this update cycle

moveWorkerX:
    LDA destination_x       ; load the x destination in A
    CMP current_worker_x    ; compare to the current worker x position
    BCC subMovementX        ; if the worker x position is greater than the destination, move the worker down
    BEQ moveWorkerY         ; if they are equal, update the y position

    addMovementX:
        INC current_worker_x    ; increment the position of the current worker
        
        ;; set flip sprite flag
        SetFlags FLIP_SPRITE, current_worker_brain

        JMP moveWorkerY ; update the worker y position

    subMovementX:
        DEC current_worker_x    ; decrement the position of the current worker

        ;; disable flip sprite flag
        DisableFlags FLIP_SPRITE, current_worker_brain

moveWorkerY:
    LDA destination_y       ; load the destination y position in A
    CMP current_worker_y    ; compare to the current worker y position
    BCC subMovementY        ; if the worker position is greater than the destination, move the worker down
    BEQ updateComponents    ; if they are equal, skip moving and update the components

    addMovementY:
        INC current_worker_y    ; increment the worker y position
        JMP updateComponents    ; go to update component

    subMovementY:
        DEC current_worker_y    ; decrement the worker y position

updateComponents:
    LDA current_worker_x            ; load the worker x position in A
    STA workers_x, X                ; store it in the worker at index X
    LDA current_worker_y            ; load the worker y position in A
    STA workers_y, X                ; store it in the worker at index X
    LDA current_worker_assignment   ; load the worker assignment in A
    STA workers_assignment, X       ; store it in the worker at index X
    LDA current_worker_brain        ; load the worker brain in A
    STA workers_brain, X            ; store it in the worker at index X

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