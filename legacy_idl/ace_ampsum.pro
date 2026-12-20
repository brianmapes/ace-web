;;; This sums the amplitudes of all the wavelet peaks, to make a map 
;;; that shows where wavelet amplitude is big (i.e. where the time series 
;;; is kinky). The amplitude contours are put over a mean field map 
;;; for the dates in question. 
;;; (although, as a detail, note that this is just a crude mean - 
;;; computed from a 2-harmonic fitted climatology only)

PRO ACE_AMPSUM, pInfo, OUT_LEVELS=levelss

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
ace_log, pInfo, 'Executing ACE_AMPSUM'
info = (*pInfo)

; Make local copies of some variables
posit = info.posit
DX = info.dx
DY = info.dy
LONSHIFT = info.lonshift
LEVELS = info.levels

lon=(*(info.pData_wf)).lon
lat=(*(info.pData_wf)).lat
ann_coeffs=(*(info.pData_wf)).ann_coeffs
imagpeakamps=(*(info.pData_wf)).imagpeakamps
imagpeakdates=(*(info.pdata_wf)).imagpeakdates
imagpeakperiods=(*(info.pData_wf)).imagpeakperiods
imagpeaksigs=(*(info.pData_wf)).imagpeaksigs
realpeakamps=(*(info.pData_wf)).realpeakamps
realpeakdates=(*(info.pData_wf)).realpeakdates
realpeakperiods=(*(info.pData_wf)).realpeakperiods
realpeaksigs=(*(info.pdata_wf)).realpeaksigs
units=(*(info.pdata_wf)).units

;;;;;;;;;;map_set only does lonshift = 180
;if stateflag EQ 1 OR riverflag EQ 1 OR countryflag EQ 1 AND lonshift EQ 0 THEN lonshift = 180

;;;;;;;;;;;;;;;;;;;;Set dates/ Timshift
lowday=info.anim_begin_date
highday=info.anim_end_date

timebug=0			;;;;;;;;;;;;;;;flag for ts over Jan 1

IF info.timeshift EQ 0 THEN BEGIN
	IF highday GT 364 THEN highday =364
	IF lowday LT 0 THEN lowday = 0
ENDIF ELSE BEGIN
	highday=highday+182
	lowday=lowday+182
	IF highday GT 364 THEN highday=highday-365
	IF lowday GT 364 THEN lowday=lowday-365
	IF highday LT lowday THEN timebug=1
ENDELSE

dumlon = lon-lonshift
latbox = WHERE(lat GT info.minlat[1] AND lat LT (info.maxlat[1] ))
lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT (info.maxlon[1] ))
dy = MEAN(ABS(DERIV(lat)))

minlon0=MIN(dumlon[lonbox])
maxlon0=MAX(dumlon[lonbox])
minlat0=MIN(lat[latbox])
maxlat0=MAX(lat[latbox])


nlons=N_ELEMENTS(lon)
nlats=N_ELEMENTS(lat)

IF info.psflag EQ 1 THEN BEGIN
	posit = [0.05, 0.60, 1.00, 0.93]
	cbpos = [0.10, 0.54, 0.90, 0.558]
ENDIF

;;;;; Filled contours of mean (approx) for the season selected.
;;;;; Use shift to handle wraparound seasons like DJF.
monmean = FLTARR(365, nlons, nlats)

FOR imo = 0, 365-1 DO monmean(imo,*,*) = ann_coeffs[*,*,4] + $
   ann_coeffs[*,*,0]*COS((imo+0.5)/365. *2*!pi) + $
   ann_coeffs[*,*,1]*SIN((imo+0.5)/365. *2*!pi) + $
   ann_coeffs[*,*,2]*COS((imo+0.5)/365. *4*!pi) + $
   ann_coeffs[*,*,3]*SIN((imo+0.5)/365. *4*!pi)

dummy = SHIFT(monmean(*,*,*), (-info.anim_begin_date+info.timeshift),0,0)

span = ABS(highday-lowday)

meanpic = TOTAL(dummy(0:(span),*,*),1)
dummy=0
meanpic = SHIFT(meanpic,-lonshift/dx,0)
meanpic = meanpic(lonbox,*) & meanpic = meanpic(*,latbox)

;;; Adjust units to standards (T in C, p in mb, rainrate in cm/d)
;;; Datafiles were not custom made for ACE so this is easier than
;;; remaking them. 

IF (info.var EQ 'air' AND MIN(meanpic) GT 150) THEN meanpic = meanpic-273.2
IF (info.var EQ 'slp' AND MIN(meanpic) GT 1e4) THEN meanpic = meanpic/100.
IF (info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN $
   meanpic = meanpic*8640. ;; mm/s -> cm/d
IF (info.var EQ 'prate' AND STRMID(info.dataset,0,1) EQ 'C') THEN $
   meanpic = meanpic*8640000.   ;; m/s -> cm/d
IF (info.var EQ 'precip') THEN meanpic = meanpic/10.   ;; mm/d -> cm/d CMAP

IF (info.freeze_clevels NE 1) THEN $
   levels = MIN(meanpic) + FINDGEN(21)/20.* $
      (MAX(meanpic) - MIN(meanpic))
IF (MIN(meanpic) ge MAX(meanpic)) then levels = MIN(meanpic) + FINDGEN(21)/20.*1.  ;;SIWON

day1 = lowday
day2 = highday
ts = 0
day_month, day1=day1, day2=day2, dd1, dd2, mnth1, mnth2, ts

monstr = mnth1 + ' ' + str(dd1) +' - ' + mnth2 + ' ' + str(dd2)

cTitle=info.timelabel+' '+info.varstr+' '+monstr+$
   ' mean (filled) & HF amp (open) w/ SIG>'+ $
   info.SIGLEVEL+', '+str(info.SHORTCUT)+'-'+str(info.LONGCUT)+'d'

CONTOUR, meanpic, lon(lonbox)-lonshift, lat(latbox), $
   /FILL, LEVELS=levels, XMARGIN=[0,0], YMARGIN=[0,0], $
   TITLE=cTitle, POSITION = posit, XTITLE=units; xtit='longitude', charsize=.85


center = map_midpoint(minlat0, minlon0, maxlat0, maxlon0)

MAP_SET, 0, center[1], $
   POSITION=posit, $
   /NOERASE, $
   LIMIT=[minlat0,minlon0,maxlat0,maxlon0]
MAP_CONTINENTS, /OVER, MLINETHICK=.5, $
   COASTS=1, $
   CONTINENTS=1, $
   USA=info.stateflag, $
   COUNTRIES=info.countryflag, $
   RIVERS=info.riverflag

;;;;; Overplotted contours of number of significant singularities

IF timebug EQ 0 THEN BEGIN
   amplitude = TOTAL(ABS(realpeakamps) * info.seerealpeaks * $
      (realpeakperiods GE info.SHORTCUT AND $
       realpeakperiods LE info.LONGCUT AND $
       realpeaksigs GE FLOAT(info.SIGLEVEL) AND $
       ((realpeakdates GE lowday AND realpeakdates LE highday))) + $
      info.seeimagpeaks * $
      (imagpeakperiods GE info.SHORTCUT AND $
       imagpeakperiods LE info.LONGCUT AND $
       imagpeaksigs GE FLOAT(info.SIGLEVEL) AND $
       ((imagpeakdates GE lowday AND imagpeakdates LE highday))),3)
ENDIF ELSE BEGIN
   amplitude = TOTAL(ABS(realpeakamps) * info.seerealpeaks * $
      (realpeakperiods GE info.SHORTCUT AND $
       realpeakperiods LE info.LONGCUT AND $
       realpeaksigs GE FLOAT(info.SIGLEVEL) AND $
       ((realpeakdates GE lowday OR realpeakdates LE highday))) + $
      info.seeimagpeaks * $
      (imagpeakperiods GE info.SHORTCUT AND $
       imagpeakperiods LE info.LONGCUT AND $
       imagpeaksigs GE FLOAT(info.SIGLEVEL) AND $
       ((imagpeakdates GE lowday OR imagpeakdates LE highday))),3)
ENDELSE

ampimage = SHIFT(amplitude,-LONSHIFT/DX,0)
ampimage = ampimage[lonbox,*] & ampimage = ampimage[*,latbox]

amplevels = (0+FINDGEN(10))/10.*(MAX(ampimage) > 1e-9)
IF (MAX(ampimage) eq min(ampimage)) then amplevels = (0+FINDGEN(10))/10.  ;; SIWON

colors=INDGEN(10)*25 +15

CONTOUR, ampimage, lon[lonbox]-LONSHIFT, lat[latbox], /OVERPLOT, $
	LEVELS=amplevels, C_COLOR=colors, $
	XMARGIN=[0,0], YMARGIN=[0,0], POSITION=posit

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]

;;;; Draw TS box: NEED TO ADJUST THESE FOR LONSHIFT SOMEDAY
OPLOT, [info.minlon[tsbox]+DX/2.], [info.minlat[tsbox]+DY/2.], $
   PSYM=6, COLOR=200
OPLOT, [info.minlon[tsbox]+DX/2.], [info.minlat[tsbox]+DY/2.], $
   PSYM=4, COLOR=50
PLOTS, [[info.minlon[tsbox], info.maxlon[tsbox], info.maxlon[tsbox], $
         info.minlon[tsbox], info.minlon[tsbox]]], $
       [info.minlat[tsbox], info.minlat[tsbox], info.maxlat[tsbox], $
        info.maxlat[tsbox], info.minlat[tsbox]], $
        /DATA, COLOR=250
PLOTS, [[info.minlon[tsbox], info.maxlon[tsbox], info.maxlon[tsbox], $
         info.minlon[tsbox], info.minlon[tsbox]]], $
       [info.minlat[tsbox], info.minlat[tsbox], info.maxlat[tsbox], $
        info.maxlat[tsbox], info.minlat[tsbox]], $
        /DATA, COLOR=175, LINESTYLE=1

;;;; COLOR BAR
CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
   /FILL, LEVELS=levels, YSTYLE=4, $
   POSITION=info.posit2, /NORM, XMARGIN=[0,0], $ 
   YMARGIN=[0,0], /NOERASE, CHARSIZE=.85
CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
   /OVER, LEVELS=levels, YSTYLE=4, $
   POSITION=info.posit2, /NORM, XMARGIN=[0,0], $
   YMARGIN=[0,0], CHARSIZE=.85

; This is a return variable
levelss=levels

ace_log, pInfo, 'ACE_AMPSUM took: ', SYSTIME(1) - t1

END
