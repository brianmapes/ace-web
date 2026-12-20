PRO ace_load_interanndata, pInfo, $
   YEAR1=year1, $
   YEAR2=year2, $
   REMOVE_TS=remove_ts

;;; This program contains the reading codes for multi-year datasets
;;; (interannual). It seeks whole years year1 to year2 and the mean
;;; climatology harmonics fit may be removed as remove_ts. This code
;;; is unfortunately dataset dependent, as I didn't want to
;;; rejigger the formats of large multiyear datasets since that makes
;;; it harder to update datasets if they must be reformatted. So
;;; instead we get this horribnle code with lots of "if"
;;; statemebts. Available multi-year data include NOAA OLR from
;;; satellite, CMAP precipitation, cpc precip over North America, CCM3
;;; and CCSM1.3 data from these older models at NCAR, and NCEP
;;; reanalysis. which needs to be repackages from multi-level files by
;;; year into multi-year files by level. See the code
;;; "refile_NCEP_interannual.pro". I hope to add MERRA reanalysis too,
;;; and sadly it will be in
;;; yet another format (an IDL .sav format, since I am usting coarse
;;; grids I made from the raw). Good luck. 

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
info = (*pInfo)
ace_log, pInfo, 'Executing ACE_LOAD_INTERANNDATA'

; Make local copies of some variables
var = info.var
units = (*(info.pData_wf)).units
dt = (*info.pData_cf).dt
dx = MAX([info.dx, info.dy])
lonshift = info.lonshift

dog = ''
discard = 0 ;; number OF days to skip at front of file


;;;;; Set variable name and year range

varname = var

IF varname EQ 'vort' THEN var = 'uwnd' & var2 = 'vwnd'

IF info.dataset EQ 'cpc' THEN BEGIN
	year1 = 1948
	year2 = 2002
ENDIF

IF info.dataset EQ 'NCEP' THEN BEGIN
	year1 = 1969
	year2 = 2009
ENDIF

IF info.dataset EQ 'nam' THEN BEGIN
	year1 = 1948
	year2 =2001
ENDIF

IF info.dataset EQ 'udel' THEN BEGIN
   year1 = 1950
   year2 = 1996
ENDIF

IF (info.dataset EQ 'NOAA' AND var EQ 'olr') THEN BEGIN
   year1 = 1974
   year2 = 2001
ENDIF

IF ( var EQ 'precip' AND info.dataset EQ 'CMAP') THEN BEGIN
   year1 = 1979
;   year2 = 2002
   year2 = 2007
   dt = 5
ENDIF

IF ( var EQ 'heating') THEN BEGIN
   year1 = 1969
   year2 = 2000
ENDIF

IF ( info.dataset EQ 'CCM3') THEN BEGIN
   year1 = 1950 ;; 12/19/1949 is first date
   discard = 13 ;; 12/19 is first date (13 days to discard)
   year2 = 1992 ;; 12/13/1992 is last UNBROKEN date
ENDIF

IF ( info.dataset EQ 'CSM.CO2') THEN BEGIN
   year1 = 2050 
   year2 = 2059 
ENDIF

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
; We always have a single interannual data file. The name
; and readability of this file have been confirmed before
; we get to this point.

id = NCDF_OPEN(info.interannfile)

; Read the lat, lon, level index arrays
; Note that we do *not* keep all the interannual data
; in the info structure. We will, however, put some
; variables in there to pass on to the INTERANNUAL routine.
varid = NCDF_VARID(id, 'lat')
NCDF_VARGET, id, varid, lats
varid = NCDF_VARID(id, 'lon')
NCDF_VARGET, id, varid, lons
IF ( STRMATCH(info.dataset,'C?M*') || (var EQ 'heating')) THEN $
   varid = NCDF_VARID(id, 'date') ELSE $
   varid = NCDF_VARID(id, 'time')
NCDF_VARGET, id, varid, time

time = time[discard:*]
IF (info.dataset EQ 'CCM3') THEN time = time[WHERE(time le 921213)]

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

dumlons =lons-lonshift
latbox = WHERE(lats GT info.minlat[tsbox] AND lats LT (info.maxlat[tsbox] ))
lonbox = WHERE(dumlons GT info.minlon[tsbox] AND dumlons LT (info.maxlon[tsbox] ))
nlons = N_ELEMENTS(lons)
nlats = N_ELEMENTS(lats)
oldlonbox = lonbox

IF lonshift EQ 180 THEN BEGIN

   nboxes = N_ELEMENTS(lonbox)
   lonbox = lonbox-(nlons/2)
   FOR i = 0,N_ELEMENTS(lonbox)-1 DO $
      IF lonbox[i] LT 0 THEN lonbox[i] = lonbox[i]+nlons
   lonbox = lonbox[SORT(lonbox)]
   count  = [N_ELEMENTS(lonbox),N_ELEMENTS(latbox),N_ELEMENTS(time)]
   readoffset = [MIN(lonbox),MIN(latbox),discard]
     
   IF MIN(lonbox) EQ 0 AND MAX(lonbox) EQ nlons-1 AND lonshift EQ 180 $
      AND nlons NE N_ELEMENTS(lonbox) THEN BEGIN
      count = [nlons,N_ELEMENTS(latbox),N_ELEMENTS(time)] 
      lonflag =1 
   ENDIF ELSE lonflag =0

ENDIF ELSE BEGIN
   lonflag = 0
   count  = [N_ELEMENTS(lonbox),N_ELEMENTS(latbox),N_ELEMENTS(time)]
   readoffset = [MIN(lonbox),MIN(latbox),discard]
ENDELSE

;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; Read the data
;;;;;;;;;;;;;;;;;;;;;;;;;;

varid = NCDF_VARID(id, var)
NCDF_VARGET, id, varid, data, COUNT = count, OFFSET = readoffset
;NCDF_ATTGET, id, varid , 'add_offset', offset
;NCDF_ATTGET, id, varid , 'scale_factor', scale
missing = -999.
IF ( ~STRMATCH(info.dataset, 'C?M*') && $
   (var EQ 'olr' or var EQ 'precip')) THEN $
   NCDF_ATTGET, id, varid , 'missing_value', missing

IF lonflag EQ 1 THEN data = data[lonbox,*,*]

;IF( scale ne 1 or offset ne 0) then $
;   data = (data*scale + offset) *(data NE missing) 

BAD = 0

NCDF_CLOSE, id

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;; Time series 
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

maints = time *0.0
coslat = (1+FLTARR(N_ELEMENTS(lons))) # COS( lats *!pi/180. )
coslatbox = coslat[lonbox,*]
coslatbox = coslatbox[*,latbox]
coslatbox = REFORM( coslatbox, N_ELEMENTS(lonbox),N_ELEMENTS(latbox))

FOR i = 0,N_ELEMENTS(time)-1 DO BEGIN
   maints[i] = TOTAL(TOTAL( coslatbox* data[*,*,i] , 1) ,1) / $
      TOTAL(TOTAL( coslatbox*((data[*,*,i] NE BAD)>1), 1) ,1)
ENDFOR

;;;;;; NCEP reanalysis or other well behaved thing: longts = maints
longts = maints


;;; pad olr to Jan 1, 1974 AND remove leap days

IF (info.dataset EQ 'NOAA' AND var EQ 'olr') THEN $
   longts = [FLTARR(31+28+31+30+31), $   ;;; padding
   maints[0:   213+365  +31+28], $ 		       ;; to Feb 1976
   maints[     213+365  +31+28+2: 639+305+365*3+31+28], $ ;; to Feb 1980
   maints[ 639+305+365*3+31+28+2:2100+305+365*3+31+28], $ ;; 1984
   maints[2100+305+365*3+31+28+2:3561+305+365*3+31+28], $ ;; 1988
   maints[3561+305+365*3+31+28+2:5022+305+365*3+31+28], $ ;; 1992
   maints[5022+305+365*3+31+28+2:6483+305+365*3+31+28], $ ;; 1996
   maints[6483+305+365*3+31+28+2:7944+305+365*3+31+28], $ ;; 2000
   maints[7944+305+365*3+31+28+2:9405+305+365] ] ;; to END OF 2001

;; precip rebinned to daily
IF ( var EQ 'precip') THEN maints = maints[0:73*(year2-year1+1)-1]
IF ( var EQ 'precip') THEN longts = REBIN(maints, (year2-year1+1)*365) 
IF ( info.dataset EQ 'CSM.CO2') THEN longts = maints - $
   harmfit(FINDGEN(N_ELEMENTS(maints)), maints,365,2)
IF ( info.dataset EQ 'CSM.CO2') THEN remove_ts = 0*remove_ts

;;; should be 43 years in 1950-1992, or 15695 days. 
;;; Looks right. Adjust units

;; 12/13/1992 is last UNBROKEN date
IF ( info.dataset EQ 'CCM3') THEN longts = [maints,FLTARR(18)]

IF ( STRMID(info.dataset,0,1) EQ 'C') THEN BEGIN
   IF ( var EQ 'prate') THEN BEGIN
      longts = longts*8640000.          ;; m/s -> cm/d
      remove_ts = remove_ts*8640000.    ;; m/s -> cm/d
   ENDIF
   IF ( var EQ 'slp') THEN BEGIN
      longts = longts/100.              ;; Pa --> hPa
      remove_ts = remove_ts/100.        ;; Pa --> hPa
   ENDIF
ENDIF

;stop
;SAVE, FILE = 'longtimeseries.sav',year1,year2,longts,remove_ts,units

; DD: New version to replace the SAVE file
;
; create a new Data_lts structure
Data_lts = { YEAR1:year1, $
             YEAR2:year2, $
             LONGTS:longts, $
             REMOVE_TS:remove_ts, $
             UNITS:units $
           }

info.pData_lts = PTR_NEW(Data_lts, /NO_COPY)

;WIDGET_CONTROL, info.tlb, SET_UVALUE=info

*pInfo = info

uname = 'fm_exportNetCDF' 
bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
WIDGET_CONTROL, bwid, SENSITIVE=PTR_VALID((*pInfo).pData_lts)

ace_log, pInfo, 'ACE_LOAD_INTERANNDATA took: ', SYSTIME(1) - t1

print, 'end of interannual loading process'
END
