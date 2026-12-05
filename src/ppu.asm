
.include "constants.asm"

.export DisableRendering, EnableRendering, ppu_mask_copy

.segment "BSS"
ppu_mask_copy: .res 1

.segment "CODE"

.proc DisableRendering
    LDA ppu_mask_copy
    AND #%11100111
    STA ppu_mask_copy
    STA PPU_MASK

    RTS
.endproc

.proc EnableRendering
    LDA ppu_mask_copy
    ORA #%00011000
    STA ppu_mask_copy
    STA PPU_MASK

    RTS
.endproc