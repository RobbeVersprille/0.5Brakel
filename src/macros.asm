;; GLOBAL MACROS

;; ========================================================
;;  Text macros
;; ========================================================

;; loads arguments into variables needed for drawing
;; a text table
;; @param table: address of the table to draw
;; @param size: size of the table
;; @param nametable: the first nametable address to write to
;; registers used: A
;; needed includes: string_table_ptr, string_table_size, nametable_offset
.macro SetupTextTable table, size, nametable
    LDA #<table
    STA string_table_ptr
    LDA #>table
    STA string_table_ptr + 1

    LDA #<nametable
    STA nametable_offset
    LDA #>nametable
    STA nametable_offset + 1

    LDA #size
    STA string_table_size
.endmacro

;; ========================================================
;;  Numbers macros
;; ========================================================

;; copies a variable with size amount of bytes into number variable
;; @param number_addr: address of the number to load
;; @param size: size in bytes of the number to load
;; registers used: A, X
;; needed includes: number, number_size
.macro FillBinaryNumber number_addr, size
    .scope
        LDA #size        ; load total size in A
        STA number_size ; store total size in number_size

        LDX #$00    ; set index to 0
    @loop:
        LDA number_addr, X  ; load byte at index X in A
        STA number, X       ; store byte in binary number at index X

        INX         ; increment index
        CPX #size    ; compare index to amount of bytes to copy
        BNE @loop   ; keep looping while index is smaller
    .endscope
.endmacro

.macro CopyBinaryNumber number_addr, size
.scope
    LDX #$00
@loop:
    LDA number, X
    STA number_addr, X

    INX
    CPX #size
    BNE @loop
.endscope
.endmacro

;; toggles a flag in a variable
;; @param to_toggle: bitmask of flag to toggle
;; @param flags: variable with flags
;; registers used: A
.macro ToggleFlag to_toggle, flags
    LDA flags       ; load flags in A
    EOR #to_toggle  ; xor with flag to toggle
    STA flags       ; store back into flags
.endmacro

;; sets the bits in a specific variable
;; @param to_enable: bitmask to set
;; @param flags: variable of the flags
;; registers used: A
.macro SetFlags to_enable, flags
    LDA flags
    ORA #to_enable
    STA flags
.endmacro

;; disables the bits in a specific variable
;; @param to_disable: bitmask to set
;; @param flags: variable of the flags
;; registers used: A
.macro DisableFlags to_disable, flags
    LDA flags
    AND #(to_disable ^ $FF)
    STA flags
.endmacro