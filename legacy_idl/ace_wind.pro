PRO ACE_WIND, pInfo

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
info = (*pInfo)
ace_log, pInfo, 'Executing ACE_WIND'

; Make local copies OF some variables
DATASET = info.dataset
POSIT = info.posit
CBPOS = info.posit2

dx2 = MEAN(ABS(DERIV((*(info.pData_wf)).lon)))
dy2 = MEAN(ABS(DERIV((*(info.pData_wf)).lat)))
latbox2 = WHERE((*(info.pData_wf)).lat GT info.minlat[1] AND (*(info.pData_wf)).lat LT (info.maxlat[1] ))
lonbox2 = WHERE((*(info.pData_wf)).lon GT info.minlon[1] AND (*(info.pData_wf)).lon LT (info.maxlon[1] ))

IF (info.psflag EQ 1) THEN BEGIN
	posit = [0.05, 0.60, 1.00, 0.93]
	cbpos = [0.10, 0.54, 0.90, 0.558]
ENDIF

;;set up the files and vars

dt = (*info.pData_cf).dt
filename = info.yearfile
datadir = FILE_DIRNAME(filename, /MARK_DIRECTORY)

; Find the wind files, based on the current dataset name.
;
temp = STRSPLIT(info.yearfile, '.', /EXTRACT)
temp[0] = 'vwnd'
vfile = datadir+STRJOIN(temp, '.')
temp[0] = 'uwnd'
ufile = datadir+STRJOIN(temp, '.')

; But, the NOAA OLR dataset is special... it gets NCEp surface winds

IF ((*pInfo).yearfile EQ datadir+'olr.0.NOAA.day.ltm.nc') THEN BEGIN
   ufile = datadir+'uwnd.0.NCEP.day.ltm.nc'
   vfile = datadir+'vwnd.0.NCEP.day.ltm.nc'
ENDIF

; Make sure wind files exist.
IF (~FILE_TEST(vfile, /READ)) THEN BEGIN
   void = DIALOG_MESSAGE(vfile+' not found. Exiting')
   RETURN
ENDIF
IF (~FILE_TEST(ufile, /READ)) THEN BEGIN
   void = DIALOG_MESSAGE(ufile+' not found. Exiting')
   RETURN
ENDIF

IF info.var EQ 'skt' OR $
   info.var EQ 'prate' OR $
   info.var EQ 'olr' OR $
   info.var EQ 'precip' THEN $
   dt = 1

time = FINDGEN(365/dt)*dt
time = SHIFT(time, info.timeshift)

image = 0
var = 'uwnd'
var2 = 'vwnd'

;;;set up the dates

halfspan = info.dates[1]/2 >1
days = info.dates[0] - halfspan + INDGEN(2*halfspan+1)
ndays = N_ELEMENTS(days)
firstday = days[0]

sdwindow_halflength = 14
sdwindow = sdwindow_halflength*(info.plot_type EQ 8)


;;;;;;;;;;;GFDL OR ens-suny models

IF dataset EQ 'GFDL' OR dataset EQ 'GFDL.W-C' THEN BEGIN

   lon =(*(info.pData_wind)).ulon
   lat =(*(info.pData_wind)).ulat
   data=(*(info.pData_wind)).udata

   coslat = (1+FLTARR(N_ELEMENTS(lon))) # COS(lat *!pi/180. )
   dx = MEAN(ABS(DERIV(lon)))
   dy = MEAN(ABS(DERIV(lat)))
	dumlon = lon-info.lonshift
   latbox = WHERE(lat GT info.minlat[1] AND lat LT (info.maxlat[1] ))
   lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT (info.maxlon[1] ))
   data1 = SHIFT(data,-info.lonshift/dx,0,0)

   data=(*(info.pData_wind)).vdata

	data2 = SHIFT(data,-info.lonshift/dx,0,0)

   ;;;;;;;;;;;;;;create u and v components
	DT = 1
	data1 = data1[lonbox,*,*]
	data1 = data1[*,latbox,*]
	data2 = data2[lonbox,*,*]
	data2 = data2[*,latbox,*]

	data1 = REBIN(data1, N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365 )
	data2 = REBIN(data2, N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365 )

	data1 = SHIFT(data1,0,0,info.timeshift)
	data2 = SHIFT(data2,0,0,info.timeshift)

	shifted1 = SHIFT(data1,0,0,-firstday+sdwindow)
	image1 = TOTAL(shifted1(*,*,sdwindow:+ndays-1), 3)/(ndays)

	shifted2 = SHIFT(data2,0,0,-firstday+sdwindow)
	image2 = TOTAL(shifted2(*,*,sdwindow:+ndays-1), 3)/(ndays)

ENDIF

latbox2 = WHERE((*(info.pData_wf)).lat GT info.minlat[1] AND $
   (*(info.pData_wf)).lat LT (info.maxlat[1] ))
lonbox2 = WHERE((*(info.pData_wf)).lon GT info.minlon[1] AND $
   (*(info.pData_wf)).lon LT (info.maxlon[1] ))

day1=firstday
day2=days[ndays-1]
day_month, day1 = day1, day2 = day2, dd1, dd2, mnth1, mnth2, info.timeshift


;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;;;NCEP
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;; Read in the original data (daily LTM, as in wavelet_calc)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;;; If it's a netCDF file, DO the following read (NCEP, CCM3)
IF (STRMID(ufile, STRLEN(ufile)-3,3) EQ '.nc') THEN BEGIN

   lon =(*(info.pData_wind)).ulon
   lat =(*(info.pData_wind)).ulat

   IF info.var EQ 'precip' THEN lat = lat[0:71]

   IF info.var EQ 'skt' OR info.var EQ 'prate' AND $
      dataset EQ 'NCEP' THEN BEGIN
         lat = CONGRID(lat,73, /INTERP)
         lon = CONGRID(lon,144, /INTERP)
   ENDIF

   ;if info.var EQ 'heating' THEN BEGIN

   nlons = N_ELEMENTS(lon)
   nlats = N_ELEMENTS(lat)
   dx = MEAN(ABS(DERIV(lon)))
   dy = MEAN(ABS(DERIV(lat)))


   ;;;;;;;;;;;;;;;;;;;;;;;;;;
   ;;;Define a hyperslab containing the indicated lat, lon, level
   ;;;Add dx to maxlat,maxlon so that a point is always indicated
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;
	dumlon =lon-info.lonshift

   latbox = WHERE(lat GT info.minlat[1] AND lat LT (info.maxlat[1] ))
   lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT (info.maxlon[1] ))

	IF info.lonshift EQ 180 THEN BEGIN

		nboxes = N_ELEMENTS(lonbox)
		lonbox = lonbox-(nlons/2)
		FOR i = 0, N_ELEMENTS(lonbox)-1 DO $
         IF lonbox[i] LT 0 THEN lonbox[i] = lonbox[i]+nlons
		lonbox = lonbox(SORT(lonbox))
		count  = [N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365/dt]
      readoffset = [MIN(lonbox), MIN(latbox), 0]

		IF MIN(lonbox) EQ 0 AND MAX(lonbox) EQ nlons-1 AND $
         info.lonshift EQ 180 AND nlons NE N_ELEMENTS(lonbox) THEN BEGIN
            count = [nlons,N_ELEMENTS(latbox),365/dt]
            lonflag =1
		ENDIF ELSE lonflag =0

	ENDIF ELSE BEGIN
		lonflag =0
		count  = [N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365/dt]
      readoffset = [MIN(lonbox),MIN(latbox),0]
	ENDELSE
	multilev = 0

   raw = (*(info.pData_wind)).udata
   offset = (*(info.pData_wind)).uoffset
   scale = (*(info.pData_wind)).uscale

   raw = raw[readoffset[0]:readoffset[0]+count[0]-1, $
             readoffset[1]:readoffset[1]+count[1]-1, $
             readoffset[2]:readoffset[2]+count[2]-1]
   
	IF info.lonshift EQ 180 THEN BEGIN
		sz = SIZE(raw)
		IF lonflag EQ 1 THEN raw = raw[lonbox,*,*]
		dumdum = FLTARR(nlons,nlats,sz[3])
		dumdum[lonbox,latbox,*] = raw
		dumdum = SHIFT(dumdum,-info.lonshift/dx,0,0)
		lonbox = WHERE(dumlon GT info.minlon[1] AND $
         dumlon LT (info.maxlon[1] ))>(-1)
		dumdum = dumdum(lonbox,*,*)
		dumdum = dumdum(*,latbox,*)
	ENDIF ELSE dumdum = raw

   ;;; This makes the same sized array whether surface or pressure level data
   data1 = REFORM(dumdum*scale + offset , N_ELEMENTS(LONBOX), $
      N_ELEMENTS(latbox), N_ELEMENTS(time) )
	data1 = REBIN(data1, N_ELEMENTS(lonbox), N_ELEMENTS(latbox),365 )
	data1 = SHIFT(data1,0,0,info.timeshift)

   ;;;;;;; lots OF missing data FOR ens-suny
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

   IF dataset EQ 'geos' THEN data1 = data1*(data1 LT 1.e15)
   IF dataset EQ 'cola' THEN data1 = data1*(data1 GT -4095.)
   IF dataset EQ 'dnm' THEN data1 = data1*(data1 GT -999.)
   IF dataset EQ 'gfdl' THEN data1 = data1*(data1 GT -999.)
   IF dataset EQ 'iap' THEN data1 = data1*(data1 GT -9.99e33)
   IF dataset EQ 'iitm' THEN data1 = data1*(data1 GT -0.10737418240e10)
   IF dataset EQ 'iprc' THEN data1 = data1*(data1 GT -9.9e33)
   IF dataset EQ 'mri' THEN data1 = data1*(data1 GT -9.99e33)
   IF dataset EQ 'ncar' THEN data1 = data1*(data1 LT 1.e36)
   IF dataset EQ 'suny' THEN data1 = data1*(data1 GT -999.)

   ;;;;;;;;;;;vwind
   ;;;;;;;;;;;;;;;Change lonbox Again
	dumlon =lon-info.lonshift
   lonbox = WHERE(dumlon GT info.minlon[1] AND dumlon LT (info.maxlon[1] ))

	IF info.lonshift EQ 180 THEN BEGIN

		nboxes = N_ELEMENTS(lonbox)
		lonbox = lonbox-(nlons/2)
		FOR i = 0, N_ELEMENTS(lonbox)-1 DO $
         IF lonbox[i] LT 0 THEN lonbox[i] = lonbox[i]+nlons
		lonbox = lonbox(SORT(lonbox))
		count  = [N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365/dt]
      readoffset = [MIN(lonbox), MIN(latbox), 0]

		IF min(lonbox) EQ 0 AND max(lonbox) EQ nlons-1 AND $
         info.lonshift EQ 180 AND nlons NE N_ELEMENTS(lonbox) THEN BEGIN
            count = [nlons, N_ELEMENTS(latbox), 365/dt]
            lonflag =1
		ENDIF ELSE lonflag =0

	ENDIF ELSE BEGIN
		lonflag =0
		count  = [N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365/dt]
      readoffset = [MIN(lonbox), MIN(latbox), 0]
	ENDELSE
	multilev = 0

   raw = (*(info.pData_wind)).vdata
   offset = (*(info.pData_wind)).voffset
   scale = (*(info.pData_wind)).vscale

   raw = raw[readoffset[0]:readoffset[0]+count[0]-1, $
             readoffset[1]:readoffset[1]+count[1]-1, $
             readoffset[2]:readoffset[2]+count[2]-1]

	IF info.lonshift EQ 180 THEN BEGIN
		sz = SIZE(RAW)
		IF lonflag EQ 1 THEN raw = raw[lonbox,*,*]
		dumdum = FLTARR(nlons,nlats,sz[3])
		dumdum[lonbox,latbox,*] = raw
		dumdum = SHIFT(dumdum,-info.lonshift/dx,0,0)
		lonbox = WHERE(dumlon GT info.minlon[1] AND $
         dumlon LT (info.maxlon[1] ))>(-1)
		dumdum = dumdum(lonbox,*,*)
		dumdum = dumdum(*,latbox,*)
	ENDIF ELSE dumdum = raw

	;;; This makes the same sized array whether surface or pressure level data
	data2 = REFORM(dumdum*scale + offset , N_ELEMENTS(lonbox), $
      N_ELEMENTS(latbox), N_ELEMENTS(time) )
	data2 = REBIN(data2, N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365 )
	data2 = SHIFT(data2,0,0,info.timeshift)

   ;;;;;;; lots of missing data FOR ens-suny
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

   IF dataset EQ 'geos' THEN data2 = data2*(data2 LT 1.e15)
   IF dataset EQ 'cola' THEN data2 = data2*(data2 GT -4095.)
   IF dataset EQ 'dnm' THEN data2 = data2*(data2 GT -999.)
   IF dataset EQ 'gfdl' THEN data2 = data2*(data2 GT -999.)
   IF dataset EQ 'iap' THEN data2 = data2*(data2 GT -9.99e33)
   IF dataset EQ 'iitm' THEN data2 = data2*(data2 GT -0.10737418240e10)
   IF dataset EQ 'iprc' THEN data2 = data2*(data2 GT -9.9e33)
   IF dataset EQ 'mri' THEN data2 = data2*(data2 GT -9.99e33)
   IF dataset EQ 'ncar' THEN data2 = data2*(data2 LT 1.e36)
   IF dataset EQ 'suny' THEN data2 = data2*(data2 GT -999.)

   ;;;;;;;;;;;;;;create u and v components

	shifted1 = SHIFT(data1,0,0,-firstday+sdwindow)
	image1 = TOTAL(shifted1(*,*,sdwindow:+ndays-1), 3)/(ndays)

	shifted2 = SHIFT(data2,0,0,-firstday+sdwindow)
	image2 = TOTAL(shifted2(*,*,sdwindow:+ndays-1), 3)/(ndays)

ENDIF


;;;;;;;;;;;;;;;;;;;;;;;;wind vectors
xx = 144
yy = 67
g = 4
image1 = CONGRID(image1,xx/g,yy/g,/INTERP)
image2 = CONGRID(image2,xx/g,yy/g,/INTERP)
image3 = image1(*,latbox)
image3 = image3(lonbox,*)

CONTOUR, image3, lon[lonbox]-info.lonshift, lat[latbox], $
   YRANGE=[MIN(lat[latbox]),MAX(lat[latbox])], $
   NLEVELS=0, TITLE=title, POSITION=posit, /NODATA, /NOERASE

y = lat(latbox)
x = lon(lonbox)-info.lonshift
x = CONGRID(x,144/g,/INTERP)
y = CONGRID(y,66/g,/INTERP)

IF info.windflag NE 1 THEN BEGIN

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

ENDIF

IF (info.psflag EQ 1) THEN sze = .9 ELSE sze = 2.5


OVECTOR, image1, image2, x, y, HSIZE = sze, $
   POSITION=posit, XMARGIN=[0,0], YMARGIN=[0,0], COLORS=255

ace_log, pInfo, 'ACE_WIND took: ', SYSTIME(1) - t1

END
