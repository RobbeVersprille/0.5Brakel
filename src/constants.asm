;; ----------------------------------------------
;; FLAG/STATE CONSTANTS
;; ----------------------------------------------
.enum
    DEPOSIT_STATE           ; Deposit
    CONVEYOR_STATE          ; Conveyor
    REFINERY_STATE          ; Refinery      
    FACTORY_STATE           ; Factory     
    COLLECTION_STATE        ; Collection     
    WORKER_STATE            ; Worker 
    DESTROY_STATE           ; Destroy
    DEBUG_COIN_STATE        ; Debug (Add coins)
.endenum

    PAUSED_FLAG          = %00000001 ; bit 0 = paused
    PAUSE_MENU_SELECTION = %00000010 ; bit 1 = Selected pause menu (0 = continue, 1 = quit)
    BUILD_MENU_FLAG      = %00000100 ; bit 2 = build mode
    IS_BUILDING_FLAG     = %00001000 ; bit 3 = is building flag
    ROTATE_FLAG          = %00010000 ; bit 4 = rotate selected item
    TITLE_SCREEN         = %00100000 ; bit 5 = title screen is playing
    DELETING_FLAG        = %01000000 ; bit 6 = deleting of shit is happening
    GAME_OVER_FLAG            = %10000000 ; bit 7 = Game is game over

;; ----------------------------------------------
;; CURSOR CONSTANTS
;; ----------------------------------------------
CURSOR_START_POS_Y = $0B
CURSOR_START_POS_X = $0F

;; ----------------------------------------------
;; BUTTON/CONTROLLER CONSTANTS
;; ----------------------------------------------

JOYPAD1 =  $4016; 
JOYPAD2 =  $4017; 

A_BUTTON      = %10000000    ; bit 0 = A
B_BUTTON      = %01000000    ; bit 1 = B
SELECT_BUTTON = %00100000    ; bit 2 = Select
START_BUTTON  = %00010000    ; bit 3 = Start     
UP_BUTTON     = %00001000    ; bit 4 = Up    
DOWN_BUTTON   = %00000100    ; bit 5 = Down 
LEFT_BUTTON   = %00000010    ; bit 6 = Left
RIGHT_BUTTON  = %00000001    ; bit 7 = Right  

;; ----------------------------------------------
;; PPU CONSTANTS
;; ----------------------------------------------

; PPU registers
PPU_CTRL = $2000                      ; NMI enable, pattern tables, nametable select
PPU_MASK = $2001                      ; show / hide background and sprites
PPU_STATUS = $2002                    ; VBlank flag, reading it resets the address latch
PPU_SCROLL = $2005                    ; scroll position, written twice (x then y)
PPU_ADDR = $2006                      ; VRAM address, written twice (high then low)
PPU_DATA = $2007                      ; VRAM data

; Nametable
NAMETABLE_0     = $2000     ; first tile of nametable 0
NAMETABLE_2     = $2800     ; first tile of nametable 2
ATTRIBUTE_0     = $23C0     ; first attribute byte of nametable 0
ATTRIBUTE_2     = $2BC0     ; first attribute byte of nametable 2
PALETTE_1_ALL   = %01010101 ; attribute byte: all four 16x16 blocks use background palette 1
PALETTE_BYTES   = 12        ; size of PaletteData in chr.asm (3 palettes of 4 colours)

SCREEN_WIDTH    = $20
SCREEN_HEIGHT   = $1E
SCREEN_ATTR_WIDTH   = SCREEN_WIDTH / ATTR_DIM
SCREEN_ATTR_HEIGHT  = SCREEN_HEIGHT / ATTR_DIM

ATTR_DIM = 4                    ; dimensions of a vram attribute tile
ATTR_SIZE = ATTR_DIM * ATTR_DIM ; amount of tiles a vram attribute tile contains

;; ----------------------------------------------
;; PPU QUEUE CONSTANTS
;; ----------------------------------------------

PPU_QUEUE_ENTRIES = 16                ; ring buffer slots; one stays empty to tell full from empty, so 15 writes fit
PPU_QUEUE_ENTRY_SIZE = 3              ; bytes per entry

;; ==============================================
;;  OAM SLOT MAP (oam_copy: 4 bytes per sprite)
;; ==============================================

OAM_SLOT_SIZE = 4                                ; bytes per sprite: y, tile, attributes, x
OAM_CURSOR = $00                                 ; sprite 0: the cursor (lowest index = drawn in front of the others)
OAM_WORKERS_START = $20
OAM_CORNER1 = OAM_CURSOR + OAM_SLOT_SIZE * 1    ; sprite 1 holds the first corner


OAM_ITEMS_START = $9C                            ; sprite 37: first item (lowest index = drawn in front of the others)
; => first 7 positions reserved for the cursor, following 32 positions reserved for the workers (might be wrong, but this is how I remember it)

OAM_FLIP_H = %01000000          ; attribute bit 6: flip horizontally
OAM_FLIP_V = %10000000          ; attribute bit 7: flip vertically
;; ==============================================
;;  ITEM IDENTIFIERS (shared by conveyors/refineries/factories)
;; ==============================================

ITEM_WOOD   = $00
ITEM_STONE  = $01
ITEM_WHEAT  = $02
ITEM_POTION = $03
ITEM_PLANK  = $04
ITEM_SAND   = $05
ITEM_FOOD   = $06

ITEM_WOOD_PRICE = 5
ITEM_STONE_PRICE = 5
ITEM_WHEAT_PRICE = 5
ITEM_PLANK_PRICE = 20
ITEM_SAND_PRICE = 20
ITEM_POTION_PRICE = 99
ITEM_FOOD_PRICE = 10

ITEM_FOOD_ADD_AMOUNT = 5
MAX_FOOD = 99

;; ==============================================
;;  RESOURCE NODE CONSTANTS
;; ==============================================
RESOURCE_NODE_MEMORY_SIZE = 3
RESOURCE_NODES_ALLOWED = 4

RESOURCE_MIN_Y = $00
RESOURCE_MAX_Y = (HUD_POS_Y-1)/2

RESOURCE_MIN_X = $00
RESOURCE_MAX_X = SCREEN_WIDTH / 2


;; ==============================================
;;  CONVEYOR CONSTANTS
;; ==============================================

MAX_CONVEYORS = 64              ; Maximum number of conveyors in conveyor_list
MAX_ITEMS = 32                  ; item slots in conveyors.asm (6 bytes of RAM each)

;; ==============================================
;;  FACTORY CONSTANTS
;; ==============================================

MAX_FACTORIES = 4              ;Set a limit for the number of factories in the game
FACTORY_QUEUE_ENTRIES = 10      ; tiles in a factory (2x3 or 3x2): queue entries one placement needs
MAX_INVENTORY = 15             ;Limit of 1 resource that a factory can hold
BUILDING_DIRECTION_MASK = %00000011      ;direction mask to make the rotation wrap 3 -> 0

;; ==============================================
;;  REFINERY CONSTANTS
;; ==============================================

MAX_REFINERIES = 12 ; Maximum number of refineries allowed

;; ==============================================
;;  DEPOSIT CONSTANTS
;; ==============================================

MAX_DEPOSITS = 16 ; Maximum number of deposits allowed
DEPOSIT_QUEUE_SIZE = 8 ; FIFO capacity per deposit (kept small for NES RAM limits)
DEPOSIT_QUEUE_MASK = DEPOSIT_QUEUE_SIZE - 1 ; mask used to wrap the circular queue

;; ==============================================
;;  SELLING POINTS CONSTANTS
;; ==============================================

MAX_SELLING_POINTS = 8

;; ==============================================
;;  RESET CONSTANTS
;; ==============================================

MAX_WORKERS = 16

;; ==============================================
;;  RESET CONSTANTS
;; ==============================================

RESET_COLOR_PALETTE_CLEAR = %01010101
START_COLOR_PALETTE_CLEAR = %01010101

RESET_WAIT      = %00000001
START_WAIT      = %00000010
RESET_FINISH    = %00000100
START_FINISH    = %00001000

;; ==============================================
;;  HUD CONSTANTS
;; ==============================================

HUD_WIDTH   = SCREEN_WIDTH
HUD_HEIGHT  = 7
HUD_POS_X   = 0
HUD_POS_Y   = SCREEN_HEIGHT - HUD_HEIGHT

;; HUD UPDATE FLAGS
HUD_UPDATE_COST     = %00000001
HUD_HIDE_COST       = %00000010
HUD_UPDATE_FOOD     = %00000100
HUD_UPDATE_WORKERS  = %00001000
HUD_UPDATE_MONEY    = %00010000

GAME_OVER_DELAY = $FF                ; frames to wait before A is accepted

.enum
    WORKER_AMOUNT_ITEM
    FOOD_AMOUNT_ITEM
    MONEY_AMOUNT_ITEM

    DEPOSIT_ITEM
    CONVEYER_ITEM
    REFINERY_ITEM
    FACTORY_ITEM
    COLLECTION_ITEM
    AREASELECT_ITEM
    WORKER_ITEM
    DESTROY_ITEM
    
    MONEY_DEBUG_ITEM
.endenum


;; ==============================================
;;  POPUP SCREEN CONSTANTS
;; ==============================================

SHOW_POPUP_BACKGROUND   = %00000001
SHOW_PAUSE_SCREEN       = %00000010
SHOW_GAMEOVER_SCREEN    = %00000100
CLOSE_POPUP             = %00001000
IS_VALID_UPDATE         = %10000000
POPUP_YPOS_OFFSET = 3

POPUP_WIDTH  = 16
POPUP_HEIGHT = 8

POPUP_POS_X = (SCREEN_WIDTH - POPUP_WIDTH) / 2
POPUP_POS_Y = ((SCREEN_HEIGHT - POPUP_HEIGHT) / 2) - POPUP_YPOS_OFFSET

POPUP_NAMETABLE_OFFSET = NAMETABLE_0 + (POPUP_POS_Y * SCREEN_WIDTH) + POPUP_POS_X

;; enum for pause screen items
.enum
    PAUSE_TEXT_ITEM
    CONTINUE_ITEM
    QUIT_ITEM
.endenum

;; ==============================================
;;  MONEY CONSTANTS
;; ==============================================

MONEY_BYTES = 5
COST_BYTES = 3

DEBUG_COIN_AMOUNT = 50 ; amount of money given by the debug

;; ==============================================
;;  COST CONSTANTS
;; ==============================================
COST_DEPOSIT_BYTE1 = 10
COST_DEPOSIT_BYTE2 = 00     ; Value = 10

COST_CONVEYOR_BYTE1 = 02
COST_CONVEYOR_BYTE2 = 00    ; Value = 2

COST_AREA_SELECT_BYTE1 = 05
COST_AREA_SELECT_BYTE2 = 00 ; Value = 5

COST_FACTORY_BYTE1 = 50    
COST_FACTORY_BYTE2 = 00     ; Value = 50

COST_REFINERY_BYTE1 = 00   
COST_REFINERY_BYTE2 = 01    ; Value = 100

COST_COLLECTION_BYTE1 = 10
COST_COLLECTION_BYTE2 = 00  ; Value = 10

COST_WORKER_BYTE1 = 01    
COST_WORKER_BYTE2 = 00      ; Value = 1

COST_DESTROY_BYTE1 = 00
COST_DESTROY_BYTE2 = 00     ; Value = 0


;; ==============================================
;;  SoundEffect ENUM
;; ==============================================
.enum
    SFX_BUTTON_PRESSED
    SFX_BUTTON_UNPRESSED
    SFX_DEATH
    SFX_FAILED_INPUT
.endenum
;; ==============================================
;;  PALETTE ENUM
;; ==============================================

;; background palette enums
.enum
    BG_PAL_1
    BG_PAL_2 ; CONVEYOR_PALETTE
    BG_PAL_3
    BG_PAL_4
.endenum

;; sprite palette enums
.enum
    CURSOR_PALETTE
    GHOST_PALLETTE
    SP_PAL_3
    SP_PAL_4
.endenum

;; ==============================================
;;  TILE CONSTANTS
;; ==============================================

.enum
    EMPTY_TILE
    
    CONVEYER_RIGHT
    CONVEYER_DOWN
    CONVEYER_LEFT
    CONVEYER_UP

    WORKER_TILE

    REFINERY_TILE_RIGHT   
    REFINERY_TILE_DOWN
    REFINERY_TILE_LEFT
    REFINERY_TILE_UP

    DEPOSIT_TILE_RIGHT   
    DEPOSIT_TILE_DOWN
    DEPOSIT_TILE_LEFT
    DEPOSIT_TILE_UP

    SELLING_POINT_TILE_RIGHT   
    SELLING_POINT_TILE_DOWN
    SELLING_POINT_TILE_LEFT
    SELLING_POINT_TILE_UP

    TREE_TRUNK_TOP_LEFT    
    TREE_TRUNK_BOTTOM_LEFT
    TREE_TRUNK_TOP_RIGHT
    TREE_TRUNK_BOTTOM_RIGHT

    WHEAT_FIELD_TOP_LEFT
    WHEAT_FIELD_BOTTOM_LEFT
    WHEAT_FIELD_TOP_RIGHT
    WHEAT_FIELD_BOTTOM_RIGHT

    ROCK_TOP_LEFT
    ROCK_BOTTOM_LEFT
    ROCK_TOP_RIGHT
    ROCK_BOTTOM_RIGHT   

    EMPTY_HUD_TILE = $20 ; also part of the font DONT MOVE!!! pinned: EMPTY_HUD_TILE must be $20 (ASCII space)

    CURSOR_TILE
    AREA_SELECT_CURSOR_TILE
    AREA_CORNER_TOP

    FONT_TILE_PROCENT = $25

    ;; item tiles
    PLACEHOLDER_TILE = $27

    OPTION_INDICATOR_TILE = $2D ; also part of the font DONT MOVE!!!

    ;; number tiles
    NUMBER_TILE_0 = $30               ; ASCII '0'
    NUMBER_TILE_1
    NUMEBR_TILE_2
    NUMBER_TILE_3
    NUMBER_TILE_4
    NUMBER_TILE_5
    NUMBER_TILE_6
    NUMBER_TILE_7
    NUMBER_TILE_8
    NUMBER_TILE_9

    FONT_TILE_COLON = $3A                 ; ASCII ':'

    LOGO_TILE_0 = $3B
    LOGO_TILE_1
    LOGO_TILE_2
    LOGO_TILE_3
    LOGO_TILE_4
    LOGO_TILE_5
    LOGO_TILE_6
    LOGO_TILE_7
    LOGO_TILE_8
    LOGO_TILE_9
    LOGO_TILE_10
    LOGO_TILE_11
    LOGO_TILE_12
    LOGO_TILE_13
    LOGO_TILE_14
    LOGO_TILE_15
    LOGO_TILE_16
    LOGO_TILE_17
    LOGO_TILE_18
    LOGO_TILE_19
    LOGO_TILE_20
    LOGO_TILE_21
    LOGO_TILE_22
    LOGO_TILE_23

    HUD_DEPOSIT_TILE
    HUD_CONVEYOR_TILE
    HUD_REFINERY_TILE
    HUD_FACTORY_TILE
    HUD_SELLING_POINT_TILE
    HUD_AREA_TILE
    HUD_WORKER_TILE
    HUD_REMOVE_TILE
    HUD_COIN_TILE
    HUD_FOOD_TILE

    ;; font tiles
    FONT_TILE_A = $61                 ; ASCII 'a'
    FONT_TILE_B
    FONT_TILE_C
    FONT_TILE_D
    FONT_TILE_E
    FONT_TILE_F
    FONT_TILE_G
    FONT_TILE_H
    FONT_TILE_I
    FONT_TILE_J
    FONT_TILE_K
    FONT_TILE_L
    FONT_TILE_M
    FONT_TILE_N
    FONT_TILE_O
    FONT_TILE_P
    FONT_TILE_Q
    FONT_TILE_R
    FONT_TILE_S
    FONT_TILE_T
    FONT_TILE_U
    FONT_TILE_V
    FONT_TILE_W
    FONT_TILE_X
    FONT_TILE_Y
    FONT_TILE_Z
    
    BREAD_TILE 
    SAND_TILE
    COIN_TILE
    WHEAT_TILE
    PLANK_TILE
    STONE_TILE
    LOG_TILE
    DUVEL_TILE
    
    ;; border tiles
    TOP_LEFT_CORNER = $83
    TOP_RIGHT_CORNER
    BOTTOM_LEFT_CORNER
    BOTTOM_RIGHT_CORNER
    HORIZONTAL_EDGE
    VERTICAL_EDGE

    ;; factory tiles (24): animated, so they live after the StaticTiles in chr.asm
    ;hey you! yes, you. Wanna see something funny?
    ;have fun
    ;0 DEG
    FACTORY_0_TOP0_TILE
    FACTORY_0_TOP1_TILE
    FACTORY_0_TOP2_TILE
    FACTORY_0_BOTTOM0_TILE
    FACTORY_0_BOTTOM1_TILE
    FACTORY_0_BOTTOM2_TILE

    ;90 DEG
    FACTORY_90_TOP0_TILE
    FACTORY_90_TOP1_TILE
    FACTORY_90_TOP2_TILE
    FACTORY_90_BOTTOM0_TILE
    FACTORY_90_BOTTOM1_TILE
    FACTORY_90_BOTTOM2_TILE

    ;180 DEG
    FACTORY_180_TOP0_TILE
    FACTORY_180_TOP1_TILE
    FACTORY_180_TOP2_TILE
    FACTORY_180_BOTTOM0_TILE
    FACTORY_180_BOTTOM1_TILE
    FACTORY_180_BOTTOM2_TILE

    ;270 DEG
    FACTORY_270_TOP0_TILE
    FACTORY_270_TOP1_TILE
    FACTORY_270_TOP2_TILE
    FACTORY_270_BOTTOM0_TILE
    FACTORY_270_BOTTOM1_TILE
    FACTORY_270_BOTTOM2_TILE
.endenum