; ---------------------------------------------------------------------
; Palette data and CHR-ROM tiles
; ---------------------------------------------------------------------
.setcpu "6502"                        ; target CPU of this file

.export PaletteData                   ; make visible to other files

; Colours and the animated sub-palette
COL_BACKDROP = $1A                         ; shared backdrop colour

CONVEYOR_DARK     = $00                    ; dark grey
CONVEYOR_LIGHT    = $10                    ; light grey
CONVEYOR_BLACK    = $0F                    ; black

;TODO RENAME THESE VARIABLES
CURSOR_COLOR2     = $30                     ; White: Foam / Cursor
CURSOR_COLOR3     = $28                     ; Yellow: Beer
CURSOR_COLOR4     = $3C                     ; Cyan/Blue: Glass

GHOST_COLOR2      = $21                     ; Light blue
GHOST_COLOR3      = $11                     ; Blue
GHOST_COLOR4      = $02                     ; Dark blue

.segment "CODE"                       ; palette lives in PRG-ROM

; ====================================================
; BACKGROUND + SPRITE PALETTES (32 bytes)
; ====================================================
; Background palette 1 is reserved for conveyors. ConveyorUpload swaps its
; colours 1 and 2 (bytes 5 and 6 below) to animate every conveyor at once,
; so nothing else may use palette 1.

PaletteData:
    ;Backdrop pallets
    .byte COL_BACKDROP, $10, $00, $0F ; stone resource point pallet
    .byte COL_BACKDROP, CONVEYOR_DARK, CONVEYOR_LIGHT, CONVEYOR_BLACK ; Conveyor pallet (has colour swapping for animation)
    .byte COL_BACKDROP, CONVEYOR_DARK, CONVEYOR_LIGHT, CONVEYOR_BLACK ; HUD 
    .byte COL_BACKDROP, $27, $17, $07 ; wood / wheat resource point pallet
    ;Sprite pallets
    .byte COL_BACKDROP, CURSOR_COLOR2, CURSOR_COLOR3, CURSOR_COLOR4 ; cursor / duvel pallet
    .byte COL_BACKDROP, GHOST_COLOR2,  GHOST_COLOR3, GHOST_COLOR4 ; ghost pallet
    .byte COL_BACKDROP, $10, $00, $0F ; stone / worker pallet
    .byte COL_BACKDROP, $27, $17, $07 ; wheat / bread / sand / planks / logs / coin pallet
    

; ====================================================
; CHR-ROM: 8 KB = two pattern tables of 4 KB
;
;   CHR0 = pattern table 0 ($0000) = animation frame A
;   CHR1 = pattern table 1 ($1000) = animation frame B
;
; Every animation step the NMI flips PPUCTRL bit 4 (background pattern
; table), so the same nametable entry shows frame A or frame B.
; The nametable is never rewritten.
;
; RULES
;   - an animated tile has the SAME index in CHR0 and CHR1
;   - a tile that never animates must be in BOTH tables, same index
;     (put it in the StaticTiles macro below)
;   - conveyor tile index = CONVEYOR_FIRST_TILE + direction
;     (0 = right, 1 = down, 2 = left, 3 = up)
;   - sprite tiles live in CHR0 (keep PPUCTRL bit 3 = 0)
;
; Frame B is frame A moved 1 px in the belt direction. Swapping palette
; colours 1 and 2 moves the pattern another 2 px (the stripes are 2 px wide),
; so the 4 steps are: A, B, A swapped, B swapped = 0, 1, 2, 3 px.
; ====================================================

.macro StaticTiles                    ; tiles that never animate 
    ; add every non-animated tile here (grass, font, UI, buildings)
    .byte $07,$0F,$1C,$3B,$3C,$3F,$3F,$38,$07,$08,$13,$24,$33,$28,$27,$27 ; Tree trunk meta tile (top left)
    .byte $38,$38,$38,$78,$70,$70,$FC,$63,$27,$27,$27,$47,$4F,$4F,$9F,$63 ; Tree trunk meta tile (bottom left)
    .byte $E0,$F0,$38,$DC,$3C,$FC,$FC,$1C,$E0,$10,$C8,$24,$CC,$14,$E4,$E4 ; Tree trunk meta tile (top right)
    .byte $1C,$1E,$0E,$0E,$06,$06,$77,$8E,$E4,$E2,$F2,$F2,$FA,$FA,$F9,$8E ; Tree trunk meta tile (bottom right)

    .byte $00,$01,$0B,$2B,$2F,$2F,$37,$37,$00,$01,$01,$21,$25,$2D,$35,$35 ; Wheat Field meta tile (top left)
    .byte $3F,$3F,$2F,$2F,$3D,$3D,$00,$00,$3D,$5D,$D9,$D9,$DB,$DB,$FF,$7F ; Wheat Field meta tile (bottom left)
    .byte $00,$00,$30,$74,$74,$F8,$DC,$DC,$00,$00,$20,$64,$64,$E8,$C8,$C8 ; Wheat Field meta tile (top right)
    .byte $EC,$EC,$E8,$F8,$FC,$88,$00,$00,$68,$7A,$77,$77,$33,$7F,$FF,$FE ; Wheat Field meta tile (bottom right)

    .byte $00,$18,$3D,$2E,$4E,$46,$46,$3F,$00,$18,$25,$37,$73,$7B,$7F,$39 ; Rocks meta tile (top left)
    .byte $11,$20,$28,$24,$20,$1F,$00,$00,$1E,$3F,$37,$3B,$3F,$1F,$00,$00 ; Rocks meta tile (bottom left)
    .byte $00,$E0,$F8,$3C,$4C,$0C,$0C,$0C,$00,$E0,$18,$C4,$B4,$F4,$F4,$F4 ; Rocks meta tile (top right)
    .byte $98,$FC,$CC,$C8,$B0,$00,$00,$00,$F8,$64,$74,$F8,$B0,$00,$00,$00 ; Rocks meta tile (bottom right)

    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16*2, $00 ; padding: 17 tiles so the space tile lands on $20 (ASCII), digits on $30, font on $61
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$00,$00,$00,$00,$00,$00,$00   ; space tile/empty HUD tile
    
    .byte $E7,$81,$81,$00,$00,$81,$81,$E7,$00,$00,$00,$00,$00,$00,$00,$00 ; Cursor sprite
    .byte $DB,$81,$00,$81,$81,$00,$81,$DB,$00,$00,$00,$00,$00,$00,$00,$00   ; Area select tile as cursor
    .byte $C0,$80,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00,$00   ; Corner top left

    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16 *1, $00    ; padding
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;

    
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00,$04,$68,$68,$10,$2C,$2C,$40   ; procent tile
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16, $00    ; padding
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;

    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$1C,$22,$22,$04,$08,$08,$00,$08   ; placeholder tile HUD

    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16 *5, $00    ; padding
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;

    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00,$00,$00,$3C,$3C,$00,$00,$00   ; popup option indicator, ASCII DONT MOVE!!!

    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16 *2, $00    ; padding
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;

    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$1C,$3E,$63,$63,$63,$63,$3E,$1C   ; 0, ASCII DONT MOVE!!!
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$0C,$1C,$3C,$2C,$0C,$0C,$0C,$0C   ; 1
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$1C,$3E,$66,$66,$0C,$18,$3E,$3E   ; 2
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$1C,$3E,$26,$0C,$0C,$26,$3E,$1C   ; 3
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$60,$C0,$D8,$FE,$FE,$18,$18,$18   ; 4
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3E,$3E,$30,$3C,$06,$06,$3E,$3C   ; 5
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3C,$62,$60,$7C,$66,$66,$7C,$38   ; 6
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$3E,$7E,$46,$0C,$0C,$18,$18,$18   ; 7
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$7C,$C6,$C6,$7C,$C6,$C6,$FE,$38   ; 8
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$1C,$3E,$66,$66,$3E,$06,$46,$3C   ; 9
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$00,$60,$60,$00,$00,$60,$60,$00   ; :

    ;; logo tiles
    .byte $3e,$3f,$21,$21,$3f,$3e,$3f,$21,$40,$40,$42,$42,$40,$40,$40,$42
    .byte $3e,$3f,$21,$21,$3f,$3e,$30,$28,$40,$40,$42,$42,$40,$40,$40,$50
    .byte $03,$04,$04,$08,$08,$1f,$1f,$10,$04,$09,$09,$10,$10,$20,$20,$20
    .byte $02,$82,$82,$42,$43,$e3,$e2,$22,$04,$04,$04,$85,$84,$04,$05,$44
    .byte $19,$31,$61,$c1,$81,$81,$c1,$61,$22,$42,$82,$02,$02,$02,$02,$82
    .byte $f9,$f1,$01,$01,$e1,$f1,$e1,$01,$02,$02,$02,$02,$02,$02,$02,$02
    .byte $00,$00,$00,$00,$00,$07,$07,$04,$00,$00,$00,$00,$00,$08,$08,$08
    .byte $21,$3f,$3e,$00,$00,$e0,$c1,$01,$42,$40,$40,$00,$00,$01,$02,$02
    .byte $24,$22,$21,$00,$00,$c0,$20,$20,$48,$44,$42,$00,$00,$00,$40,$40
    .byte $20,$20,$20,$00,$00,$1c,$20,$40,$40,$40,$40,$00,$00,$21,$40,$80
    .byte $12,$12,$12,$00,$00,$ff,$08,$08,$24,$24,$24,$00,$00,$00,$10,$10
    .byte $31,$19,$09,$00,$00,$1f,$20,$40,$42,$22,$12,$00,$00,$20,$41,$80
    .byte $01,$f9,$f9,$00,$00,$07,$87,$44,$02,$02,$02,$00,$00,$08,$08,$88
    .byte $00,$fc,$fc,$00,$00,$c4,$e2,$21,$00,$00,$00,$00,$00,$08,$04,$42
    .byte $00,$00,$00,$00,$00,$04,$08,$10,$00,$00,$00,$00,$00,$08,$10,$20
    .byte $04,$07,$07,$04,$04,$04,$04,$04,$08,$08,$08,$08,$08,$08,$08,$08
    .byte $02,$c2,$87,$07,$04,$08,$08,$08,$04,$04,$08,$08,$08,$10,$10,$10
    .byte $10,$10,$f8,$f8,$08,$04,$04,$04,$20,$21,$01,$01,$10,$08,$08,$08
    .byte $40,$80,$80,$80,$40,$40,$20,$1c,$80,$00,$00,$00,$80,$80,$40,$20
    .byte $08,$08,$08,$08,$08,$08,$08,$08,$10,$11,$11,$11,$10,$10,$10,$10
    .byte $40,$80,$80,$80,$40,$40,$20,$1f,$80,$00,$00,$00,$80,$80,$41,$20
    .byte $44,$27,$27,$26,$45,$44,$84,$04,$88,$48,$48,$48,$8a,$89,$08,$08
    .byte $20,$e0,$c0,$00,$00,$80,$40,$20,$41,$00,$00,$00,$00,$00,$80,$40
    .byte $e0,$40,$40,$40,$40,$40,$40,$40,$00,$80,$80,$80,$80,$80,$80,$80
    
    .byte $FF,$FF,$FD,$FC,$FC,$FD,$FF,$FF,$FF,$84,$B6,$B7,$B7,$B6,$84,$FF ; HUD Deposit point tile
    .byte $FF,$CC,$66,$33,$33,$66,$CC,$FF,$FF,$33,$99,$CC,$CC,$99,$33,$FF ; HUD conveyor tile
    .byte $FF,$FE,$66,$5B,$5B,$66,$FE,$FF,$81,$7F,$DB,$FE,$FE,$DB,$7F,$81 ; HUD refinery tile
    .byte $CF,$C7,$E7,$FF,$FF,$81,$81,$FF,$30,$38,$18,$0C,$FF,$FF,$FF,$FF ; HUD Factory tile
    .byte $FF,$21,$AD,$ED,$ED,$AD,$21,$FF,$FF,$FF,$7F,$3F,$3F,$7F,$FF,$FF ; HUD Selling point tile
    .byte $24,$7E,$FF,$7E,$7E,$FF,$7E,$24,$DB,$81,$00,$81,$81,$00,$81,$DB ; HUD area tile
    .byte $FF,$FF,$FF,$FF,$FF,$FF,$FF,$FF,$18,$18,$4E,$39,$08,$1C,$24,$22 ; HUD worker tile
    .byte $81,$00,$A5,$A5,$A5,$A5,$A5,$81,$7E,$FF,$5A,$5A,$5A,$5A,$5A,$7E ; HUD remove tile
    .byte $C3,$BD,$66,$66,$66,$66,$BD,$C3,$3C,$42,$99,$99,$99,$99,$42,$3C ; HUD coin tile
    .byte $FF,$EB,$E5,$93,$C7,$AF,$DF,$FF,$1C,$36,$5B,$EF,$BF,$DE,$7C,$38 ; HUD bread tile

    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;
    .res 16 *4, $00    ; padding
    ; ~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~ ;

    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$10,$28,$28,$38,$44,$44,$44   ; A , ASCII DONT MOVE!!!
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$44,$58,$44,$44,$78   ; B
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$3c,$40,$40,$40,$40,$40,$3c   ; C
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$70,$48,$44,$44,$44,$44,$78   ; D
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$3c,$40,$40,$78,$40,$40,$7c   ; E
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$3c,$40,$40,$70,$40,$40,$40   ; F
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$40,$5c,$44,$44,$38   ; G
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$44,$7c,$44,$44,$44   ; H
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$7c,$10,$10,$10,$10,$10,$7c   ; I
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$04,$04,$04,$04,$44,$44,$38   ; J
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$58,$60,$60,$50,$48,$44   ; K
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$40,$40,$40,$40,$40,$40,$7c   ; L
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$28,$38,$38,$54,$44,$44,$44   ; M
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$64,$64,$54,$54,$54,$4c,$4c   ; N
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$44,$44,$44,$44,$38   ; O
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$44,$78,$40,$40,$40   ; P
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$44,$44,$54,$48,$34   ; Q
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$38,$44,$44,$78,$50,$48,$44   ; R
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$3c,$40,$40,$38,$04,$04,$78   ; S
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$7c,$10,$10,$10,$10,$10,$10   ; T
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$44,$44,$44,$44,$38   ; U
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$44,$28,$28,$10,$10   ; V
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$44,$54,$38,$38,$28   ; W
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$28,$10,$28,$44,$44   ; X
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$44,$44,$28,$28,$10,$10,$10   ; Y
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$7c,$04,$08,$10,$20,$40,$7c   ; Z

    .byte $1C,$2A,$65,$93,$C7,$AE,$5C,$38,$1C,$36,$5B,$EF,$BF,$DE,$7C,$38 ; Bread
    .byte $08,$1C,$1A,$3E,$56,$E3,$85,$20,$00,$00,$04,$00,$28,$1C,$7A,$DF ; Sand
    .byte $00,$3C,$66,$66,$66,$66,$3C,$00,$3C,$42,$99,$99,$99,$99,$42,$3C ; Coin
    .byte $04,$0A,$06,$0C,$20,$30,$C0,$00,$00,$04,$09,$12,$3C,$70,$20,$40 ; Wheat
    .byte $0C,$12,$27,$4E,$DC,$F8,$70,$20,$0C,$1E,$3D,$7A,$F4,$A8,$50,$20 ; Planks
    .byte $1C,$3A,$79,$F5,$CB,$96,$FE,$7C,$1C,$26,$47,$8F,$BF,$FE,$FE,$7C ; Stone
    .byte $0C,$5E,$3B,$5F,$A6,$84,$48,$30,$0C,$52,$35,$79,$FE,$FC,$78,$30 ; Log
    .byte $FF,$7E,$42,$81,$81,$66,$18,$7E,$81,$42,$7E,$FF,$FF,$7E,$18,$7E ; DUVEL

    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$00,$3f,$3f,$38,$30,$30,$30   ; top-left corner HUD
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$00,$fc,$fc,$1c,$0c,$0c,$0c   ; top-right corner HUD
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$30,$30,$30,$38,$3f,$3f,$00,$00   ; bottom-left corner HUD
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$0c,$0c,$0c,$1c,$fc,$fc,$00,$00   ; bottom-right corner HUD
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$00,$00,$00,$ff,$ff,$00,$00,$00   ; horizontal edge HUD
    .byte $ff,$ff,$ff,$ff,$ff,$ff,$ff,$ff,$18,$18,$18,$18,$18,$18,$18,$18   ; vertical edge HUD
.endmacro                             ; expanded once in CHR0 and once in CHR1

.segment "CHR0"                       ; pattern table 0 = frame A

.res 16, $00                          ; tile $00: empty tile (16 bytes)

.byte $FF,$CC,$66,$33,$33,$66,$CC,$FF,$FF,$33,$99,$CC,$CC,$99,$33,$FF ; conveyor tile $01 right A >
.byte $C3,$E7,$BD,$99,$C3,$E7,$BD,$99,$BD,$99,$C3,$E7,$BD,$99,$C3,$E7 ; conveyor tile $02 down  A v
.byte $FF,$33,$66,$CC,$CC,$66,$33,$FF,$FF,$CC,$99,$33,$33,$99,$CC,$FF ; conveyor tile $03 left  A <
.byte $99,$BD,$E7,$C3,$99,$BD,$E7,$C3,$E7,$C3,$99,$BD,$E7,$C3,$99,$BD ; conveyor tile $04 up    A ^

.byte $18,$18,$4E,$39,$08,$1C,$24,$22,$18,$18,$4E,$39,$08,$1C,$24,$22 ; worker tile A

.byte $81,$FE,$5A,$7F,$7F,$5A,$FE,$81,$81,$7F,$E7,$DA,$DA,$E7,$7F,$81 ; refinery A >
.byte $C3,$7E,$5A,$7E,$7E,$5A,$7E,$99,$BD,$7E,$66,$5A,$5A,$66,$7E,$E7 ; Refinery A v
.byte $81,$7F,$6E,$FA,$DE,$76,$7F,$81,$81,$FE,$D3,$5F,$7B,$CB,$FE,$81 ; Refinery A <
.byte $99,$7E,$5A,$7E,$7E,$5A,$7E,$C3,$E7,$7E,$66,$5A,$5A,$66,$7E,$BD ; Refinery A ^

.byte $FF,$E4,$F6,$FF,$FF,$BE,$9C,$FF,$FF,$9F,$BD,$FC,$FC,$F5,$E7,$FF ; Deposit point tile A >
.byte $FF,$9F,$BF,$FD,$F9,$FF,$BD,$99,$FF,$F9,$FD,$BF,$9F,$FF,$C3,$E7 ; Deposit point tile A v
.byte $FF,$27,$6F,$FF,$FF,$7D,$39,$FF,$FF,$F9,$BD,$3F,$3F,$AF,$E7,$FF ; Deposit point tile A <
.byte $99,$BD,$FF,$9F,$BF,$FD,$F9,$FF,$E7,$C3,$FF,$F9,$FD,$BF,$9F,$FF ; Deposit point tile A ^

.byte $FF,$E4,$F6,$FF,$FF,$BE,$9C,$FF,$FF,$9F,$BD,$FC,$FC,$F5,$E7,$FF ; Selling point tile A >
.byte $FF,$9F,$BF,$FD,$F9,$FF,$BD,$99,$FF,$F9,$FD,$BF,$9F,$FF,$C3,$E7 ; Selling point tile A v
.byte $FF,$27,$6F,$FF,$FF,$7D,$39,$FF,$FF,$F9,$BD,$3F,$3F,$AF,$E7,$FF ; Selling point tile A <
.byte $99,$BD,$FF,$9F,$BF,$FD,$F9,$FF,$E7,$C3,$FF,$F9,$FD,$BF,$9F,$FF ; Selling point tile A ^

StaticTiles                           ; Expand StaticTiles macro here for CHR0

; factory tiles
;FACTORY TILES
;0 DEG
.byte $84,$FF,$40,$7F,$7F,$41,$DD,$9D,$84,$7F,$C0,$FF,$FF,$C1,$5D,$95
.byte $21,$FE,$02,$BA,$BA,$BB,$82,$8A,$21,$FE,$02,$AA,$A2,$BB,$82,$BA
.byte $9D,$DD,$41,$79,$79,$58,$D8,$98,$95,$5D,$C1,$F9,$F9,$D8,$58,$98
.byte $8A,$BA,$83,$FA,$FA,$1A,$1A,$1B,$BA,$BA,$83,$FA,$FA,$1A,$1A,$1B
.byte $99,$FF,$6E,$7A,$5E,$76,$FF,$81,$99,$7E,$D3,$DF,$FB,$CB,$7E,$81
.byte $99,$FE,$EE,$7B,$5F,$F6,$FE,$81,$99,$7F,$53,$DE,$FA,$4B,$7F,$81

;90 DEG
.byte $84,$7F,$40,$5D,$5C,$DC,$40,$5F,$84,$7F,$40,$55,$45,$DD,$40,$5F
.byte $21,$FF,$00,$DF,$5F,$58,$18,$F8,$21,$FF,$00,$DF,$DF,$D8,$18,$F8
.byte $99,$7E,$5A,$FE,$FE,$5A,$7E,$BD,$E7,$7E,$66,$DA,$DA,$66,$7E,$C3
.byte $5F,$58,$DB,$5A,$5B,$58,$7E,$C3,$5F,$58,$DB,$5B,$5B,$58,$7E,$BD
.byte $F8,$00,$C0,$DF,$DF,$18,$7E,$C3,$F8,$00,$C0,$5F,$DF,$18,$7E,$BD
.byte $E7,$7E,$5A,$FE,$FE,$5A,$7E,$C3,$99,$7E,$66,$DA,$DA,$66,$7E,$BD

;180 DEG 
.byte $81,$7F,$66,$DA,$DA,$66,$7F,$99,$81,$FE,$DB,$7F,$7F,$DB,$FE,$99
.byte $81,$7F,$66,$DA,$DA,$66,$7F,$99,$81,$FE,$DB,$7F,$7F,$DB,$FE,$99
.byte $D8,$58,$58,$5F,$5F,$C1,$5D,$51,$D8,$58,$58,$5F,$5F,$C1,$5D,$5D
.byte $19,$1B,$1A,$9E,$9E,$82,$BB,$B9,$19,$1A,$1B,$9F,$9F,$83,$BA,$A9
.byte $51,$41,$DD,$5D,$5D,$40,$7F,$84,$5D,$41,$DD,$45,$55,$40,$7F,$84
.byte $A9,$BB,$82,$FE,$FE,$02,$FF,$21,$B9,$BA,$83,$FF,$FF,$03,$FE,$21

;270 DEG
.byte $C3,$7E,$66,$5B,$5B,$66,$7E,$99,$BD,$7E,$5A,$7F,$7F,$5A,$7E,$E7
.byte $C3,$7E,$18,$FB,$FB,$03,$00,$1F,$BD,$7E,$18,$FB,$FA,$03,$00,$1F
.byte $C3,$7E,$1A,$DA,$5A,$DB,$1A,$FA,$BD,$7E,$1A,$DA,$DA,$DB,$1A,$FA
.byte $C3,$7E,$66,$5B,$5B,$66,$7E,$99,$BD,$7E,$5A,$7F,$7F,$5A,$7E,$E7
.byte $1F,$18,$1A,$FA,$FB,$00,$FF,$84,$1F,$18,$1B,$FB,$FB,$00,$FF,$84
.byte $FA,$02,$3B,$3A,$BA,$02,$FE,$21,$FA,$02,$BB,$A2,$AA,$02,$FE,$21

.segment "CHR1"                       ; pattern table 1 = frame B

.res 16, $00                          ; tile $00: empty tile (16 bytes), same as CHR0

.byte $FF,$66,$33,$99,$99,$33,$66,$FF,$FF,$99,$CC,$66,$66,$CC,$99,$FF ; conveyor tile $01 right B >
.byte $99,$C3,$E7,$BD,$99,$C3,$E7,$BD,$E7,$BD,$99,$C3,$E7,$BD,$99,$C3 ; conveyor tile $02 down  B v
.byte $FF,$66,$CC,$99,$99,$CC,$66,$FF,$FF,$99,$33,$66,$66,$33,$99,$FF ; conveyor tile $03 left  B <
.byte $BD,$E7,$C3,$99,$BD,$E7,$C3,$99,$C3,$99,$BD,$E7,$C3,$99,$BD,$E7 ; conveyor tile $04 up    B ^

.byte $18,$18,$08,$1C,$2A,$1C,$14,$14,$18,$18,$08,$1C,$2A,$1C,$14,$14 ; worker tile B

.byte $81,$7E,$6F,$FB,$DF,$77,$7E,$81,$81,$FF,$D2,$5E,$7A,$CA,$FF,$81 ; refinery B >
.byte $99,$7E,$6E,$7A,$5E,$76,$7E,$BD,$E7,$7E,$52,$5E,$7A,$4A,$7E,$C3 ; Refinery B v
.byte $81,$7E,$DA,$FF,$FF,$DA,$7E,$81,$81,$FF,$67,$5A,$5A,$67,$FF,$81 ; Refinery B <
.byte $BD,$7E,$6E,$7A,$5E,$76,$7E,$99,$C3,$7E,$52,$5E,$7A,$4A,$7E,$E7 ; Refinery B ^

.byte $FF,$F6,$B7,$FD,$FD,$B7,$BE,$FF,$FF,$8D,$FC,$FE,$FE,$FC,$C5,$FF ; Deposit point tile B >
.byte $FF,$9B,$FF,$FF,$D9,$FF,$E7,$BD,$FF,$FD,$BD,$BD,$BF,$FF,$99,$C3 ; Deposit point tile B v
.byte $FF,$6F,$ED,$BF,$BF,$ED,$7D,$FF,$FF,$B1,$3F,$7F,$7F,$3F,$A3,$FF ; Deposit point tile B <
.byte $BD,$E7,$FF,$9B,$FF,$FF,$D9,$FF,$C3,$99,$FF,$FD,$BD,$BD,$BF,$FF ; Deposit point tile B ^

.byte $FF,$F6,$B7,$FD,$FD,$B7,$BE,$FF,$FF,$8D,$FC,$FE,$FE,$FC,$C5,$FF ; Selling point tile B >
.byte $FF,$9B,$FF,$FF,$D9,$FF,$E7,$BD,$FF,$FD,$BD,$BD,$BF,$FF,$99,$C3 ; Selling point tile B v
.byte $FF,$6F,$ED,$BF,$BF,$ED,$7D,$FF,$FF,$B1,$3F,$7F,$7F,$3F,$A3,$FF ; Selling point tile B <
.byte $BD,$E7,$FF,$9B,$FF,$FF,$D9,$FF,$C3,$99,$FF,$FD,$BD,$BD,$BF,$FF ; Selling point tile B ^

StaticTiles                           ; Expand StaticTiles macro here for CHR1

;;FACTORY TILES
;;0 degrees
.byte $84,$7F,$40,$FF,$FF,$41,$5D,$95,$84,$FF,$C0,$7F,$7F,$C1,$DD,$9D
.byte $21,$FE,$02,$BA,$BA,$BB,$82,$8A,$21,$FE,$02,$AA,$A2,$BB,$82,$BA
.byte $9D,$5D,$41,$F9,$F9,$58,$58,$98,$95,$DD,$C1,$79,$79,$D8,$D8,$98
.byte $8A,$BA,$83,$FA,$FA,$1A,$1A,$1B,$BA,$BA,$83,$FA,$FA,$1A,$1A,$1B
.byte $99,$7E,$66,$DB,$DB,$66,$7E,$81,$99,$FF,$DB,$7E,$7E,$DB,$FF,$81
.byte $99,$FE,$67,$5B,$5B,$67,$FE,$81,$99,$7F,$DA,$FE,$FE,$DA,$7F,$81

;;90 degrees
.byte $84,$7F,$40,$5D,$5C,$DC,$40,$5F,$84,$7F,$40,$55,$45,$DD,$40,$5F ; T0
.byte $21,$FF,$00,$DF,$5F,$58,$18,$F8,$21,$FF,$00,$DF,$DF,$D8,$18,$F8 ; T1
.byte $BD,$7E,$6E,$FA,$DE,$76,$7E,$E7,$C3,$7E,$52,$DE,$FA,$4A,$7E,$99 ; TOP 2
.byte $5F,$58,$DB,$5B,$5B,$58,$7E,$99,$5F,$58,$DB,$5A,$5B,$58,$7E,$E7 ; B0
.byte $F8,$00,$C0,$DF,$DF,$18,$7E,$99,$F8,$00,$C0,$5F,$DF,$18,$7E,$E7 ; B1
.byte $C3,$7E,$6E,$FA,$DE,$76,$7E,$99,$BD,$7E,$52,$DE,$FA,$4A,$7E,$E7 ; BOTTOM 2

;;180 degrees
.byte $81,$7F,$66,$DA,$DA,$66,$7F,$99,$81,$FE,$DB,$7F,$7F,$DB,$FE,$99
.byte $81,$7F,$66,$DA,$DA,$66,$7F,$99,$81,$FE,$DB,$7F,$7F,$DB,$FE,$99
.byte $D8,$58,$58,$5F,$5F,$C1,$5D,$51,$D8,$58,$58,$5F,$5F,$C1,$5D,$5D
.byte $19,$1B,$1A,$9E,$9E,$82,$BB,$B9,$19,$1A,$1B,$9F,$9F,$83,$BA,$A9
.byte $51,$41,$DD,$5D,$5D,$40,$7F,$84,$5D,$41,$DD,$45,$55,$40,$7F,$84
.byte $A9,$BB,$82,$FE,$FE,$02,$FF,$21,$B9,$BA,$83,$FF,$FF,$03,$FE,$21

;;270 degrees
.byte $C3,$7E,$66,$5B,$5B,$66,$7E,$99,$BD,$7E,$5A,$7F,$7F,$5A,$7E,$E7
.byte $C3,$7E,$18,$FB,$FB,$03,$00,$1F,$BD,$7E,$18,$FB,$FA,$03,$00,$1F
.byte $C3,$7E,$1A,$DA,$5A,$DB,$1A,$FA,$BD,$7E,$1A,$DA,$DA,$DB,$1A,$FA
.byte $C3,$7E,$66,$5B,$5B,$66,$7E,$99,$BD,$7E,$5A,$7F,$7F,$5A,$7E,$E7
.byte $1F,$18,$1A,$FA,$FB,$00,$FF,$84,$1F,$18,$1B,$FB,$FB,$00,$FF,$84
.byte $FA,$02,$3B,$3A,$BA,$02,$FE,$21,$FA,$02,$BB,$A2,$AA,$02,$FE,$21