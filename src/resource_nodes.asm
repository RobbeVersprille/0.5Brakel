.import RandomByte

.include "constants.asm"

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
        ; 1. Get random X
        JSR GetXPos
        ; Controleer X bounds
        ; Indien ongeldig: opnieuw genereren

        ; 2. Get random Y
        JSR GetYPos
        ; Controleer Y bounds
        ; Indien ongeldig: opnieuw genereren

        ; 3. Bepaal resource type
        CPX #$03
        BCC @fixedType

        ; Random resource type
        JSR RandomByte
        ; Check random = valid type keep first 2 bits and check if it is != 00000011
        JMP @storeType

    @fixedType:
        TXA

    @storeType:
        ; SAVE

        INX
        CPX #RESOURCE_NODES_ALLOWED
        BNE @loop

    RTS
.endproc

.proc GetYPos
rts
.endproc

.proc GetXPos
rts
.endproc