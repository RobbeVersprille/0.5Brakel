
;; ========================================================
;;  General PPU functionality
;; ========================================================

;; =======================EXPORTS==========================

;; ---------------------SUBROUTINES------------------------

;; DisableRendering
;;  disables rendering for background and sprites => Ideally called during VBLANK
;;  registers used: A

;; EnableRendering
;;  enables rendering for background and sprites => MUST BE CALLED DURING VBLANK
;;  registers used: A

;; =========================================================

.include "constants.asm"

.export DisableRendering, EnableRendering, ppu_mask_copy

.segment "BSS"
ppu_mask_copy: .res 1

.segment "CODE"

;; disables rendering for background and sprites => Ideally called during VBLANK
;; registers used: A
.proc DisableRendering
    LDA ppu_mask_copy
    AND #%11100111
    STA ppu_mask_copy
    STA PPU_MASK

    RTS
.endproc

;; enables rendering for background and sprites => MUST BE CALLED DURING VBLANK
;; registers used: A
.proc EnableRendering
    LDA ppu_mask_copy
    ORA #%00011000
    STA ppu_mask_copy
    STA PPU_MASK

    RTS
.endproc