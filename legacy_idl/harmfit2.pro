;+
; NAME:
;    HARMFIT2
; PURPOSE:
;    Harmonic series fit to a function.
; CALLING SEQUENCE:
;   YFIT = HARMFIT2(Y,#HARMONICs)
;
;;; Gil's version with SVD crashes. use fft for this special purpose
;;; Brian Mapes June 2000
; INPUTS:
;

FUNCTION HARMFIT2,Y,HARMONIC,coeffs

COMPILE_OPT hidden
ON_ERROR, 2

fitted = y*0

ft = fft(y)

coeffs = fltarr(2*harmonic+1)

;;; Fill coefficients arrays and construct fitted function
for i=0, harmonic-1 do begin
    phase = findgen(n_elements(y))/n_elements(y) *2*!pi*(i+1)
	fitted = fitted + 2*float(ft(i+1))*cos(phase) - 2*imaginary(ft(i+1))*sin(phase)
	coeffs(2*i+0) = float(ft(i+1))
    coeffs(2*i+1) = -imaginary(ft(i+1))
endfor

;;; Capture mean in last coeff
COEFFS(2*HARMONIC) = FLOAT(ft(0))
fitted = fitted + FLOAT(ft(0))

return, fitted

end
