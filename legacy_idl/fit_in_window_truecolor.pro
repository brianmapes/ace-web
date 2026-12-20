;+
; NAME:
;   FIT_IN_WINDOW_TRUECOLOR
; PURPOSE:
;   Scales and TVs a two-dimensional array of data to a plot window.
;   Actually, a 3D array, with 3 channels of true color
; CATEGORY:
; CALLING SEQUENCE:
;   FIT_IN_WINDOW, PRINTFLAG, RRR,GGG,BBB
; INPUTS:
;   PRINTFLAG: Code for the display device.
;   DATA: Two-dimensional (x3) array of true colors to be displayed.
; KEYWORD PARAMETERS:
;   MN: Minimum value to be used in scaling.
;   MX: Maximum value to be used in scaling.
;   GAP: Value to be omitted from scaling.
;   TOP: top BYTE value to scale into (just like BYTSCL)
; TRUECOLOR: we don't BYTSCL the data, just use it...
;   FLIP: flip the array upside down
; OUTPUTS:
;   None.
; OPTIONAL OUTPUT PARAMETERS:
;   None.
; COMMON BLOCKS:
;   None.
; SIDE EFFECTS:
;   None.
; MODIFICATION HISTORY:
;   Written by: Eric Leuliette  8/18/94.
;-
PRO FIT_IN_WINDOW_TRUECOLOR,printflag,rrr,ggg,bbb, $
    MN=mn,MX=mx,GAP=gap,NOSCALE=noscale,TOP=top,FLIP=flip

COMPILE_OPT hidden
ON_ERROR,2

;IF (NOT(KEYWORD_SET(mn))) THEN mn=MIN(sdata)
;IF (NOT(KEYWORD_SET(mx))) THEN mx=MAX(sdata)
;IF (NOT(KEYWORD_SET(top))) THEN top=255
;IF (NOT(KEYWORD_SET(noscale))) THEN c=BYTSCL(data,MIN=mn,MAX=mx,TOP=top) $
;   ELSE c=data

CASE (printflag AND 1) OF
    0:BEGIN
       px=!X.WINDOW*!D.X_VSIZE
       py=!Y.WINDOW*!D.Y_VSIZE
       sx=px(1)-px(0)+1
       sy=py(1)-py(0)+1
       ;print, px(0)
       ;print, py(0)

       TV,[[[CONGRID(rrr,sx,sy)]],[[CONGRID(ggg,sx,sy)]],[[CONGRID(bbb,sx,sy)]]], $
         px(0),py(0), TRUE=3
    END
    1:BEGIN
       ; print, 'here i am'
       px=!X.WINDOW
       py=!Y.WINDOW
       TV,[[[rrr]],[[ggg]],[[bbb]]], $
         px(0),py(0),XSIZE=px(1)-px(0),YSIZE=py(1)-py(0),/NORM,TRUE=3
    END
ENDCASE
END
