PRO ace_interannual, pInfo, smoothscale, title, OUTFILENAME=outfilename

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
info = (*pInfo)
ace_log, pInfo, 'Executing ACE_INTERANNUAL'


;;; Some plots regarding the correlation OF individual years with 
;;; a time-mean signal in the annual cycle (68-96). 
;;; call like this:
;;  interannual, 10,50,3 ,'January thaw', ps = 0

; Make local copies of some variables
day1 = info.firstday
day2 = info.lastday
TIMESHIFT = info.timeshift

year1 =     (*info.pData_lts).year1
year2 =     (*info.pData_lts).year2
longts =    (*info.pData_lts).longts
remove_ts = (*info.pData_lts).remove_ts
units =     (*info.pData_lts).units

SAVE, FILE = 'longtimeseries.sav',year1,year2,longts,remove_ts,units  ;;SIWON

;;;;;;;define the days
day_month, day1 = day1, day2 = day2, dd1, dd2, mnth1, mnth2, timeshift

;;;;;;;plotting positions
posit1 = [.09,.69,.93,.96]
posit2 = [.09,.37,.93,.60]
posit3 = [.09,.05,.93,.30]

;;;; TRIPLE WIDE WINDOW FOR SIGNAL PROCESSING
;;;; RESET DAY1, DAY1 FOR TRIPLE WIDTH, ALL ELSE SAME
;midday = (day1+day2)/2
;width = day2-day1
;day1 = FIX( midday - 1.5*width )
;day2 = FIX( midday + 1.5*width )
;;;;;;;;;;;;;;;;;;;;;;;

daydiff = day2-day1 >2

longts = SHIFT(longts,timeshift)
remove_ts = SHIFT(remove_ts,timeshift)

elnino = [1958,1966,1969,1973,1983,1988,1992,1998]
lanina = [1950,1956,1965,1971,1974,1976,1989,1999]


ccolor = 255
IF (info.psflag EQ 1) THEN ccolor = (info.prefs.pscolor EQ 0) ? 254 : 0

;;; FIRST remove mean 
remo = REFORM( REBIN(remove_ts, 365,(year2-year1+1)), 365*(year2-year1+1) )
newts = (longts - remo)

;;;Grab annual, semiannual harmonics of each year for climate drift
annphase = FLTARR(year2-year1+1)
semiannphase = annphase
ann = annphase
semiann = annphase
annmean = annphase

coeffs = 1 ;;; Stores the mean AND first two annual harmonics
nharm = info.remove_semiannual+1
;print, 'trying to grab years ', year1,'-', year2
;hlp, longts   ;;; BEM 2009 better error checking would be good here
dummy = REBIN(longts, 365*(year2-year1+1))

;; loop over years. FOR each year, fit harmonics

IF nharm EQ 2 THEN BEGIN 
	FOR iy = 0, year2-year1 DO BEGIN
	 	harmonics2 = harmfit2(dummy[iy*365:iy*365+364],nharm,coeffs)
		ann[iy]  = SQRT( coeffs[0]^2+coeffs[1]^2)
		annphase[iy]  = (ATAN( coeffs[0],coeffs[1]) *365./2./!pi +365) MOD 365
		semiann[iy] = SQRT( coeffs[2]^2+coeffs[3]^2)
		semiannphase[iy]  = (ATAN( coeffs[2],coeffs[3])*182.5/2./!pi +182.5) $
         MOD 182.5
		annmean[iy] = coeffs[4]
	ENDFOR 
ENDIF ELSE BEGIN 
	FOR iy = 0, year2-year1 DO BEGIN
 		harmonics2 = harmfit2(dummy[iy*365:iy*365+364],nharm,coeffs)
		ann[iy]  = SQRT( coeffs[0]^2+coeffs[1]^2)
		annphase[iy]  = (ATAN( coeffs[0],coeffs[1]) *365./2./!pi +365) mod 365
		annmean[iy] = coeffs[2]
	ENDFOR
ENDELSE

;;; make anomaly = 0 where longts = 0 (unless it's precip) MISSING DATA.
IF (STRMID(units,0,2) NE 'cm') THEN newts = (longts - remo)*(longts NE 0)


;;; GRAB SPECTRUM BEFORE SMOOTHING
length = N_ELEMENTS(newts)
window = (1-COS(FINDGEN(length)/length *2.*!pi) )/2.
freq = FINDGEN(length) /length *2 ; cycles per day
;spectrum = ABS(FFT( newts*window) ) ^2.
spectrum = ABS(FFT( longts*window) ) ^2.

;;;smooth the anomaly time series to the desired degree
newts = SMOOTH(newts, info.smoothts)

;;; Rebin time series into year-day form
ydanom = REFORM(newts, 365, year2-year1+1)


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; 2D pentad histogram OF ydanom values - 20 bins equally divided in range
nbins = 30

range = 6*MEAN(ABS(ydanom))
IF (range eq 0) then range = 1. ;; SIWON
binmin = [-9.9e9, -range/2. +    FINDGEN(nbins-1) /(nbins-1)*range]
binmax = [-range/2. + (1+FINDGEN(nbins-1))/(nbins-1) *range, 9.9e9]
histo = FLTARR(73,nbins)

FOR ip = 0, 73-1 DO BEGIN
   FOR ibin = 0,NBINS-1 DO BEGIN
      histo[ip,ibin] = TOTAL( ydanom[ip*5:ip*5+4,*] GE $
         binmin[ibin] AND ydanom[ip*5:ip*5+4,*] LT binmax[ibin] )
   ENDFOR
ENDFOR

;;; make zeros be >large instead (white on paper)

IF (info.prefs.pscolor NE 0) THEN $
   histo = histo + (MAX(histo)+1)*(histo EQ 0)

;;;;;;;;;;;;;; Make Mean anomaly time seriess FOR all time
w6896 = 1968-year1 + INDGEN(year2-1968+1)
mean6896 = REFORM( REBIN( ydanom[*,w6896], 365,1))
;wnot  = [INDGEN((1968-year1)>1),1996-year1+INDGEN(year2-1996+1)]
;mean_not = REFORM( REBIN( ydanom[*,wnot ], 365,1))

;meants = mean6896
meants = REFORM( REBIN( ydanom[*,*], 365,1))

IF (year1 GT 1970) THEN meants = REFORM( REBIN( ydanom, 365,1))

;;;; Covariance, year by year, between the 1968-96 signal and actual
;;;; do it with periodic shift so that day1 or day2 can be <0 or >365

;;;; Zero-lag correlation of climo with year times stdev is "amplitude" 
amplitude = FLTARR(year2-year1+1)
signal = (SHIFT(meants,-day1)) (0:daydiff)
test   = (SHIFT(ydanom,-day1,0)) (0:daydiff,*)
FOR iy = 0, year2-year1-1 DO $
   amplitude[iy] = CORRELATE(signal, test[*,iy]) * STDEV(test[*,iy])

;;;; Lag at which correlation OF climo AND year is greatest is "lag"
;;;; (early or late monsoon, etc.)
bestlag = FLTARR(year2-year1+1)
bestcor = FLTARR(year2-year1+1)-1

;; loop over years. FOR each year, loop over lags, picking the maximum
FOR iy = 0, year2-year1 DO BEGIN
	FOR ilag = -daydiff/2, daydiff/2 DO BEGIN
		test   = (SHIFT(REFORM(ydanom[*,iy]),-day1-ilag)) (0:daydiff)
		lagcor = CORRELATE(signal, test)
		IF (lagcor GT bestcor[iy]) THEN BEGIN
			bestlag[iy] = ilag
			bestcor[iy] = lagcor
		ENDIF
	ENDFOR ; lag loop
ENDFOR ; year loop


;;;;;;;;;;;;;;;;;PLOTS;;;;;;;;;;;;;;;

LOADCT, info.prefs.colortable, /SILENT

IF (info.psflag EQ 0) THEN BEGIN
   ; Not PostScript. Get drawable window index
   win = get_drawable_idx(info.widgets.inttlb)
   ;void = dialog_message(['Base: '+strtrim(string(info.widgets.inttlb),2), $
   ;   'Win idx in interannual: '+strtrim(string(win),2)])
   IF (win GT 0) THEN BEGIN
      WSET, win
   ENDIF ELSE BEGIN
      base = create_window(info.widgets.tlb, /INTWIN)
      WIDGET_CONTROL, base, /REALIZE;, /ICONIFY
      ;WIDGET_CONTROL, base, /MAP
      win = get_drawable_idx(base)
      IF (win GT 0) THEN BEGIN
         WSET, win

      ENDIF ELSE BEGIN
      ace_log, pInfo, 'Failed to get drawable. Error code: ', win
      ENDELSE
   ENDELSE
   ; If we're exporting an image file, use Z buffer.
   IF (info.image_int EQ 1) THEN BEGIN
      xSize = !D.x_size
      ySize = !D.y_size
      SET_PLOT, 'Z', /COPY
      DEVICE, SET_RESOLUTION=[xsize, ysize]
   ENDIF
ENDIF ELSE BEGIN
; We're making PostScript, set DEVICE parameters
   IF (info.ps_int EQ 1) THEN BEGIN
      ;ps_ext = (info.prefs.psencapsulated EQ 1) ? '.eps' : '.ps'
      ofilename = outfilename+'_int'
      ; Set the PS parameters
      set_up_postscript, ofilename, pInfo
   ENDIF
ENDELSE

;;; panels: time series, image, smoothscale covariance in [day1,day2]

time = INDGEN(365)
dumdum = LABEL_DATE(DATE_FORMAT = ['%D%M'])

IF (timeshift EQ 182) THEN BEGIN

   tticks = [29,60,90,121,151,182,213,241,273,302,333,363]
   ticknames = ['1Aug','1Sep','1Oct','1Nov','1Dec','1Jan', $
                '1Feb','1Mar','1Apr','1May','1Jun','1Jul']

   PLOT, time, meants, $
      YRANGE = [-range/2,range/2], $
      XTICKS = 12, $
      XTICKNAME = str(ticknames), $
      XTICKV = tticks, $
      TITLE = title+' '+str(smoothscale)+'d smoothed '+str(year1)+ $
         '-'+str(year2)+' -clim. 2-harm fit', $
      POSITION = posit1

ENDIF ELSE BEGIN

   PLOT, time, meants, $
      YRANGE = [-range/2,range/2], $
      XTICKUNITS = ['Time'], $
      XTICKFORMAT = 'LABEL_DATE', $
      XTICKS = 12, $
      TITLE = title+' '+str(smoothscale)+'d smoothed '+str(year1)+ $
         '-'+str(year2)+' -clim. 2-harm fit', $
      POSITION = posit1

ENDELSE
;;;;; overplot the 2D histogram

maxnum = FIX(MAX(histo))
IF (info.prefs.pscolor NE 0) THEN BEGIN
   hue = 240+BYTARR(255)
   sat = FINDGEN(255)/255
   val = [0,1+FLTARR(254)]
   COLOR_CONVERT, hue, sat, val, r, g, b, /HSV_RGB
   TVLCT, r, g, b
   ;TVLCT, hue,sat,val,/HSV
ENDIF

fit_in_window, info.psflag, histo, MN = (-1),MX = MAX(histo)

IF (info.psflag NE 0) THEN $
   MAKE_KEY, COLORS = (FINDGEN(maxnum+1))/(maxnum+1) *!D.N_colors, $
      LABELS = ['0',str(FIX(maxnum/2.+0.5))], $
      /ORIENTATION
   ;; refresh the line

;oplot, mean_not, lines = 1
ver, (day1+365) MOD 365, COLOR = 0 & ver, (day2+365) MOD 365, COLOR = 0
hor, 0, COLOR = 0
OPLOT, time, meants, COLOR = 0, THICK = 3


;;;;;;;;;;;;;;;;;;;NINO;;;;;NINA;;;;;;;;;;;;;;;;;;;;;;;
;;; Make mean El Nino AND La Nina anomaly time series
years = year1+INDGEN(year2-year1+1)

;;; EL NINO
indx = elnino - year1
indx = indx[ WHERE(indx GE 0 AND indx LE (year2-year1)) ]
;;; Oct-Sept time series, put NAN in to BREAK line in plot
octanom = SHIFT(ydanom[*,indx],90)
ninots = SHIFT( REFORM(REBIN( octanom, 365,1)) ,-90)
ninots[365-105:365-90] = !VALUES.F_NAN

;;; LA NINA
indx = lanina - year1
indx = indx[ WHERE(indx GE 0 AND indx LE (year2-year1)) ]
;;; Oct-Sept time series, put NAN in to BREAK line in plot
octanom = SHIFT(ydanom[*,indx],90)
ninats = SHIFT( REFORM(REBIN( octanom, 365,1)) ,-90)
ninats[365-105:365-90] = !VALUES.F_NAN

;;; NINO AND NINA lines, in rainbow color scale

IF (info.prefs.pscolor NE 0) THEN BEGIN
   OPLOT, time, ninots, COLOR = 200
   OPLOT, time, ninats, COLOR = 100
ENDIF ELSE BEGIN
	OPLOT, time, ninots, LINESTYLE = 1
	OPLOT, time, ninats, LINESTYLE = 2
ENDELSE

;;;; YEAR-DAY ANOMALY IMAGE
range = 2*MAX(ABS(ydanom))
IF (range eq 0) then range = 1. ;; SIWON
;ydmean = ydanom*0. & range= MAX((longts))-MIN(longts)
levels = -range/2 + range* FINDGEN(21)/20.
;levels = MIN(longts)+range*FINDGEN(21)/20.
;FOR iyear = 0,23 DO ydmean[*,iyear] = longts[(365*iyear):(364+(365*iyear))]


IF timeshift EQ 0 THEN BEGIN
   PLOT, [0],[0], $
      XRANGE = [0,365], $
      YRANGE = [year1,year2+1], $
      XTICKUNITS = ['Time'], $
      XTICKFORMAT = 'LABEL_DATE', $
      XTICKS = 12, $
      YTITLE = 'year', $
      TITLE = 'Year-day anomalies (-climo 2harm fit)  +/-'+str(range/2), $
      POSITION = posit2
ENDIF ELSE BEGIN
   PLOT, [0],[0], $
      XRANGE = [0,365], $
      YRANGE = [year1,year2+1], $
      YTITLE = 'year', $
      XTICKS = 12, $
      XTICKNAME = str(ticknames), $
      XTICKV = tticks, $
      TITLE = 'Year-day anomalies (-climo 2harm fit)  +/-'+str(range/2), $
      POSITION = posit2
ENDELSE

IF (info.prefs.pscolor NE 0) THEN BEGIN
   hue = [240+BYTARR(128)        , 360+BYTARR(127)]
   sat = [1-FINDGEN(127)/150.    , (150-127+FINDGEN(127))/150.,0]
   val = [0,1-0.3*FINDGEN(126)/125., 1+FLTARR(127),1] ; black=0, white=255
   COLOR_CONVERT, hue, sat, val, r, g, b, /HSV_RGB
   TVLCT, r, g, b
   ;TVLCT, hue,sat,val,/HSV
ENDIF ELSE BEGIN
   ;tallbw
ENDELSE

fit_in_window, info.psflag, ydanom, MN = MIN(levels), MX = MAX(levels)

IF (info.psflag NE 0) THEN BEGIN
   MAKE_KEY, COLORS = (1+FINDGEN(N_ELEMENTS(levels))) * $
      !D.N_COLORS/(N_ELEMENTS(levels)+1), $
      LABELS = ['-','0'], $
      UNITS = units, $
      ORIENTATION = 1
ENDIF

LOADCT, info.prefs.colortable, /SILENT

ver, (day1+365) MOD 365, COLOR = 0 & ver, (day2+365) MOD 365, COLOR = 0
ver, (day1+365) MOD 365 & ver, (day2+365) MOD 365
hor, 1950+5*INDGEN(11)
IF (info.prefs.pscolor NE 0) THEN BEGIN
   hor, elnino, COLOR = 200
   hor, lanina, COLOR = 100
ENDIF ELSE BEGIN
   hor, elnino, LINESTYLE = 2
   hor, lanina, LINESTYLE = 1
ENDELSE


;;; COVARIANCE TIME SERTIES AND DELAY (INTERANNUAL)

LOADCT, info.prefs.colortable, /SILENT

years = year1+INDGEN(year2-year1+1)
PLOT, years, amplitude, $
   XTITLe = 'year', $
   YTITLE = 'amplitude ('+units+')', $
   TITLE = mnth1 + ' '+str(dd1) +' - '+ mnth2 + ' ' +str(dd2)+ $
      ' amplitude contribution to mean signal', $
   YSTYLE = 9, $
   COLOR = ccolor, $
   POSITION = posit3, $
   /NOERASE
hor, 0, LINESTYLE = 1

;;; Delay plot
AXIS, YAXIS = 1, $
   /SAVE, $
   YTITLE = 'EARLY        LATE', $
   YRANGE = [-0.5,0.5]*daydiff

USERSYM, COS(FINDGEN(16)/15*2*!PI), SIN(FINDGEN(16)/15*2*!PI), /FILL

FOR iy = 0,year2-year1 DO BEGIN
   OPLOT, [years[iy]], [bestlag[iy]], $
      PSYM = 8, $
      SYMSIZE = (bestcor[iy]>0)*4, $
      COLOR = 144
ENDFOR

hor, 0, COLOR = 144

IF (info.prefs.pscolor NE 0) THEN BEGIN
   ver, elnino, COLOR = 200 
   ver, lanina, COLOR = 100
ENDIF ELSE BEGIN
   ver, elnino, LINESTYLE = 2, COLOR = 256
   ver, lanina, LINESTYLE = 1, COLOR = 256
ENDELSE

;;;;;;;POWER SPECTRUM
;freeq = (REBIN(freq,365))(0:180)
;plot, freeq, freeq*(REBIN(spectrum,365))(0:180), /xlog, $
;	xtit = 'freq (cpd, log scale)',ytit = 'freq*power', tit = 'power spectrum'
;ver, [1/4.,1/10.,1/40.,1/365.,1/3650.]
;
;h = HIST(amplitude, x)
;plot, x, h, psym = 10, tit = 'Histogram OF above'
;ver,0

; Get a fresh copy of the info structure
info = (*pInfo)
 
IF (info.image_int EQ 1) THEN BEGIN
   ; We were writing to an image file. Save the file
   ; and restore defaults.
   image = TVRD()
   ofilename = outfilename+'_int.'+STRLOWCASE(info.prefs.imageformat)
   filter = '*.'+STRLOWCASE(info.prefs.imageformat)
   IF (info.interactive EQ 1) THEN $
      ofilename = DIALOG_PICKFILE(/WRITE, PATH=info.prefs.outputdir, $
         FILE=FILE_BASENAME(ofilename), FILTER=filter, /FIX_FILTER, $
         DIALOG_PARENT=info.widgets.tlb)

   ;TVLCT, h, s, v, /GET, /HSV
   ;COLOR_CONVERT, h, s, v, red, green, blue, /HSV_RGB

   TVLCT, r, g, b, /GET

   IF (ofilename NE '') THEN BEGIN
      dirinfo = FILE_INFO(FILE_DIRNAME(ofilename))
      IF dirInfo.directory && dirInfo.write THEN BEGIN
         WRITE_IMAGE, ofilename, info.prefs.imageformat, image, $
            ;r_curr, g_curr, b_curr
            r, g, b
      ENDIF ELSE BEGIN
         IF (info.interactive EQ 1) THEN BEGIN
            void = DIALOG_MESSAGE(['The file cannot be written to', $
               'the specified directory. Image not saved.'])
         ENDIF
      ENDELSE
   ENDIF

   SET_PLOT, (*pInfo).device

ENDIF

IF (info.psflag NE 0) THEN BEGIN
   ; Close the PostScript file and reset the plot device.
   IF (!D.NAME EQ 'PS') THEN DEVICE, /CLOSE
   SET_PLOT, (*pInfo).device
   !P.FONT = -1
   !P.MULTI = [0,1,2]
ENDIF

(*pInfo).interannflag = 0

WIDGET_CONTROL, info.widgets.inttlb, ICONIFY=0, SHOW=1

LOADCT, info.prefs.colortable, /SILENT

ace_log, pInfo, 'ACE_INTERANNUAL took: ', SYSTIME(1) - t1

END

