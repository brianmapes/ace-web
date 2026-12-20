FUNCTION HARMFIT,X,Y,PERIOD,HARMONIC,ZERO=zero,COEFF=coeff,DOUBLE=double
;+
; NAME:
;    HARMFIT
;
; PURPOSE:
;    Harmonic series fit to a function.
;
; CATEGORY:
;    E2 - Curve and Surface Fitting.
;
; CALLING SEQUENCE:
; Result = HARMFIT(X,Y,PERIOD,HARMONIC,ZERO=zero)
;
; INPUTS:
;
;    X:  A row vector of independent variables.
;
;    Y:  A row vector of dependent variable, the same length as x.
;
;    PERIOD: The period of the 1st harmonic cos & sin function
;
;    HARMONIC:  The harmonic to fit up to. i.e. HARMONIC=1 fits
;      up to the 1st harmonic, HARMONIC=2 fits up to the 2nd harmonic
;      (nth harmonic = PERIOD/n)
;
; OUTPUTS:
;    Returns the vector of the fit.
;
; OPTIONAL INPUT/OUTPUT PARAMETERS:
;    ZERO:  A flag to remove the mean (0th harmonic) of the function,
;    or leave the mean in (zero=0). Default is zero=1. If zero is
;    declared beforehand with zero=1 then a call with 'zero=zero'
;    will return the coefficients of the fit in variable zero
;    in the order:
;	   [1st harm cos, 1st sin, 2nd cos, 2nd sin, ..., mean]
; 
; OPTIONAL KEYWORD PARAMETERS:
;
;    COEFF: if set, then Result is just the coefficients instead of
;           the actual fit. This saves one # operation.
;           Actual fit can be reconstructed by 
;               M + C1*Cos(x) + S1*Sin(x) + ...
;           where M is mean, and C1,S1,C2,S2... are the cos & sin coeffs.
;
;    DOUBLE: use double precision for calculations.
;
; RESTRICTIONS:
; Uses NR_LUDCMP and NR_LUBKSB.
; x and y must have same # of elements.
;
; MODIFICATION HISTORY:
; Written, E. Leuliette & C. Torrence, April 15, 1993.
; Modified & Fixed 4/4/94 to use NR_SVD & NR_SVBKSB (C.T.)
; All calculations before 4/4/94 using HARMFIT are incorrect.
;-

COMPILE_OPT hidden

	ON_ERROR,2  ;RETURN TO CALLER IF ERROR
	N = N_ELEMENTS(x) 	;SIZE
	IF N NE N_ELEMENTS(y) THEN Begin  ;SAME # OF DATA POINTS.
		message, 'X and Y must have same # of elements.'
		Return,undefined
	ENDIF
	double=KEYWORD_SET(double)
	IF N_ELEMENTS(zero) LE 0 THEN zero=1
	IF N_ELEMENTS(zero) GT 1 THEN zero=1

	Pi=3.1415926D
	omegatime=2D*Pi/period*DOUBLE(REFORM(x))
	IF NOT double THEN omegatime=FLOAT(omegatime)
	terms=(harmonic*2) + (zero EQ 1)            ;# of terms in fit
	comp=FLTARR(terms,N) + 1.
	IF double THEN comp=DOUBLE(comp)

	FOR i=0,harmonic-1 DO BEGIN
		comp(i*2,*)=COS(omegatime*(i+1))
		comp(i*2+1,*)=SIN(omegatime*(i+1))
	ENDFOR
	good=WHERE(TOTAL(comp^2,2) GT 1./terms,terms)
	comp=comp(good,*)

	matrix=comp # TRANSPOSE(comp)
	B=comp # REFORM(y)
	NR_SVD,matrix,indx,U,V,DOUBLE=double
	B=NR_SVBKSB(U,indx,V,B,DOUBLE=double)

	zero=B  ;return coefficients
	IF KEYWORD_SET(coeff) THEN RETURN,zero ELSE RETURN,REFORM(B # comp)
END
