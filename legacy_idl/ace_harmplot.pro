PRO ACE_HARMPLOT, pInfo, OUT_LEVELS = levelss

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
info = (*pInfo)
ace_log, pInfo, 'Executing ACE_HARMPLOT'

; Make local copies of some variables
posit = info.posit
posit2 = info.posit2
LONSHIFT = info.lonshift
LEVELS = info.levels

lon=(*(info.pData_wf)).lon
lat=(*(info.pData_wf)).lat
ann_coeffs=(*(info.pData_wf)).ann_coeffs

;;;;;;;;;;map_set only does lonshift = 180
;if stateflag EQ 1 OR riverflag EQ 1 OR countryflag EQ 1 AND lonshift EQ 0 THEN lonshift = 180


;;; make a plot OF the amplitude OR phase of 1st 2 harmonics
;;; 1 = amp ann
;;; 2 = phase ann
;;; 3 = amp semi
;;; 4 = phase semi

IF info.psflag EQ 1 THEN BEGIN
	posit = [0.05, 0.60, 1.00, 0.93]
	cbpos = [0.10, 0.54, 0.90, 0.558]
ENDIF

dumlon =lon-lonshift
latbox = WHERE(lat GT info.minlat[1] AND lat LT (info.maxlat[1] ))
lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT (info.maxlon[1] ))
minlon0 = MIN(dumlon[lonbox])
maxlon0 = MAX(dumlon[lonbox])
minlat0 = MIN(lat[latbox])
maxlat0 = MAX(lat[latbox])


IF ( info.plot_type EQ 1) THEN $
   imag = SQRT(ann_coeffs[*,*,0]^2 + ann_coeffs[*,*,1]^2)
IF ( info.plot_type EQ 2) THEN BEGIN
   imag =(ATAN(ann_coeffs[*,*,1], ann_coeffs[*,*,0]) * $
      365./2./!pi +365) MOD 365
   ;;; Express annual phase as days from summer solstice, 
   ;;; set to 0 at lat = 0
   FOR ilon = 0, N_ELEMENTS(lon)-1 DO imag[ilon,*] = $
      (1-(lat EQ 0))*( imag[ilon,*]-172*(lat GT 0) -355*(lat LT 0))
   imag = imag -365*(imag GT 182) +365*(imag LT -182)
ENDIF
IF ( info.plot_type EQ 3) THEN $
   imag = SQRT(ann_coeffs[*,*,2]^2 + ann_coeffs[*,*,3]^2)
IF ( info.plot_type EQ 4) THEN $
   imag =(ATAN(ann_coeffs[*,*,3], ann_coeffs[*,*,2]) * $
      182.5/2./!pi +182.5) MOD 182.5

IF info.plot_type EQ 1 OR info.plot_type EQ 2 THEN BEGIN
   annsem1 = 1
   annsem2 = 0
   annsem3 = 365
ENDIF ELSE BEGIN
   annsem1 = 2
   annsem2 = 3
   annsem3 = 182.5
ENDELSE


image1 = (ATAN(ann_coeffs[*,*,annsem1]))*SQRT(ann_coeffs[*,*,annsem2]^2 + $
   ann_coeffs[*,*,annsem1]^2)
image2 = (ATAN(ann_coeffs[*,*,annsem2]))*SQRT(ann_coeffs[*,*,annsem2]^2 + $
   ann_coeffs[*,*,annsem1]^2)

IF info.plot_type EQ 3 OR info.plot_type EQ 4 THEN BEGIN
   theta = ATAN(image2,image1)
   sz = SIZE(image1)

   FOR i = 0,sz(1)-1 DO BEGIN
      FOR j = 0,sz(2)-1 DO BEGIN
         IF theta(i,j) LT 0 THEN theta(i,j) = 2*!pi-abs(theta(i,j))
      ENDFOR
   ENDFOR

   theta = theta/(2)
   image1 = SIN(theta)*SQRT(ann_coeffs[*,*,annsem2]^2 + $
      ann_coeffs[*,*,annsem1]^2) MOD annsem3
   image2 = COS(theta)*SQRT(ann_coeffs[*,*,annsem2]^2 + $
      ann_coeffs[*,*,annsem1]^2) MOD annsem3
ENDIF

dx = MEAN(ABS(DERIV(lon)))
dy = MEAN(ABS(DERIV(lat)))

image1 = SHIFT(image1,-lonshift/dx,0)
image2 = SHIFT(image2,-lonshift/dx,0)

image1 = image1(lonbox,*)
image1 = image1(*,latbox)
image2 = image2(lonbox,*)
image2 = image2(*,latbox)


label = ['', $
         'annual harmonic amplitude', $
         'annual harmonic phase', $
         'semiannual harmonic amplitude', $
         'semiannual harmonic phase']

cblabel = ['', $
           (*(info.pData_wf)).units, $
           'Time of peak (days after summer solstice - note discontinuous def. across equator!)', $
           (*(info.pData_wf)).units, $
           'Calendar day of 1st maximum']


imag = SHIFT(imag, -lonshift/DX,0)
imag = imag(lonbox,*)
imag = imag(*,latbox)
xx = 144
yy = 67

g = 2
image1 = CONGRID(image1,xx/g,yy/g,/INTERP)
image2 = CONGRID(image2,xx/g,yy/g,/INTERP)


;;; hPa, cm/day are the display standards
IF ( info.var EQ 'slp' AND MAX(imag) GT 100 AND $
   info.plot_type MOD 2 EQ 1) THEN $
   imag = imag/100.   ;;; <100 mb amplitude
IF ( info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN $
   imag = imag*8640.     ;; mm/s -> cm/d
IF ( info.var EQ 'prate' AND info.dataset EQ 'CCM3') THEN $
   imag = imag*8640000.  ;; m/s -> cm/d
IF ( info.var EQ 'prate' AND info.dataset EQ 'GFDL') THEN $
   imag = imag*10.       ;; -> cm/d
IF ( info.var EQ 'precip') THEN $
   imag = imag/10.       ;; mm/d (CMAP) -> cm/d

;;; Set the new levels, unless it's frozen.
IF ( info.freeze_clevels NE 1) THEN $
   levels = MIN(imag) + FINDGEN(21)/20*(MAX(imag)-MIN(imag))

;;; Phase always has same levels if posit in lower half OF page
;;; (amp/phase plots)
IF ( info.plot_type EQ 4 AND posit[1] LT 0.5 ) THEN $
   levels = FINDGEN(21)*365./20./2.


;; Plotting code

labels = [1,0,0,0,1,0,0,0,1,0,0,0,1,0,0,0,1,0,0,0,1]

nada = FLTARR(144/g,67/g)
nada = nada(*,latbox)
nada = nada(lonbox,*)

;IF info.psflag NE 2 THEN BEGIN
IF info.prefs.pscolor NE 0 THEN BEGIN
   CONTOUR, imag, lon(lonbox)-lonshift,lat(latbox), $
      /FILL, $
      XTITLE = cblabel[info.plot_type], $
      LEVELS = levels, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      TITLE = info.varstr+' '+label[info.plot_type], $
      POSITION = posit, $
      CHARSIZE = .85
ENDIF ELSE BEGIN
   CONTOUR, nada, lon(lonbox)-lonshift, lat(latbox), $
      XTITLE = cblabel[info.plot_type], $
      NLEVELS = 0, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      TITLE = info.varstr+' '+label[info.plot_type], $
      POSITION = posit, $
      CHARSIZE = .85
ENDELSE

y = lat(latbox)
x = lon(lonbox)-lonshift
x = CONGRID(x,144/g,/INTERP)
y = CONGRID(y,66/g,/INTERP)

;; Overplot time series box
OPLOT, [info.minlon[0]+DX/2.],[info.minlat[0]+DY/2.], $
   PSYM = 6, COLOR = 200
OPLOT, [info.minlon[0]+DX/2.],[info.minlat[0]+DY/2.], $
   PSYM = 4, COLOR = 50
PLOTS, [[info.minlon[0], info.maxlon[0], info.maxlon[0], $
         info.minlon[0], info.minlon[0]]], $
        [info.minlat[0], info.minlat[0], info.maxlat[0], $
         info.maxlat[0], info.minlat[0]], $
         /DATA, COLOR = 250
PLOTS, [[info.minlon[0], info.maxlon[0], info.maxlon[0], $
         info.minlon[0], info.minlon[0]]], $
        [info.minlat[0], info.minlat[0], info.maxlat[0], $
         info.maxlat[0], info.minlat[0]], $
         /DATA, COLOR = 175, LINESTYLE = 1

center = map_midpoint(minlat0, minlon0, maxlat0, maxlon0)

MAP_SET, 0, center[1], $  ;P0lat must be zero for cylindrical map
   POSITION = posit, $
   /NOERASE, $
   LIMIT = [minlat0,minlon0,maxlat0,maxlon0]
MAP_CONTINENTS, /OVER, MLINETHICK = .5, $
   COASTS = 1, $
   CONTINENTS = 1, $
   USA = info.stateflag, $
   COUNTRIES = info.countryflag, $
   RIVERS = info.riverflag

IF (info.plot_type EQ 1) OR (info.plot_type EQ 2) THEN BEGIN
   OVECTOR, image1, image2, x, y, $
      POSITION = posit, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      /CENTER, $
      HSIZE = .75, $
      /SCALE_HEAD, $
      LENGTH = .8

ENDIF ELSE BEGIN
   OVECTOR, image1, image2, x, y, $
      POSITION = posit, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      /CENTER, $
      HSIZE = 0
ENDELSE

;IF info.psflag NE 2 THEN BEGIN
IF info.prefs.pscolor NE 0 THEN BEGIN
   ;;;; COLOR BAR
   CONTOUR, levels#(1+fltarr(2)), levels, [0,1], $
      /FILL, $
      LEVELS = levels, $
      YSTYLE = 4, $
      POSITION = posit2, $
      /NORM, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      /NOERASE, $
      CHARSIZE = .85
   CONTOUR, levels#(1+fltarr(2)), levels, [0,1], $
      /OVER, $
      LEVELS = levels, $
      YSTY = 4, $
      POSITION = posit2, $
      /NORM, $
      XMARGIN = [0,0], $
      YMARGIN = [0,0], $
      CHARSIZE = .85
ENDIF

; This is a return variable
levelss = levels

ace_log, pInfo, 'ACE_HARMPLOT took: ', SYSTIME(1) - t1

END
