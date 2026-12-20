;;; The wavelet calculation: first thing written (in like 2000), much tinkered.

PRO ace_wavelet_calc, pInfo, $
                      PLOTFLAG=plotflag, $
                      OUTFILENAME=outfilename, $
                      YEARTS=yearts, $
                      MINSIG=minsig, $
                      WAVELET_ONLY=wavelet_only, $
                      SURVEY_OUT=survey_out
  
  COMPILE_OPT hidden
  ON_ERROR, 2
  t1 = SYSTIME(1)
  
; If we're making the wave file, don't print message to
; log for each iteration. There are many, many of them.
  IF ~ARG_PRESENT(survey_out) THEN ace_log, pInfo, 'Executing ACE_WAVELET_CALC'
  
  COMMON COLORS, R_orig, G_orig, B_orig, R_curr, G_curr, B_curr
  
  info = (*pInfo)
  
tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

; Make local copies of some variables
  minlat = info.minlat[tsbox]  ;;; this is the time series box location
  maxlat = info.maxlat[tsbox]
  minlon = info.minlon[tsbox]
  maxlon = info.maxlon[tsbox]
  dt = (*info.pData_cf).dt
  dx = MAX([info.dx, info.dy])
  sigplot = FLOAT(info.siglevel)
  label = info.timelabel+'  Aqua:total Red:-(ann,semiann)'
  SPECIALDAY = info.dates
  
  IF (N_ELEMENTS(minsig) LT 1) THEN minsig = 0.9
  IF (N_ELEMENTS(sigplot) LT 1) THEN sigplot = 0.9
  IF (N_ELEMENTS(label) LT 1) THEN label = ''
  IF (N_ELEMENTS(specialday) LT 1) THEN specialday = [0,0]
  DTINIT = DT
  
  tsposit =   [0.12, 0.55, 0.98, 0.95]
  waveposit = [0.12, 0.05, 0.98, 0.45]
  csize = .75
  
  IF info.psflag NE 0 THEN BEGIN
     tsposit =   [0.05, 0.27, 1.00, 0.47]
     waveposit = [0.05, 0.00, 1.00, 0.20]
  ENDIF
  
  cbpos = [0.88,.05,.9,.5] ;; color bar position
  
  varstr = info.var+'.'+info.level+'.'+info.dataset
  label = ''
  IF info.show_HF_line_on_timeseries NE 0 THEN label = 'Red:TOTAL, Cyan: High freq. (HF) part'

;if info.psflag NE 0 THEN RETURN
  baddata = 0
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;; OPEN THE NETCDF FILE, READ IN MEAN ANNUAL CYCLE DATA
;;;;;; NCEP multilevel data array dimensions: (144,73,17,365)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  IF (N_ELEMENTS(yearts) LT 1) THEN BEGIN
     
   ;;; If it's a netCDF file, DO the following read (NCEP, CCM3)
     IF (STRMID( info.yearfile, STRLEN(info.yearfile)-3,3) EQ '.nc') THEN BEGIN
        
        lats = (*(info.pData_cf)).lat
        lons = (*(info.pData_cf)).lon
        
        dx = MEAN(ABS(DERIV(lons)))
        dy = MEAN(ABS(DERIV(lats)))
        
        coslat = (1+FLTARR(N_ELEMENTS(LONS))) # COS( lats *!pi/180. )
        
      ;;;;;;;;;;;;;;;;;;;;;;;;;;
      ;;;Define a hyperslab containing the indicated lats, lons, level
      ;;;If MIN = MAX, add/sub dx so that a point is always indicated
      ;;;;;;;;;;;;;;;;;;;;;;;;;;;
        
        IF ((maxlat-minlat) LT 0.01) THEN BEGIN
           minlat = minlat-Dx/2.
           maxlat = maxlat+Dx/2.
        ENDIF
        
        IF ((maxlon-minlon) LT 0.01) THEN BEGIN
           minlon = minlon-DX/2.
           maxlon = maxlon+DX/2.
        ENDIF
        
      ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;lonshift
        nlons = N_ELEMENTS(lons)
        nlats = N_ELEMENTS(lats)
        
        dumlon =lons - info.lonshift
        latbox = WHERE(lats GT minlat AND lats LT (maxlat ))
        lonbox = WHERE(dumlon GT minlon AND dumlon LT (maxlon ))
        lonboxold = WHERE(lons GT minlon AND lons LT (maxlon ))
        
        IF latbox[0] EQ (-1) THEN latbox = 0 ;WHERE(minlat EQ lats)
        IF lonbox[0] EQ (-1) THEN lonbox = 0 ;WHERE(minlon EQ dumlon)
        
        IF info.lonshift EQ 180 THEN BEGIN           
           nboxes = N_ELEMENTS(lonbox)
           lonbox = lonbox-(nlons/2)
           FOR i = 0,N_ELEMENTS(lonbox)-1 DO BEGIN
              IF lonbox[i] LT 0 THEN lonbox[i] = lonbox[i]+nlons
           ENDFOR
           lonbox = lonbox(sort(lonbox))
           count  = [N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365/dt]
           readoffset = [MIN(lonbox),MIN(latbox),0]
           
           IF MIN(lonbox) EQ 0 AND MAX(lonbox) EQ nlons-1 $
              AND info.lonshift EQ 180 $
              AND nlons NE N_ELEMENTS(lonbox) THEN BEGIN
              count = [nlons,N_ELEMENTS(latbox),365/dt]
              lonflag =1
           ENDIF ELSE $
              lonflag =0
           
        ENDIF ELSE BEGIN
           lonflag =0
           count  = [N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365/dt]
           readoffset = [MIN(lonbox),MIN(latbox),0]
        ENDELSE
        
        time = FINDGEN(365/dt)*dt
        
      ;;;;;;;;;;;;;;;;;;;;;;;;;;
      ;;; Read the data
      ;;;;;;;;;;;;;;;;;;;;;;;;;;
        
        raw = (*(info.pData_cf)).data
        offset = (*(info.pData_cf)).offset
        scale = (*(info.pData_cf)).scale
        
        raw = raw[readoffset[0]:readoffset[0]+count[0]-1, $
                  readoffset[1]:readoffset[1]+count[1]-1, $
                  readoffset[2]:readoffset[2]+count[2]-1]
        
        dum = SIZE(raw)
        
;;;; PROBLEMS -- Brian Dec 09
        
        IF info.lonshift EQ 180 THEN BEGIN
           IF lonflag EQ 1 THEN raw = raw[lonbox,*,*]
           dumdum = FLTARR(nlons,nlats,365/dt)
           dumdum[lonbox,latbox,*] = raw
           dumdum = SHIFT(dumdum,-info.lonshift/dx,0,0)
           lonbox = WHERE(dumlon GT minlon AND dumlon LE (maxlon ))>(-1)
           dumdum = dumdum(lonbox,*,*)
           raw = dumdum(*,latbox,*)
        ENDIF
        
        data= (raw*scale+offset)
        
        data = SHIFT(data,0,0,info.timeshift)
        raw = 0
        BAD = -9.0 ;;; no missing data in reanalysis!
        
      ;;;;;;;;;;;;;;;;;;;;;;;;;
      ;;; Close file
      ;;;;;;;;;;;;;;;;;;;;;;;;;
                                ;ncdf_close, id
        
     ENDIF ELSE BEGIN ;;; Must not be a .nc file
   ;;; Other possibility is that it is a .sav file (GFDL, ens-suny) OR vorticity
        
        lat = (*(info.pData_cf)).lat
        lon = (*(info.pData_cf)).lon
        data = (*(info.pData_cf)).data
        dumlon = lon-info.lonshift
        coslat = (1+FLTARR(N_ELEMENTS(LON))) # COS( lat *!pi/180. )
        dx = MEAN(ABS(DERIV(lon)))
        dy = MEAN(ABS(DERIV(lat)))
        data = SHIFT(data,-info.lonshift/dx,0,0)
        latbox = WHERE(lat GT minlat AND lat LE maxlat)
        lonbox = WHERE(dumlon GT minlon AND dumlon LE maxlon)
        data = data[lonbox,*,*]
        data = data[*,latbox,*]
        data = SHIFT(data,0,0,info.timeshift)
        data = REBIN(data,N_ELEMENTS(lonbox),N_ELEMENTS(latbox),365)
        time = FINDGEN(365/dt)*dt
        BAD = -999.9 ;;; no missing data in models!
        dt = 1
        lons = lon
        lats = lat
     ENDELSE
     
     
   ;;;;;;:CHECK FOR MISSING DATA
   ;;;;;;;;Unwise to do the pcomp if it exists
     
     IF info.dataset EQ 'geos' OR info.dataset EQ 'ens' THEN BEGIN
        IF MIN(data NE 1.e15) EQ 0 THEN baddata = 1
        data = data*(data NE 1.e15)
     ENDIF
     
     IF info.dataset EQ 'cola' THEN BEGIN
        IF MIN(data NE -4095.) EQ 0 THEN baddata = 1
        data = data*(data NE -4095.)
     ENDIF
     
     IF info.dataset EQ 'dnm' THEN BEGIN
        IF MIN(data NE -999.) EQ 0 THEN baddata = 1
        IF info.var NE 'chi' AND info.var NE 'psi' THEN $
           data = data*(data NE -999.)
     ENDIF
     
     IF info.dataset EQ 'gfdl' THEN BEGIN
        IF MIN(data NE -999.) EQ 0 THEN baddata = 1
        IF info.var NE 'chi' AND info.var NE 'psi' THEN $
           data = data*(data NE -999.)
     ENDIF
     
     IF info.dataset EQ 'iap' THEN BEGIN
        IF MIN(data GT -9.99e33) EQ 0 THEN baddata = 1
        data = data*(data GT -9.99e33)
     ENDIF
     
     IF info.dataset EQ 'iitm' THEN BEGIN
        IF MIN(data GT -0.10737418240e10) EQ 0 THEN baddata = 1
        data = data*(data GT -0.10737418240e10)
     ENDIF
     
     IF info.dataset EQ 'iprc' OR info.dataset EQ 'iprc5' OR $
        info.dataset EQ 'iprc51' THEN BEGIN
        IF MIN(data GT -9.99e33) EQ 0 THEN baddata = 1
        data = data*(data GT -9.9e33)
     ENDIF
     
     IF info.dataset EQ 'mri' THEN BEGIN
        IF MIN(data GT -9.99e33) EQ 0 THEN baddata = 1
        data = data*(data GT -9.99e33)
     ENDIF
     
     IF info.dataset EQ 'ncar' THEN BEGIN
        IF MIN(data LT 1.e36) EQ 0 THEN baddata = 1
        data = data*(data LT 1.e36)
     ENDIF
     
     IF info.dataset EQ 'suny' THEN BEGIN
        IF MIN(data NE -999.) EQ 0 THEN baddata = 1
        IF info.var NE 'chi' AND info.var NE 'psi' THEN $
           data = data*(data GT -999.)
     ENDIF
     
     IF info.dataset EQ 'sa15' THEN BEGIN
        IF MIN(data GT -9.) EQ 0 THEN baddata = 1
        data = data*(data GT -9.)
     ENDIF
     
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
   ;;;; Time series cosine weightged in box
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
     yearts = time *0.0
     coslatbox = coslat(lonbox,*)
     coslatbox = coslatbox(*,latbox)
     
     coslatbox = reform( coslatbox, N_ELEMENTS(lonbox),N_ELEMENTS(latbox))
     FOR i = 0,N_ELEMENTS(time)-1 DO $
        yearts(i) = TOTAL(TOTAL( coslatbox* data(*,*,i)        , 1) ,1) / $
        TOTAL(TOTAL( coslatbox*((data(*,*,i) NE BAD)>1), 1) ,1)
     
  ENDIF ;;; IF yearts TIME SERIES NOT SUPPLIED EXPLICITLY
  
;;;; Make a 365 day time series
  time = FINDGEN(365)
  
  yearts = REBIN(yearts,365)
  dt = 1
  
;;; This was added to process rainfall which is forever 0 at lat -21.25 lon 280
  
  IF ( STDEV(yearts) EQ 0) THEN BEGIN
     REALPEAKPERIODS = [0]
     REALPEAKDATES = [0]
     REALPEAKAMPS = [0]
     REALPEAKSIGS = [0]
     IMAGPEAKPERIODS = [0]
     IMAGPEAKDATES = [0]
     IMAGPEAKAMPS = [0]
     IMAGPEAKSIGS = [0]
     COEFFS = [0,0,0,0,0]
  ENDIF
  
;;;;;;;;;;;;;;;
;;; Remove but keep track of first 2 annual harmonics and mean
;;;;;;;;;;;;;;;;
  
  IF info.remove_semiannual EQ 1 THEN BEGIN
     nharm = 2
     coeffs = 1 ;;; Stores the mean and first two annual harmonics
     harmonics2 = harmfit2(yearts,nharm,coeffs)
     
     fast_ts = yearts - harmonics2
     fast_ts3 = [fast_ts,fast_ts,fast_ts]
     ann  = sqrt( coeffs(0)^2+coeffs(1)^2)
     annphase  = atan( coeffs(0),coeffs(1))
     semiann = sqrt( coeffs(2)^2+coeffs(3)^2)
     semiannphase  = atan( coeffs(2),coeffs(3))
     annmean = coeffs(4)
  ENDIF ELSE BEGIN
     
     nharm = 1
     coeffs = 1 ;;; Stores the mean and first two annual harmonics
     harmonics2 = harmfit2(yearts,nharm,coeffs)
     
     fast_ts = yearts - harmonics2
     fast_ts3 = [fast_ts,fast_ts,fast_ts]
     ann  = sqrt( coeffs(0)^2+coeffs(1)^2)
     annphase  = atan( coeffs(0),coeffs(1))
     annmean = coeffs(2)
  ENDELSE ;;;;;;removing only the annharm
  
;;;;;;;;;;;;;;;;
;;; Do the wavelet transform
;;; Define some things (psi0 and cdelta are copied from inside wavelet.pro  )
;;; Dimension of wave is wave(365,periods)
;;;;;;;;;;;;;;;
  dj =0.125
  mother = 'Paul'
  m = 4
  psi0 = 2^m*FACTORIAL(m)/sqrt(!pi*factorial(2*m))
  Cdelta = 1.132
  yearlag1 = correlate(fast_ts, SHIFT(fast_ts,1))
  yearlag1 = 0.5*( yearlag1 + sqrt(correlate(fast_ts, SHIFT(fast_ts,2))) )
  
  wave = wavelet(fast_ts, dt, DJ = dj, PERIOD = period,SCALE = scale, $
                 mother = mother, SIGLVL = 0.95, LAG1 = yearlag1, SIGNIF = sig)
  
  real_amp = FLOAT(wave)
  real_pow = real_amp^2
  imag_amp = IMAGINARY(wave)
  imag_pow = imag_amp^2
  rootpower = ABS(wave)
  power = rootpower^2
  
  powerts = TOTAL( power/((1+INTARR(365))#scale) ,2) *dj*dt/cdelta
  w2365 = WHERE(period GT 2 AND period LE 365)
  var2365 = TOTAL( power(*,w2365)/((1+INTARR(365))#scale(w2365)) ,2) *dj*dt/cdelta
  recon2365 = TOTAL( real_amp(*,w2365)/((1+INTARR(365))#SQRT(scale(w2365))) ,2) $
              *dj*SQRT(dt)/cdelta/psi0
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; FIND WAVELET POWER PEAKS
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
  realpeaks = WHERE ( $
              real_pow GE SHIFT(real_pow,-1,-1) AND $
              real_pow GE SHIFT(real_pow,-1,0) AND $
              real_pow GE SHIFT(real_pow,-1,1) AND $
              
              real_pow GE SHIFT(real_pow,0,-1) AND $
              real_pow GE SHIFT(real_pow,0,1) AND $
              
              real_pow GE SHIFT(real_pow,1,-1) AND $
              real_pow GE SHIFT(real_pow,1,0) AND $
              real_pow GE SHIFT(real_pow,1,1) )
  
  imagpeaks = WHERE ( $
              imag_pow GE SHIFT(imag_pow,-1,-1) AND $
              imag_pow GE SHIFT(imag_pow,-1,0) AND $
              imag_pow GE SHIFT(imag_pow,-1,1) AND $
              
              imag_pow GE SHIFT(imag_pow,0,-1) AND $
              imag_pow GE SHIFT(imag_pow,0,1) AND $
              
              imag_pow GE SHIFT(imag_pow,1,-1) AND $
              imag_pow GE SHIFT(imag_pow,1,0) AND $
              imag_pow GE SHIFT(imag_pow,1,1) )
  
;;;;;;;;;;;;;;
;; Peaks' locations in period AND time arrays:
;;; Only keep peaks with periods > MINPERIOD
;;;;;;;;;;;;;;
  MINPERIOD = 10 ;; days
  MAXPERIOD = 180 ;; days
  
;;; Real
  ipdates = realpeaks MOD (365/dt)
  ip_pers_real = realpeaks /   (365/dt)
  inrange = WHERE( (period(ip_pers_real) GE MINPERIOD) AND $
                   (period(ip_pers_real) LE MAXPERIOD) )
  ip_pers_real = ip_pers_real(inrange)
  ipdates = ipdates(inrange)
  
  realpeakperiods = period( ip_pers_real  )
  realpeakdates   = time(   ipdates  )
  realpeakamps    = real_amp(ipdates,ip_pers_real)
  
;;; Imaginary
  ipdates = imagpeaks MOD (365/dt)
  ip_pers_imag = imagpeaks /   (365/dt)
  inrange = WHERE( (period(ip_pers_imag) GE MINPERIOD) AND $
                   (period(ip_pers_imag) LE MAXPERIOD) )
  ip_pers_imag = ip_pers_imag(inrange)
  ipdates = ipdates(inrange)
  
  imagpeakperiods = period( ip_pers_imag  )
  imagpeakdates   = time(   ipdates  )
  imagpeakamps    = imag_amp(ipdates,ip_pers_imag)
  
;;;;;;;;;;;;;
;;; Local (90d window) lag-1 autocorrelation around the peaks FOR significance
;;; Following Compo AND Torrence, lag1 = 0.5* (lag-1 + sqrt(lag-2))
;;;;;;;;;;;;;
  LAGWIN = 90 ;;; A 90-day window
  fast_ts3_1 = SHIFT(fast_ts3, 1)
  fast_ts3_2 = SHIFT(fast_ts3, 2)
  
;;;;;;;;;;;;;;;;;
;;; significance OF peaks: cutting AND pasting from wavelet.PRO
;;;;;;;;;;;;;;;;
;....construct wavenumber array used in transform [Eqn(5)]
  n = N_ELEMENTS(time)
  k = (DINDGEN(n/2) + 1)*(2*!PI)/(n*dt)
  k = [0d,k,-REVERSE(k(0:(n-1)/2 - 1))]
  realpeaksigs = realpeakdates*0.0 ;; dummy array
  imagpeaksigs = imagpeakdates*0.0 ;; dummy array
  
;;;;;;;;;;;;;;;;;;;;
;;;;; Loop over peaks, finding local significance: REAL
;;;;;;;;;;;;;;;;;;;;
  
  FOR i = 0,N_ELEMENTS(realpeakdates)-1 DO BEGIN
   ;;; lag-1 autocorrelation
     lag1 = 0.5*(correlate( $
            fast_ts3  ((365+realpeakdates(i)-LAGWIN/2)/dt:(365+realpeakdates(i)+LAGWIN/2)/dt), $
            fast_ts3_1((365+realpeakdates(i)-LAGWIN/2)/dt:(365+realpeakdates(i)+LAGWIN/2)/dt)) +$
                 sqrt( correlate( $
            fast_ts3  ((365+realpeakdates(i)-LAGWIN/2)/dt:(365+realpeakdates(i)+LAGWIN/2)/dt), $
            fast_ts3_2((365+realpeakdates(i)-LAGWIN/2)/dt:(365+realpeakdates(i)+LAGWIN/2)/dt))>0) $
                ) <0.995
   ;;; Red noise spectrum
     fft_theor_k = (1-lag1^2)/(1-2*lag1*COS(k*dt)+lag1^2) ; [Eqn(16)]
   ;;; Wavelet red noise spectrum
     peakscale = scale(ip_pers_real(i))
     
     psi_fft = CALL_FUNCTION(mother, $
                             m,peakscale,k,period1,coi,dofmin,Cdelta,psi0)
     fft_theor = TOTAL((ABS(psi_fft)^2)*fft_theor_k)/n
   ;;; OR just sample Fourier red noise spectrum at peak period
                                ;	wavenumber = 365. /period(ip_pers_real(i)) +1
                                ;	fft_theor = fft_theor_k(wavenumber)
   ;;; window stdev
     sdv = stdev(fast_ts3((365+realpeakdates(i)-LAGWIN/2)/dt: $
                          (365+realpeakdates(i)+LAGWIN/2)/dt))
     fft_theor = sdv*sdv*fft_theor ; include time-series variance
     
   ;;; Finally significance
     dof = 1 ;;; Only one because it's FOR real OR imaginary, not complex
     realpeaksigs(i) = CHISQR_PDF(realpeakamps(i)^2/fft_theor, dof)
  ENDFOR ;; realpeak loop FOR significance test
  
;;;;;;;;;;;;;;;;;;;;
;;;;; Loop over peaks, finding local significance: IMAG
;;;;;;;;;;;;;;;;;;;;
  
  FOR i = 0,N_ELEMENTS(imagpeakdates)-1 DO BEGIN
   ;;; lag-1 autocorrelation
     lag1 = 0.5*(CORRELATE( $
            fast_ts3  ((365+imagpeakdates(i)-LAGWIN/2)/dt:(365+imagpeakdates(i)+LAGWIN/2)/dt), $
            fast_ts3_1((365+imagpeakdates(i)-LAGWIN/2)/dt:(365+imagpeakdates(i)+LAGWIN/2)/dt)) +$
                 SQRT( CORRELATE( $
            fast_ts3  ((365+imagpeakdates(i)-LAGWIN/2)/dt:(365+imagpeakdates(i)+LAGWIN/2)/dt), $
            fast_ts3_2((365+imagpeakdates(i)-LAGWIN/2)/dt:(365+imagpeakdates(i)+LAGWIN/2)/dt))>0) $
                ) <0.995
   ;;; Red noise spectrum
     fft_theor_k = (1-lag1^2)/(1-2*lag1*COS(k*dt)+lag1^2) ; [Eqn(16)]
   ;;; Wavelet red noise spectrum
     peakscale = scale(ip_pers_imag(i))
     psi_fft = CALL_FUNCTION(mother, $
                             m,peakscale,k,period1,coi,dofmin,Cdelta,psi0)
     fft_theor = TOTAL((ABS(psi_fft)^2)*fft_theor_k)/n
   ;;; OR just sample Fourier red noise spectrum at peak period
                                ;	wavenumber = 365. /period(ip_pers_imag(i)) +1
                                ;	fft_theor = fft_theor_k(wavenumber)
   ;;; window stdev
     sdv = stdev(fast_ts3((365+imagpeakdates(i)-LAGWIN/2)/dt: $
                          (365+imagpeakdates(i)+LAGWIN/2)/dt))
     fft_theor = sdv*sdv*fft_theor ; include time-series variance
     
   ;;; Finally significance
     dof = 1 ;;; Only one because it's FOR real OR imaginary, not complex
     imagpeaksigs(i) = CHISQR_PDF(imagpeakamps(i)^2/fft_theor, dof)
  ENDFOR ;; imagpeak loop for significance test
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; PLOTS: 2 panels. Time series on top, wavelet on 2nd panel
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
  IF (info.psflag EQ 0) THEN BEGIN
     !P.MULTI = [0,1,2]
  ENDIF ELSE BEGIN
     !P.MULTI = [1,1,3]
  ENDELSE
  
; If we're not making PostScript, we need a window
  IF (info.psflag EQ 0) THEN BEGIN
     win = get_drawable_idx(info.widgets.tstlb)
     IF (win GT 0) THEN BEGIN
        WSET, win
     ENDIF ELSE BEGIN
        base = create_window(info.widgets.tlb, /TSWIN)
        info.widgets.tstlb = base
        WIDGET_CONTROL, base, /REALIZE
        win = get_drawable_idx(base)
        IF (win GT 0) THEN BEGIN
           WSET, win
        ENDIF ELSE BEGIN
           ace_log, pInfo, 'Failed to get drawable. Error code: ', win
        ENDELSE
     ENDELSE
                                ; If we're exporting an image file, use Z buffer.
     IF (info.image_ts EQ 1) THEN BEGIN
        xSize = !D.x_size
        ySize = !D.y_size
        SET_PLOT, 'Z', /COPY
        DEVICE, SET_RESOLUTION=[xsize, ysize]
     ENDIF
  ENDIF ELSE BEGIN
                                ; We're already in the PS workflow here, thanks to
                                ; call to set_up_postscript in ace_draw.
  ENDELSE
  
; Erase the Time Series window
  IF (info.psflag NE 1) THEN ERASE
  
  IF KEYWORD_SET(plotflag) THEN BEGIN
     
     IF ~KEYWORD_SET(wavelet_only) THEN BEGIN
        
      ;;; Fix units to common standard (C, mb, cm/d) - at display time only
        IF ( info.var EQ 'air' AND MIN(yearts) GT 150) THEN BEGIN
           yearts = yearts-273.2
           ANNMEAN = ANNMEAN-273.2
        ENDIF
        IF ( info.var EQ 'slp' AND (MIN(yearts) GT 1e4 OR $
                                    STRMID(info.dataset,0,1) EQ 'C')) THEN BEGIN
           yearts = yearts/100.
           fast_ts = fast_ts/100.
           annmean = annmean/100.
        ENDIF
        IF ( info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN BEGIN
           yearts = yearts*86400. ;; mm/s -> mm/d
           fast_ts = fast_ts*86400.
           annmean = annmean*86400.
        ENDIF
        IF ( info.var EQ 'prate' AND STRMID(info.dataset,0,1) EQ 'C') THEN BEGIN
           yearts = yearts*86400000. ;; m/s -> mm/d
           fast_ts = fast_ts*86400000. ;; m/s -> mm/d
           annmean = annmean*86400000. ;; m/s -> mm/d
        ENDIF
        
        IF ( info.var EQ 'prate' AND STRMID(info.dataset,0,1) EQ 'G') THEN BEGIN
           yearts = yearts*10. ;; cm/d -> mm/d
           fast_ts = fast_ts*10. ;; cm/d -> mm/d
           annmean = annmean*10. ;; cm/d -> mm/d
        ENDIF
        
        IF ( info.var EQ 'precip') AND info.dataset EQ 'cpc' THEN BEGIN
           yearts = yearts*25.4 ;; inches/d (cpc) --> mm/d
           fast_ts = fast_ts*25.4 ;; inches/d (cpc) --> mm/d
           annmean = annmean*25.4 ;; inches/d (cpc) --> mm/d
        ENDIF
        
                                ;IF ( info.var EQ 'precip') THEN BEGIN
                                ;	yearts = yearts/10. ;; mm/d (CMAP) --> cm/d
                                ;	fast_ts = fast_ts/10. ;; mm/d (CMAP) --> cm/d
                                ;	annmean = annmean/10. ;; mm/d (CMAP) --> cm/d
                                ;ENDIF
        
      ;;;;;;;different thickness FOR b/w ps plots
                                ;IF info.psflag NE  2 THEN BEGIN
        IF (info.prefs.pscolor NE 0) THEN BEGIN
           thick = 2 ;; for total time series
           thick2 = 1 ;; for HF residual
        ENDIF ELSE BEGIN
           thick = 3
           thick2 = 1
        ENDELSE
        
      ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;SMOOTH THE TS
        IF info.smoothts NE 0 THEN BEGIN
           yearts = SMOOTH(yearts, info.smoothts)
           highfreq_ts = SMOOTH((fast_ts + annmean),info.smoothts)
        ENDIF ELSE highfreq_ts = fast_ts + annmean
        
        IF info.timeshift EQ 182 THEN BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['%D%M'], OFFSET=FIX(365/2))
           xtn = ['1Jul', '1Aug', '1Sep', '1Oct', '1Nov', '1Dec', $
                  '1Jan', '1Feb', '1Mar', '1Apr', '1May', '1Jun', ' ']
        ENDIF ELSE BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['%D%M'], OFFSET=0)
           xtn = ['1Jan', '1Feb', '1Mar', '1Apr', '1May', '1Jun', $
                  '1Jul', '1Aug', '1Sep', '1Oct', '1Nov', '1Dec', ' ']
        ENDELSE
        
        IF (info.psflag EQ 1) THEN !P.MULTI=[1,1,3]
        
        PLOT, time, yearts, $
              THICK = thick, $
                                ;XTICKUNITS = ['Time'], $
                                ;XTICKFORMAT = 'LABEL_DATE', $
              XTICKS = 12, $
              XTICKNAME=xtn, $
              TITLE = varstr+' lat ' + str(FIX(minlat))+'-'+str(FIX(maxlat)) +$
              '; lon '+str(FIX(minlon))+'-'+str(FIX(maxlon))+' '+label, $
                                ;TITLE = varstr+' lat ' +str(FIX(minlat))+'-'+str(FIX(maxlat)) +$
                                ;   '; lon '+str(FIX(minlon-360*(minlon GT 180)))+'-'+ $
                                ;   str(FIX(maxlon-360*(maxlon GT 180)))+' '+label, $
              YTITLE = (*(info.pData_wf)).units, $
              CHARSIZE = csize*(1+info.psflag), $
              POSITION = tsposit
        
;;; BEM 2009: Toggle HF time series plot         
        IF info.show_HF_line_on_timeseries NE 0 THEN $
           OPLOT, time, highfreq_ts, COLOR = 100, THICK = thick2
        OPLOT, time, yearts, COLOR = 250, THICK = thick

;;; abandoned overplots on time series
                                ;oplot, REBIN(time,73), rebin(fast_ts + annmean, 73), thick = 3
                                ;oplot, recon2365+annmean, lines = 1, color = 55

      ;  hor, annmean
        ver, specialday[0]-specialday[1]/2
        ver, specialday[0]+specialday[1]/2
        ver, specialday[0]-3*specialday[1]/2, linestyle = 1
        ver, specialday[0]+3*specialday[1]/2, linestyle = 1
        
     ENDIF ;; if not wavelet_only
     
     SIGLEVEL = STRMID(str(SIGPLOT),0,4)
     
     IF (info.timeshift EQ 182) THEN BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['01%M'], OFFSET=365/2)
        xtn = ['182', '282', '17', '117']
     ENDIF ELSE BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['01%M'], OFFSET=0)
        xtn = ['0', '100', '200', '300']
     ENDELSE
     
     IF (info.psflag EQ 1) THEN !P.MULTI=[2,1,3]
     
     CONTOUR, rootpower, time, period, $
                                ;XTICKS = 12, $
                                ;XTICKUNITS = ['Time'], $
                                ;XTICKFORMAT = 'LABEL_DATE', $
              XTICKINTERVAL=100, $
              XTICKNAME=xtn, $
              XSTYLE = 1, $
              XTITLE = 'day of year', $
              YTITLE = 'Period', $
              TITLE = 'HF wavelet analysis: complex amp., real/imag peaks w/SIG >'+SIGLEVEL, $
              YRANGE = [MAX(period),MIN(period)], $ ;*** Large- -> Small period
              /YTYPE, $                             ;*** make y-axis logarithmic
              NLEVELS = 25, $
              /FILL,  $
              CHARSIZE = csize*(1+info.psflag), $
              POSITION = waveposit
     
     
     ver, specialday[0]-specialday[1]/2
     ver, specialday[0]+specialday[1]/2
     ver, specialday[0]-3*specialday[1]/2, LINESTYLE = 1
     ver, specialday[0]+3*specialday[1]/2, LINESTYLE = 1
     
                                ;signif = REBIN(TRANSPOSE(sig),N_ELEMENTS(time),N_ELEMENTS(scale))
                                ;CONTOUR,ABS(wave)^2/signif,time,period, /OVERPLOT,LEVEL = 1.0,C_ANNOT = '95%'
     
     sigpeak = WHERE(realpeaksigs GT SIGPLOT)
     
     IF ( MAX(sigpeak) GE 0 ) THEN BEGIN
        OPLOT, [realpeakdates(sigpeak)], [realpeakperiods(sigpeak)], $
               PSYM = 4         ; diamond
        FOR i = 0, N_ELEMENTS(sigpeak)-1 DO BEGIN
           XYOUTS, realpeakdates(sigpeak(i)), realpeakperiods(sigpeak(i)), $
                   STRMID(str(realpeaksigs(sigpeak(i))),1,3)
        ENDFOR
     ENDIF
     
     sigpeak = WHERE(imagpeaksigs GT SIGPLOT)
     
     IF ( MAX(sigpeak) GE 0 ) THEN BEGIN $
        OPLOT, [imagpeakdates(sigpeak)], [imagpeakperiods(sigpeak)], $
        PSYM = 6                ; square
        FOR i = 0,N_ELEMENTS(sigpeak)-1 DO BEGIN
           XYOUTS, imagpeakdates(sigpeak(i)), imagpeakperiods(sigpeak(i)), $
                   STRMID(str(imagpeaksigs(sigpeak(i))),1,3)
        ENDFOR
     ENDIF
     
     IF (info.image_ts EQ 1) THEN BEGIN
                                ; We were writing to an image file. Save the file
                                ; and restore defaults.
        image = TVRD()
        ofilename = outfilename+'_ts.'+STRLOWCASE(info.prefs.imageformat)
        filter = '*.'+STRLOWCASE(info.prefs.imageformat)
        IF (info.interactive EQ 1) THEN $
           ofilename = DIALOG_PICKFILE(/WRITE, PATH=info.prefs.outputdir, $
                                       FILE=FILE_BASENAME(ofilename), FILTER=filter, /FIX_FILTER, $
                                       DIALOG_PARENT=info.widgets.tlb)
        
        IF (ofilename NE '') THEN BEGIN
           dirinfo = FILE_INFO(FILE_DIRNAME(ofilename))
           IF dirInfo.directory && dirInfo.write THEN BEGIN
              WRITE_IMAGE, ofilename, info.prefs.imageformat, image, $
                           r_curr, g_curr, b_curr
           ENDIF ELSE BEGIN
              IF (info.interactive EQ 1) THEN BEGIN
                 void = DIALOG_MESSAGE(['The file cannot be written to', $
                                        'the specified directory. Image not saved.'])
              ENDIF
           ENDELSE
        ENDIF
        
        SET_PLOT, (*pInfo).device
        
     ENDIF
     
   ;;;;;;;;;;;;;;;;;;;;;;;;LON/LAT-TIME Plots timelat timelon
     
     sz = SIZE(data)
     IF sz(1) GT 1 OR sz(2) GT 1 THEN BEGIN
        
                                ; Don't draw LLTIME win unless we get a good window.
        drawLLTIME = 0
        
                                ; If we're not making PostScript, we need a window or buffer.
        IF (info.psflag EQ 0) THEN BEGIN
                                ; Not PostScript. Get drawable window index
           win = get_drawable_idx(info.widgets.lltimetlb)
           IF (win GT 0) THEN BEGIN
              WSET, win
              drawLLTIME = 1
           ENDIF ELSE BEGIN
              base = create_window(info.widgets.tlb, /LLTWIN)
              WIDGET_CONTROL, base, /REALIZE, ICONIFY=1
              WIDGET_CONTROL, base, /MAP
              win = get_drawable_idx(base)
              IF (win GT 0) THEN BEGIN
                 WSET, win
                 drawLLTIME = 1
              ENDIF ELSE BEGIN
                 ace_log, pInfo, 'Failed to get drawable. Error code: ', win
              ENDELSE
           ENDELSE
                                ; If we're exporting an image file, use Z buffer.
           IF ((drawLLTIME EQ 1) && (info.image_llt EQ 1)) THEN BEGIN
              xSize = !D.x_size
              ySize = !D.y_size
              SET_PLOT, 'Z', /COPY
              DEVICE, SET_RESOLUTION=[xsize, ysize]
           ENDIF
        ENDIF ELSE BEGIN
                                ; PostScript output is set up at the top of ace_draw.pro.
           drawLLTIME = 1
           ERASE
        ENDELSE
        
        IF (drawLLTIME EQ 1) THEN BEGIN
           
;;; If plot is HF anomaly, then remove harmonics
           harmonics3 = data*0.
           anom_string = ''
           IF info.plot_type EQ 7 THEN BEGIN
              FOR ilon = 0, sz(1)-1 DO BEGIN
                 FOR ilat = 0,sz(2)-1 DO BEGIN
                    harmonics3[ilon,ilat,*] = $
                       harmfit2(data[ilon,ilat,*],nharm,coeffs)
                 ENDFOR
              ENDFOR
              data = data-harmonics3
              anom_string = 'HF '
           ENDIF
           
           timelat = TOTAL( data, 1)/N_ELEMENTS(lonbox)
           timelon = TOTAL( data, 2)/N_ELEMENTS(latbox)
           
           timelat = REBIN(timelat, N_ELEMENTS(latbox), 365)
           timelon = REBIN(timelon, N_ELEMENTS(lonbox), 365)
           timelat = TRANSPOSE(timelat)
           
           FOR i = 0,N_ELEMENTS(latbox)-1 DO $
              timelat[*,i] = SMOOTH(timelat[*,i],info.smoothts)
           FOR i = 0,N_ELEMENTS(lonbox)-1 DO $
              timelon[i,*] = SMOOTH(timelon[i,*], info.smoothts)
           
           range = MAX([MAX(timelat),MAX(timelon)])- $
                   MIN([MIN(timelon),MIN(timelat)])
           
;;; Experimenting with freezing timelon/ timelat levels. 
;;; Let's use the same frozen levels used for the xy plot.
           LEVELS = info.levels
;;; If we are not freezing (using old levels), set fresh new ones: 
           IF (info.freeze_clevels NE 1) THEN $
              levels= MIN([MIN(timelon),MIN(timelat)]) + FINDGEN(21)/20*(range)
           IF (range eq 0) then levels= MIN([MIN(timelon),MIN(timelat)]) + FINDGEN(21)/20*1.  ;; SIWON
;;; Brian and Siwon Oct 2009
           
           IF (info.timeshift EQ 182) THEN BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['01%M'], OFFSET=365/2)
              xtn = ['1Jul', '1Aug', '1Sep', '1Oct', '1Nov', '1Dec', $
                     '1Jan', '1Feb', '1Mar', '1Apr', '1May', '1Jun', ' ']
           ENDIF ELSE BEGIN
                                ;dumdum = LABEL_DATE(DATE_FORMAT = ['1%M'], OFFSET=0)
              xtn = ['1Jan', '1Feb', '1Mar', '1Apr', '1May', '1Jun', $
                     '1Jul', '1Aug', '1Sep', '1Oct', '1Nov', '1Dec', ' ']
           ENDELSE
           
           IF N_ELEMENTS(timelat[0,*]) GT 1 THEN BEGIN
              
              CONTOUR, timelat, time, lats(latbox), $
                       TITLE = anom_string + varstr+' lat ' + $
                       str(FIX(minlat))+'-'+str(FIX(maxlat)) + $
                       '; lon '+str(FIX(minlon-360*(minlon GT 180)))+'-'+ $
                       str(FIX(maxlon-360*(maxlon GT 180)))+' Units= '+ $
                       (*(info.pData_wf)).units, $
                       YTITLE = 'latitude', $
                       XTITLE = 'days', $
                                ;XTICKINTERVAL=100, $
                       XTICKS=12, $
                       XTICKNAME=xtn, $
                       LEVELS = levels, $
                       CHARSIZE = csize*(1+info.psflag), $
                       /FILL, $
                       POSITION = [.1,.55,.9,.95]
              ver, specialday[0]-specialday[1]/2
              ver, specialday[0]+specialday[1]/2
              ver, specialday[0]-3*specialday[1]/2, linestyle = 1
              ver, specialday[0]+3*specialday[1]/2, linestyle = 1
              
           ENDIF
           
           IF N_ELEMENTS(timelon[*,0]) GT 1 THEN BEGIN
              CONTOUR, timelon, dumlon(lonbox), time, $
                       TITLE = '', $
                       YTITLE = 'days', $
                       XTITLE = 'longitude', $
                       YTICKS=12, $
                       YTICKNAME=xtn, $
                       LEVELS = levels, $
                       CHARSIZE = csize*(1+info.psflag), $ 
                       /FILL, $
                       POSITION = [0.1,.05,.8,.48], /noerase
              hor, specialday[0]-specialday[1]/2
              hor, specialday[0]+specialday[1]/2
              hor, specialday[0]-3*specialday[1]/2, linestyle = 1
              hor, specialday[0]+3*specialday[1]/2, linestyle = 1
              
           ENDIF
           
         ;;;; COLOR BAR
           IF (info.prefs.pscolor NE 0) THEN BEGIN
              collevels = TRANSPOSE(levels#(1+FLTARR(2)))
              
              CONTOUR, collevels, [0,1], levels, $
                       /FILL, $
                       LEVELS = levels, $
                       XSTYLE = 4, $
                       POSITION = cbpos, $
                       /NORM, $
                       YMARGIN = [0,0], $
                       XMARGIN = [0,0], $
                       CHARSIZE = csize*(1+info.psflag), $ 
                       /NOERASE
              CONTOUR, collevels, [0,1], levels, $
                       /OVER, $
                       LEVELS = levels, $
                       XSTYLE = 4, $
                       POSITION = cbpos, $
                       /NORM, $
                       YMARGIN = [0,0], $
                       XMARGIN = [0,0], $
                       CHARSIZE = csize*(1+info.psflag), $ 
                       XTITLE = (*(info.pData_wf)).units
           ENDIF
           
        ENDIF                   ; Drawing LLTIME window
        
        IF (info.image_llt EQ 1) THEN BEGIN
                                ; We were writing to an image file. Save the file
                                ; and restore defaults.
           image = TVRD()
           ofilename = outfilename+'_llt.'+STRLOWCASE(info.prefs.imageformat)
           filter = '*.'+STRLOWCASE(info.prefs.imageformat)
           IF (info.interactive EQ 1) THEN $
              ofilename = DIALOG_PICKFILE(/WRITE, PATH=info.prefs.outputdir, $
                                          FILE=FILE_BASENAME(ofilename), FILTER=filter, /FIX_FILTER, $
                                          DIALOG_PARENT=info.widgets.tlb)
           
           IF (ofilename NE '') THEN BEGIN
              dirinfo = FILE_INFO(FILE_DIRNAME(ofilename))
              IF dirInfo.directory && dirInfo.write THEN BEGIN
                 WRITE_IMAGE, ofilename, info.prefs.imageformat, image, $
                              r_curr, g_curr, b_curr
              ENDIF ELSE BEGIN
                 IF (info.interactive EQ 1) THEN BEGIN
                    void = DIALOG_MESSAGE(['The file cannot be written to', $
                                           'the specified directory. Image not saved.'])
                 ENDIF
              ENDELSE
           ENDIF
           
           SET_PLOT, info.device
        ENDIF
        
     ENDIF ;; time section plots
     
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
   ;;;;; Try principal component analysis
   ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
     IF baddata EQ 1 THEN $
        ace_log, pInfo, 'EOFs not done: TS box has missing data'
     
     IF specialday[1] EQ 0 THEN $
        ace_log, pInfo, 'EOFs not done: Must be more than 1 day'
     
     coefficients = 1 & variances = 1
     sz = SIZE(data)
     
     IF ( sz(1) GT 1 AND sz(2) GT 1) AND (baddata EQ 0) AND $
        (specialday[1] NE 0) THEN BEGIN
        ace_log, pInfo, 'PRINCIPAL COMPONENTS ANALYSIS'
        
;;; regrid so there are about 250 points in space
        dummy = REBIN(data,sz(1),sz(2),365/dt)
        plotlon = dumlon(lonbox)
        plotlat = lats(latbox)
        sfactor = sqrt(sz(1)*sz(2)/250.)
        
        IF (sfactor GT 1) THEN BEGIN
           dummy = CONGRID(data, FIX(sz(1)/sfactor),FIX(sz(2)/sfactor),365/dt )
           plotlon = CONGRID(dumlon(lonbox), FIX(sz(1)/sfactor) )
           plotlat = CONGRID(lats(latbox), FIX(sz(2)/sfactor) )
        ENDIF
        sz = SIZE(dummy)
        
        data2 = REFORM(dummy, sz(1)*sz(2), 365/dt)
        
                                ; Remove harmonics and smooth a bit
        FOR i = 0,sz(1)*sz(2)-1 DO $
           data2(i,*) = SMOOTH(data2(i,*) - $
                               harmfit2(data2(i,*),nharm, dumcoeffs), $
                               info.smoothts)
        
      ;;; Window in time: center on specialday[0], width 3*specialday[1]
        data2 = SHIFT(data2,0,-(specialday[0] -3./2.*specialday[1]) )
        data2 = data2(*,0:( 3.*specialday[1]/dt <(365/dt -1)) )
        
                                ; DD: We have intermittent errors in the PCOMP call below; it
                                ;     complains with:
                                ;EIGENQL: Input array must be symmetric.
                                ;Error occurred at: EIGENQL           109 C:\RSI\IDL63\lib\eigenql.pro
                                ;   PCOMP             119 C:\RSI\IDL63\lib\pcomp.pro
                                ;   ACE_WAVELET_CALC  870 C:\Test\ACE\code\ace_wavelet_calc.pro
                                ;   ACE_DRAW          260 C:\Test\ACE\code\ace_draw.pro
                                ;   RUBBER            229 C:\Test\ACE\code\resize_and_rubberband.pro
                                ;   WIDGET_PROCESS_EVENTS
                                ;   $MAIN$          
                                ;     
                                ; So, let's try a catch block:
        
        CATCH, Error_status
        
        IF Error_status NE 0 THEN BEGIN  
           ace_log, pInfo, 'Error index: ', Error_status  
           ace_log, pInfo, 'Error message: ', !ERROR_STATE.MSG  
           ace_log, pInfo, 'Skipping principal components'
           CATCH, /CANCEL  
           IF (info.psflag NE 1) THEN BEGIN
              win = get_drawable_idx(info.widgets.eoftlb)
              IF (win GT 0) THEN BEGIN
                 WSET, win
                 ERASE
              ENDIF
              win = get_drawable_idx(info.widgets.lltimetlb)
              IF (win GT 0) THEN BEGIN
                 WSET, win
;               ERASE   ;;; no erase timelons just because PComp fails BEM2009
              ENDIF
              win = get_drawable_idx(info.widgets.tstlb)
              IF (win GT 0) THEN WSET, win
           ENDIF
           RETURN
        ENDIF  
        
                                ; DD: This keeps us from crashing, but leaves us with
                                ;     empty windows for HF EOFs and lat/lon time.
                                ;     A better solution would be to validate the inputs
                                ;     to the PCOMP call somehow to avoid the error,
                                ;     but I'm not sure off the top of my head how to
                                ;     do this.
        
        pcs = PCOMP(data2, /DOUBLE, $ ; /covariance, $
                    COEFFICIENTS = coefficients, VARIANCES = variances, $
                    NVARIABLES = 4)
        
                                ; Don't draw EOF win unless we get a good window.
        drawEOF = 0
        
                                ; If we're not making PostScript, we need a window or buffer.
        IF (info.psflag EQ 0) THEN BEGIN
                                ; Not PostScript. Get drawable window index
           win = get_drawable_idx(info.widgets.eoftlb)
           IF (win GT 0) THEN BEGIN
              WSET, win
              drawEOF = 1
           ENDIF ELSE BEGIN
              base = create_window(info.widgets.tlb, /EOFWIN)
              WIDGET_CONTROL, base, /REALIZE, ICONIFY=1
              WIDGET_CONTROL, base, /MAP
              win = get_drawable_idx(base)
              IF (win GT 0) THEN BEGIN
                 WSET, win
                 drawEOF = 1
              ENDIF ELSE BEGIN
                 ace_log, pInfo, 'Failed to get drawable. Error code: ', win
              ENDELSE
           ENDELSE
                                ; If we're exporting an image file, use Z buffer.
           IF ((drawEOF EQ 1) && (info.image_eof EQ 1)) THEN BEGIN
              xSize = !D.x_size
              ySize = !D.y_size
              SET_PLOT, 'Z', /COPY
              DEVICE, SET_RESOLUTION=[xsize, ysize]
           ENDIF
        ENDIF ELSE BEGIN
                                ; PostScript output is set up at the top of ace_draw.pro.
           drawEOF=1
           !P.MULTI=0
           ERASE
        ENDELSE
        
        IF (drawEOF EQ 1) THEN BEGIN
           
           !P.MULTI = [0,2,3]
           
           IF (info.psflag NE 1) THEN BEGIN
              positions = [[0.05, 0.70, 0.47, 0.95], $
                           [0.55, 0.70, 0.95, 0.95], $
                           [0.05, 0.40, 0.47, 0.65], $
                           [0.55, 0.40, 0.95, 0.65], $
                           [0.05, 0.10, 0.47, 0.35], $
                           [0.55, 0.10, 0.95, 0.35]]
           ENDIF ELSE BEGIN
              positions = [[0.05, 0.70, 0.49, 0.97], $
                           [0.56, 0.70, 1.00, 0.97], $
                           [0.05, 0.35, 0.49, 0.64], $
                           [0.56, 0.35, 1.00, 0.64], $
                           [0.05, 0.00, 0.49, 0.29], $
                           [0.56, 0.00, 1.00, 0.29]]
           ENDELSE
           
           index = 0
           
           FOR eof = 0,2 DO BEGIN
              struct = REFORM( coefficients(*,eof), sz(1), sz(2))
              ts = pcs(eof,*)
              CASE eof OF
                 0:index=0
                 1:index=2
                 2:index=4
              ENDCASE
              
              !P.MULTI = [index, 2, 3]
              range = MAX(ABS(struct))
              IF (range eq 0) then range = 1.  ;; SIWON
              levels = -range + 2*range*FINDGEN(16)/15.
              CONTOUR, struct, plotlon, plotlat,$
                       /FILL, $
                       LEVELS=levels,$ ;, c_lines = 0, /noerase,$
                       TITLE=info.dataset+' '+info.var +'_'+info.level+ $
                       ' EOF '+str(eof+1), $
                       POSITION = positions[*,index], $
                       CHARSIZE = csize*2
                                ;CHARSIZE = 1.4
              
              !P.MULTI = [index, 2, 3]
              
;;;;;; Call a map background --- 
;;;;;; PCOMPS (EOFs) defined only over the selected box
              
              center = map_midpoint(minlat, minlon, maxlat, maxlon)
              
              MAP_SET, 0, center[1], /NOERASE, $
                       POSITION = positions[*,index], $
                       LIMIT=[minlat,minlon,maxlat,maxlon]
              MAP_CONTINENTS, /OVER, $
                              MLINETHICK = 0.5, /COASTS, /CONTINENTS, $
                              USA=info.stateflag, $
                              COUNTRIES=info.countryflag, $
                              RIVERS=info.riverflag, $
                              LIMIT=[minlat,minlon,maxlat,maxlon]
              
              !P.MULTI = [index+1, 2, 3]
              time2 = SHIFT(time,-(specialday[0] -3./2.*specialday[1]) )
              PLOT, time2(0:N_ELEMENTS(ts)-1), XRANGE = [0,365], $
                    range*(ts-MEAN(ts))/sz(2)/sz(1), $
                    TITLE = 'variance = '+str(FIX(100*variances(eof)))+'%', $
                    XTICKS=12, $
                    XTICKNAME=xtn, $
                    YTITLE = (*(info.pData_wf)).units, $
                    POSITION = positions[*,index+1], $
                    CHARSIZE = csize*2
                                ;CHARSIZE = 1.4
              
              ver, specialday[0]-specialday[1]/2
              ver, specialday[0]+specialday[1]/2
              ver, specialday[0]-3*specialday[1]/2, linestyle = 1
              ver, specialday[0]+3*specialday[1]/2, linestyle = 1
              
           ENDFOR ;; eof loop
           !P.MULTI = [0,1,2]
        ENDIF ;; Drawing EOF window
        
        IF (info.image_eof EQ 1) THEN BEGIN
                                ; We were writing to an image file. Save the file
                                ; and restore defaults.
           image = TVRD()
           ofilename = outfilename+'_eof.'+STRLOWCASE(info.prefs.imageformat)
           filter = '*.'+STRLOWCASE(info.prefs.imageformat)
           IF (info.interactive EQ 1) THEN $
              ofilename = DIALOG_PICKFILE(/WRITE, PATH=info.prefs.outputdir, $
                                          FILE=FILE_BASENAME(ofilename), FILTER=filter, /FIX_FILTER, $
                                          DIALOG_PARENT=info.widgets.tlb)
           
           IF (ofilename NE '') THEN BEGIN
              dirinfo = FILE_INFO(FILE_DIRNAME(ofilename))
              IF dirInfo.directory && dirInfo.write THEN BEGIN
                 WRITE_IMAGE, ofilename, info.prefs.imageformat, image, $
                              r_curr, g_curr, b_curr
              ENDIF ELSE BEGIN
                 IF (info.interactive EQ 1) THEN BEGIN
                    void = DIALOG_MESSAGE(['The file cannot be written to', $
                                           'the specified directory. Image not saved.'])
                 ENDIF
              ENDELSE
           ENDIF
           
           SET_PLOT, info.device
        ENDIF
        
     ENDIF ;; if PCOMP is to be done
     
  ENDIF ;; if plotflag set
  
  IF (info.psflag NE 0) THEN BEGIN
                                ; Close the PostScript file and reset the plot device.
     IF (!D.NAME EQ 'PS') THEN DEVICE, /CLOSE
     SET_PLOT, info.device
     !P.FONT = -1
  ENDIF
  
;;;Throw out ones with significance less than MINSIG
;
  wh_real = WHERE(realpeaksigs GE MINSIG) >0
  wh_imag = WHERE(imagpeaksigs GE MINSIG) >0
  
  IF ARG_PRESENT(survey_out) THEN BEGIN
     survey_out = { REALPEAKPERIODS:realpeakperiods(wh_real), $
                    REALPEAKDATES:realpeakdates(wh_real), $
                    REALPEAKAMPS:realpeakamps(wh_real), $
                    REALPEAKSIGS:realpeaksigs(wh_real), $ 
                    IMAGPEAKPERIODS:imagpeakperiods(wh_imag), $
                    IMAGPEAKDATES:imagpeakdates(wh_imag), $
                    IMAGPEAKAMPS:imagpeakamps(wh_imag), $
                    IMAGPEAKSIGS:imagpeaksigs(wh_imag), $
                    COEFFS:coeffs $
                  }
  ENDIF ELSE BEGIN
     (*info.pData_wf).REALPEAKPERIODS = realpeakperiods(wh_real)
     (*info.pData_wf).REALPEAKDATES = realpeakdates(wh_real)
     (*info.pData_wf).REALPEAKAMPS = realpeakamps(wh_real)
     (*info.pData_wf).REALPEAKSIGS = realpeaksigs(wh_real)
     (*info.pData_wf).IMAGPEAKPERIODS = imagpeakperiods(wh_imag)
     (*info.pData_wf).IMAGPEAKDATES = imagpeakdates(wh_imag)
     (*info.pData_wf).IMAGPEAKAMPS = imagpeakamps(wh_imag)
     (*info.pData_wf).IMAGPEAKSIGS = imagpeaksigs(wh_imag)
  ENDELSE
  
  IF (info.interactive EQ 1) THEN BEGIN
     win = get_drawable_idx(info.widgets.tstlb)
     IF (win GT 0) THEN WSET, win
  ENDIF
  
  IF ~ARG_PRESENT(survey_out) THEN $
     ace_log, pInfo, 'ACE_WAVELET_CALC took: ', SYSTIME(1) - t1
  
END
