;
;+
;	OVECTOR
;
; PURPOSE:
;	Produce a two-dimensional velocity field overplot.
;
;	A directed arrow is drawn at each point showing the direction and 
;	magnitude of the field.
;       
; CATEGORY:
;	Plotting, two-dimensional.
;
; CALLING SEQUENCE:
;	OVECTOR, U, V [, X, Y]
;
; INPUTS:
;
;	U:	The X component of the two-dimensional field.  
;		U must be a two-dimensional array.
;
;	V:	The Y component of the two dimensional field.  Y must have
;		the same dimensions as X.  The vector at point (i,j) has a 
;		magnitude of:
;
;			(U(i,j)^2 + V(i,j)^2)^0.5
;
;		and a direction of:
;
;			ATAN2(V(i,j),U(i,j)).
;
;
; OPTIONAL INPUT PARAMETERS:
;
; 	X:	Optional abcissae values. X must be a vector with a length 
;		equal to the first dimension of U and V.
;
;	Y:	Optional ordinate values. Y must be a vector with a length
;		equal to the second dimension of U and V.
;
;
; KEYWORD INPUT PARAMETERS:
;
;   NX: The # of vectors to actually plot in the X-direction.
;       Uses CONGRID to reduce the size of the U,V,X arrays
;   NY: The # of vectors to plot in the Y-direction.
;
;   MISSING: Missing data value. Vectors with a LENGTH greater
;		than MISSING are ignored.
;
;   MINIMUM: Minimum data value. Vectors with LENGTH < MINIMUM are ignored.
;
;   MAXIMUM: Maximum data value. Vectors with LENGTH > MAXIMUM are ignored.
;
;   LENGTH: The vector length as fraction of Max(magnitude)
;
;   STANDARD: The standard length of a vector, instead of 2*STDEV(lengths).
;             This is useful when plotting several graphs, each of
;             which should have vectors of the same standard length.
;
;	HSIZE: Size of arrowhead, default is 1.
;
;	COLORS: A scalar or array (same size as U) containing the colors
;           used for each vector. Default is black.
;
;	FCOLORS: A scalar or array (same size as U) containing the colors
;            used for the vector heads. Default is black.
;
;	DOTS: Set this keyword to place a dot at each missing point. 
;          Has effect only IF MISSING is specified.
;
;	ZERO: Set this keyword to place a dot at each point
;          with magnitude 0.
;
;	NOTAIL: Set this keyword to not draw any tail, just the arrowhead.
;            (note that HSIZE may then need to be adjusted)
;
;   SCALE_HEAD: If set then scale the arrowheads in proportion to the length.
;
;   NOSCALE: Do not scale the vectors. Normally, OVECTOR takes
;             the ratio of plot window size to data coordinate 
;             window size and uses this to scale the V component,
;             so the scale in the V-direction is the same in the U.
;
;   NOFILL: If set then don't fill arrow heads.
;
;   CENTER: If set then center the vectors over each point, rather
;           than starting from the tail.
;
;   LEGEND: Place a vector of the STANDARD length on the plot with a label
;
;   LEG_LOC: Two element vector in data coords for the LEGEND location
;
;   LEG_UNITS: String containing the units of the LEGEND vector eg. "m/s"
;
; OUTPUTS:
;	None.
;
; COMMON BLOCKS:
;	None.
;
; SIDE EFFECTS:
;	Plotting on the selected device is performed.  System
;	variables concerning plotting are changed.
;
; RESTRICTIONS:
;	None.
;
; MODIFICATION HISTORY:
;	Created 2/16/93  C. Torrence
;
;	6/10/95 Added LEGEND keyword G. Compo
;	3/16/98 Added CENTER keyword C. Torrence
;	
;-
;
PRO OVECTOR,UU,VV,XX,YY, $
	MISSING=missing,MINIMUM=minimum,MAXIMUM=maximum, $
	LENGTH=length,STANDARD=standard, $
	DOTS=dots,ZERO=zero,COLORS=colors,NOTAIL=notail,NOSCALE=noScale, $
	FILL=fill,NOFILL=nofill,NOCLIP=noclip,$
	LEGEND=legend,LEG_LOC=leg_loc,LEG_UNITS=leg_units,NX=nx,NY=ny, $
	HSIZE=hsize,SCALE_HEAD=scale_head,CENTER=center,FCOLORS=fcolors, $
	PSYM_X=psym_x,PSYM_Y=psym_y, $
	TEXT=text,CHARSIZE=charsize,TXT_COLOR=txt_color, $
	MASK=mask, $
	_EXTRA=_extra

	ON_ERROR,2      ;Return to caller IF an error occurs

;----------------------------------
; check dimensions of input variables
	s = SIZE(uu)
	t = SIZE(vv)
	mess0='U and V parameters must be 2D and same size.'
	mess1='U('+StrCompress(s(1))+','+StrCompress(s(2))+')'
	mess2=',   V('+StrCompress(t(1))+','+StrCompress(t(2))+')'

	twoD = (s[0] EQ 2) AND (t[0] EQ 2)
	same_size = (s[1] EQ t[1]) AND (s[2] EQ t[2])
	IF ((NOT twoD) OR (NOT same_size)) THEN BEGIN ; not a 2D array
		MESSAGE,mess0,/INFORM   ; first line is information
		MESSAGE,mess1+mess2     ; second line is actual error msg
	ENDIF

; if X not supplied then construct it
	IF (N_PARAMS() LT 3) THEN xx = FINDGEN(s(1))
	x=FLOAT(xx)
	x1 = N_ELEMENTS(xx)
	mess3=',   X('+StrCompress(x1)+')'
	IF (x1 NE s(1)) THEN $
		MESSAGE,'X array has incorrect size. '+mess1+mess3

; if Y not supplied then construct it
	IF (N_PARAMS() LT 4) THEN yy = FINDGEN(s(2))
	y=FLOAT(yy)
	y1 = N_ELEMENTS(yy)
	mess4=',   Y('+StrCompress(y1)+')'
	IF y1 NE s(2) THEN $
		MESSAGE,'Y array has incorrect size. '+mess1+mess4

; check keywords
	IF (N_ELEMENTS(colors) EQ 0) THEN colors = !P.COLOR
	IF (N_ELEMENTS(colors) EQ 1) THEN colors = BYTARR(x1,y1) + colors
	IF N_ELEMENTS(fcolors) LE 0 THEN fcolors= colors
	IF (N_ELEMENTS(fcolors) EQ 1) THEN fcolors = BYTARR(x1,y1) + fcolors
	IF N_ELEMENTS(missing) LE 0 THEN missing=1E30
	IF N_ELEMENTS(length) LE 0 THEN length = 1.0
	IF N_ELEMENTS(hsize) LE 0 THEN hsize = 1.0
	IF N_ELEMENTS(Leg_units) LE 0 THEN Leg_units='' ELSE Leg_units=' '+Leg_units
	IF N_ELEMENTS(legend) LT 1 THEN legend = 0
	IF (N_ELEMENTS(charsize) LT 1) THEN charsize = 1
	IF (N_ELEMENTS(txt_color) LT 1) THEN txt_color = !P.COLOR

	noAspect = KEYWORD_SET(noAspect)
	noScale = KEYWORD_SET(noScale)
	notail = KEYWORD_SET(notail)
	zero = KEYWORD_SET(zero)
	fill = 1 - KEYWORD_SET(nofill)
	noclip = KEYWORD_SET(noclip)
	scale_head = KEYWORD_SET(scale_head)
	center = KEYWORD_SET(center)
	do_text = N_ELEMENTS(text) EQ x1*y1
	dots = KEYWORD_SET(dots)
	
; construct the base ARROW plotting symbol. Initially points Right >
	IF ((N_ELEMENTS(psym_x) EQ 0) OR (N_ELEMENTS(psym_y) EQ 0)) THEN BEGIN
		psym_x = [0,-1,-0.5,-1,0];+0.5
		psym_y = [0,0.5,0,-0.5,0]
	ENDIF
	psym_x = FLOAT(psym_x)
	psym_y = FLOAT(psym_y)

;----------------------------------
; make internal copies of variables
	u = uu
	v = vv
	color = BYTE(colors)
	fcolor = BYTE(fcolors)
	IF (do_text) THEN text1 = text
	
; shrink array sizes if desired
	IF (N_ELEMENTS(nx) EQ 0) THEN nx=x1
	IF (N_ELEMENTS(ny) EQ 0) THEN ny=y1
	nx = LONG(nx)
	ny = LONG(ny)
	IF ((nx NE x1) OR (ny NE y1)) THEN BEGIN
		x = CONGRID(TEMPORARY(x),nx)
		y = CONGRID(TEMPORARY(y),ny)
		u = CONGRID(TEMPORARY(u),nx,ny)
		v = CONGRID(TEMPORARY(v),nx,ny)
		color = CONGRID(TEMPORARY(color),nx,ny)
		fcolor = CONGRID(TEMPORARY(fcolor),nx,ny)
; if TEXT is given, then use CONGRID over a LINDGEN to pick out the correct
; TEXT elements that correspond to the congridded U & V
		IF (do_text) THEN text1 = text1[CONGRID(LINDGEN(x1,y1),nx,ny)]
	ENDIF

; if MASK is given, then use it
	IF (N_ELEMENTS(mask) EQ x1*y1) THEN BEGIN
		mask1 = CONGRID(mask,nx,ny)
		u = mask1*TEMPORARY(u)
		v = mask1*TEMPORARY(v)
	ENDIF

; turn color arrays into vectors
	color = REFORM(TEMPORARY(color),nx*ny)
	fcolor = REFORM(TEMPORARY(fcolor),nx*ny)

;----------------------------------
; construct scaling parameters using window size & vector length
	length = FLOAT(length)/FLOAT(nx>ny) ; rescale length by largest dimension
	IF (noScale) THEN BEGIN
		deltaX = 1.
		deltaY = 1.
	ENDIF ELSE BEGIN
		deltaX = (!X.CRANGE(1) - !X.CRANGE(0)) ; scale by X axis range
		deltaY = (!Y.CRANGE(1) - !Y.CRANGE(0)) ; scale by Y axis range
	ENDELSE
	xsize = !X.WINDOW*!D.X_SIZE ; (plot window size)*(screen size)
	ysize = !Y.WINDOW*!D.Y_SIZE ; (plot window size)*(screen size)

	rmag = SQRT(u^2+v^2)     	;real magnitude.
	IF (N_ELEMENTS(minimum) GT 0) THEN rmag = rmag*(rmag GT minimum)
	IF (N_ELEMENTS(maximum) GT 0) THEN rmag = rmag*(rmag LT maximum)

	aspectratio = (ysize(1)-ysize(0))/(xsize(1)-xsize(0))
	IF (noAspect) THEN aspectratio = 1.
	v = TEMPORARY(v)/aspectratio

;----------------------------------
; check for missing data	
	checked_map = 0b ; havn't checked for !MAP projection yet

check_again:
	nbad = 0	;# of missing points
	nzero = 0   ;# of zero-length vectors
	IF (zero) THEN zeroes = WHERE(rmag EQ 0.,nzero)
	IF (dots) THEN bad = WHERE(rmag GE missing,nbad)
	good = WHERE((rmag NE 0.) AND (rmag LT missing),ngood)
	IF ngood EQ 0 THEN GOTO,skipp   ; no decent vectors, skip over vectors

	rmag = rmag[good]
	ugood = u[good]
	vgood = v[good]
	IF (do_text) THEN text1 = text1[good]
	IF (N_ELEMENTS(standard) LE 0) THEN BEGIN
		IF (ngood GT 1) THEN standard=2*STDEV(rmag) ELSE standard=rmag(0)
	ENDIF

	IF (legend GT 0) THEN BEGIN ; legend
		ngood = ngood + 1
		ugood =[TEMPORARY(ugood),standard]
		vgood=[TEMPORARY(vgood),0.]
		rmag=[TEMPORARY(rmag),standard]
		IF (do_text) THEN text1 = [text1,'']
		char=CONVERT_COORD(!D.X_CH_SIZE,!D.Y_CH_SIZE,/DEVICE,/TO_DATA) - $
					CONVERT_COORD(0,0,/DEVICE,/TO_DATA)
		IF (N_ELEMENTS(leg_loc) LT 1) THEN BEGIN
			xuse=!X.CRANGE
			yuse=!Y.CRANGE
			leg_loc=[xuse(1)-length*deltaX,yuse(1)+0.75*char(1)]
		ENDIF
		color = [color,color(0)]
		fcolor = [fcolor,fcolor(0)]
	ENDIF ; legend

	dx = TEMPORARY(ugood)*length/standard*deltaX 	;sin & cos comps.
	dy = TEMPORARY(vgood)*length/standard*deltaY

	x0 = x(good MOD nx)		;get coords of start & end
	y0 = y(good/nx)

	IF (notail) THEN BEGIN ; shift arrow heads to be over base points
		x0 = x0 - dx
		y0 = y0 - dy
	ENDIF ELSE BEGIN
		IF (center) THEN BEGIN ; center vectors over base points
			x0 = x0 - 0.5*dx
			y0 = y0 - 0.5*dy
		ENDIF
	ENDELSE
	IF (legend GT 0) THEN BEGIN
		x0=[x0,leg_loc(0)]
		y0=[y0,leg_loc(1)]
	ENDIF

; find endpoints of vectors
	x1 = x0 + dx
	y1 = y0 + dy

; if on a MAP projection, then remove vectors that hang off either edge
	on_a_map = (!X.TYPE EQ 3)
	IF ((on_a_map) AND (NOT checked_map)) THEN BEGIN
		checked_map = 1b ; no need to repeat this step
		west_limit = !MAP.LL_BOX[1]
		east_limit = !MAP.LL_BOX[3]
		off_map = WHERE((x1 LT west_limit) OR (x1 GT east_limit),n_off)
		IF (n_off GT 0) THEN BEGIN
			rmag[off_map] = 0.0  ; force length to be zero
			GOTO,check_again
		ENDIF
	ENDIF
	
;----------------------------------
; change from DATA to DEVICE coordinates
	xydev0 = CONVERT_COORD(x0,y0,/DATA,/TO_DEVICE)
	xydev1 = CONVERT_COORD(x1,y1,/DATA,/TO_DEVICE)
	dx = xydev1(0,*) - xydev0(0,*)
	dy = xydev1(1,*) - xydev0(1,*)
	mag = SQRT(dx^2 + dy^2)
	IF (scale_head) THEN mag = MEAN(mag)
	costheta = hsize*dx/mag
	sintheta = hsize*dy/mag

	FOR i=0L,ngood-1L DO BEGIN	;Each point
		px = psym_x*costheta(i) - psym_y*sintheta(i)
		py = psym_x*sintheta(i) + psym_y*costheta(i)
		noclip1 = (noclip) OR ((i EQ ngood-1) AND (legend GT 0))
		g1 = good(i < (N_ELEMENTS(good)-1))
		color1 = color(g1)
		fcolor1 = ([!P.BACKGROUND,fcolor(g1)])(fill)
		IF (NOT KEYWORD_SET(notail)) THEN $
			PLOTS,[xydev0[0,i],xydev1[0,i]],[xydev0[1,i],xydev1[1,i]], $
				NOCLIP=noclip1,_EXTRA=_extra,/DEVICE,COLOR=color1
		IF (fill) THEN extra1={COLOR:fcolor1}
		USERSYM,px,py,FILL=fill,_EXTRA=extra1
		PLOTS,xydev1[0,i],xydev1[1,i],PSYM=8, $
			NOCLIP=noclip1,_EXTRA=_extra,/DEVICE,COLOR=color1
		IF (do_text) THEN BEGIN
			angle = dy[i]/dx[i]
			x_charsize = charsize*!D.X_CH_SIZE
			y_charsize = charsize*!D.Y_CH_SIZE
			IF (ABS(angle) GT 1) THEN BEGIN
				align = 0.5
				xoffset = 0.
				IF (dy[i] GE 0) THEN yoffset = y_charsize/4. $
					ELSE yoffset = -y_charsize
			ENDIF ELSE BEGIN
				align = (dx[i] LT 0)
				xoffset = x_charsize/3.*((dx[i] GE 0)*2-1)
				yoffset = -y_charsize/3.
			ENDELSE
			XYOUTS,xydev1[0,i]+xoffset,xydev1[1,i]+yoffset,text1[i], $
				/DEVICE,ALIGN=align,CHARSIZE=charsize,COLOR=txt_color
		ENDIF
	ENDFOR

;----------------------------------
; output the Legend
	CASE legend OF
	0:
	1: XYOUTS,x0(ngood-1)-0.5*char(0),y0(ngood-1)-0.5*0.75*char(1),$
				STRTRIM(STRING(standard,FORMAT='(G10.2)'),2)+Leg_units,$
				COLOR=color(0),ALIGN=1,CHARSIZE=1 ;.75*!P.CHARSIZE
	2: XYOUTS,x1(ngood-1)+0.5*char(0),y0(ngood-1)-0.5*0.75*char(1),$
				STRTRIM(STRING(standard,FORMAT='(G10.2)'),2)+Leg_units,$
				COLOR=color(0),ALIGN=0,CHARSIZE=1 ;.75*!P.CHARSIZE
	ENDCASE

skipp:

;----------------------------------
; Dots for missing or zero?
	IF (nzero GT 0) THEN PLOTS,x(zeroes MOD nx),y(zeroes/nx), $
		PSYM=3,COLOR=color(zeroes),NOCLIP=noclip
	IF (nbad GT 0) THEN OPLOT,x(bad mod nx),y(bad/nx), $
		PSYM=3,COLOR=color(bad),NOCLIP=noclip

END
