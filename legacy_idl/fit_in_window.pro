;+
; NAME:
;	FIT_IN_WINDOW
; PURPOSE:
;	Scales and TVs a two-dimensional array of data to a plot window.
; CATEGORY:
; CALLING SEQUENCE:
;	FIT_IN_WINDOW, PRINTFLAG, DATA [, MN=mn, MX=mx, GAP=gap, TOP=top]
; INPUTS:
;	PRINTFLAG: Code for the display device.
;	DATA: Two-dimensional array to be displayed.
; KEYWORD PARAMETERS:
;	MN: Minimum value to be used in scaling.
;	MX: Maximum value to be used in scaling.
;	GAP: Value to be omitted from scaling.
;   TOP: top BYTE value to scale into (just like BYTSCL)
;   NOSCALE: if set, then don't BYTSCL the data, just use it...
;   FLIP: flip the array upside down
; OUTPUTS:
;	None.
; OPTIONAL OUTPUT PARAMETERS:
;	None.
; COMMON BLOCKS:
;	None.
; SIDE EFFECTS:
;	None.
; MODIFICATION HISTORY:
;	Written by: Eric Leuliette  8/18/94.
;-
PRO FIT_IN_WINDOW,printflag,data, $
	MN=mn,MX=mx,GAP=gap,NOSCALE=noscale,TOP=top,FLIP=flip

COMPILE_OPT hidden

ON_ERROR,2
IF (N_PARAMS() NE 2) THEN $
	MESSAGE,'Two parameters must be specified'

IF (KEYWORD_SET(gap)) THEN BEGIN
	sdata=data(WHERE(data NE gap))
ENDIF ELSE BEGIN
	sdata=data
ENDELSE

IF (NOT(KEYWORD_SET(mn))) THEN mn=MIN(sdata)
IF (NOT(KEYWORD_SET(mx))) THEN mx=MAX(sdata)
IF (NOT(KEYWORD_SET(top))) THEN top=255
IF (NOT(KEYWORD_SET(noscale))) THEN c=BYTSCL(data,MIN=mn,MAX=mx,TOP=top) $
	ELSE c=data
IF KEYWORD_SET(flip) THEN c=ROTATE(c,7)

CASE (printflag AND 1) OF
	0:BEGIN
		px=!X.WINDOW*!D.X_VSIZE
		py=!Y.WINDOW*!D.Y_VSIZE
		sx=px(1)-px(0)+1
		sy=py(1)-py(0)+1
		TV,CONGRID(c,sx,sy),px(0),py(0)
	END
	1:BEGIN
		px=!X.WINDOW
		py=!Y.WINDOW
		TV,c,px(0),py(0),XSIZE=px(1)-px(0),YSIZE=py(1)-py(0),/NORM
	END
ENDCASE
END
