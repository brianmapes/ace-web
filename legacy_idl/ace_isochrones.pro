;;; Draw isochrones of the nearest wavelet peak to a specified
;;; target date

PRO ace_isochrones, pInfo, OUT_MAXAMPP=maxampp

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
ace_log, pInfo, 'Executing ACE_ISOCHRONES'
info = (*pInfo)

; Make local copies of some variables
dates = info.dates
minsig = FLOAT(info.siglevel)
POSIT = info.posit
CBPOS = info.posit2
lonshift = info.lonshift
maxamp = info.maxamp

lon=            (*(info.pData_wf)).lon
lat=            (*(info.pData_wf)).lat
imagpeakamps=   (*(info.pData_wf)).imagpeakamps
imagpeakdates=  (*(info.pData_wf)).imagpeakdates
imagpeakperiods=(*(info.pData_wf)).imagpeakperiods
imagpeaksigs=   (*(info.pData_wf)).imagpeaksigs
realpeakamps=   (*(info.pData_wf)).realpeakamps
realpeakdates=  (*(info.pData_wf)).realpeakdates
realpeakperiods=(*(info.pData_wf)).realpeakperiods
realpeaksigs=   (*(info.pData_wf)).realpeaksigs

;;;;;;;;;;map_set only does lonshift = 180
;if stateflag EQ 1 OR riverflag EQ 1 OR countryflag EQ 1 AND lonshift EQ 0 THEN lonshift = 180

LOADCT, 0, /SILENT

dumdates = dates
dates[0] = dates[0]+info.timeshift
IF dates[0] GT 364 THEN dates[0] = dates[0]-365

nlons = N_ELEMENTS(lon)
nlats = N_ELEMENTS(lat)
dx = MEAN(ABS(DERIV(lon)))
dy = MEAN(ABS(DERIV(lat)))

DT = 1

dumlon = lon-lonshift
latbox = WHERE(lat GT info.minlat[1] AND lat LT info.maxlat[1])
lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT info.maxlon[1])
IF nlons EQ N_ELEMENTS(lonbox)+1 THEN lonbox = indgen(nlons) ;correct FOR shift

minlon0 = MIN(dumlon[lonbox])
maxlon0 = MAX(dumlon[lonbox])
minlat0 = MIN(lat[latbox])
maxlat0 = MAX(lat[latbox])


latbox2 = WHERE(lat GT info.minlat[0] AND lat LT info.maxlat[0])
lonbox2 = WHERE(lon GT info.minlon[0] AND lon LT info.maxlon[0])
;;;;;;;For testing program accuracy


peaktypes = ['imag','real','imag','real']
peaksigns = [-1,1,1,-1]
peaktypenames = ['rise','crest','fall','dip']
peaktype = peaktypes[info.peaktype]
peaktypename = peaktypenames[info.peaktype]
peaksign = peaksigns[info.peaktype]
keydate = dates[0] ;; Jan 22, FOR the jan thaw

;;;;;;;;;;;;;;; Grab singularities file

;;; Adjust significance, increasing it according to period,
;;; leave 40d unchanged
realpeaksigs = 1-( (1-realpeaksigs)*(40./realpeakperiods) )
imagpeaksigs = 1-( (1-imagpeaksigs)*(40./imagpeakperiods) )
varstr = info.var+info.level+'.'+info.dataset

IF ( info.var EQ 'olr' AND info.dataset EQ 'NOAA') THEN varstr = 'NOAA OLR'
IF ( info.var EQ 'precip') THEN varstr = 'CMAP precip'
IF ( info.var EQ 'heating') THEN varstr = 'NCEP Chi heating'

;;;;;;;;;;;;;;;;;;;;;;;;; Here construct the image: dates
image = INTARR(nlons,nlats)
image2 = FLTARR(nlons,nlats)

;;; Real/Imag: a little awkward
IF (STRMID(peaktype,0,4) EQ 'real') THEN BEGIN
   pkdates = realpeakdates
   pksigs = realpeaksigs
   pkamps = realpeakamps
   pkperiods = realpeakperiods
ENDIF ELSE BEGIN
   pkdates = imagpeakdates
   pksigs = imagpeaksigs
   pkamps = imagpeakamps
   pkperiods = imagpeakperiods
ENDELSE

;;; Now consrtruct the image
span = dates[1]
plotdates = [dates[0]-(span/2),dates[0]+span/2]
;;; Fix dates if necessary
IF ( MIN(plotdates) LT 0) THEN $
    pkdates = pkdates-365*(pkdates GE 182)
IF ( MAX(PLOTDATES) GT 365) THEN $
    pkdates = pkdates+365*(pkdates LT 182)
;;; Delay is distance from keydate
delay = FIX(ABS(pkdates - keydate))

;;; Find all peaks satisfying criteria
FOR ilat = 0,nlats-1 DO BEGIN
   FOR ilon = 0,nlons-1 DO BEGIN
      candidates = $
         WHERE(pkamps(ilon,ilat,*)*peaksign GT 0 AND $
         pksigs(ilon,ilat,*) GT MINSIG AND $
         pkperiods(ilon,ilat,*) GT info.shortcut AND $
         pkperiods(ilon,ilat,*) LT info.longcut AND $
         delay(ilon,ilat,*) LT span/2. )    ;;; may be -1 (no candidates)

      ;;; Find address OF biggest candidate in amplitude terms
      bigdog = MAX(ABS(pkamps(ilon,ilat,candidates>0)), biggest)

      ;;; Make image OF peak dates, set to zero where candidates EQ -1
      image(ilon,ilat) = $
         pkdates(ilon,ilat,candidates(biggest)>0) *(max(candidates) GE 0)
      ;;; Make image OF peak amplitudes, FOR saturation
      image2(ilon,ilat) = $
         ABS(pkamps(ilon,ilat,candidates(biggest)>0) *(MAX(CANDIDATES) GE 0))
   ENDFOR
ENDFOR ;; latlon loop

IF lonshift NE 0 THEN BEGIN
	image2 = SHIFT(image2, (-nlons/2), 0)
	image = SHIFT(image, (-nlons/2), 0)
ENDIF

;;; Grab the subimage
subimage =    image(  lonbox,*)
subimage = subimage(*,latbox )
subimage2 =    image2(  lonbox,*) ;; FOR color saturation
subimage2 = subimage2(*,latbox )  ;; FOR color saturation

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;;;;;;;Plotting code
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

; Note: range values must be at least 1, or levels arrays
; will contain 21 copies of the same value, and CONTOUR
; will crash.
range2 = MAX(subimage2)-MIN(subimage2) > 1 
levels2 = MIN(subimage2) + FINDGEN(21)/20.*range2

range = MAX(plotdates)-MIN(plotdates) > 1
levels = MIN(plotdates) + FINDGEN(21)/20.*range

; Dummy plot, just for the axes and labels
IF info.psflag EQ 1 THEN BEGIN
	posit = [0.05, 0.60, 1.00, 0.93]
	cbpos = [0.10, 0.54, 0.90, 0.558]
ENDIF

PLOT, [0], [0], $
   XRANGE = [info.minlon[1],info.maxlon[1]], $
   YRANGE = [info.minlat[1],info.maxlat[1]], $
   POSITION = posit, $
   TITLE = varstr+' largest wavelet '+peaktypename+' w/in '+str(dates[1])+ $
      ' days OF '+str(dates[0])+' w/SIG>'+ STRMID(str(minsig),0,4)+ $
      ', '+str(info.shortcut)+'-'+str(info.longcut)+'d', $
   XTITLE = 'calendar day', $
   CHARSIZE = .85

; Use decomposed color for the wavelet plot
IF info.psflag EQ 0 THEN DEVICE, DECOMPOSED = 1

;;; set missing dates to max+1 (FOR white on paper w/Rainbow scheme)
subimage(WHERE(subimage EQ 0)) = MAX(plotdates) + 1


subimage3 = subimage-MIN(plotdates)

dateratio = FLOAT(subimage3)/FLOAT(MAX(subimage3))

IF info.freeze_chrones NE 1 THEN maxamp = MAX(subimage2)
ampli = subimage2/maxamp

nlons2 = N_ELEMENTS(lonbox)
nlats2 = N_ELEMENTS(latbox)

rrr = BYTARR(nlons2,nlats2)
ggg = BYTARR(nlons2,nlats2)
bbb = BYTARR(nlons2,nlats2)

;;;;look at each lat, lon
FOR ilon = 0, nlons2-1 DO for ilat = 0, nlats2-1 do BEGIN

   IF subimage[ilon,ilat] EQ 0 THEN BEGIN
    rrr[ilon,ilat] = 255
    ggg[ilon,ilat] = 255
    bbb[ilon,ilat] = 255
   ENDIF                  ;;;;;;;;;blank gridpoint

   IF dateratio[ilon,ilat] GT (18./19.) THEN BEGIN ;;;;;;red

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 153
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 196
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 240
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 29
         bbb[ilon,ilat] = 29
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 72
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 116
         bbb[ilon,ilat] = 116
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 160
         bbb[ilon,ilat] = 160
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 203
         bbb[ilon,ilat] = 203
      ENDIF

   ENDIF

   IF dateratio[ilon,ilat] LE (18./19.) AND $
      dateratio[ilon,ilat] GT (17./19.) THEN BEGIN ;;;;;;  Orange/red

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 155
         ggg[ilon,ilat] = 47
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 196
         ggg[ilon,ilat] = 58
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 240
         ggg[ilon,ilat] = 72
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 96
         bbb[ilon,ilat] = 28
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 128
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 158
         bbb[ilon,ilat] = 117
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 188
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 218
         bbb[ilon,ilat] = 202
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (17./19.) AND $
      dateratio[ilon,ilat] GT (16./19.) THEN BEGIN ;;orange

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 153
         ggg[ilon,ilat] = 99
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 196
         ggg[ilon,ilat] = 127
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 240
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 175
         bbb[ilon,ilat] = 29
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 190
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 206
         bbb[ilon,ilat] = 116
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 221
         bbb[ilon,ilat] = 160
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 221
         bbb[ilon,ilat] = 203
      ENDIF
   ENDIF


   IF dateratio[ilon,ilat] LE (16./19.) AND $
      dateratio[ilon,ilat] GT (15./19.) THEN BEGIN ;;orange/yellow

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 155
         ggg[ilon,ilat] = 128
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 196
         ggg[ilon,ilat] = 162
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 240
         ggg[ilon,ilat] = 198
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 216
         bbb[ilon,ilat] = 28
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 223
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 231
         bbb[ilon,ilat] = 117
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 238
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 245
         bbb[ilon,ilat] = 202
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (15./19.) AND $
      dateratio[ilon,ilat] GT (14./19.) THEN BEGIN ;;;;;;yellow

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 153
         ggg[ilon,ilat] = 153
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 196
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 240
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 29
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 116
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 160
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 203
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (14./19.) AND $
      dateratio[ilon,ilat] GT (13./19.) THEN BEGIN ;;;;;;yellow/green 1

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 147
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 180
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 199
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 28
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 209
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 221
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 117
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 232
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 242
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 202
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (13./19.) AND $
      dateratio[ilon,ilat] GT (12./19.) THEN BEGIN ;;;;;;yellow/green 2

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 78
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 98
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 120
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 141
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 28
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 164
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 186
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 117
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 207
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 228
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 202
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (12./19.) AND $
      dateratio[ilon,ilat] GT (11./19.) THEN BEGIN ;;;;;;yellow/green 1

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 39
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 49
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 60
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 85
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 28
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 118
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 152
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 117
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 184
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 219
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 206
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (11./19.) AND $
      dateratio[ilon,ilat] GT (10./19.) THEN BEGIN ;;;;;green

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 153
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 29
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 29
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 116
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 116
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 160
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 160
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 203
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 203
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (10./19.) AND $
      dateratio[ilon,ilat] GT (9./19.) THEN BEGIN ;;;;;green/cyan 1

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 50
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 64
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 80
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 28
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 102
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 132
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 162
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 159
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 190
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 202
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 219
      ENDIF
   ENDIF


   IF dateratio[ilon,ilat] LE (9./19.) AND $
      dateratio[ilon,ilat] GT (8./19.) THEN BEGIN ;;;;;green/cyan 2

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 105
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 132
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 160
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 28
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 181
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 196
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 210
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 159
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 224
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 202
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 238
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (8./19.) AND $
      dateratio[ilon,ilat] GT (7./19.) THEN BEGIN ;;;;;cyan

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 155
         bbb[ilon,ilat] = 155
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 196
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 240
         bbb[ilon,ilat] = 240
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 28
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 159
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 202
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (7./19.) AND $
      dateratio[ilon,ilat] GT (6./19.) THEN BEGIN ;;;;;cyan/blue 1

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 105
         bbb[ilon,ilat] = 155
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 131
         bbb[ilon,ilat] = 193
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 160
         bbb[ilon,ilat] = 240
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 28
         ggg[ilon,ilat] = 181
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 196
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 210
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 159
         ggg[ilon,ilat] = 224
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 202
         ggg[ilon,ilat] = 238
         bbb[ilon,ilat] = 255
      ENDIF
   ENDIF


   IF dateratio[ilon,ilat] LE (6./19.) AND $
      dateratio[ilon,ilat] GT (5./19.) THEN BEGIN ;;;;;cyan/blue 2

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 50
         bbb[ilon,ilat] = 155
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 64
         bbb[ilon,ilat] = 193
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 80
         bbb[ilon,ilat] = 240
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 28
         ggg[ilon,ilat] = 102
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 132
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 117
         ggg[ilon,ilat] = 159
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 159
         ggg[ilon,ilat] = 190
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 202
         ggg[ilon,ilat] = 219
         bbb[ilon,ilat] = 255
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (5./19.) AND $
      dateratio[ilon,ilat] GT (4./19.) THEN BEGIN ;;;;;blue

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 153
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 196
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 240
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 27
         ggg[ilon,ilat] = 27
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 72
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 116
         ggg[ilon,ilat] = 116
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 160
         ggg[ilon,ilat] = 160
         bbb[ilon,ilat] = 255
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 203
         ggg[ilon,ilat] = 203
         bbb[ilon,ilat] = 255
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (4./19.) AND $
      dateratio[ilon,ilat] GT (3./19.) THEN BEGIN ;;;;;indigo/blue

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 31
         ggg[ilon,ilat] = 16
         bbb[ilon,ilat] = 131
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 40
         ggg[ilon,ilat] = 21
         bbb[ilon,ilat] = 172
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 52
         ggg[ilon,ilat] = 27
         bbb[ilon,ilat] = 217
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 70
         ggg[ilon,ilat] = 47
         bbb[ilon,ilat] = 230
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 100
         ggg[ilon,ilat] = 81
         bbb[ilon,ilat] = 234
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 128
         ggg[ilon,ilat] = 112
         bbb[ilon,ilat] = 237
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 157
         ggg[ilon,ilat] = 146
         bbb[ilon,ilat] = 241
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 184
         ggg[ilon,ilat] = 175
         bbb[ilon,ilat] = 245
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (3./19.) AND $
      dateratio[ilon,ilat] GT (2./19.) THEN BEGIN ;;indigo

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 67
         ggg[ilon,ilat] = 29
         bbb[ilon,ilat] = 123
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 86
         ggg[ilon,ilat] = 37
         bbb[ilon,ilat] = 159
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 105
         ggg[ilon,ilat] = 45
         bbb[ilon,ilat] = 194
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 128
         ggg[ilon,ilat] = 72
         bbb[ilon,ilat] = 211
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 152
         ggg[ilon,ilat] = 107
         bbb[ilon,ilat] = 220
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 177
         ggg[ilon,ilat] = 142
         bbb[ilon,ilat] = 228
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 201
         ggg[ilon,ilat] = 178
         bbb[ilon,ilat] = 201
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 226
         ggg[ilon,ilat] = 213
         bbb[ilon,ilat] = 245
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (2./19.) AND $
      dateratio[ilon,ilat] GT (1./19.) THEN BEGIN ;;violet

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 95
         ggg[ilon,ilat] = 57
         bbb[ilon,ilat] = 95
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 123
         ggg[ilon,ilat] = 73
         bbb[ilon,ilat] = 123
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 150
         ggg[ilon,ilat] = 89
         bbb[ilon,ilat] = 150
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 170
         ggg[ilon,ilat] = 113
         bbb[ilon,ilat] = 170
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 187
         ggg[ilon,ilat] = 140
         bbb[ilon,ilat] = 187
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 203
         ggg[ilon,ilat] = 168
         bbb[ilon,ilat] = 203
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 219
         ggg[ilon,ilat] = 195
         bbb[ilon,ilat] = 219
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 235
         ggg[ilon,ilat] = 223
         bbb[ilon,ilat] = 235
      ENDIF
   ENDIF

   IF dateratio[ilon,ilat] LE (1./19.) AND $
      dateratio[ilon,ilat] GE (0./19.) THEN BEGIN ;;black

      IF ampli[ilon,ilat] GE .875 THEN BEGIN
         rrr[ilon,ilat] = 0
         ggg[ilon,ilat] = 0
         bbb[ilon,ilat] = 0
      ENDIF

      IF ampli[ilon,ilat] LT .875 AND ampli[ilon,ilat] GE .75 THEN BEGIN
         rrr[ilon,ilat] = 36
         ggg[ilon,ilat] = 36
         bbb[ilon,ilat] = 36
      ENDIF

      IF ampli[ilon,ilat] LT .75 AND ampli[ilon,ilat] GE .625 THEN BEGIN
         rrr[ilon,ilat] = 72
         ggg[ilon,ilat] = 72
         bbb[ilon,ilat] = 72
      ENDIF

      IF ampli[ilon,ilat] LT .625 AND ampli[ilon,ilat] GE .5 THEN BEGIN
         rrr[ilon,ilat] = 109
         ggg[ilon,ilat] = 109
         bbb[ilon,ilat] = 109
      ENDIF

      IF ampli[ilon,ilat] LT .5 AND ampli[ilon,ilat] GE .375 THEN BEGIN
         rrr[ilon,ilat] = 145
         ggg[ilon,ilat] = 145
         bbb[ilon,ilat] = 145
      ENDIF

      IF ampli[ilon,ilat] LT .375 AND ampli[ilon,ilat] GE .25 THEN BEGIN
         rrr[ilon,ilat] = 182
         ggg[ilon,ilat] = 182
         bbb[ilon,ilat] = 182
      ENDIF

      IF ampli[ilon,ilat] LT .25 AND ampli[ilon,ilat] GE .125 THEN BEGIN
         rrr[ilon,ilat] = 218
         ggg[ilon,ilat] = 218
         bbb[ilon,ilat] = 218
      ENDIF

      IF ampli[ilon,ilat] LT .125 AND ampli[ilon,ilat] GT 0 THEN BEGIN
         rrr[ilon,ilat] = 255
         ggg[ilon,ilat] = 255
         bbb[ilon,ilat] = 255
      ENDIF
   ENDIF
ENDFOR


;;; Lightness adjusted toward 1 for low amplitudes
ampli = subimage2 / MAX(subimage2)
ampli1 = 1-ampli
ll=  ampli

;;; Set missing values to white for paper, black for screen
wmiss = WHERE(subimage GT MAX(plotdates) )
IF (MAX(wmiss) GE 0) THEN BEGIN
   rrr(wmiss) = info.psflag*255
   ggg(wmiss) = rrr(wmiss)
   bbb(wmiss) = rrr(wmiss)
ENDIF

fit_in_window_truecolor, info.psflag, rrr, ggg, bbb

LOADCT, info.prefs.colortable, /SILENT

; Unset decomposed color for the overplots
IF info.psflag EQ 0 THEN DEVICE, DECOMPOSED=0

;; Another dummy plot, for the axes
PLOT, [0], [0], $
   XRANGE = [info.minlon[1],info.maxlon[1]], $
   YRANGE = [info.minlat[1],info.maxlat[1]], $
   POSITION = posit, $
   /NOERASE, $
   CHARSIZE = .85



;; Overplot time series box
OPLOT, [info.minlon[0]+dx/2.], [info.minlat[0]+dy/2.], $
   PSYM = 6, COLOR = 200
OPLOT, [info.minlon[0]+dx/2.], [info.minlat[0]+dy/2.], $
   PSYM = 4, COLOR = 50
PLOTS, [info.minlon[0], info.maxlon[0], info.maxlon[0], $
        info.minlon[0], info.minlon[0]], $
       [info.minlat[0], info.minlat[0], info.maxlat[0], $
        info.maxlat[0], info.minlat[0]], $
        /DATA, COLOR = 250
PLOTS, [info.minlon[0], info.maxlon[0], info.maxlon[0], $
        info.minlon[0], info.minlon[0]], $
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

;;;; COLOR BAR

CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
   /FILL, $
   LEVELS = levels, $
   YSTYLE = 4, $
   POSITION = cbpos, $
   /NORM, $
   XMARGIN = [0,0], $
   YMARGIN = [0,0], $
   /NOERASE, $
   CHARSIZE = .85
CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
   /OVER, $
   LEVELS = levels, $
   YSTYLE = 4, $
   POSITION = cbpos, $
   /NORM, $
   XMARGIN = [0,0], $
   YMARGIN = [0,0], $
   CHARSIZE = .85

; This is a return variable
maxampp = maxamp

ace_log, pInfo, 'ACE_ISOCHRONES took: ', SYSTIME(1) - t1

END
