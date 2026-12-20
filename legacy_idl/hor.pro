;-------------------------------------------------------------
;+
; NAME:
;       HOR
; PURPOSE:
;       Plot a horizontal line on a graph at specified y value.
; CATEGORY:
; CALLING SEQUENCE:
;       hor, y
; INPUTS:
;       y = Y value of horizontal line.  Scalar or array.    in
; KEYWORD PARAMETERS:
;       Keywords:
;         /DEVICE means work in device coordinates.
;         /NORMALIZED means work in normalized coordinates.
;           Default is data coordinates.
;         LINESTYLE = s.  Linestyle.
;         COLOR = c.  color.
; OUTPUTS:
; COMMON BLOCKS:
; NOTES:
;       Notes: see ver.
; MODIFICATION HISTORY:
;       R. Sterner, 2 Aug, 1989.
;       R. Sterner, 21 May, 1992 --- fixed for log X axes.
;       R. Sterner,  3 Nov, 1992 --- Added /device.
;       R. Sterner, 20 Jun, 1993 --- Added /normalized.
;
; Copyright (C) 1989, Johns Hopkins University/Applied Physics Laboratory
; This software may be used, copied, or redistributed as long as it is not
; sold and this copyright notice is reproduced on each copy made.  This
; routine is provided as is without any express or implied warranties
; whatsoever.  Other limitations apply as described in the file disclaimer.txt.
;-
;-------------------------------------------------------------
 
	pro hor, y, help=hlp, device=device, linestyle=ls, color=clr, $
	  normalized=norm
 
	if (n_params(0) lt 1) or keyword_set(hlp) then begin
	  print,' Plot a horizontal line on a graph at specified y value.'
	  print,' hor, y'
	  print,'   y = Y value of horizontal line.  Scalar or array.    in'
	  print,' Keywords:'
          print,'   /DEVICE means work in device coordinates.'
          print,'   /NORMALIZED means work in normalized coordinates.'
	  print,'     Default is data coordinates.'
	  print,'   LINESTYLE = s.  Linestyle.'
	  print,'   COLOR = c.  color.'
	  print,' Notes: see ver.'
	  return
	end
 
	yy = y
	n = n_elements(yy)
	if n_elements(ls) eq 0 then ls = 0
	if n_elements(clr) eq 0 then clr = !p.color
 
        if keyword_set(device) then begin
          xx = [0,!d.x_size-1]
          for i = 0, n-1 do begin
            plots, /device, xx, [0,0]+yy(i), linestyle=ls, color=clr
          endfor
        endif else if keyword_set(norm) then begin
          xx = [0,1]
          for i = 0, n-1 do begin
            plots, /norm, xx, [0,0]+yy(i), linestyle=ls, color=clr
          endfor
        endif else begin
	  xx = [!x.range, !x.crange]
	  for i = 0, n-1 do begin
	    if !x.type eq 0 then begin
	      oplot, [min(xx),max(xx)], [1.,1.]*yy(i), linestyle=ls, color=clr
	    endif else begin
	      oplot, 10^[min(xx),max(xx)],[1.,1.]*yy(i),linestyle=ls,color=clr
	    endelse
	  endfor
	endelse
 
	return
	end
