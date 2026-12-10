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

    ResourcePalette:
        .byte BG_PAL_4              ; type 0 (tree)  = palette 4
        .byte BG_PAL_4              ; type 1 (wheat) = palette 4
        .byte BG_PAL_1              ; type 2 (rock)  = palette 3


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

; SetResourcePalette
; Zet het palette van één resource node. Leest de huidige attribute-byte uit de PPU,
; verandert enkel de 2 bits van onze quadrant en schrijft de byte terug.
; IN  : temp + 8 = node-index
; OUT : niets (A, X, Y zijn kapot)
; Gebruikt: temp + 3 (tile x), temp + 4 (tile y), temp + 5 (palette), temp + 6 (tmp / masker)
; Rendering moet uit staan. Zet daarna de scroll opnieuw.
.proc SetResourcePalette
    LDA temp + 8                ; node-index
    ASL                         ; * 2
    CLC                         ; carry leeg voor ADC
    ADC temp + 8                ; * 3 = offset in de tabel
    TAY                         ; Y = offset

    LDA ResourceNodeTable, Y    ; byte 0: x (top left)
    ASL                         ; * 2 = tile x (even)
    STA temp + 3                ; bewaar tile x
    INY                         ; naar byte 1
    LDA ResourceNodeTable, Y    ; y (top left)
    ASL                         ; * 2 = tile y (even)
    STA temp + 4                ; bewaar tile y
    INY                         ; naar byte 2
    LDA ResourceNodeTable, Y    ; resource type
    TAX                         ; X = type
    LDA ResourcePalette, X      ; palette-waarde 0-3
    STA temp + 5                ; bewaar palette

    ; byte-index = (y/4)*8 + (x/4)
    LDA temp + 4                ; tile y
    LSR                         ; y / 2
    LSR                         ; y / 4
    ASL                         ; * 2
    ASL                         ; * 4
    ASL                         ; * 8
    STA temp + 6                ; rij-offset
    LDA temp + 3                ; tile x
    LSR                         ; x / 2
    LSR                         ; x / 4
    CLC                         ; carry leeg voor ADC
    ADC temp + 6                ; index 0-63
    PHA                         ; bewaar index op de stack

    ; quadrant = ((y>>1)&1)*2 + ((x>>1)&1)
    LDA temp + 4                ; tile y
    LSR                         ; y / 2
    AND #$01                    ; enkel de onderste bit
    ASL                         ; 0 of 2
    STA temp + 6                ; tijdelijk
    LDA temp + 3                ; tile x
    LSR                         ; x / 2
    AND #$01                    ; 0 of 1
    ORA temp + 6                ; quadrant 0-3
    TAY                         ; Y = aantal keer 2 bits schuiven

    LDA #%00000011              ; masker voor 1 quadrant
    STA temp + 6                ; werkkopie
@shiftLoop:
    CPY #$00                    ; klaar met schuiven?
    BEQ @shifted                ; ja
    ASL temp + 5                ; palette 2 bits op
    ASL temp + 5
    ASL temp + 6                ; masker 2 bits op
    ASL temp + 6
    DEY                         ; een quadrant minder
    JMP @shiftLoop              ; herhaal
@shifted:
    LDA temp + 6                ; masker van onze quadrant
    EOR #$FF                    ; omdraaien tot wis-masker
    STA temp + 6                ; bewaar wis-masker
    PLA                         ; index terug van de stack
    TAX                         ; X = index (blijft bewaard tot het einde)

    ; --- huidige attribute-byte uit de PPU lezen ---
    BIT PPU_STATUS              ; reset address latch
    LDA #>ATTRIBUTE_0           ; high byte = $23
    STA PPU_ADDR                ; eerste address write
    TXA                         ; A = index
    CLC                         ; carry leeg voor ADC
    ADC #<ATTRIBUTE_0           ; low byte = $C0 + index
    STA PPU_ADDR                ; tweede address write
    LDA PPU_DATA                ; dummy read (nametable-reads zijn gebufferd)
    LDA PPU_DATA                ; echte waarde
    AND temp + 6                ; wis onze quadrant, de andere 3 blijven staan
    ORA temp + 5                ; zet het node-palette in onze quadrant
    TAY                         ; Y = nieuwe attribute-byte

    ; --- terugschrijven (het adres is door het lezen opgeschoven) ---
    BIT PPU_STATUS              ; reset address latch
    LDA #>ATTRIBUTE_0           ; high byte = $23
    STA PPU_ADDR                ; eerste address write
    TXA                         ; A = index
    CLC                         ; carry leeg voor ADC
    ADC #<ATTRIBUTE_0           ; low byte = $C0 + index
    STA PPU_ADDR                ; tweede address write
    STY PPU_DATA                ; schrijf de attribute-byte
    RTS                         ; klaar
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

    JSR SetResourcePalette      ; palette van de node in temp + 8 zetten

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


