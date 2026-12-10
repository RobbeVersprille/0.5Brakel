; ;; ========================================================
; ;;  HANDLE THE NMI
; ;; ========================================================

; ;; =====================EXPORTS============================

; ;; ---------------------VARIABLES--------------------------

; ;; --------------------SUBROUTINES-------------------------

; ;; ========================================================

; .include "constants.asm"
; .include "macros.asm"

; .export CallNMI

; .segment "ZEROPAGE"
; nmi_subroutine: .res 2  ; adress of subroutine to call in nmi

; .segment "BSS"

; .segment "CODE"

; .proc CallNMI
;     PHA
;     TXA
;     PHA
;     TYA
;     PHA

;     JMP (nmi_subroutine)
; .endproc

; .proc EndNMI
;     PLA
;     TAY
;     PLA
;     TAX
;     PLA

;     RTI
; .endproc

; .proc BigUpdateNMI
    
;     ;; setup nes for rendering large amount of data
;     JSR DisableNMI          ; make sure no new nmi's get called in the middle of update
;     JSR DisableRendering    ; disable full rendering of background and sprites

;     ;; check if 
;     @checkStartGame:
;         LDA big_update_flags
;         AND #START_GAME
;         BEQ @checkResetGame

;         DisableFlags START_GAME, big_update_flags
;         JSR StartGame

;     @checkResetGame:
;         LDA big_update_flags
;         AND #RESET_GAME
;         BEQ @checkUpdatePopup

;         DisableFlags RESET_GAME, big_update_flags
;         JSR ResetGame
        
;     @checkUpdatePopup:
;         LDA big_update_flags
;         AND #UPDATE_POPUP
;         BEQ endBigUpdate

;         DisableFlags UPDATE_POPUP, big_update_flags
;         JSR UpdatePopupScreen

; endBigUpdate:
;     SetFlags (ENABLE_RENDERING | SKIP_NMI), nmi_flag

;     JSR EnableNMI
;     JMP EndNMI
; .endproc

; .proc SmallUpdateNMI
;     JMP EndNMI
; .endproc