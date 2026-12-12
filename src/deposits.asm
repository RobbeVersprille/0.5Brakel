.include "constants.asm"                               ; shared game constants

.import QueueTileWrite                                 ; queue a tile update for the NMI
.import SpawnItem                                      ; put an item on a conveyor
.import FindConveyor                                   ; check the conveyor in front of a deposit

.export InitDeposit, UpdateDeposit                                                  ; initialise and update deposits
.export PlaceDeposit, RotateDeposit                                                 ; placement
.export FindDeposit, GetDepositCoordsByIndex, GetDepositResourceByIndex             ; search and retrieve
.export RemoveDeposit, TakeDepositInput                                             ; removal and worker input
.exportzp deposit_dir                                                               ; current placement direction

DIRECTION_MASK = %00000011                             ; two bits store one of four directions
IS_PLACED = %10000000                                  ; bit 7 means this deposit slot is in use

DepositOutDx:                                          ; x step for right, down, left and up
    .byte $01, $00, $FF, $00                           ; one tile in the selected direction
DepositOutDy:                                          ; y step for right, down, left and up
    .byte $00, $01, $00, $FF                           ; one tile in the selected direction

.segment "ZEROPAGE"                                    ; frequently used deposit variables

deposit_dir: .res 1                                    ; direction for the next deposit placement

.segment "BSS"                                         ; persistent deposit data

; Temporary deposit variables
deposit_index: .res 1                                  ; current deposit slot
deposit_tile_x: .res 1                                 ; tile column used by place/remove
deposit_tile_y: .res 1                                 ; tile row used by place/remove
deposit_new_resource: .res 1                           ; resource node assigned to the new deposit
deposit_find_x: .res 1                                 ; x coordinate searched by FindDeposit
deposit_find_y: .res 1                                 ; y coordinate searched by FindDeposit
deposit_out_x: .res 1                                  ; output conveyor column
deposit_out_y: .res 1                                  ; output conveyor row
deposit_out_item: .res 1                               ; item being spawned
incoming_item: .res 1                                  ; item received from a worker
deposit_queue_offset: .res 1                           ; offset inside one deposit's queue

; Persistent deposit data
deposit_queue_head: .res MAX_DEPOSITS                  ; oldest item in each deposit queue
deposit_items: .res MAX_DEPOSITS                       ; number of queued items in each deposit
deposit_x: .res MAX_DEPOSITS                           ; x position of each deposit
deposit_y: .res MAX_DEPOSITS                           ; y position of each deposit
deposit_state: .res MAX_DEPOSITS                       ; placed flag and direction for each deposit
deposit_resource_slot: .res MAX_DEPOSITS               ; resource slot for each deposit
deposit_queue: .res MAX_DEPOSITS * DEPOSIT_QUEUE_SIZE  ; eight FIFO slots per deposit

.segment "CODE"                                        ; deposit routines

;---------------------------------------------------------------------
; FindDeposit - check whether a deposit is on the given tile
; IN:  A = x tile column, X = y tile row
; OUT: carry set = found and X = deposit slot; carry clear = not found
;---------------------------------------------------------------------
.proc FindDeposit
    STA deposit_find_x                                ; save searched x coordinate
    STX deposit_find_y                                ; save searched y coordinate
    LDX #$00                                          ; begin with deposit slot zero
searchLoop:
    LDA deposit_state, X                              ; check whether this slot is occupied
    BPL next                                          ; unplaced slots cannot match
    LDA deposit_x, X                                  ; compare the deposit's x coordinate
    CMP deposit_find_x                                ; does it match the requested column?
    BNE next                                          ; no: check the next slot
    LDA deposit_y, X                                  ; compare the deposit's y coordinate
    CMP deposit_find_y                                ; does it match the requested row?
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
; GetDepositCoordsByIndex - retrieve the coordinates of a deposit by its index
; IN:  X = deposit slot
; OUT: A = x coordinate, X = y coordinate
;---------------------------------------------------------------------
.proc GetDepositCoordsByIndex
    TXY                 ; Y = deposit slot index

    LDA deposit_y, Y    ; A = y coordinate
    TAX                 ; X = y coordinate
    LDA deposit_x, Y    ; A = x coordinate
    
    RTS
.endproc

;---------------------------------------------------------------------
; GetDepositResourceByIndex - retrieve the resource slot of a deposit by its index
; IN:  X = deposit slot
; OUT: A = resource slot
;---------------------------------------------------------------------
.proc GetDepositResourceByIndex
    LDA deposit_resource_slot, X    ; A = resource slot
    RTS

;---------------------------------------------------------------------
; InitDeposit - clear all deposit slots and their FIFO metadata
;---------------------------------------------------------------------
.proc InitDeposit
    LDA #$00                                          ; reset value
    STA deposit_dir                                   ; default new deposits to face right
    LDX #$00                                          ; start at the first deposit slot
initLoop:
    STA deposit_items, X                              ; clear the queue count
    STA deposit_queue_head, X                         ; reset the FIFO head
    STA deposit_state, X                              ; mark the slot as unused
    STA deposit_x, X                                  ; clear the stored x position
    STA deposit_y, X                                  ; clear the stored y position
    STA deposit_resource_slot, X                      ; clear the resource slot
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
    LDA deposit_tile_y                                ; load tile row
    LSR A                                             ; divide by two
    LSR A                                             ; divide by four
    LSR A                                             ; divide by eight: nametable address block
    CLC                                               ; clear carry before adding the nametable base
    ADC #>NAMETABLE_0                                 ; calculate high address byte
    TAX                                               ; save high byte in X
    LDA deposit_tile_y                                ; load tile row again
    AND #%00000111                                    ; keep the row inside the eight-row block
    ASL A                                             ; multiply row by two
    ASL A                                             ; multiply row by four
    ASL A                                             ; multiply row by eight
    ASL A                                             ; multiply row by sixteen
    ASL A                                             ; multiply row by thirty-two
    ORA deposit_tile_x                                ; add the tile column to get the low byte
    RTS                                               ; A/X now contain the PPU address
.endproc

;---------------------------------------------------------------------
; PlaceDeposit - place a deposit at the supplied tile coordinates
; IN:  A = x tile column, X = y tile row, Y = resource slot to use for this deposit
; OUT: carry clear = placed and X = slot; carry set = placement failed
;---------------------------------------------------------------------
.proc PlaceDeposit
    STA deposit_tile_x                                ; remember the tile column
    STX deposit_tile_y                                ; remember the tile row
    STY deposit_new_resource                          ; remember the resource slot for this deposit

    LDX #$00                                          ; start searching at slot zero
findFree:
    LDA deposit_state, X                              ; is this slot already in use?
    BPL found                                         ; bit 7 clear means this slot is free

    INX                                               ; move to the next slot
    CPX #MAX_DEPOSITS                                 ; have all slots been checked?
    BNE findFree                                      ; no: continue searching

    SEC                                               ; carry set means there is no free slot
    RTS                                               ; return without changing anything
found:
    TXA                                               ; save the free slot across the PPU helpers
    PHA                                               ; PositionToAddress and QueueTileWrite may change X

    LDA deposit_dir                                   ; load the selected placement direction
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
    STA deposit_items, X                              ; the new deposit starts with an empty queue
    STA deposit_queue_head, X                         ; the FIFO starts at position zero

    LDA deposit_tile_x                                ; load the deposit's x coordinate
    STA deposit_x, X                                  ; store the deposit's x coordinate
    LDA deposit_tile_y                                ; load the deposit's y coordinate
    STA deposit_y, X                                  ; store the deposit's y coordinate

    LDA deposit_new_resource                          ; load the resource slot for this deposit
    STA deposit_resource_slot, X                      ; store the resource slot for this deposit

    LDA deposit_dir                                   ; load the selected direction
    AND #DIRECTION_MASK                               ; keep only the direction bits
    ORA #IS_PLACED                                    ; mark the slot as occupied
    STA deposit_state, X                              ; save the direction and placed flag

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
    LDA deposit_dir                                  ; load current direction
    CLC                                               ; clear carry before incrementing
    ADC #$01                                          ; select the next direction
    AND #DIRECTION_MASK                               ; wrap direction three back to zero
    STA deposit_dir                                  ; save the new direction
    RTS                                               ; return to caller
.endproc

;---------------------------------------------------------------------
; TakeDepositInput - append an item to a deposit's FIFO queue
; IN:  A = item ID, X = deposit slot (returned by FindDeposit)
; OUT: carry set = item accepted; carry clear = invalid item, unused deposit or full queue
;---------------------------------------------------------------------
.proc TakeDepositInput
    STA incoming_item                                 ; keep the incoming item ID
    STX deposit_index                                 ; remember which deposit receives the item
    CMP #(ITEM_FOOD + 1)                              ; item IDs run from zero through ITEM_FOOD
    BCS refused                                       ; reject IDs outside the known item range
    LDX deposit_index                                 ; restore the deposit slot
    LDA deposit_state, X                              ; check that this deposit is still placed
    BPL refused                                       ; an unused slot cannot accept an item
    LDA deposit_items, X                              ; check the current queue length
    CMP #DEPOSIT_QUEUE_SIZE                           ; is the queue already at capacity?
    BCS refused                                       ; a full queue refuses the item
    LDA deposit_queue_head, X                         ; load the current FIFO head
    CLC                                               ; add the queue length to find the FIFO tail
    ADC deposit_items, X                              ; tail = head + count
    AND #DEPOSIT_QUEUE_MASK                           ; wrap the tail within the eight queue slots
    STA deposit_queue_offset                          ; save the offset inside this deposit's queue
    TXA                                               ; convert the deposit slot into a queue base offset
    ASL A                                             ; multiply slot index by two
    ASL A                                             ; multiply slot index by four
    ASL A                                             ; multiply slot index by eight
    CLC                                               ; add the FIFO tail offset
    ADC deposit_queue_offset                          ; A = deposit slot * 8 + tail
    TAX                                               ; X now indexes the shared queue array
    LDA incoming_item                                 ; reload the item that the worker is dropping off
    STA deposit_queue, X                              ; append it at the FIFO tail
    LDX deposit_index                                 ; restore the deposit slot
    INC deposit_items, X                              ; increment the number of queued items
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
    STA deposit_index                                 ; store the loop index
updateLoop:
    LDX deposit_index                                 ; load the current deposit slot
    LDA deposit_state, X                              ; is this deposit placed?
    BPL nextDeposit                                   ; no: skip unused slots
    LDA deposit_items, X                              ; does this deposit have a queued item?
    BEQ nextDeposit                                   ; no: nothing to output this frame
    LDA deposit_queue_head, X                         ; load the oldest item's queue position
    STA deposit_queue_offset                          ; save that offset before calculating the base
    TXA                                               ; convert deposit slot into its queue base offset
    ASL A                                             ; multiply slot index by two
    ASL A                                             ; multiply slot index by four
    ASL A                                             ; multiply slot index by eight
    CLC                                               ; add the head offset
    ADC deposit_queue_offset                          ; A = deposit slot * 8 + head
    TAX                                               ; X now indexes the shared queue array
    LDA deposit_queue, X                              ; load the oldest item in FIFO order
    TAY                                               ; TrySpawnQueuedItem expects the item ID in Y
    LDX deposit_index                                 ; restore the deposit slot
    JSR TrySpawnQueuedItem                            ; attempt to put the item on its output conveyor
    BCS nextDeposit                                   ; failure: leave the item at the head and retry next frame
    LDX deposit_index                                 ; restore the deposit slot after SpawnItem changed X
    INC deposit_queue_head, X                         ; advance the FIFO head after a successful spawn
    LDA deposit_queue_head, X                         ; load the advanced head position
    AND #DEPOSIT_QUEUE_MASK                           ; wrap it around the eight queue slots
    STA deposit_queue_head, X                         ; save the new head position
    DEC deposit_items, X                              ; one item has now left the deposit
nextDeposit:
    INC deposit_index                                 ; move to the next deposit slot
    LDA deposit_index                                 ; check the loop index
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
    STY deposit_out_item                              ; keep the item ID safe while finding the conveyor
    LDA deposit_state, X                              ; load this deposit's direction
    AND #DIRECTION_MASK                               ; keep only the direction bits
    TAY                                               ; use direction as lookup-table index
    LDA deposit_x, X                                  ; load deposit x coordinate
    CLC                                               ; clear carry before adding the output step
    ADC DepositOutDx, Y                               ; calculate the conveyor x coordinate
    STA deposit_out_x                                 ; save output x coordinate
    LDA deposit_y, X                                  ; load deposit y coordinate
    CLC                                               ; clear carry before adding the output step
    ADC DepositOutDy, Y                               ; calculate the conveyor y coordinate
    STA deposit_out_y                                 ; save output y coordinate
    LDA deposit_out_x                                 ; check the tile in front of the deposit
    LDX deposit_out_y                                 ; X = output y coordinate
    JSR FindConveyor                                  ; is there a conveyor at that position?
    BCC noConveyor                                    ; no: retain the queued item
    LDA deposit_out_x                                 ; load output conveyor x coordinate
    LDX deposit_out_y                                 ; load output conveyor y coordinate
    LDY deposit_out_item                              ; load the item ID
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
    STA deposit_tile_x                                ; remember the tile column
    STX deposit_tile_y                                ; remember the tile row
    JSR FindDeposit                                   ; find the deposit on this tile
    BCC noDeposit                                     ; no deposit was found
    STX deposit_index                                 ; remember its slot for ResetDeposit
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
    LDY deposit_index                                 ; load the deposit slot
    LDA #$00                                          ; reset value
    STA deposit_items, Y                              ; discard all queued items
    STA deposit_queue_head, Y                         ; reset the FIFO head
    STA deposit_state, Y                              ; mark the slot as unused
    LDA #$FF                                          ; unused position marker
    STA deposit_x, Y                                  ; clear x coordinate
    STA deposit_y, Y                                  ; clear y coordinate
    RTS                                               ; return to caller
.endproc
