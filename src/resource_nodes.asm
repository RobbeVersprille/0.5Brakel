.import RandomByte
.import temp


.include "constants.asm"

.export ResourceNodeTable
.export InitResourceNodes, PlaceResourceNodes, FindResourceNode
.export selected_resource_index


.segment "BSS"
    ;; Memory for resource
    ; Byte 0: pos x (top left)
    ; Byte 1: pos y (top left)
    ; Byte 2: resource type
    ResourceNodeTable: .res (RESOURCE_NODE_MEMORY_SIZE*RESOURCE_NODES_ALLOWED)
    selected_resource_index: .res 1   ; The index of the selected resource 


.segment "CODE"

    ResourcePalette:
        .byte BG_PAL_4              ; type 0 (wheat)  = palette 4
        .byte BG_PAL_4              ; type 1 (tree) = palette 4
        .byte BG_PAL_1              ; type 2 (rock)  = palette 3


.proc InitResourceNodes
    LDA #$FF
    STA selected_resource_index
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

;---------------------------------------------------------------------
; FindResourceNode - is there a resource node on this tile?
; The table stores the top left position in 2x2 metatile units (tile / 2),
; so the tile coordinates are divided by 2 before comparing.
; IN:  A = x (tile column), X = y (tile row)
; OUT: carry set = yes, X = node index (0 - RESOURCE_NODES_ALLOWED-1), Y = table offset (index * 3)
;      carry clear = no (X and Y are clobbered)
; Uses: temp + 3 (x / 2), temp + 4 (y / 2)
;---------------------------------------------------------------------
.proc FindResourceNode
    LSR                         ; tile x / 2 = metatile x
    STA temp + 3                ; store metatile x
    TXA                         ; A = tile y
    LSR                         ; tile y / 2 = metatile y
    STA temp + 4                ; store metatile y

    LDX #$00                    ; X = node index
    LDY #$00                    ; Y = offset into the table (index * 3)
@loop:
    LDA ResourceNodeTable, Y    ; byte 0: node x
    CMP temp + 3                ; same metatile column?
    BNE @next                   ; no, try the next node
    LDA ResourceNodeTable + 1, Y ; byte 1: node y
    CMP temp + 4                ; same metatile row?
    BEQ @found                  ; yes, hit
@next:
    INY                         ; skip byte 0 (x)
    INY                         ; skip byte 1 (y)
    INY                         ; skip byte 2 (type)
    INX                         ; next node index
    CPX #RESOURCE_NODES_ALLOWED ; past the last node?
    BCC @loop                   ; no, check the next node
    CLC                         ; no node on this tile
    RTS                         ; return with carry clear
@found:
    SEC                         ; node found
    RTS                         ; return with carry set, X = index, Y = offset
.endproc
; Set the pallet of the resource node in temp + 8. Reads the current attribute-byte from PPU,
; Only changes bits in its quadrant.
; IN  : temp + 8 = node-index
; Uses: temp + 3 (tile x), temp + 4 (tile y), temp + 5 (palette), temp + 6 (tmp / masker)
.proc SetResourcePalette
    LDA temp + 8                ; node-index
    ASL                         ; * 2
    CLC                         ; clear carry 
    ADC temp + 8                ; * 3 = offset in tabel
    TAY                         ; Y = offset

    LDA ResourceNodeTable, Y    ; byte 0: x (top left)
    ASL                         ; * 2 = tile x
    STA temp + 3                ; store tile x
    
    INY                         ; inc to byte 1
    LDA ResourceNodeTable, Y    ; y (top left)
    ASL                         ; * 2 = tile y 
    STA temp + 4                ; store tile y
    
    INY                         ; inc to byte 2
    LDA ResourceNodeTable, Y    ; resource type
    TAX                         ; X = type
    LDA ResourcePalette, X      ; palette-value 0-3
    STA temp + 5                ; stotre palette

    ; byte-index = (y/4)*8 + (x/4)
    LDA temp + 4                ; tile y
    LSR                         ; y / 2
    LSR                         ; y / 4
    ASL                         ; * 2
    ASL                         ; * 4
    ASL                         ; * 8
    STA temp + 6                ; store the row offset
    LDA temp + 3                ; tile x
    LSR                         ; x / 2
    LSR                         ; x / 4
    CLC                         ; carry leeg voor ADC
    ADC temp + 6                ; add row offset => index 0-63
    PHA                         ; save index to stack

    ; quadrant = ((y/2)&1)*2 + ((x/2)&1)
    LDA temp + 4                ; tile y
    LSR                         ; y / 2
    AND #$01                    ; only first bit
    ASL                         ; * 2 => 0 or 2
    STA temp + 6                ; save temp
    LDA temp + 3                ; tile x
    LSR                         ; x / 2
    AND #$01                    ; only first bit
    ORA temp + 6                ; quadrant 0-3
    TAY                         ; transfer A to Y (amount of shifts to be done)

    LDA #%00000011              ; Mask of quadrant 1
    STA temp + 6                ; Copy to temp
@shiftLoop:
    CPY #$00                    ; Finished shifting?
    BEQ @shifted                ; yes
    ASL temp + 5                ; * 2 => shift pallet 1 bits left
    ASL temp + 5                ; * 2 => shift pallet 1 bits left
    ASL temp + 6                ; * 2 => shift mask 1 bits left
    ASL temp + 6                ; * 2 => shift mask 1 bits left
    DEY                         ; Dec the loop counter
    JMP @shiftLoop              ; repeat
@shifted:
    LDA temp + 6                ; Load the mask
    EOR #$FF                    ; Invert mask
    STA temp + 6                ; save inverted mask
    PLA                         ; pop the index from the stack
    TAX                         ; transfer index to X

   ; read the current attribute byte from the PPU
    BIT PPU_STATUS              ; reset address latch
    LDA #>ATTRIBUTE_0           ; high byte = $23
    STA PPU_ADDR                ; first address write
    TXA                         ; A = index
    CLC                         ; clear carry before ADC
    ADC #<ATTRIBUTE_0           ; low byte = $C0 + index
    STA PPU_ADDR                ; second address write
    LDA PPU_DATA                ; dummy read (nametable reads are buffered)
    LDA PPU_DATA                ; real value
    AND temp + 6                ; clear our quadrant, the other 3 stay untouched
    ORA temp + 5                ; put the node palette in our quadrant
    TAY                         ; Y = new attribute byte

    ; write the new attribute byte back (the read advanced the address)
    BIT PPU_STATUS              ; reset address latch
    LDA #>ATTRIBUTE_0           ; high byte = $23
    STA PPU_ADDR                ; first address write
    TXA                         ; A = index
    CLC                         ; clear carry before ADC
    ADC #<ATTRIBUTE_0           ; low byte = $C0 + index
    STA PPU_ADDR                ; second address write
    STY PPU_DATA                ; write the attribute byte
    RTS                         ; Return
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

    JSR PositionToAddress    ; Calculate PPU-adres

    ; Save PPU_addres
    STA temp
    STX temp + 1

    ; Get tile index
    JSR GetTopLeftResourceTile                  ; expects temp + 8 to have the current resource node index
    STY temp + 7
    LDA temp
    LDX temp + 1
    JSR WriteToPPU

    ; BOTTOM_LEFT (+ #$20)
    INC temp + 7
    LDA temp
    CLC
    ADC #$20
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU


    ; TOP_RIGHT (+ #$01)
    INC temp + 7
    LDA temp
    CLC
    ADC #$01
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU


    ; BOTTOM_RIGHT (+ #$21)
    INC temp + 7
    LDA temp
    CLC
    ADC #$21
    LDX temp + 1
    LDY temp + 7
    JSR WriteToPPU

    JSR SetResourcePalette      ; palette van de node in temp + 8 zetten

    ;; Increment the index
    INC temp + 8
    LDA temp + 8
    CMP #RESOURCE_NODES_ALLOWED
    BCC @loop

    RTS                         ; Return
.endproc

; Write the tile data to ppu
; IN A = low byte, X = high byte of its PPU address
; Y = Tile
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
    ADC #WHEAT_FIELD_TOP_LEFT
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


