; OEMDEV - serial, printer, sound, light pen and joystick routines of the
; GW-BASIC OEM layer: stubs
;
; Copyright (c) 2026 Graham Ollis. MIT License: see LICENSE.
; Written for this project from the interface in Microsoft's GIOCOM.ASM,
; GIOLPT.ASM and GWSTS.ASM (docs/oem-interface.md); no OEM code was copied.
;
; This build has none of these devices yet. Each routine keeps every
; register except its documented results:
;   COM routines: AH = 3, which GIOCOM's CKCMER reports as "Device Timeout".
;     INICOM fails, so no COM file is ever opened and the others are not
;     reached; they fail the same way in case one is.
;   SNDLPT: AH = 1, which GIOLPT reports as "Device Unavailable".
;   DONOTE: notes are accepted and not played, so BEEP, SOUND and PLAY run
;     silently.
;   RDPEN: no pen (BX = 0). RDSTIK: "Illegal function call". RDTRIG: not
;     pressed.

	.8086			; the assembler refuses later instructions

CSEG	SEGMENT PUBLIC 'CODESG'
	ASSUME	CS:CSEG

	PUBLIC	INICOM, STACOM, RECCOM, SNDCOM, TRMCOM, SNDLPT
	PUBLIC	DONOTE, RDPEN, RDSTIK, RDTRIG

; STACOM: also DX = bytes queued, CX = free space, both 0.
STACOM:	XOR	CX,CX
	XOR	DX,DX
	; fall through
INICOM:
SNDCOM:
TRMCOM:
; RECCOM: AH nonzero also sets NZ ("a byte is present"), so the caller
; reports the error rather than waiting.
RECCOM:	MOV	AH,3
	OR	AH,AH
	RET

SNDLPT:	MOV	AH,1
	RET

; DONOTE: AL = voice (255: stop and reset), CX = Hz, DX = 2.5 ms units.
; Carry clear: accepted.
DONOTE:	CLC
	RET

; RDPEN: AL = 0: BX nonzero if the pen was used; 1-9: BX = PEN(AL);
; 254, 255: PEN ON, OFF. Keeps DX.
RDPEN:	XOR	BX,BX
	RET

; RDSTIK: BX = STICK(AL); carry set: Illegal function call.
RDSTIK:	STC
	RET

; RDTRIG: AL = 1 if trigger AL is (AH = 1: was) pressed, else 0.
RDTRIG:	XOR	AL,AL
	RET

CSEG	ENDS
	END
