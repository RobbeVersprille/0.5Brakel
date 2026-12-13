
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

;; DisableNMI
;;  disables nmi
;;  registers used: A

;; EnableNMI
;;  enable nmi
;;  registers used: A

;; =========================================================

.include "constants.asm"

.export DisableRendering, EnableRendering, DisableNMI, EnableNMI
.export ppu_mask_copy, ppu_ctrl_copy, current_nametable

.segment "BSS"
ppu_mask_copy: .res 1
ppu_ctrl_copy: .res 1   ; MAKE SURE BIT 6 IS NEVER SET (master/slave) THIS DAMAGES THE PPU

current_nametable: .res 1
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

;; disables nmi
;; registers used: A
.proc DisableNMI
    LDA ppu_ctrl_copy
    AND #%00111111
    STA ppu_ctrl_copy
    STA PPU_CTRL

    RTS
.endproc

;; enable nmi
;; registers used: A
.proc EnableNMI
    LDA ppu_ctrl_copy
    ORA #%10000000
    STA ppu_ctrl_copy
    STA PPU_CTRL

    RTS
.endproc