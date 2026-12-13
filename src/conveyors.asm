; ---------------------------------------------------------------------
; Conveyor logic
;
; Public subroutines (callable from any file that does .import):
;   FindConveyor   - IN: A = x (tile column 0..31), X = y (tile row 0..29)
;                    OUT: carry set = there is a conveyor on that tile and X = the offset of its
;                    entry in conveyor_list (its direction: LDA conveyor_list + CONVEYOR_ENTRY_DIR,X
;                    then AND #CONVEYOR_DIR_MASK, because bit 7 of that byte is the 'item on this
;                    belt' flag, see CONVEYOR_ENTRY_OCCUPIED)
;                    carry clear = no conveyor on that tile
;                    CPU only: it never touches the PPU, so call it from the input code.
;   PlaceConveyor  - IN: A = x (tile column), X = y (tile row)
;                    OUT: carry clear = placed, carry set = refused (list full or PPU queue full)
;                    Adds (x, y, conveyor_dir) to conveyor_list and queues the tile write, which the
;                    NMI sends (FlushPpuQueue). It does NOT check if the tile is free: the caller
;                    must do that first with FindConveyor (and with the other buildings), because
;                    two entries on one tile would corrupt the list.
;   RotateConveyor - IN: none; turns conveyor_dir 90 degrees
;   RemoveConveyor - IN: A = x (tile column), X = y (tile row)
;                    OUT: carry clear = removed, carry set = there was no conveyor there (or the
;                    PPU queue was full: nothing changed)
;                    Removes the entry from conveyor_list, queues the empty tile and removes the
;                    items that were on that belt or on their way to it.
;   SpawnItem      - IN: A = x (tile column), X = y (tile row) of the conveyor to put the item on,
;                    Y = item id (ITEM_WOOD .. ITEM_FOOD from constants.asm)
;                    OUT: carry clear = the item is on the belt and will travel along it,
;                    carry set = refused (no conveyor there, another item is already on that belt,
;                    or all MAX_ITEMS item slots are in use): the caller keeps the item and tries again later.
;                    Called by the deposit points, factories and refineries to push a product onto
;                    the belt in front of them. Call it from the MAIN LOOP only.
;   InitConveyor   - IN: none; call once in reset, before NMI is enabled
;   UpdateConveyor - IN: none; call once per frame from the main loop
;   DrawConveyor   - IN: none; call from NMI, while VBlank is running
;                    OUT: A = value for PPUCTRL bit 4 (OR it into $2000)
;
; All of them may change A, X and Y.
;
; HOW THE ANIMATION WORKS (see chr.asm for the tiles)
;   step 0 = pattern table 0, normal colours   (belt at 0 px)
;   step 1 = pattern table 1, normal colours   (belt at 1 px)
;   step 2 = pattern table 0, colours 1+2 swapped (belt at 2 px)
;   step 3 = pattern table 1, colours 1+2 swapped (belt at 3 px)
;   bit 0 of the step = background pattern table (PPUCTRL bit 4)
;   bit 1 of the step = palette colour order     ($3F05 / $3F06)
; Every conveyor on screen shares the same 4 tiles and palette 1, so the
; cost is 2 palette bytes + 1 register bit, whatever the number of belts.
;
; HOW THE ITEMS WORK
;   An item is one slot in the item_* arrays (RAM) and one sprite in the item block of oam_copy.
;   - Position: item_x / item_y = the sprite's top left pixel. An item sits exactly on one tile
;     (a belt cell) and slides to the next cell in 8 steps of 1 px, one step per belt animation
;     step, so it moves with the belt texture. Its sprite is as big as a tile, so it stays
;     centered on the lane: moving horizontally it is centered vertically, moving vertically it is
;     centered horizontally.
;   - Pushing: an item that is centered on a cell looks at the cell in front of it (the next
;     cell in the direction of its belt) before it slides on:
;       * a conveyor no other item holds         -> the item reserves it and slides there
;       * a conveyor another item holds          -> the item waits (a queue forms behind a blocked item)
;       * a factory / refinery / selling point   -> the item is pushed into it, see TryHandItemToBuilding
;       * nothing                                -> the item waits at the end of the belt
;     'An item is on this belt' is bit 7 of byte 3 of the conveyor's entry in conveyor_list. An item
;     holds the cell it is on and, while it slides, the cell it slides to as well; it releases the
;     old cell only when it has arrived. A cell is held by one item at a time, so two item sprites
;     never overlap, also not where belts join.
;   - Flicker: the hardware draws at most 8 sprites per scanline and 64 in total, and what does not
;     fit is dropped: always the sprites that come last in OAM. So the order in OAM changes every
;     frame (BuildItemSprites): the items of one slot parity (even / odd slot numbers) go first, and
;     which parity that is changes every frame, so a sprite that is dropped is dropped for one
;     frame at a time: it flickers instead of being invisible for a long time. Inside a
;     parity the starting item moves on by one every frame, so who is dropped keeps changing.
;     With more items than ITEM_OAM_SLOTS sprite slots, all item sprites flicker.
; ---------------------------------------------------------------------

; ---------------------------------------------------------------------
; TO BE IMPLEMENTED:
; The item hand-off: FindFactory / FindRefinery / FindSellingPoint and
; TakeFactoryInput / TakeRefineryInput / TakeSellingPointInput
; The deposit points, factories and refineries calling SpawnItem.
; Item removal when a conveyor is removed.
; Per-cell attribute bytes once other background content exists.
; ----------------------------------------------------------------------

.include "constants.asm"

.setcpu "6502"                        ; target CPU of this file

.import PaletteData                   ; palette bytes from chr.asm
.import oam_copy                      ; sprite buffer from oam.asm (sent to the PPU by TransferOamData)
.import QueueTileWrite                ; queues a PPU write for the NMI, from ppuqueue.asm
.import rect2_pos, rect2_dims, IsOverlappingRect

.export DrawAllConveyors
.import FindFactory, TakeFactoryInput, FactoryAccepts ; factory.asm
.import FindRefinery, TakeRefineryInput, RefineryAccepts ; refinery.asm

.import FindFactory, TakeFactoryInput ; factory.asm
.import FindRefinery, TakeRefineryInput ; refinery.asm
.import FindSellingPoint, SellItem, SellingPointAccepts ; the selling point (collection) module
.import current_nametable

; .export PositionToAddress
.export PlaceConveyor                 ; make visible to other files
.export RotateConveyor                ; make visible to other files
.export RemoveConveyor                ; make visible to other files
.export InitConveyor                  ; make visible to other files
.export UpdateConveyor                  ; make visible to other files
.export DrawConveyor                ; make visible to other files
.export FindConveyor                  ; make visible to other files
.export SpawnItem                     ; make visible to other files
.export conveyor_list                 ; the list itself, for code that wants to walk through it
.export conveyor_dir                ; make zp var visible to other files
.exportzp conveyor_list_end           ; number of used bytes in conveyor_list (a multiple of CONVEYOR_ENTRY_SIZE)

; Conveyor directions (value of 'conveyor_dir')
CONVEYOR_DIR_MASK = %00000011         ; 4 directions: 0..3
CONVEYOR_FIRST_TILE = CONVEYER_RIGHT  ; tile index of the right conveyor, + conveyor_dir for the others

;---------------------------------------------------------------------
; Item tables, indexed with the direction (0 right, 1 down, 2 left, 3 up) or the item id
;---------------------------------------------------------------------
ItemDirDx:
    .byte $01, $00, $FF, $00          ; x step per direction (right, down, left, up)
ItemDirDy:
    .byte $00, $01, $00, $FF          ; y step per direction
ItemDirBiasX:
    .byte $00, $00, $07, $00          ; added to x before / 8: a sprite that slides left has left its cell already, so it rounds up
ItemDirBiasY:
    .byte $00, $00, $00, $07          ; added to y before / 8: the same for sliding up
ItemTiles:
    .byte LOG_TILE, WHEAT_TILE, STONE_TILE,  DUVEL_TILE, PLANK_TILE, SAND_TILE, BREAD_TILE ; sprite tile of ITEM_WOOD .. ITEM_FOOD
ItemPalettes:
    .byte SP_PAL_4, SP_PAL_4, SP_PAL_3, CURSOR_PALETTE, SP_PAL_4, SP_PAL_4, SP_PAL_4 ; sprite palette of ITEM_WOOD .. ITEM_FOOD (palettes in chr.asm: 0 cursor / duvel, 2 stone / worker, 3 wheat / bread / sand / planks / logs / coin)

; The conveyor list: one entry per placed conveyor, entries follow each other without gaps
CONVEYOR_ENTRY_X = 0                  ; byte 1 of an entry: x position (tile column 0..31)
CONVEYOR_ENTRY_Y = 1                  ; byte 2 of an entry: y position (tile row 0..29)
CONVEYOR_ENTRY_DIR = 2                ; byte 3 of an entry: direction (0 right, 1 down, 2 left, 3 up) + the occupied flag
CONVEYOR_ENTRY_OCCUPIED = %10000000   ; bit 7 of byte 3: an item holds this belt: it is on it, sliding onto it, or has not released it yet
CONVEYOR_ENTRY_SIZE = 3               ; bytes per entry
CONVEYOR_LIST_SIZE = MAX_CONVEYORS * CONVEYOR_ENTRY_SIZE ; bytes of the whole list

; Animation
CONVEYOR_STEP_FRAMES = 9              ; video frames per animation step (belt speed = 1 px per step)
CONVEYOR_STEP_MASK = %00000011        ; 4 animation steps: 0..3
CONVEYOR_PALETTE_HIGH = $3F           ; high byte of $3F05 (background palette 1, colour 1)
CONVEYOR_PALETTE_LOW = $05            ; low byte of $3F05; colour 2 is the next byte, $3F06

; Items ; MAX_ITEMS is in constants.asm
ITEM_FREE = $FF                       ; item_type of an unused slot
ITEM_NO_NEXT = $FF                    ; item_ndir while the item has not reserved the belt in front of it, item_from when it has nothing to release
ITEM_CELL_SIZE = 8                    ; pixels per tile = steps an item needs to slide to the next cell
ITEMS_PER_FRAME = 4                   ; items that look at the cell in front of them per frame (round robin)
ITEM_FLICKER_ABOVE = 8                ; the starting items start to move on when there are more items than this (8 sprites per scanline)
ITEM_HIDDEN_Y = $F0                   ; OAM y value that hides a sprite
ITEM_OAM_SLOTS = (256 - OAM_ITEMS_START) / OAM_SLOT_SIZE ; sprites that are left for the items in oam_copy
ITEM_OAM_BYTES = ITEM_OAM_SLOTS * OAM_SLOT_SIZE          ; the same in bytes

; Set to 1 to spawn an item on the first conveyor in the list every CONVEYOR_DEBUG_STEPS steps, to see
; the items without any deposit points (cycles through all item types). Leave it 0 in the real game.
CONVEYOR_DEBUG_SPAWN = 0
CONVEYOR_DEBUG_STEPS = 16

.segment "ZEROPAGE"                   ; variables private to this file

    conveyor_list_end: .res 1         ; offset of the first free entry of conveyor_list = bytes in use
    conveyor_find_x: .res 1           ; FindConveyor: column it is looking for
    conveyor_find_y: .res 1           ; FindConveyor: row it is looking for

    item_cur: .res 1                  ; the item that is being worked on (the subroutines below change X)
    item_cx: .res 1                   ; ItemCells: tile column of the cell the item is on (or came from)
    item_cy: .res 1                   ; ItemCells: tile row of that cell
    item_tx: .res 1                   ; ItemCells: tile column of the cell in front of the item
    item_ty: .res 1                   ; ItemCells: tile row of that cell
    item_px: .res 1                   ; ItemPrevCell: tile column of the cell the item came from
    item_py: .res 1                   ; ItemPrevCell: tile row of that cell
    item_rr: .res 1                   ; ItemDecisions: the item that is looked at next (round robin)
    item_left: .res 1                 ; BuildItemSprites: items left to look at

.segment "BSS"                        ; RAM variables
    conveyor_dir: .res 1              ; direction of the conveyor to place (0..3)

    ; Temporary conveyor variables
    conveyor_x: .res 1                ; tile column of the conveyor that PlaceConveyor / RemoveConveyor is working on
    conveyor_y: .res 1                ; tile row of that conveyor
    conveyor_slot: .res 1             ; RemoveConveyor: offset of the entry that is being removed

    ; Animation variables
    conveyor_step: .res 1             ; animation step that must be on screen (0..3), written by UpdateConveyor
    conveyor_shown: .res 1            ; animation step that the PPU shows now, written by DrawConveyor
    conveyor_timer: .res 1            ; video frames left until the next animation step
    conveyor_stepping: .res 1         ; UpdateConveyor: 1 in a frame in which the animation steps

    ; Temporary item variables
    item_scan: .res 1                 ; CheckItemsOnRemoval: loop counter
    spawn_slot: .res 1                ; SpawnItem: the free item slot
    spawn_type: .res 1                ; SpawnItem: the item id

    ; Debug variables
    debug_timer: .res 1               ; debug spawner (CONVEYOR_DEBUG_SPAWN): steps until the next item
    debug_type: .res 1                ; debug spawner: item id of the next item

    ; Existing conveyor data
    conveyor_list: .res CONVEYOR_LIST_SIZE ; per conveyor: x, y, direction + occupied flag. Only the first conveyor_list_end bytes are in use

    ; the items: one slot per index, all arrays are indexed with the item number
    item_type: .res MAX_ITEMS         ; item id (ITEM_WOOD ..), or ITEM_FREE
    item_x: .res MAX_ITEMS            ; sprite x in pixels
    item_y: .res MAX_ITEMS            ; sprite y in pixels (the OAM y is one less: sprites are drawn 1 line lower)
    item_dir: .res MAX_ITEMS          ; direction it moves in: 0 right, 1 down, 2 left, 3 up (that of the belt it is on)
    item_ndir: .res MAX_ITEMS         ; direction of the belt it slides to, or ITEM_NO_NEXT: it has not reserved a next belt yet
    item_prog: .res MAX_ITEMS         ; pixels it has slid away from the center of its cell (0..7)
    item_from: .res MAX_ITEMS         ; direction of its last slide while it still has to release the cell it came from, else ITEM_NO_NEXT

    item_budget: .res 1               ; ItemDecisions: items left to look at this frame
    item_count: .res 1                ; number of items that are in use
    item_start: .res 2                ; BuildItemSprites: the slot each parity starts with: item_start = even slots, item_start + 1 = odd slots
    item_phase: .res 1                ; BuildItemSprites: which parity goes first in this frame (0 even, 1 odd), changes every frame
.segment "CODE"                       ; code goes into PRG-ROM

;---------------------------------------------------------------------
; FindConveyor - is there a conveyor on this tile?
; IN:  A = x (tile column), X = y (tile row)
; OUT: carry set = yes, X = offset of its entry in conveyor_list
;      carry clear = no
; Does not touch the PPU. Changes A and X.
;---------------------------------------------------------------------
.proc FindConveyor
    STA conveyor_find_x               ; remember the column we look for
    STX conveyor_find_y               ; remember the row we look for
    LDX #$00                          ; X = offset of the entry that is being checked
searchLoop:
    CPX conveyor_list_end             ; checked every entry in use?
    BEQ notFound                      ; yes: it is not in the list
    LDA conveyor_list + CONVEYOR_ENTRY_X,X ; x of this entry
    CMP conveyor_find_x               ; same column?
    BNE nextEntry                     ; no: next entry
    LDA conveyor_list + CONVEYOR_ENTRY_Y,X ; y of this entry
    CMP conveyor_find_y               ; same row?
    BEQ found                         ; yes: found it
nextEntry:
    INX                               ; skip the 3 bytes of this entry
    INX                               ; ...
    INX                               ; ...
    JMP searchLoop                    ; check the next entry
found:
    SEC                               ; carry set = there is a conveyor, X = its offset
    RTS                               ; return to caller
notFound:
    CLC                               ; carry clear = no conveyor here
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; PositionToAddress - the PPU address of the tile at conveyor_x / conveyor_y (nametable 0)
; OUT: A = low byte, X = high byte.  Changes A and X.
;---------------------------------------------------------------------
.proc PositionToAddress
    LDA conveyor_y                    ; row
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8: which block of 8 rows
    CLC                               ; clear carry before adding
    ADC current_nametable             ; + $20, the high byte of nametable 0
    TAX                               ; X = high byte

    LDA conveyor_y                    ; row
    AND #%00000111                    ; the row inside its block of 8 rows
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8
    ASL A                             ; * 16
    ASL A                             ; * 32
    ORA conveyor_x                    ; + the column = low byte

    RTS                               ; return to caller
.endproc

.proc PlaceConveyor
    STA conveyor_x                    ; remember the column
    STX conveyor_y                    ; remember the row

    LDX conveyor_list_end             ; offset of the first free entry
    CPX #CONVEYOR_LIST_SIZE           ; is the list full?
    BEQ refused                       ; yes: no room for another conveyor

    LDA conveyor_dir                  ; direction 0..3
    CLC                               ; clear carry before adding
    ADC #CONVEYOR_FIRST_TILE          ; tile index = first conveyor tile + direction
    TAY                               ; Y = the tile to write
    JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    JSR QueueTileWrite                ; the NMI will write it
    BCS refused                       ; queue full: do not touch the list either

    LDX conveyor_list_end             ; offset of the first free entry
    LDA conveyor_x                    ; byte 1: x position
    STA conveyor_list + CONVEYOR_ENTRY_X,X ; store it
    LDA conveyor_y                    ; byte 2: y position
    STA conveyor_list + CONVEYOR_ENTRY_Y,X ; store it
    LDA conveyor_dir                  ; byte 3: direction
    STA conveyor_list + CONVEYOR_ENTRY_DIR,X ; store it
    INX                               ; the list is one entry longer
    INX                               ; ...
    INX                               ; ...
    STX conveyor_list_end             ; save the new end of the list

    CLC                               ; carry clear = placed
    RTS                               ; return to caller
refused:
    SEC                               ; carry set = not placed, nothing was changed
    RTS                               ; return to caller
.endproc

.proc RotateConveyor
    LDA conveyor_dir                  ; load current direction
    CLC                               ; clear carry before adding
    ADC #$01                          ; next direction
    AND #CONVEYOR_DIR_MASK            ; wrap 3 -> 0
    STA conveyor_dir                  ; save new direction

    RTS                               ; return to caller
.endproc

.proc RemoveConveyor
    STA conveyor_x                    ; remember the column
    STX conveyor_y                    ; remember the row

    ; LDA conveyor_x                    ; column
    ; LDX conveyor_y                    ; row
    JSR FindConveyor                  ; X = offset of its entry
    BCC notFound                      ; there is no conveyor here: nothing to remove
    STX conveyor_slot                 ; keep the offset of the entry

    LDY #EMPTY_TILE                   ; Y = the tile to write: the empty tile
    JSR PositionToAddress             ; A = low byte, X = high byte of its PPU address
    JSR QueueTileWrite                ; the NMI will write it
    BCS notFound                      ; queue full: nothing was changed

    ; fill the hole with the last entry, so the list stays without gaps
    LDX conveyor_slot                 ; X = offset of the removed entry
    LDA conveyor_list_end             ; bytes in use
    SEC                               ; set carry before subtracting
    SBC #CONVEYOR_ENTRY_SIZE          ; offset of the last entry
    STA conveyor_list_end             ; the list is one entry shorter
    TAY                               ; Y = offset of the last entry
    CPX conveyor_list_end             ; was the removed entry the last one?
    BEQ removed                       ; yes: nothing to move
    LDA conveyor_list + CONVEYOR_ENTRY_X,Y ; x of the last entry
    STA conveyor_list + CONVEYOR_ENTRY_X,X ; into the hole
    LDA conveyor_list + CONVEYOR_ENTRY_Y,Y ; y of the last entry
    STA conveyor_list + CONVEYOR_ENTRY_Y,X ; into the hole
    LDA conveyor_list + CONVEYOR_ENTRY_DIR,Y ; direction of the last entry
    STA conveyor_list + CONVEYOR_ENTRY_DIR,X ; into the hole
removed:
    JSR CheckItemsOnRemoval                   ; items on that belt, or on their way to it, disappear with it
    CLC                               ; carry clear = removed
    RTS                               ; return to caller
notFound:
    SEC                               ; carry set = nothing was removed
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; InitConveyor - reset the animation and the items
;---------------------------------------------------------------------
.proc InitConveyor
    LDA #CONVEYOR_STEP_FRAMES         ; frames per animation step
    STA conveyor_timer                ; start the countdown of the first step
    LDA #$00                          ; step 0 = frame A, normal colours
    STA conveyor_step                 ; the step that must be on screen
    STA conveyor_dir                  ; the first conveyor to place points right (direction 0)
    STA conveyor_list_end             ; the conveyor list is empty
    STA conveyor_stepping             ; this is not a step frame
    STA item_rr                       ; the round robin starts at item 0
    STA item_start                    ; the even slots start with slot 0
    STA item_phase                    ; ...
    STA item_count                    ; no items yet
    LDA #$01                          ; the odd slots start with slot 1
    STA item_start + 1                ; ...
    LDA #$FF                          ; a value that is not a step
    STA conveyor_shown                ; forces the first DrawConveyor to write the palette

    LDX #$00                          ; X = item index
initLoop:
    LDA #ITEM_FREE                    ; every slot is unused
    STA item_type,X                   ; mark it
    LDA #ITEM_NO_NEXT                 ; no belt reserved
    STA item_ndir,X                   ; ...
    STA item_from,X                   ; and nothing to release
    LDA #$00                          ; zero for the rest
    STA item_x,X                      ; x = 0
    STA item_y,X                      ; y = 0
    STA item_dir,X                    ; direction right
    STA item_prog,X                   ; in the center of its cell
    INX                               ; next item
    CPX #MAX_ITEMS                    ; all items done?
    BNE initLoop                      ; no: continue

    LDY #$00                          ; Y = offset in the item block of oam_copy
hideLoop:
    LDA #ITEM_HIDDEN_Y                ; park the sprite below the visible screen
    STA oam_copy + OAM_ITEMS_START,Y  ; (items own OAM_ITEMS_START.., never the cursor or the workers)
    INY                               ; next sprite is 4 bytes further
    INY                               ; ...
    INY                               ; ...
    INY                               ; ...
    CPY #ITEM_OAM_BYTES               ; all item sprites hidden?
    BNE hideLoop                      ; no: continue

    JSR DebugInit                     ; the debug spawner starts from the beginning (does nothing when it is off)

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; UpdateConveyor - main loop, once per frame (NOT in NMI)
; Every frame: a few items look at the cell in front of them, the item sprites are built.
; Every CONVEYOR_STEP_FRAMES-th frame: all items move 1 px and the next animation step is
; published for the NMI (last, so the NMI never sees half an update).
;---------------------------------------------------------------------
.proc UpdateConveyor
    DEC conveyor_timer                ; one more video frame has passed
    BNE noStep                        ; not time for a new step yet

    LDA #CONVEYOR_STEP_FRAMES         ; reload the frame countdown
    STA conveyor_timer                ; for the next step
    JSR ItemStep                      ; items move 1 px, like the belt texture does
    LDA #$01                          ; remember that the animation steps in this frame
    STA conveyor_stepping             ; ...
    JSR DebugSpawn                    ; put a test item on the first conveyor now and then (does nothing when it is off)
noStep:
    JSR ItemDecisions                 ; a few items look at the cell in front of them
    JSR BuildItemSprites              ; write the item sprites for this frame

    LDA conveyor_stepping             ; was this a step frame?
    BEQ done                          ; no: nothing to publish
    LDA #$00                          ; clear the flag again
    STA conveyor_stepping             ; ...
    LDA conveyor_step                 ; current step
    CLC                               ; clear carry before adding
    ADC #$01                          ; next step
    AND #CONVEYOR_STEP_MASK           ; wrap 3 -> 0
    STA conveyor_step                 ; publish LAST: the NMI never sees half an update
done:
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ItemCells - the cells around an item
; IN:  X = item index (kept)
; OUT: item_cx / item_cy = the cell the item is on, or the cell it is sliding away from
;      item_tx / item_ty = the cell in front of it (one step in its direction)
; Changes A and Y.
;---------------------------------------------------------------------
.proc ItemCells
    LDY item_dir,X                    ; Y = the direction it moves in
    LDA item_x,X                      ; sprite x in pixels
    CLC                               ; clear carry before adding
    ADC ItemDirBiasX,Y                ; +7 when sliding left, so the division rounds to the cell it came from
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8 = tile column
    STA item_cx                       ; keep it
    LDA item_y,X                      ; sprite y in pixels
    CLC                               ; clear carry before adding
    ADC ItemDirBiasY,Y                ; +7 when sliding up
    LSR A                             ; / 2
    LSR A                             ; / 4
    LSR A                             ; / 8 = tile row
    STA item_cy                       ; keep it
    LDA item_cx                       ; the column of its cell
    CLC                               ; clear carry before adding
    ADC ItemDirDx,Y                   ; + 0, +1 or $FF (-1)
    STA item_tx                       ; the column in front of it
    LDA item_cy                       ; the row of its cell
    CLC                               ; clear carry before adding
    ADC ItemDirDy,Y                   ; + 0, +1 or $FF (-1)
    STA item_ty                       ; the row in front of it

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ReleaseCell - clear the 'item on this belt' flag of the conveyor on a tile
; IN: A = x (tile column), X = y (tile row). Nothing happens when there is no conveyor there.
; Changes A and X.
;---------------------------------------------------------------------
.proc ReleaseCell
    JSR FindConveyor                  ; X = offset of its entry
    BCC done                          ; no conveyor (anymore): nothing to release
    LDA conveyor_list + CONVEYOR_ENTRY_DIR,X ; direction + flag
    AND #(CONVEYOR_ENTRY_OCCUPIED ^ $FF) ; clear the flag
    STA conveyor_list + CONVEYOR_ENTRY_DIR,X ; save it
done:
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ItemPrevCell - the cell an item came from, for an item that still has to release it
; IN:  X = item index (kept), item_cx / item_cy as set by ItemCells, item_from,X is not ITEM_NO_NEXT
; OUT: item_px / item_py. Changes A and Y.
;---------------------------------------------------------------------
.proc ItemPrevCell
    LDY item_from,X                   ; Y = the direction of its last slide
    LDA item_cx                       ; the cell it is on now ...
    SEC                               ; set carry before subtracting
    SBC ItemDirDx,Y                   ; ... one step back
    STA item_px                       ; keep it
    LDA item_cy                       ; the same for the row
    SEC                               ; set carry before subtracting
    SBC ItemDirDy,Y                   ; ...
    STA item_py                       ; keep it

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; RemoveItem - take an item out of the game: every belt cell it held is free again and the slot can
; be used for a new item. Its sprite disappears (BuildItemSprites only draws items that are in use).
; Used when a building has taken the item, and when its belt is removed.
; IN: X = item index (of an item that is in use). Changes A, X and Y.
;---------------------------------------------------------------------
.proc RemoveItem
    STX item_cur                      ; keep the item
    JSR ItemCells                     ; the cells around it
    LDA item_cx                       ; the cell it is on (or sliding away from)
    LDX item_cy                       ; ...
    JSR ReleaseCell                   ; free it
    LDX item_cur                      ; X = the item again
    LDA item_ndir,X                   ; has it reserved the belt in front of it?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ checkPrev                     ; no
    LDA item_tx                       ; yes: free that one too
    LDX item_ty                       ; ...
    JSR ReleaseCell                   ; ...
    LDX item_cur                      ; X = the item again
checkPrev:
    LDA item_from,X                   ; has it released the cell it came from?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ freeSlot                      ; yes
    JSR ItemPrevCell                  ; no: that cell is held by this item as well
    LDA item_px                       ; ...
    LDX item_py                       ; ...
    JSR ReleaseCell                   ; free it
    LDX item_cur                      ; X = the item again
freeSlot:
    LDA #ITEM_FREE                    ; the slot is unused from now on
    STA item_type,X                   ; ...
    LDA #ITEM_NO_NEXT                 ; forget the reservation and the release
    STA item_ndir,X                   ; ...
    STA item_from,X                   ; ...
    LDA #$00                          ; and the progress
    STA item_prog,X                   ; ...
    DEC item_count                    ; one item less

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; SpawnItem - put a new item in the middle of a conveyor (see the list at the top of the file)
; IN: A = x, X = y (tile of the conveyor), Y = item id
; OUT: carry clear = spawned, carry set = refused
;---------------------------------------------------------------------
.proc SpawnItem
    STA conveyor_x                    ; keep the column
    STX conveyor_y                    ; keep the row
    STY spawn_type                    ; keep the item id

    LDX #$00                          ; look for a free item slot
findSlot:
    LDA item_type,X                   ; is this slot unused?
    CMP #ITEM_FREE                    ; ...
    BEQ gotSlot                       ; yes
    INX                               ; next slot
    CPX #MAX_ITEMS                    ; all slots checked?
    BNE findSlot                      ; no: continue
    SEC                               ; carry set = all slots are in use
    RTS                               ; return to caller
gotSlot:
    STX spawn_slot                    ; keep the slot

    LDA conveyor_x                    ; the tile the item must go on
    LDX conveyor_y                    ; ...
    JSR FindConveyor                  ; X = offset of that conveyor's entry
    BCC refused                       ; there is no conveyor there
    LDA conveyor_list + CONVEYOR_ENTRY_DIR,X ; direction + flag
    BMI refused                       ; bit 7 set: another item is already on that belt
    ORA #CONVEYOR_ENTRY_OCCUPIED      ; the belt is occupied from now on
    STA conveyor_list + CONVEYOR_ENTRY_DIR,X ; ...
    AND #CONVEYOR_DIR_MASK            ; the direction of the belt
    LDX spawn_slot                    ; X = the item slot
    STA item_dir,X                    ; the item moves that way
    LDA spawn_type                    ; the item id
    STA item_type,X                   ; the slot is in use from now on
    LDA conveyor_x                    ; tile column
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8 = pixels
    STA item_x,X                      ; the item sits exactly on the tile
    LDA conveyor_y                    ; tile row
    ASL A                             ; * 2
    ASL A                             ; * 4
    ASL A                             ; * 8 = pixels
    STA item_y,X                      ; ...
    LDA #ITEM_NO_NEXT                 ; no belt reserved in front of it yet
    STA item_ndir,X                   ; ...
    STA item_from,X                   ; and no cell to release
    LDA #$00                          ; in the center of its cell
    STA item_prog,X                   ; ...
    INC item_count                    ; one item more

    CLC                               ; carry clear = spawned
    RTS                               ; return to caller
refused:
    SEC                               ; carry set = refused
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ItemStep - on every animation step: every item that is sliding moves 1 px along its belt
; (an item that has not reserved the next belt yet waits). At 8 px it has arrived in the center
; of the next cell, turns onto the direction of the belt it reserved and remembers which way it
; came (item_from), because the cell behind it is only released later, in ItemDecide.
;---------------------------------------------------------------------
.proc ItemStep
    LDX #$00                          ; X = item index
stepLoop:
    LDA item_type,X                   ; is this slot in use?
    CMP #ITEM_FREE                    ; ...
    BEQ nextItem                      ; no: skip it
    LDA item_prog,X                   ; is it already sliding?
    BNE slide                         ; yes: move it
    LDA item_ndir,X                   ; centered on a cell: has it reserved the next belt?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ nextItem                      ; no: it waits for ItemDecide
slide:
    LDY item_dir,X                    ; Y = the direction it moves in
    LDA item_x,X                      ; current x
    CLC                               ; clear carry before adding
    ADC ItemDirDx,Y                   ; add 0, +1 or -1
    STA item_x,X                      ; save it
    LDA item_y,X                      ; current y
    CLC                               ; clear carry before adding
    ADC ItemDirDy,Y                   ; add 0, +1 or -1
    STA item_y,X                      ; save it
    INC item_prog,X                   ; one pixel further
    LDA item_prog,X                   ; has it slid a whole cell?
    CMP #ITEM_CELL_SIZE               ; ...
    BNE nextItem                      ; no: keep sliding next step

    LDA item_dir,X                    ; arrived in the center of the next cell: remember which way it came,
    STA item_from,X                   ; so ItemDecide releases the cell behind it
    LDA item_ndir,X                   ; and turn onto the belt it is on now
    STA item_dir,X                    ; ...
    LDA #ITEM_NO_NEXT                 ; it has to look around again
    STA item_ndir,X                   ; ...
    LDA #$00                          ; centered on its new cell
    STA item_prog,X                   ; ...

nextItem:
    INX                               ; next item
    CPX #MAX_ITEMS                    ; all items done?
    BNE stepLoop                      ; no: continue

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ItemDecide - an item that is centered on a cell and not sliding: first release the cell it came
; from (if it still holds it), then look at the cell in front of it
; IN: X = item index (an item in use, prog = 0, no belt reserved)
;
; In front of it is
;   a conveyor no other item holds -> reserve it (item_ndir = its direction): the item slides on the next step
;   a conveyor another item holds   -> do nothing, we try again the next time this item is looked at
;   a building                       -> hand the item over, see below
;   nothing                          -> do nothing: the item waits at the end of the belt
;---------------------------------------------------------------------
.proc ItemDecide
    STX item_cur                      ; keep the item
    JSR ItemCells                     ; its cell and the cell in front of it
    LDX item_cur                      ; X = the item again
    LDA item_from,X                   ; does it still hold the cell it came from?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ lookAhead                     ; no
    JSR ItemPrevCell                  ; yes: that cell is free for the item behind it now
    LDA item_px                       ; ...
    LDX item_py                       ; ...
    JSR ReleaseCell                   ; ...
    LDX item_cur                      ; X = the item again
    LDA #ITEM_NO_NEXT                 ; nothing left to release
    STA item_from,X                   ; ...
lookAhead:
    LDA item_tx                       ; the cell in front of it
    LDX item_ty                       ; ...
    JSR FindConveyor                  ; is that a conveyor?
    BCC notConveyor                   ; no
    LDA conveyor_list + CONVEYOR_ENTRY_DIR,X ; direction + flag of that belt
    BMI done                          ; another item holds it: wait
    ORA #CONVEYOR_ENTRY_OCCUPIED      ; reserve the belt for this item
    STA conveyor_list + CONVEYOR_ENTRY_DIR,X ; ...
    AND #CONVEYOR_DIR_MASK            ; the direction of that belt
    LDX item_cur                      ; X = the item again
    STA item_ndir,X                   ; it slides there on the next animation step and turns onto that belt
    RTS                               ; return to caller
notConveyor:
    JSR TryHandItemToBuilding           ; the buildings can take it
done:
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; TryHandItemToBuilding - the cell in front of an item is not a conveyor: is it a building that takes the item?
; IN: item_cur = the item, item_tx / item_ty = the cell in front of it
;
; Every building type has two subroutines, and a switch above (ITEM_HOOK_...) that you set to 1 when they exist:
;   FindX          IN: A = x, X = y (tile)        OUT: carry set = a building X covers that tile, X = its slot
;                                                       carry clear = none (CPU only, like FindConveyor)
;                  A building that covers more than one tile (a factory) must answer for every tile it covers.
;   TakeXInput     IN: A = item id, X = slot      OUT: carry set = taken (it is in the building now),
;                                                       carry clear = refused (full / not wanted): the item waits
;                  The building must not touch OAM: when it takes the item, RemoveItem makes the sprite disappear.
; Each type is its own proc, because ca65 wants the .if on file level and not inside a proc.
;---------------------------------------------------------------------
.proc TryHandItemToBuilding
    JSR TryHandToFactory                ; a factory in front of the item?
    BCS done                          ; yes: it took the item, or it is full and the item waits
    JSR TryHandToRefinery               ; a refinery?
    BCS done                          ; yes
    JSR TryHandToSellingPoint           ; a selling point? (if not, the item waits at the end of the belt)
done:
    RTS                               ; return to caller
.endproc

; OUT of each TryHandToX: carry set = a building of that type is in front of the item (it took the item, or is full),
;                       carry clear = no building of that type is there
.proc TryHandToFactory
    LDA item_tx                       ; the cell in front of the item
    LDX item_ty                       ; ...
    JSR FindFactory                   ; X = the factory's slot
    BCC none                          ; no factory there
    LDY item_cur                      ; Y = the item
    LDA item_dir,Y                    ; A = the direction the item moves in
    JSR SellingPointAccepts           ; X = slot (kept): does the factory take items from this side?
    BCC waits                         ; no, it comes in at the side or the front: the item waits on the belt
    LDY item_cur                      ; Y = the item
    LDA item_type,Y                   ; A = its item id
    JSR TakeFactoryInput              ; the factory handles the incoming item
    BCC waits                         ; refused: the item waits on the belt
    LDX item_cur                      ; X = the item
    JSR RemoveItem                      ; make its sprite disappear and free the slot
waits:
    SEC                               ; carry set = a factory is in front of the item
    RTS                               ; return to caller
none:
    CLC                               ; carry clear = no factory there
    RTS                               ; return to caller
.endproc

.proc TryHandToRefinery
    LDA item_tx                       ; the cell in front of the item
    LDX item_ty                       ; ...
    JSR FindRefinery                  ; X = the refinery's slot
    BCC none                          ; no refinery there
    LDY item_cur                      ; Y = the item
    LDA item_dir,Y                    ; A = the direction the item moves in
    JSR RefineryAccepts               ; X = slot (kept): does the refinery take items from this side?
    BCC waits                         ; no, it comes in at the side or the front: the item waits on the belt
    LDY item_cur                      ; Y = the item
    LDA item_type,Y                   ; A = its item id
    JSR TakeRefineryInput             ; the refinery handles the incoming item
    BCC waits                         ; refused: the item waits on the belt
    LDX item_cur                      ; X = the item
    JSR RemoveItem                      ; make its sprite disappear and free the slot
waits:
    SEC                               ; carry set = a refinery is in front of the item
    RTS                               ; return to caller
none:
    CLC                               ; carry clear = no refinery there
    RTS                               ; return to caller
.endproc

.proc TryHandToSellingPoint
    LDA item_tx                       ; the cell in front of the item
    LDX item_ty                       ; ...
    JSR FindSellingPoint              ; X = the selling point's slot
    BCC none                          ; no selling point there
    LDY item_cur                      ; Y = the item
    LDA item_dir,Y                    ; A = the direction the item moves in
    JSR SellingPointAccepts           ; X = slot (kept): does the selling point take items from this side?
    BCC waits                         ; no, it comes in at the side or the front: the item waits on the belt
    LDY item_cur                      ; Y = the item
    LDA item_type,Y                   ; A = its item id
    JSR SellItem         ; the selling point handles the incoming item (sells it)
    BCC waits                         ; refused: the item waits on the belt
    LDX item_cur                      ; X = the item
    JSR RemoveItem                      ; make its sprite disappear and free the slot
waits:
    SEC                               ; carry set = a selling point is in front of the item
    RTS                               ; return to caller
none:
    CLC                               ; carry clear = no selling point there
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; ItemDecisions - every frame: look at the next ITEMS_PER_FRAME items (round robin) and let those
; that are waiting in the center of a cell decide. Every item gets a turn at least once per animation step.
;---------------------------------------------------------------------
.proc ItemDecisions
    LDA #ITEMS_PER_FRAME              ; items to look at in this frame
    STA item_budget                   ; ...
decideLoop:
    LDX item_rr                       ; X = the item that is next
    LDA item_type,X                   ; is this slot in use?
    CMP #ITEM_FREE                    ; ...
    BEQ nextItem                      ; no: skip it
    LDA item_prog,X                   ; is it centered on a cell?
    BNE nextItem                      ; no: it is sliding
    LDA item_ndir,X                   ; has it reserved the next belt already?
    CMP #ITEM_NO_NEXT                 ; ...
    BNE nextItem                      ; yes: it slides on the next animation step
    JSR ItemDecide                    ; look at the cell in front of it
nextItem:
    INC item_rr                       ; the next item is next time
    LDA item_rr                       ; wrap around after the last item
    CMP #MAX_ITEMS                    ; ...
    BNE counted                       ; ...
    LDA #$00                          ; ...
    STA item_rr                       ; ...
counted:
    DEC item_budget                   ; one item looked at
    BNE decideLoop                    ; more to look at in this frame

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; CheckItemsOnRemoval - a conveyor was removed: remove the items that were on it (or sliding away from it)
; and the items that were sliding towards it. An item that only still had to release the removed
; cell stays: there is nothing left to release. conveyor_x / conveyor_y = the tile of the removed conveyor.
;---------------------------------------------------------------------
.proc CheckItemsOnRemoval
    LDX #$00                          ; X = item index
dropLoop:
    STX item_scan                     ; keep the loop counter (RemoveItem changes X)
    LDA item_type,X                   ; is this slot in use?
    CMP #ITEM_FREE                    ; ...
    BEQ nextItem                      ; no: skip it
    JSR ItemCells                     ; its cell and the cell in front of it
    LDA item_cx                       ; is it on (or sliding away from) the removed belt?
    CMP conveyor_x                    ; ...
    BNE notOnIt                       ; no
    LDA item_cy                       ; ...
    CMP conveyor_y                    ; ...
    BEQ dropIt                        ; yes: it goes
notOnIt:
    LDA item_ndir,X                   ; has it reserved the belt in front of it?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ checkPrev                     ; no
    LDA item_tx                       ; is the belt it reserved the removed one?
    CMP conveyor_x                    ; ...
    BNE checkPrev                     ; no
    LDA item_ty                       ; ...
    CMP conveyor_y                    ; ...
    BEQ dropIt                        ; yes: it goes
checkPrev:
    LDA item_from,X                   ; does it still have to release the cell it came from?
    CMP #ITEM_NO_NEXT                 ; ...
    BEQ nextItem                      ; no
    JSR ItemPrevCell                  ; is that the removed belt?
    LDA item_px                       ; ...
    CMP conveyor_x                    ; ...
    BNE nextItem                      ; no
    LDA item_py                       ; ...
    CMP conveyor_y                    ; ...
    BNE nextItem                      ; no
    LDX item_scan                     ; yes: the belt is gone, there is nothing left to release
    LDA #ITEM_NO_NEXT                 ; ...
    STA item_from,X                   ; ...
    JMP nextItem                      ; the item itself stays
dropIt:
    JSR RemoveItem                      ; X = the item
nextItem:
    LDX item_scan                     ; X = the item again
    INX                               ; next item
    CPX #MAX_ITEMS                    ; all items done?
    BNE dropLoop                      ; no: continue

    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; BuildItemSprites - write the sprites of the items that are in use into the item block of oam_copy.
; The hardware draws at most 8 sprites per scanline and 64 sprites in total; what does not fit is
; not drawn, always the sprites that come last in OAM. So the order changes every frame:
;   - the items in the even slots and the items in the odd slots are written as two groups; the
;     group that goes first changes every frame (item_phase). A sprite that is dropped is therefore
;     dropped for one frame at a time and comes back in the next one: it flickers fast (30 Hz),
;     which looks like a half transparent sprite, instead of being gone for a long time.
;   - inside a group the walk starts at another item every frame (AdvanceStart), so it is not
;     always the same items of a group that are dropped. This only happens with more than
;     ITEM_FLICKER_ABOVE items: with fewer, nothing is dropped.
; The even / odd split spreads items that were spawned right after each other over both groups.
; With more items than ITEM_OAM_SLOTS sprite slots the items that do not get a slot change every frame too.
;---------------------------------------------------------------------
.proc BuildItemSprites
    LDA item_phase                    ; the other parity goes first than in the last frame
    EOR #$01                          ; ...
    STA item_phase                    ; ...
    TAX                               ; X = the parity that goes first
    LDY #$00                          ; Y = offset in the item block of oam_copy
    LDA item_start,X                  ; the slot it starts with
    TAX                               ; X = that slot
    JSR WriteGroupSprites             ; the first group
    LDA item_phase                    ; the other parity
    EOR #$01                          ; ...
    TAX                               ; ...
    LDA item_start,X                  ; the slot it starts with
    TAX                               ; X = that slot
    JSR WriteGroupSprites             ; the second group
hideRest:
    CPY #ITEM_OAM_BYTES               ; are all sprite slots written?
    BCS moveOn                        ; yes
    LDA #ITEM_HIDDEN_Y                ; hide the sprite slots that are not used
    STA oam_copy + OAM_ITEMS_START,Y  ; ...
    INY                               ; next sprite slot is 4 bytes further
    INY                               ; ...
    INY                               ; ...
    INY                               ; ...
    JMP hideRest                      ; next one
moveOn:
    LDA item_count                    ; how many items are in use?
    CMP #(ITEM_FLICKER_ABOVE + 1)     ; more than 8: the 8 sprites per scanline limit can be hit
    BCC done                          ; no: nothing is dropped, the starting items stay
    LDX #$00                          ; the even slots move on ...
    JSR AdvanceStart                  ; ...
    LDX #$01                          ; ... and the odd slots
    JSR AdvanceStart                  ; ...
done:
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; WriteGroupSprites - write the sprites of the items in one parity of the slots, starting at one slot
; and wrapping around once (MAX_ITEMS / 2 slots)
; IN:  X = the slot to start with, Y = offset in the item block of oam_copy
; OUT: Y = offset after the last sprite that was written (nothing is written when the block is full)
; Changes A and X.
;---------------------------------------------------------------------
.proc WriteGroupSprites
    LDA #(MAX_ITEMS / 2)              ; the number of slots of this parity
    STA item_left                     ; ...
groupLoop:
    CPY #ITEM_OAM_BYTES               ; are all sprite slots used?
    BCS done                          ; yes: the other items are not drawn this frame
    LDA item_type,X                   ; is this slot in use?
    CMP #ITEM_FREE                    ; ...
    BEQ nextSlot                      ; no: skip it
    STX item_cur                      ; keep the slot
    TAX                               ; X = its item id
    LDA ItemTiles,X                   ; its sprite tile
    STA oam_copy + OAM_ITEMS_START + 1,Y ; tile
    LDA ItemPalettes,X                ; its sprite palette (in front of the background: bit 5 stays 0)
    STA oam_copy + OAM_ITEMS_START + 2,Y ; attributes
    LDX item_cur                      ; X = the slot again
    LDA item_x,X                      ; x in pixels
    STA oam_copy + OAM_ITEMS_START + 3,Y ; sprite x
    LDA item_y,X                      ; y in pixels
    SEC                               ; set carry before subtracting
    SBC #$01                          ; sprites are drawn 1 line lower than their y
    STA oam_copy + OAM_ITEMS_START,Y  ; sprite y
    INY                               ; next sprite slot is 4 bytes further
    INY                               ; ...
    INY                               ; ...
    INY                               ; ...
nextSlot:
    INX                               ; the next slot of the same parity
    INX                               ; ...
    CPX #MAX_ITEMS                    ; wrap around after the last slot
    BCC counted                       ; ...
    TXA                               ; ...
    SEC                               ; ...
    SBC #MAX_ITEMS                    ; ...
    TAX                               ; ...
counted:
    DEC item_left                     ; one slot looked at
    BNE groupLoop                     ; more to look at
done:
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; AdvanceStart - let one parity start with the next item that is in use
; IN: X = the parity (0 even slots, 1 odd slots), kept. Changes A and Y.
; Nothing changes when there is no item in use in that parity.
;---------------------------------------------------------------------
.proc AdvanceStart
    LDA #(MAX_ITEMS / 2)              ; look at most once around the slots of this parity
    STA item_left                     ; ...
    LDA item_start,X                  ; the slot it starts with now
    TAY                               ; Y = the slot that is looked at
nextSlot:
    INY                               ; the next slot of the same parity
    INY                               ; ...
    CPY #MAX_ITEMS                    ; wrap around after the last slot
    BCC checkSlot                     ; ...
    TYA                               ; ...
    SEC                               ; ...
    SBC #MAX_ITEMS                    ; ...
    TAY                               ; ...
checkSlot:
    LDA item_type,Y                   ; is this slot in use?
    CMP #ITEM_FREE                    ; ...
    BNE found                         ; yes: start with it from now on
    DEC item_left                     ; one slot looked at
    BNE nextSlot                      ; more to look at
    RTS                               ; none in use: the start stays
found:
    TYA                               ; the new starting slot
    STA item_start,X                  ; ...
    RTS                               ; return to caller
.endproc

;---------------------------------------------------------------------
; Debug spawner (CONVEYOR_DEBUG_SPAWN = 1): every CONVEYOR_DEBUG_STEPS steps put the next item type on
; the first conveyor, to see the items without any deposit points. When it is off both are empty.
;---------------------------------------------------------------------
.if CONVEYOR_DEBUG_SPAWN
.proc DebugInit
    LDA #$00                          ; start with item id 0
    STA debug_type                    ; ...
    LDA #CONVEYOR_DEBUG_STEPS         ; steps between two debug items
    STA debug_timer                   ; start its countdown

    RTS                               ; return to caller
.endproc

.proc DebugSpawn
    DEC debug_timer                   ; one more step
    BNE done                          ; not yet
    LDA #CONVEYOR_DEBUG_STEPS         ; reload the countdown
    STA debug_timer                   ; ...
    LDA conveyor_list_end             ; are there conveyors?
    BEQ done                          ; no
    LDA conveyor_list + CONVEYOR_ENTRY_X ; the first conveyor in the list
    LDX conveyor_list + CONVEYOR_ENTRY_Y ; ...
    LDY #$02                    ; the item type of this one
    JSR SpawnItem                     ; (refused when its belt is busy: then the same type is tried next time)
    BCS done                          ; refused
    INC debug_type                    ; next type next time
    LDA debug_type                    ; wrap around after ITEM_FOOD
    CMP #(ITEM_FOOD + 1)              ; ...
    BNE done                          ; ...
    LDA #$00                          ; ...
    STA debug_type                    ; ...
done:
    RTS                               ; return to caller
.endproc
.else
.proc DebugInit
    RTS                               ; debug spawner is off
.endproc

.proc DebugSpawn
    RTS                               ; debug spawner is off
.endproc
.endif

; ---------------------------------------------------------------------
; DrawConveyor - call from NMI, VBlank only
; Writes the two palette bytes when the step changed (about 80 cycles) and
; always returns the PPUCTRL background pattern table bit in A.
; The caller must write PPUCTRL ($2000) and the scroll AFTER this call.
; ---------------------------------------------------------------------
.proc DrawConveyor
    LDA conveyor_step                 ; step that must be on screen
    CMP conveyor_shown                ; is it already on screen?
    BEQ ready                         ; yes: no palette write needed
    STA conveyor_shown                ; remember what is on screen from now on

    LSR A                             ; A = 0 for steps 0 and 1, 1 for steps 2 and 3
    TAX                               ; X = colour order: 0 normal, 1 swapped
    EOR #$01                          ; A = the opposite order
    TAY                               ; Y = the opposite order

    BIT PPU_STATUS                    ; reset the PPU address latch
    LDA #CONVEYOR_PALETTE_HIGH        ; high byte of $3F05
    STA PPU_ADDR                      ; first address write
    LDA #CONVEYOR_PALETTE_LOW         ; low byte of $3F05
    STA PPU_ADDR                      ; second address write
    LDA PaletteData + 5,X             ; colour 1: dark when normal, light when swapped
    STA PPU_DATA                      ; write $3F05 (address auto-increments)
    LDA PaletteData + 5,Y             ; colour 2: light when normal, dark when swapped
    STA PPU_DATA                      ; write $3F06
ready:

    LDA conveyor_shown                ; step that is on screen
    AND #%00000001                    ; 0 = frame A (pattern table 0), 1 = frame B (pattern table 1)
    ASL A                             ; move bit 0 up to bit 4
    ASL A                             ; ...
    ASL A                             ; ...
    ASL A                             ; ... = PPUCTRL background pattern table select
    RTS                               ; return to caller
.endproc

;; draws all conveyors
;; registers used: A, X, Y
.proc DrawAllConveyors
    LDY #$00

    ;; check if there are any conveyors in the list

loopConveyor:
    CPY conveyor_list_end   ; check if amount of containers is 0
    BEQ end                 ; jumpt to the end if so

    LDA conveyor_list, Y    ; load x position of conveyor
    STA conveyor_x          ; store in x variable for getting vram position
    INY                     ; increment byte index (y position byte)
    LDA conveyor_list, Y    ; load y position of conveyor
    STA conveyor_y          ; store in y variable for getting vram position
    INY                     ; increment byte index (rotation byte)

    JSR PositionToAddress   ; get position of the conveyor in vram
    STX PPU_ADDR            ; store high byte in ppu address
    STA PPU_ADDR            ; store low byte in ppu address

    LDA conveyor_list, Y    ; load first conveyor tile in A    AND #DIRECTION_MASK    ; remove occupied flag to get proper rotation tile
    AND #CONVEYOR_DIR_MASK  ; remove occupied flag to get proper rotation tile
    CLC                     ; clear carry for arithmetic
    ADC #CONVEYER_RIGHT     ; add rotation offset

    STA PPU_DATA    ; store tile with needed rotation in vram

    INY                     ; next conveyor first byte (x position)
    JMP loopConveyor

end:
    RTS
.endproc