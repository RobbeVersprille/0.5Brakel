.include "constants.asm"                               ; shared game constants

.import QueueTileWrite                                 ; queue a tile update for the NMI
.import SpawnItem                                      ; put an item on a conveyor
.import FindConveyor                                   ; check the conveyor in front of a deposit

.export Deposit_x, Deposit_y
.export InitDeposit, UpdateDeposit                     ; initialise and update deposits
.export PlaceDeposit, RotateDeposit, FindDeposit       ; placement and lookup
.export RemoveDeposit, TakeDepositInput                ; removal and worker input
.exportzp Deposit_dir                                  ; current placement direction

DIRECTION_MASK = %00000011                             ; two bits store one of four directions
IS_PLACED = %10000000                                  ; bit 7 means this deposit slot is in use

DepositOutDx:                                          ; x step for right, down, left and up
    .byte $01, $00, $FF, $00                           ; one tile in the selected direction
DepositOutDy:                                          ; y step for right, down, left and up
    .byte $00, $01, $00, $FF                           ; one tile in the selected direction

.segment "ZEROPAGE"                                    ; frequently used deposit variables

Deposit_index: .res 1                                  ; current deposit slot
Deposit_tile_x: .res 1                                 ; tile column used by place/remove
Deposit_tile_y: .res 1                                 ; tile row used by place/remove
Deposit_dir: .res 1                                    ; direction for the next deposit placement
Deposit_find_x: .res 1                                 ; x coordinate searched by FindDeposit
Deposit_find_y: .res 1                                 ; y coordinate searched by FindDeposit
Deposit_out_x: .res 1                                  ; output conveyor column
Deposit_out_y: .res 1                                  ; output conveyor row
Deposit_out_item: .res 1                               ; item being spawned
incoming_item: .res 1                                  ; item received from a worker
Deposit_queue_offset: .res 1                           ; offset inside one deposit's queue
Deposit_queue_head: .res MAX_DEPOSITS                  ; oldest item in each deposit queue

.segment "BSS"                                         ; persistent deposit data

Deposit_items: .res MAX_DEPOSITS                       ; number of queued items in each deposit
Deposit_x: .res MAX_DEPOSITS                           ; x position of each deposit
Deposit_y: .res MAX_DEPOSITS                           ; y position of each deposit
Deposit_state: .res MAX_DEPOSITS                       ; placed flag and direction for each deposit
Deposit_queue: .res MAX_DEPOSITS * DEPOSIT_QUEUE_SIZE  ; eight FIFO slots per deposit

.segment "CODE"                                        ; deposit routines

;---------------------------------------------------------------------
; FindDeposit - check whether a deposit is on the given tile
; IN:  A = x tile column, X = y tile row
; OUT: carry set = found and X = deposit slot; carry clear = not found
;---------------------------------------------------------------------
.proc FindDeposit
    STA Deposit_find_x                                ; save searched x coordinate
    STX Deposit_find_y                                ; save searched y coordinate
    LDX #$00                                          ; begin with deposit slot zero
searchLoop:
    LDA Deposit_state, X                              ; check whether this slot is occupied
    BPL next                                          ; unplaced slots cannot match
    LDA Deposit_x, X                                  ; compare the deposit's x coordinate
    CMP Deposit_find_x                                ; does it match the requested column?
    BNE next                                          ; no: check the next slot
    LDA Deposit_y, X                                  ; compare the deposit's y coordinate
    CMP Deposit_find_y                                ; does it match the requested row?
    BEQ found                                         ; yes: the deposit was found
next:
    INX                                               ; advance to the next deposit slot
    CPX #MAX_DEPOSITS                                 ; have all deposit slots been checked?
    BNE searchLoop                                    ; no: continue searching
    CLC                                               ; carry clear means no deposit was found
    RTS                                               ; return to caller
found:
    SEC                                               ; carry set means a deposit was found
    RTS                                               ; X still contains its slot
.endproc

;---------------------------------------------------------------------
; InitDeposit - clear all deposit slots and their FIFO metadata
;---------------------------------------------------------------------
.proc InitDeposit
    LDA #$00                                          ; reset value
    STA Deposit_dir                                   ; default new deposits to face right
    LDX #$00                                          ; start at the first deposit slot
initLoop:
    STA Deposit_items, X                              ; clear the queue count
    STA Deposit_queue_head, X                         ; reset the FIFO head
    STA Deposit_state, X                              ; mark the slot as unused
    STA Deposit_x, X                                  ; clear the stored x position
    STA Deposit_y, X                                  ; clear the stored y position
    INX                                               ; advance to the next slot
    CPX #MAX_DEPOSITS                                 ; have all deposits been initialised?
    BNE initLoop                                      ; no: keep clearing slots
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; PositionToAddress - convert Deposit_tile_x/y to a nametable-0 PPU address
; OUT: A = low byte, X = high byte; Y is preserved for QueueTileWrite
;---------------------------------------------------------------------
.proc PositionToAddress
    LDA Deposit_tile_y                                ; load tile row
    LSR A                                             ; divide by two
    LSR A                                             ; divide by four
    LSR A                                             ; divide by eight: nametable address block
    CLC                                               ; clear carry before adding the nametable base
    ADC #>NAMETABLE_0                                 ; calculate high address byte
    TAX                                               ; save high byte in X
    LDA Deposit_tile_y                                ; load tile row again
    AND #%00000111                                    ; keep the row inside the eight-row block
    ASL A                                             ; multiply row by two
    ASL A                                             ; multiply row by four
    ASL A                                             ; multiply row by eight
    ASL A                                             ; multiply row by sixteen
    ASL A                                             ; multiply row by thirty-two
    ORA Deposit_tile_x                                ; add the tile column to get the low byte
    RTS                                               ; A/X now contain the PPU address
.endproc

;---------------------------------------------------------------------
; PlaceDeposit - place a deposit at the supplied tile coordinates
; IN:  A = x tile column, X = y tile row
; OUT: carry clear = placed and X = slot; carry set = placement failed
;---------------------------------------------------------------------
.proc PlaceDeposit
    STA Deposit_tile_x                                ; remember the tile column
    STX Deposit_tile_y                                ; remember the tile row
    LDX #$00                                          ; start searching at slot zero
findFree:
    LDA Deposit_state, X                              ; is this slot already in use?
    BPL found                                         ; bit 7 clear means this slot is free
    INX                                               ; move to the next slot
    CPX #MAX_DEPOSITS                                 ; have all slots been checked?
    BNE findFree                                      ; no: continue searching
    SEC                                               ; carry set means there is no free slot
    RTS                                               ; return without changing anything
found:
    TXA                                               ; save the free slot across the PPU helpers
    PHA                                               ; PositionToAddress and QueueTileWrite may change X
    LDA Deposit_dir                                   ; load the selected placement direction
    AND #DIRECTION_MASK                               ; keep only the direction bits
    CLC                                               ; clear carry before adding the tile base
    ADC #DEPOSIT_TILE_RIGHT                           ; choose the matching deposit tile
    TAY                                               ; QueueTileWrite expects the tile in Y
    JSR PositionToAddress                             ; calculate the PPU address for this tile
    JSR QueueTileWrite                                ; queue the deposit tile write
    BCS queueFull                                     ; if the queue is full, leave the slot unused
    PLA                                               ; retrieve the free slot
    TAX                                               ; X = the deposit slot
    LDA #$00                                          ; clear the queue metadata for this slot
    STA Deposit_items, X                              ; the new deposit starts with an empty queue
    STA Deposit_queue_head, X                         ; the FIFO starts at position zero
    LDA Deposit_tile_x                                ; load the deposit's x coordinate
    STA Deposit_x, X                                  ; store the deposit's x coordinate
    LDA Deposit_tile_y                                ; load the deposit's y coordinate
    STA Deposit_y, X                                  ; store the deposit's y coordinate
    LDA Deposit_dir                                   ; load the selected direction
    AND #DIRECTION_MASK                               ; keep only the direction bits
    ORA #IS_PLACED                                    ; mark the slot as occupied
    STA Deposit_state, X                              ; save the direction and placed flag
    CLC                                               ; carry clear means placement succeeded
    RTS                                               ; return to caller
queueFull:
    PLA                                               ; discard the saved slot
    SEC                                               ; carry set means placement failed
    RTS                                               ; return without changing the slot
.endproc

;---------------------------------------------------------------------
; RotateDeposit - rotate the direction used by the next deposit placement
;---------------------------------------------------------------------
.proc RotateDeposit
    LDA Deposit_dir                                  ; load current direction
    CLC                                               ; clear carry before incrementing
    ADC #$01                                          ; select the next direction
    AND #DIRECTION_MASK                               ; wrap direction three back to zero
    STA Deposit_dir                                  ; save the new direction
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; TakeDepositInput - append an item to a deposit's FIFO queue
; IN:  A = item ID, X = deposit slot (returned by FindDeposit)
; OUT: carry set = item accepted; carry clear = invalid item, unused deposit or full queue
;---------------------------------------------------------------------
.proc TakeDepositInput
    STA incoming_item                                 ; keep the incoming item ID
    STX Deposit_index                                 ; remember which deposit receives the item
    CMP #(ITEM_FOOD + 1)                              ; item IDs run from zero through ITEM_FOOD
    BCS refused                                       ; reject IDs outside the known item range
    LDX Deposit_index                                 ; restore the deposit slot
    LDA Deposit_state, X                              ; check that this deposit is still placed
    BPL refused                                       ; an unused slot cannot accept an item
    LDA Deposit_items, X                              ; check the current queue length
    CMP #DEPOSIT_QUEUE_SIZE                           ; is the queue already at capacity?
    BCS refused                                       ; a full queue refuses the item
    LDA Deposit_queue_head, X                         ; load the current FIFO head
    CLC                                               ; add the queue length to find the FIFO tail
    ADC Deposit_items, X                              ; tail = head + count
    AND #DEPOSIT_QUEUE_MASK                           ; wrap the tail within the eight queue slots
    STA Deposit_queue_offset                          ; save the offset inside this deposit's queue
    TXA                                               ; convert the deposit slot into a queue base offset
    ASL A                                             ; multiply slot index by two
    ASL A                                             ; multiply slot index by four
    ASL A                                             ; multiply slot index by eight
    CLC                                               ; add the FIFO tail offset
    ADC Deposit_queue_offset                          ; A = deposit slot * 8 + tail
    TAX                                               ; X now indexes the shared queue array
    LDA incoming_item                                 ; reload the item that the worker is dropping off
    STA Deposit_queue, X                              ; append it at the FIFO tail
    LDX Deposit_index                                 ; restore the deposit slot
    INC Deposit_items, X                              ; increment the number of queued items
    SEC                                               ; carry set tells the worker the item was accepted
    RTS                                               ; return to caller
refused:
    CLC                                               ; carry clear tells the worker to keep the item
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; UpdateDeposit - try to output the oldest queued item from every deposit
; Call once per frame from the main loop, not from the NMI
;---------------------------------------------------------------------
.proc UpdateDeposit
    LDA #$00                                          ; start with deposit slot zero
    STA Deposit_index                                 ; store the loop index
updateLoop:
    LDX Deposit_index                                 ; load the current deposit slot
    LDA Deposit_state, X                              ; is this deposit placed?
    BPL nextDeposit                                   ; no: skip unused slots
    LDA Deposit_items, X                              ; does this deposit have a queued item?
    BEQ nextDeposit                                   ; no: nothing to output this frame
    LDA Deposit_queue_head, X                         ; load the oldest item's queue position
    STA Deposit_queue_offset                          ; save that offset before calculating the base
    TXA                                               ; convert deposit slot into its queue base offset
    ASL A                                             ; multiply slot index by two
    ASL A                                             ; multiply slot index by four
    ASL A                                             ; multiply slot index by eight
    CLC                                               ; add the head offset
    ADC Deposit_queue_offset                          ; A = deposit slot * 8 + head
    TAX                                               ; X now indexes the shared queue array
    LDA Deposit_queue, X                              ; load the oldest item in FIFO order
    TAY                                               ; TrySpawnQueuedItem expects the item ID in Y
    LDX Deposit_index                                 ; restore the deposit slot
    JSR TrySpawnQueuedItem                            ; attempt to put the item on its output conveyor
    BCS nextDeposit                                   ; failure: leave the item at the head and retry next frame
    LDX Deposit_index                                 ; restore the deposit slot after SpawnItem changed X
    INC Deposit_queue_head, X                         ; advance the FIFO head after a successful spawn
    LDA Deposit_queue_head, X                         ; load the advanced head position
    AND #DEPOSIT_QUEUE_MASK                           ; wrap it around the eight queue slots
    STA Deposit_queue_head, X                         ; save the new head position
    DEC Deposit_items, X                              ; one item has now left the deposit
nextDeposit:
    INC Deposit_index                                 ; move to the next deposit slot
    LDA Deposit_index                                 ; check the loop index
    CMP #MAX_DEPOSITS                                 ; have all deposits been updated?
    BNE updateLoop                                    ; no: update the next deposit
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; TrySpawnQueuedItem - try to spawn one item on the conveyor in front
; IN: X = deposit slot, Y = item ID
; OUT: carry clear = spawned; carry set = no conveyor or SpawnItem refused
;---------------------------------------------------------------------
.proc TrySpawnQueuedItem
    STY Deposit_out_item                              ; keep the item ID safe while finding the conveyor
    LDA Deposit_state, X                              ; load this deposit's direction
    AND #DIRECTION_MASK                               ; keep only the direction bits
    TAY                                               ; use direction as lookup-table index
    LDA Deposit_x, X                                  ; load deposit x coordinate
    CLC                                               ; clear carry before adding the output step
    ADC DepositOutDx, Y                               ; calculate the conveyor x coordinate
    STA Deposit_out_x                                 ; save output x coordinate
    LDA Deposit_y, X                                  ; load deposit y coordinate
    CLC                                               ; clear carry before adding the output step
    ADC DepositOutDy, Y                               ; calculate the conveyor y coordinate
    STA Deposit_out_y                                 ; save output y coordinate
    LDA Deposit_out_x                                 ; check the tile in front of the deposit
    LDX Deposit_out_y                                 ; X = output y coordinate
    JSR FindConveyor                                  ; is there a conveyor at that position?
    BCC noConveyor                                    ; no: retain the queued item
    LDA Deposit_out_x                                 ; load output conveyor x coordinate
    LDX Deposit_out_y                                 ; load output conveyor y coordinate
    LDY Deposit_out_item                              ; load the item ID
    JSR SpawnItem                                     ; carry clear = spawned, carry set = refused
    RTS                                               ; return SpawnItem's carry result
noConveyor:
    SEC                                               ; carry set means the item could not be spawned
    RTS                                               ; return to UpdateDeposit
.endproc

;----------------------------------------------------------------------
; RemoveDeposit - remove the deposit at the supplied tile coordinates
; IN: A = x tile column, X = y tile row
; OUT: carry clear = removed; carry set = no deposit or PPU queue full
;----------------------------------------------------------------------
.proc RemoveDeposit
    STA Deposit_tile_x                                ; remember the tile column
    STX Deposit_tile_y                                ; remember the tile row
    JSR FindDeposit                                   ; find the deposit on this tile
    BCC noDeposit                                     ; no deposit was found
    STX Deposit_index                                 ; remember its slot for ResetDeposit
    LDY #EMPTY_TILE                                   ; queue the empty tile
    JSR PositionToAddress                             ; calculate its PPU address
    JSR QueueTileWrite                                ; queue the tile removal
    BCS noDeposit                                     ; queue full: keep the deposit unchanged
    JSR ResetDeposit                                  ; clear its queue and release its slot
    CLC                                               ; carry clear means removal succeeded
    RTS                                               ; return to caller
noDeposit:
    SEC                                               ; carry set means removal failed
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ResetDeposit - clear the data belonging to the slot in Deposit_index
;---------------------------------------------------------------------
.proc ResetDeposit
    LDY Deposit_index                                 ; load the deposit slot
    LDA #$00                                          ; reset value
    STA Deposit_items, Y                              ; discard all queued items
    STA Deposit_queue_head, Y                         ; reset the FIFO head
    STA Deposit_state, Y                              ; mark the slot as unused
    LDA #$FF                                          ; unused position marker
    STA Deposit_x, Y                                  ; clear x coordinate
    STA Deposit_y, Y                                  ; clear y coordinate
    RTS                                               ; return to caller
.endproc
