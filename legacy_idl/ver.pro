;-------------------------------------------------------------
;+
; NAME:
;       VER
; PURPOSE:
;       Plot a vertical line on a graph at specified x value.
; CATEGORY:
; CALLING SEQUENCE:
;       ver, x
; INPUTS:
;       x = X value of vertical line. Scalar or array.    in
; KEYWORD PARAMETERS:
;       Keywords:
;         /DEVICE means work in device coordinates.
;         /NORMALIZED means work in normalized coordinates.
;           Default is data coordinates.
;         LINESTYLE = s.  Linestyle.
;         COLOR = c.  Color.
; OUTPUTS:
; COMMON BLOCKS:
; NOTES:
;       Note: see hor.
; MODIFICATION HISTORY:
;       R. Sterner, 2 Aug, 1989.
;       R. Sterner, 21 May, 1992 --- fixed for log Y axes.
;       R. Sterner,  3 Nov, 1992 --- Added /device.
;       R. Sterner, 27 Jan, 1993 --- dropped reference to array.
;       R. Sternerm 20 Jun, 1993 --- added /norm.
;
; Copyright (C) 1989, Johns Hopkins University/Applied Physics Laboratory
; This software may be used, copied, or redistributed as long as it is not
; sold and this copyright notice is reproduced on each copy made.  This
; routine is provided as is without any express or implied warranties
; whatsoever.  Other limitations apply as described in the file disclaimer.txt.
;-
;-------------------------------------------------------------
 
	pro ver, x, help=hlp, device=device, linestyle=ls, color=clr, $
	  normalized=norm
 
	if (n_params(0) lt 1) or keyword_set(hlp) then begin
	  print,' Plot a vertical line on a graph at specified x value.'
	  print,' ver, x'
	  print,'   x = X value of vertical line. Scalar or array.    in'
	  print,' Keywords:'
	  print,'   /DEVICE means work in device coordinates.'
	  print,'   /NORMALIZED means work in normalized coordinates.'
	  print,'     Default is data coordinates.'
	  print,'   LINESTYLE = s.  Linestyle.'
	  print,'   COLOR = c.  Color.'
	  print,' Note: see hor.'
	  return
	end
 
	xx = x
	if n_elements(ls) eq 0 then ls = 0
	if n_elements(clr) eq 0 then clr = !p.color
	n = n_elements(xx)
 
	if keyword_set(device) then begin
	  yy = [0,!d.y_size-1]
	  for i = 0, n-1 do begin
 	    plots, /device, [0,0]+xx(i), yy, linestyle=ls, color=clr
	  endfor
	endif else if keyword_set(norm) then begin
	  yy = [0,1]
	  for i = 0, n-1 do begin
 	    plots, /norm, [0,0]+xx(i), yy, linestyle=ls, color=clr
	  endfor
	endif else begin
	  yy = [!y.range, !y.crange]
	  for i = 0, n-1 do begin
	    if !y.type eq 0 then begin
 	      oplot, [1.,1.]*xx(i), [min(yy),max(yy)], linestyle=ls, color=clr
	    endif else begin
 	      oplot,[1.,1.]*xx(i),10^[min(yy),max(yy)],linestyle=ls,color=clr
	    endelse
	  endfor
	endelse
 
	return
	end
