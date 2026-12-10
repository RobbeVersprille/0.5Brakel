.import RandomByte
.import QueueTileWrite, QueueHasRoom ; PPU write queue (ppuqueue.asm): the NMI sends what we queue
.import temp


.include "constants.asm"

.export InitResourceNodes, PlaceResourceNodes


.segment "BSS"
    ;; Memory for resource
    ; Byte 0: pos x (top left)
    ; Byte 1: pos y (top left)
    ; Byte 2: resource type
    ResourceNodeTable: .res (RESOURCE_NODE_MEMORY_SIZE*RESOURCE_NODES_ALLOWED)

.segment "CODE"

.proc InitResourceNodes
    LDX #$00

@loop:  
    ; Calc offset in storage and put it in Y register
    TXA
    ASL
    STA temp + 6
    TXA
    CLC
    ADC temp + 6
    TAY 

    ; Get random x pos
    JSR GetXPos
    STA ResourceNodeTable, Y

    ; Get random y pos
    JSR GetYPos
    INY
    STA ResourceNodeTable, Y

    ; Get Resource type
    CPX #$03
    BCC @fixedType  ; first 3 are fixed

    JSR GetResourceType ; Afther that the node types are random
    JMP @storeType

@fixedType:
    TXA 

@storeType:
    INY
    STA ResourceNodeTable, Y    ; Store the resource type

    INX
    CPX #RESOURCE_NODES_ALLOWED ; check if all nodes have been initialised
    BNE @loop
    JMP PlaceResourceNodes
.endproc

.proc PlaceResourceNodes
    LDA #$00
    STA temp + 8

@loop:
    ;; calc the offset (* 3 => node size)
    LDA temp + 8
    ASL
    CLC
    ADC temp + 8
    TAY

    ;; Get x pos and multiply by 2 to fit to grid
    LDA ResourceNodeTable, Y
    ASL
    TAX

    ;; Get Y pos and multiply by 2 to fit to grid 
    INY
    LDA ResourceNodeTable, Y
    ASL
    TAY

    JSR PositionToAddress    ; Calc PPU-adres

    ; Save PPU_addres
    STA temp
    STX temp + 1

    ; Get tile index
    JSR GetTopLeftResourceTile                  ; expects temp + 8 to have the current resource node index
    STY temp + 7
    LDA temp
    LDX temp + 1
    JSR WriteToPPU

    ; BOTTOM_LEFT (+32)
    INC temp + 7
    LDA temp
    CLC
    ADC #$20
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU


    ; TOP_RIGHT (+1)
    INC temp + 7
    LDA temp
    CLC
    ADC #$01
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU


    ; BOTTOM_RIGHT (+33)
    INC temp + 7
    LDA temp
    CLC
    ADC #$21
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU

    
    ;; Increment the index
    INC temp + 8
    LDA temp + 8
    CMP #RESOURCE_NODES_ALLOWED
    BCC @loop

    RTS
.endproc

.proc WriteToPPU
    STX PPU_ADDR
    STA PPU_ADDR
    STY PPU_DATA
    RTS
.endproc

.proc GetTopLeftResourceTile
    LDA temp + 8
    ASL
    CLC
    ADC temp + 8
    ADC #$02                    ; Go to offset where resource index is stored
    TAY

    LDA ResourceNodeTable, Y    ; Get the current resource index   
    ASL
    ASL
    ADC #TREE_TRUNK_TOP_LEFT
    TAY
    RTS
.endproc


; OUT: A = low byte, X = high byte of its PPU address
; IN: X => xpos, Y => ypos
.proc PositionToAddress
    STX temp + 9

    ; High byte = $20 + (Y / 8)
    TYA
    LSR
    LSR
    LSR
    CLC
    ADC #>NAMETABLE_0
    TAX

    ; Low byte = (Y & 7) * 32 + X
    TYA
    AND #%00000111
    ASL
    ASL
    ASL
    ASL
    ASL
    STA temp + 10

    LDA temp + 9
    ORA temp + 10

    RTS
.endproc

; Put random value between [0 and 3] in A
.proc GetResourceType
@retry:
    JSR RandomByte
    AND #%00000011
    CMP #$03
    BEQ @retry
    RTS
.endproc

; Put random value between [min and max] in A
.proc GetXPos
@retry:
    JSR RandomByte
    SEC
    SBC #1
    CMP #RESOURCE_MIN_X
    BCC @retry
    CMP #RESOURCE_MAX_X
    BCS @retry
    RTS
.endproc

; Put random value between [min and max] in A
.proc GetYPos
@retry:
    JSR RandomByte
    SEC
    SBC #1
    CMP #RESOURCE_MIN_Y
    BCC @retry
    CMP #RESOURCE_MAX_Y
    BCS @retry
    RTS
.endproc


