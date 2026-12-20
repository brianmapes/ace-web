PRO ace_wavelet_survey, pInfo

COMPILE_OPT hidden
ON_ERROR, 2

t1 = SYSTIME(1)
ace_log, pInfo, 'Executing ACE_WAVELET_SURVEY'

info = (*pInfo)
lon = (*info.pData_cf).lon
lat = (*info.pData_cf).lat
data = (*info.pData_cf).data
units = (*info.pData_cf).units
var = info.var

minsig = 0.85

MAXPEAKS = 100

;;;; DEFINE THE STORING VARIABLES for each variable at each level
REALPEAKPERIODS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
REALPEAKDATES_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
REALPEAKAMPS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
REALPEAKSIGS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
IMAGPEAKPERIODS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
IMAGPEAKDATES_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
IMAGPEAKAMPS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
IMAGPEAKSIGS_all = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),MAXPEAKS)
ANN_COEFFS = FLTARR(N_ELEMENTS(lon),N_ELEMENTS(lat),5)

FOR ilat = 0, N_ELEMENTS(lat)-1 DO BEGIN
    ;PRINT, var, lat[ilat]
    FOR ilon = 0, N_ELEMENTS(lon)-1 DO BEGIN
       ;dt = 1
       (*(*pInfo).pData_cf).dt = 1
       ;dx = 3.75
       (*pInfo).dx = 3.75
       yearts = REFORM(data[ilon,ilat,*])

       ACE_WAVELET_CALC, pInfo, YEARTS=yearts, MINSIG=minsig, SURVEY_OUT=survey

       ; Get the revised values after ACE_WAVELET_CALC

       REALPEAKPERIODS = survey.realpeakperiods
       REALPEAKDATES = survey.realpeakdates
       REALPEAKAMPS = survey.realpeakamps
       REALPEAKSIGS = survey.realpeaksigs
       IMAGPEAKPERIODS = survey.imagpeakperiods
       IMAGPEAKDATES = survey.imagpeakdates
       IMAGPEAKAMPS = survey.imagpeakamps
       IMAGPEAKSIGS = survey.imagpeaksigs
       COEFFS = survey.coeffs

       ;;;store the results
       REALPEAKPERIODS_all(ilon,ilat,0:N_ELEMENTS(realpeakperiods)-1) = $
          realpeakperiods
       REALPEAKDATES_all(ilon,ilat,0:N_ELEMENTS(realpeakdates)-1) = $
          realpeakdates
       REALPEAKAMPS_all(ilon,ilat,0:N_ELEMENTS(realpeakamps)-1) = $
          realpeakamps
       REALPEAKSIGS_all(ilon,ilat,0:N_ELEMENTS(realpeaksigs)-1) = $
          realpeaksigs
       IMAGPEAKPERIODS_all(ilon,ilat,0:N_ELEMENTS(imagpeakperiods)-1) = $
          imagpeakperiods
       IMAGPEAKDATES_all(ilon,ilat,0:N_ELEMENTS(imagpeakdates)-1) = $
          imagpeakdates
       IMAGPEAKAMPS_all(ilon,ilat,0:N_ELEMENTS(imagpeakamps)-1) = $
          imagpeakamps
       IMAGPEAKSIGS_all(ilon,ilat,0:N_ELEMENTS(imagpeaksigs)-1) = $
          imagpeaksigs
       ANN_COEFFS(ilon,ilat,0:N_ELEMENTS(COEFFS)-1) = COEFFS

    ENDFOR ;ilon
ENDFOR ;ilat

;; trim empty parts of arrays before saving
realdummy = TOTAL(TOTAL(REALPEAKPERIODS_all ,1),1)
realn = MIN( WHERE(realdummy EQ 0) )
REALPEAKPERIODS = realpeakperiods_all(*,*,0:realn-1)
REALPEAKDATES = realpeakdates_all(*,*,0:realn-1)
REALPEAKAMPS = realpeakamps_all(*,*,0:realn-1)
REALPEAKSIGS = realpeaksigs_all(*,*,0:realn-1)
imagdummy = TOTAL(TOTAL(IMAGPEAKPERIODS_all ,1),1)
imagn = MIN( WHERE(imagdummy eq 0) )
IMAGPEAKPERIODS = imagpeakperiods_all(*,*,0:imagn-1)
IMAGPEAKDATES = imagpeakdates_all(*,*,0:imagn-1)
IMAGPEAKAMPS = imagpeakamps_all(*,*,0:imagn-1)
IMAGPEAKSIGS = imagpeaksigs_all(*,*,0:imagn-1)

;PRINT, 'real and imaginary peaks: ',realn, imagn
SAVE, FILE=(*pInfo).wavefile,$
    REALPEAKPERIODS, $
    REALPEAKDATES, $
    REALPEAKAMPS, $
    REALPEAKSIGS, $
    IMAGPEAKPERIODS, $
    IMAGPEAKDATES, $
    IMAGPEAKAMPS, $
    IMAGPEAKSIGS, $
    ANN_COEFFS, $
    lat, $
    lon, $
    units

ace_log, pInfo, 'ACE_WAVELET_SURVEY took: ', SYSTIME(1) - t1

END
