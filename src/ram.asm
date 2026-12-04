.exportzp selected_building_mode, flags
.export temp
.segment "ZEROPAGE"
    selected_building_mode: .res 1      ; Keeps track of the selected HUD element (factory, depo, area, belt,....) 
    flags:                  .res 1      ; Keeps the current state of the game

.segment "BSS"
    temp:                   .res 10     ; to store temperary shit for various functions