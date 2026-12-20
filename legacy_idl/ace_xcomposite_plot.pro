;;; This makes the map plot (x = space is why it's named
;;; named xcomposite) BEM 2009

PRO ACE_XCOMPOSITE_PLOT, pInfo, OUT_LEVELS=contour_levels_to_reuse
  
  COMPILE_OPT hidden
  ON_ERROR, 2
  t1 = SYSTIME(1)
  ace_log, pInfo, 'Executing ACE_XCOMPOSITE_PLOT'
  info = (*pInfo)
  
;;;; Make local copies of some variables
  dt = (*info.pData_cf).dt
  LEVELS = info.levels
  LONSHIFT = info.lonshift
  TIMESHIFT = info.timeshift
  PLOTUNITS = (*(info.pData_wf)).units
  varstr = info.varstr   ;;; name of variable BEM 2009

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]
  
;;;; Plot positioning - set from info, reset for ps
  CBPOS = info.posit2
  POSIT = info.posit
;;; Position of plot on page for postscript plotting
  IF (info.psflag EQ 1) THEN BEGIN
     posit = [0.05, 0.60, 1.00, 0.93]
     cbpos = [0.10, 0.54, 0.90, 0.558]
  ENDIF
  
;;; Some color bar stuff
  COMMON COLORS, R_orig, G_orig, B_orig, R_curr, G_curr, B_curr
  
  
;;;;;;;;;; map_set only does lonshift=180 (?? "does" ??) BEM 2009
;IF info.stateflag EQ 1 OR $
;   info.riverflag EQ 1 OR $
;   info.countryflag EQ 1 AND lonshift EQ 0 AND $
;   info.dataset NE 'cpc' AND info.dataset NE 'sa15' THEN $
;lonshift=180
  
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; GRAB DATA: if netCDF file, it had lon, lat
  
  lat = (*(info.pData_cf)).lat
  lon = (*(info.pData_cf)).lon
  nlons = N_ELEMENTS(lon)
  nlats = N_ELEMENTS(lat)
  dx = MEAN(ABS(DERIV(lon)))
  dy = MEAN(ABS(DERIV(lat)))
  
;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;Define a hyperslab containing the indicated lat, lon, level
;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
;;; Shiftedlon may be offset by 180 degrees from the dataset's
;;; inherent structure (all longitudes are positive by default). 
  
  shiftedlon =lon-lonshift
  
;;; minlat[1] is about the zoom box min latitude so the latbox and
;;; lonbox being defined here are the display (zoom) box BEM 2009
  
  latbox = WHERE(lat GT info.minlat[zoombox] AND lat LT (info.maxlat[zoombox] ))
  lonbox = WHERE(shiftedlon GT info.minlon[zoombox] AND shiftedlon LT (info.maxlon[zoombox] ))
  minlon0=MIN(shiftedlon[lonbox])
  maxlon0=MAX(shiftedlon[lonbox])
  minlat0=MIN(lat[latbox])
  maxlat0=MAX(lat[latbox])
  center = map_midpoint(minlat0, minlon0, maxlat0, maxlon0) ;; for map
  
;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; Read the data
;;;;;;;;;;;;;;;;;;;;;;;;;;
  
  lonboxinit = lonbox
;;; Data  
  raw = (*(info.pData_cf)).data
  offset = (*(info.pData_cf)).offset
  scale = (*(info.pData_cf)).scale
  
  data= raw*scale + offset
  data = data[lonbox,latbox,*]
  
;;; time array for plotting
  time = FINDGEN(365/dt)*dt
  time = SHIFT(time, timeshift)
  dt=1
  
;;; make data array right size (365 DAYS IN CASE DT = 5 (PENTAD)
  data = REBIN(data, N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365 )
  data = SHIFT(data, 0, 0, timeshift)
  
  
;;;;;;;;;;;;;;; UNITS CONVERSIONS
  IF (info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN $
     data = data*86400.     ;; mm/s -> mm/d
  
  IF (info.var EQ 'prate' AND strmid(info.dataset,0,1) EQ 'C') THEN $
     data = data*86400000.  ;; m/s -> mm/d
  
  IF (info.var EQ 'precip' AND info.dataset EQ 'cpc') THEN $
     data= data*25.4        ;; inches/d (cpc) --> mm/d
  
  IF (info.var EQ 'prate' AND info.dataset EQ 'GFDL') THEN data = data*10.   ;; cm/d -> mm/d
  
;;;;;;;;;;;;;;;;;; MASK MISSING DATA
;;;;;;; lots of missing data for AMIP datasets (ens-suny)
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
  IF info.dataset EQ 'geos' OR info.dataset EQ 'ens' THEN $
     data=data*(data NE 1.e15)
  IF info.dataset EQ 'cola' AND info.var NE 'chi' AND info.var NE 'psi' THEN $
     data=data*(data NE -4095.)
  IF info.dataset EQ 'dnm' AND info.var NE 'chi' AND info.var NE 'psi' THEN $
     data=data*(data NE -999.)
  IF info.dataset EQ 'gfdl' AND info.var NE 'chi' AND info.var NE 'psi' THEN $
     data=data*(data NE -999.)
  IF info.dataset EQ 'iap' THEN $
     data=data*(data NE -9.99e33)
  IF info.dataset EQ 'iitm' THEN $
     data=data*(data NE -0.10737418240e10)
  IF info.dataset EQ 'iprc' OR info.dataset EQ 'iprc5' OR $
     info.dataset EQ 'iprc51' THEN $
        data=data*(data NE -9.9e33)
  IF info.dataset EQ 'mri' THEN $
     data=data*(data NE -9.99e33)
  IF info.dataset EQ 'ncar' THEN $
     data=data*(data NE 1.e36)
  IF info.dataset EQ 'suny' THEN $
     data=data*(data NE -999.)
  IF info.dataset EQ 'sa15' THEN $
     data=data*(data NE -999.)
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;; Construct the image array from data(lonbox,latbox,365)
;;;; If plot_type equals 8 (normalized anomaly), divide anomaly
;;;; by the stdev over a period of 2*span + 2*SDWINDOW_HALFLENGTH days.
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;; Grab time period by shifting, since it may cross Dec31
;;;; shift enough for the stdev window (which may be 0)
  
  sdwindow_halflength = 14 ;;; why fixed at 14? BEM 2009 kill this? 
  halfspan = info.date_range/2 >1
  sdwindow = sdwindow_halflength*(info.plot_type EQ 8)
  days = info.central_date - halfspan + INDGEN(2*halfspan+1)
  ndays = N_ELEMENTS(days)
  
  firstday = days[0]
  shifted = SHIFT(data, 0, 0, -firstday+sdwindow)
  image = TOTAL(shifted(*,*,sdwindow:sdwindow+ndays-1), 3)/(ndays)
  
;;;; Wider time window for animations: 3 times the date span
  halfspan2 = 3*info.date_range/2 >1
  days2 = info.anim_begin_date + INDGEN((2*halfspan2+1)<365)
  ndays2 = N_ELEMENTS(days2)
  
  
  range = MAX(image)-MIN(image)
  IF (range eq 0) then range = 1. ;;SIWON
  
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; ANOMALY type 7 plot
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;;;;;;;;;;;;;;;;;;;;;;;; PLOT TYPE GE 7 = ANOMALIES
;;;; If it's an anomaly plot, remove the harmonic fit to the annual cycle
  
  IF(info.plot_type GE 7) THEN BEGIN
     ann_coeffs=(*(info.pData_wf)).ann_coeffs
     coef = SHIFT(ann_coeffs, -lonshift/dx, 0, 0)
     coef = coef[lonbox,*,*]
     coef = coef[*,latbox,*]
     
     ;; loop over days, build up average
     dummy=0
     days2=INDGEN(365)
     days2=SHIFT(days2, timeshift)
     days3=days2(days)
     FOR iday=0, N_ELEMENTS(days3)-1 DO $
        dummy = dummy + coef[*,*,0]*cos(days3[iday] *2.*!pi/365.) + $
        coef[*,*,1]*sin(days3[iday] *2.*!pi/365.) + $
        (coef[*,*,2]*cos(days3[iday] *4.*!pi/365.) + $
         coef[*,*,3]*sin(days3[iday] *4.*!pi/365.) )*info.remove_semiannual+ $
        coef[*,*,4]
     dummy = dummy/N_ELEMENTS(days3)

     image = image - dummy
     range = MAX(image)-MIN(image)
     IF (range eq 0) then range = 1. ;; SIWON
  ENDIF
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;NORMALIZED ANOMALY type 8
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  IF (info.plot_type EQ 8) THEN BEGIN
     sddays = days[0]-sdwindow + INDGEN(2*halfspan+2*sdwindow+1)
     sdimages = shifted(*,*,0:2*sdwindow+ndays-1)
     
     ;; loop over days, build up sddummy time series
     sddummy = FLTARR(N_ELEMENTS(lonbox), N_ELEMENTS(latbox2), 2*sdwindow+ndays)
     FOR iday=0, N_ELEMENTS(sddays)-1 DO $
        sddummy[*,*,iday] = $
        coef[*,*,0]*cos(sddays[iday] *2.*!pi/365.) + $
        coef[*,*,1]*sin(sddays[iday] *2.*!pi/365.) + $
        coef[*,*,2]*cos(sddays[iday] *4.*!pi/365.) + $
        coef[*,*,3]*sin(sddays[iday] *4.*!pi/365.) + $
        coef[*,*,4]
     
   ;;; Loop over longitudes, Interpolate sddummy to display latitudes
   ;;; & grab sdev
     sdimage = image*0
     FOR ilon = 0, N_ELEMENTS(lonbox)-1 DO BEGIN
        ;; loop over days, removing the harmonic fit sddummy interpolated
        ;; from lat2 to lat grid
        FOR iday=0, N_ELEMENTS(sddays)-1 DO $
           sdimages(ilon,*,iday) = sdimages(ilon,*,iday) - $
           INTERPOL(sddummy(ilon,*,iday),lat2[latbox2],lat[latbox])
   ;;; loop over latitudes, doing a time stdev at each point
        FOR ilat=0, N_ELEMENTS(LATBOX)-1 DO $
           sdimage(ilon,ilat) = STDEV(sdimages[ilon,ilat,*])
     ENDFOR ;; lon loop
     
   ;;; NORMALIZE
     image = image/(sdimage > 1e-8)  ;; never crash
     maxx = MAX(ABS(image)) <3
     levels = -maxx + FINDGEN(21)/20.* 2*maxx                   ;; -3 to 3 stdev contour levels
     if (maxx eq 0) then levels = -maxx + FINDGEN(21)/20.* 2*1. ;; SIWON
     plotunits = 'stdevs'
     
  ENDIF ;; if info.plot_type eq 8, normalized anom
  
  
  day1 = firstday
  day2 = days[ndays-1]
  day_month, day1=day1, day2=day2, dd1, dd2, mnth1, mnth2, timeshift
  
  IF (info.freeze_clevels NE 1) THEN $
     levels = MIN(image) + FINDGEN(21)/20*(MAX(image)-MIN(image))
  
  IF (MIN(image) ge MAX(image)) then levels = MIN(image) + FINDGEN(21)/20*1.  ;;; SIWON 
  
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;;;;;;; Plotting code for non-anomalies
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
  labels=[0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1,0,1]
  sz=SIZE(image)
  
;;;;;; If removing 1 or 2 harmonics, make labels
  if info.remove_semiannual eq 1 then harmnum='2' else harmnum='1'
  labl = [' mean',' -'+harmnum+'harm fit', ' -'+harmnum+'harm fit, normalized']
  cTitle=varstr+labl[info.plot_type-6]+ ' ' + mnth1 + ' '+str(dd1) +'-'+ $
         mnth2 + ' ' +str(dd2)
  
  
;;;;;;color contours
  
  IF (info.prefs.pscolor NE 0) THEN BEGIN
     CONTOUR, image, lon[lonbox]-lonshift, lat[latbox],$
              YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], $
              /FILL, LEVELS=levels, TITLE=cTitle, $
              POSITION = posit, XTITLE=plotunits, CHARSIZE=.85
     
     CONTOUR, image, lon[lonbox]-lonshift, lat[latbox], $
              POSITION=posit, CHARSIZE=.85, /NODATA, /NOERASE
     
  ENDIF ELSE BEGIN   ;;;;;;;;;;;;;;; black and white contours
     
     IF MAX(levels) GT 9 THEN levels=ROUND(levels)
     interval=.5
     levels = (-7.5 + (INDGEN(29) * INTERVAL))
     levels2 =(-1 + (INDGEN(20) * INTERVAL))
     
     CONTOUR, image, lon[lonbox]-lonshift, lat[latbox], $
              YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], LEVELS=levels, $
              TITLE=cTitle, POSITION = posit, MIN_VALUE=bad, $
              XTITLE='Contour Units: '+plotunits, C_LABELS=labels, $
              CHARSIZE=.85, C_CHARSIZE=.85, C_LINESTYLE = (levels LT 0.0), $
              THICK=.5, /NODATA
     
     LOADCT, 0, /SILENT
     
     CONTOUR, image, lon[lonbox]-lonshift, lat[latbox], $
              YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], LEVELS=levels, $
              POSITION = posit, MIN_VALUE=bad, /FILL, /NOERASE, CHARSIZE=.85
     
     !p.color = 255
     
     CONTOUR, image, lon[lonbox]-lonshift, lat[latbox], $
              YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], LEVELS=levels, $
              TITLE=cTitle, POSITION = posit, MIN_VALUE=bad, $
              XTITLE='Contour Units: '+plotunits, C_LABELS=labels, $
              C_CHARSIZE=.85, C_LINESTYLE = (levels LT 0.0), $
              THICK=.5, /NOERASE, CHARSIZE=.85
  ENDELSE
  
  
;;;;; Overplot time series box indicator
  
  OPLOT, [info.minlon[tsbox]+DX/2.], [info.minlat[tsbox]+DY/2.], $
         PSYM=6, COLOR=200
  OPLOT, [info.minlon[tsbox]+DX/2.], [info.minlat[tsbox]+DY/2.], $
         PSYM=4, COLOR=50
  PLOTS, [[info.minlon[tsbox], info.maxlon[tsbox], info.maxlon[tsbox], $
           info.minlon[tsbox],info.minlon[tsbox]]], $
         [info.minlat[tsbox], info.minlat[tsbox], info.maxlat[tsbox], $
          info.maxlat[tsbox],info.minlat[tsbox]], $
         /DATA, COLOR=250
  PLOTS, [[info.minlon[tsbox], info.maxlon[tsbox], info.maxlon[tsbox], $
           info.minlon[tsbox], info.minlon[tsbox]]], $
         [info.minlat[tsbox], info.minlat[tsbox], info.maxlat[tsbox], $
          info.maxlat[tsbox],info.minlat[tsbox]], $
         /DATA, COLOR=175, LINESTYLE=1
  
  
;;;;; MAP REGION OVERLAY
  
  MAP_SET, 0, center[1], $      ;P0lat must be zero for cylindrical map
           POSITION=posit, $
           /NOERASE, $
                                ;LIMIT=[info.minlat[zoombox], info.minlon[zoombox], info.maxlat[zoombox], info.maxlon[zoombox]]
           LIMIT=[minlat0,minlon0,maxlat0,maxlon0]
  MAP_CONTINENTS, /OVER, MLINETHICK=.5, $
                  LIMIT=[minlat0,minlon0,maxlat0,maxlon0], $
                  COASTS=1, $
                  CONTINENTS=1, $
                  USA=info.stateflag, $
                  COUNTRIES=info.countryflag, $
                  RIVERS=info.riverflag
  
;;;; COLOR BAR
  
  IF info.prefs.pscolor EQ 0 THEN BEGIN
  ENDIF ELSE BEGIN
     CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
              /FILL, LEVELS=levels, YSTYLE=4, $
              POSITION=cbpos, /NORM, XMARGIN=[0,0], $
              YMARGIN=[0,0], /NOERASE, CHARSIZE=.85
     CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
              /OVER, LEVELS=levels, YSTYLE=4, $
              POSITION=cbpos, /NORM, XMARGIN=[0,0], $
              YMARGIN=[0,0], CHARSIZE=.85
  ENDELSE
  
; This is an output argument
  
  contour_levels_to_reuse = levels  ;;;;;;in case we're freezing contour levels
  
  
;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;  ANIMATION SECTION 
;;;;;;;;;;;;;;;;;;;;;;;;;;;;
  
;;;;;; Make a title for the animation
  day1anim = fix( mean(days) - 1.5*n_elements(days) ) >0
  day2anim = fix( mean(days) + 1.5*n_elements(days) ) <364
  day_month, day1=day1anim, day2=day2anim, dd1anim, dd2anim, mnth1anim, mnth2anim, timeshift
  animTitle=varstr+labl[info.plot_type-6]+ ' ' + mnth1anim + ' '+str(dd1anim) +'-'+ $
            mnth2anim + ' ' +str(dd2anim)
  
;;;;;;;;;;;;;;MEAN animation
  
  IF (info.Anim EQ 1 AND info.psflag EQ 0) THEN BEGIN
     dt = (*info.pData_cf).dt
     lonbox=lonboxinit
     days2 = info.anim_begin_date + INDGEN((2*halfspan2+1)<365)
     
     data = raw*scale+offset
     data = data[lonbox,latbox,*]
     data = REBIN(data, N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 365 )
     data = SHIFT(data, 0, 0, timeshift)
     
;;;;;;;;;;;;;;;CONVERSIONS of UNITS - repeated from above
     IF (info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN $
        data = data*86400.      ;; mm/s -> mm/d
     IF (info.var EQ 'prate' AND STRMID(info.dataset,0,1) EQ 'C') THEN $
        data = data*86400000.   ;; m/s -> mm/d
     IF (info.var EQ 'precip') AND info.dataset EQ 'cpc' THEN $
        data= data*25.4         ;; inches/d (cpc) --> mm/d   

     dt=1
  
   ;;; shift data to start at first day of WIDER time window
     firstday = days2[0]
     shifted = SHIFT(data,0,0,-firstday)
     dummy = shifted(*,*,0:(ndays2 > 10 <365)-1)
     sz=SIZE(dummy)
     
   ;;; Interpolate to 9 frames, then back to 12, for smoother r
   ;;; frame-to-frame continuity
     gg1=9       ;; number of independent times in the animation
     gg=12       ;; number of frames in the animation: months, for the whole year
     images=CONGRID(dummy, sz(1), sz(2), gg1, /INTERP)
     images=CONGRID(images, sz(1), sz(2), gg, /INTERP)
     
     XINTERANIMATE, 25, $
                    SET=[800,500,gg+3], $
                    /SHOWLOAD, $
                    /TRACK, $
                    /BLOCK, $
                    /MODAL, $
                                ;MPEG_QUALITY=100, $
                    CYCLE=0
     
     WINDOW, 9, XPOS=100, YPOS=100, XSIZE=800, YSIZE=470, $
             TITLE="Animation Loader"
     
     labeldays = [CONGRID(days2, gg, /INTERP), MAX(days2)]
     range = MAX(images)-MIN(images)
     IF (range eq 0) then range = 1.               ;; SIWON 
     levels = MIN(images) + FINDGEN(21)/20.*range  ;; contour levels
     
     
   ;;;;;;;;;;Load Images
     
     FOR i=0, gg-1 DO BEGIN
        !p.multi=[0,1,0]
        image= images(* ,* ,i)
        day_month, day1=labeldays[i], day2=labeldays[i+1], $
                   dd1, dd2, mnth1, mnth2, timeshift
        CONTOUR, image, shiftedlon[lonbox], lat[latbox], $
                 YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], $
                 /FILL, LEVELS=levels, TITLE=animTitle + ', frame '+string(i+1)+'/12', $
                 POSITION=posit, XTITLE=plotunits, CHARSIZE=.85
        
        ;; Overplot time series box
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
        
        center = map_midpoint(minlat0, minlon0, maxlat0, maxlon0)
        
        MAP_SET, 0, center[1], $ ;P0lat must be zero for cylindrical map
                 POSITION=posit, $
                 /NOERASE, $
                 LIMIT=[minlat0,minlon0,maxlat0,maxlon0]
        MAP_CONTINENTS, /OVER, MLINETHICK=.5, $
                        COASTS=1, $
                        CONTINENTS=1, $
                        USA=info.stateflag, $
                        COUNTRIES=info.countryflag, $
                        RIVERS=info.riverflag
        
      ;;;; COLOR BAR
        CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
                 /FILL, LEVELS=levels, YSTYLE=4, $
                 POSITION=cbpos, /NORM, XMARGIN=[0,0], $
                 YMARGIN=[0,0], /NOERASE, CHARSIZE=.85
        CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
                 /OVER, LEVELS=levels, YSTYLE=4, $
                 POSITION=cbpos, /NORM, XMARGIN=[0,0], $
                 YMARGIN=[0,0], CHARSIZE=.85
        
        XINTERANIMATE, FRAME=i, WINDOW=9
        
     ENDFOR
     
     WDELETE, 9
     
     ace_log, pInfo, 'Calling animation: will continue after you kill animation'
     
     XINTERANIMATE, 10, /BLOCK, /MODAL
     
                                ; Reset to draw in map window
     win = get_drawable_idx(info.widgets.maptlb)
     IF (win GT 0) THEN BEGIN
        WSET, win
     ENDIF ELSE BEGIN
        ace_log, pInfo, 'Failed to get drawable. Error code: ', win
     ENDELSE 
     
  ENDIF ;; if info.plot_type eq 6, mean plot w/ animation
  

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;;;;;;;;;;;;;;;ANOMALIES animation
  
  IF (info.Anim EQ 2 AND info.psflag EQ 0) THEN BEGIN
     
   ;;;;;;;;;;;;; FIRST: GET THE MEAN
     dt = (*info.pData_cf).dt
     lonbox=lonboxinit
     days2 = info.anim_begin_date + INDGEN((2*halfspan2+1)<365)
     
   ;;;;;;;lonshift the data
     
     IF (STRMID(info.yearfile, 2, 3, /REVERSE) EQ '.nc') THEN BEGIN
        IF lonshift EQ 180 THEN BEGIN
           IF lonflag EQ 1 THEN raw=raw[lonbox,*,*]
           dumdum=fltarr(nlons,nlats,365/dt)
           dumdum[lonbox,latbox,*]=raw
           dumdum=SHIFT(dumdum,-lonshift/dx,0,0)
           lonbox=WHERE(shiftedlon GT info.minlon[zoombox] AND $
                        shiftedlon LT (info.maxlon[zoombox] ))>(-1)
           dumdum=dumdum(lonbox,*,*)
           raw=dumdum(*,latbox,*)
        ENDIF
        
        data=raw*scale+offset
        data=REBIN(data, N_ELEMENTS(lonbox), N_ELEMENTS(latbox),365 )
        data=SHIFT(data, 0, 0, -timeshift)
        
      ;;;;;;;;;;;;;;;CONVERSIONS
        IF (info.var EQ 'prate' AND info.dataset EQ 'NCEP') THEN $
           data = data*86400.      ;; mm/s -> mm/d
        IF (info.var EQ 'prate' AND STRMID(info.dataset,0,1) EQ 'C') THEN $
           data = data*86400000.   ;; m/s -> mm/d
        IF (info.var EQ 'precip') AND info.dataset EQ 'cpc' THEN $
           data = data*25.4        ;; inches/d (cpc) --> mm/d
        
     ENDIF   
     dt=1
     
;;;;;;;;;;;;;;;; CREATE IMAGE ARRAYS (Data)    
   ;;; shift data to start at first day of WIDER time window
                                ;	firstday = days2[0] etc - this was done above
     
     images=FLTARR(N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 9)
     days2=INDGEN(365)
     days2=SHIFT(days2, timeshift)
     days=INDGEN(ABS(info.anim_end_date-info.anim_begin_date)>1)+info.anim_begin_date
     days3=days2(days)
     days33=CONGRID(days3,9,/INTERP)
     days3label=days3
     data=SHIFT(data,0,0,timeshift)
     
     FOR iframe=0,8 DO BEGIN
        dummy=0
        days4=days33[iframe]
        IF iframe NE 8 THEN days44=days33[iframe+1]-1 ELSE $
           days44=days3[n_elements(days3)-1]
        days5=INDGEN(ABS(days44-days4)+1)+days4
        IF days44 LT days4 THEN days5=[(INDGEN(365-days4)+days4), $
                                       (INDGEN(DAYS44))]
        ndays=N_ELEMENTS(days5)
        FOR iday=0, (ndays)-1 DO dummy=dummy+data[*,*,days5[iday]]
        images[*,*,iframe]=dummy/ndays
     ENDFOR
     
   ;;; Interpolate to 9 frames, then back to 12, for smoother
   ;;; frame-to-frame continuity
     ;;	gg1=9 ;; number of independent times in the animation;
     gg=12                        ;; number of frames in the animation: months, for the whole year
                                ;	images= congrid (dummy, sz(1), sz(2), gg1,/interp)
     
;;;;;;;;;;;;;;;; CREATE IMAGE ARRAYS (Harmonic fit (to subtract)) 
   ;;;;;;;;2 HARM FIT
     
     images2=FLTARR(N_ELEMENTS(lonbox), N_ELEMENTS(latbox), 9)
     days2=INDGEN(365)
     days2=SHIFT(days2,timeshift)
     days=INDGEN(ABS(info.anim_end_date-info.anim_begin_date)>1)+info.anim_begin_date
     days3=days2(days)
     days33=CONGRID(days3,9,/INTERP)
     
     FOR iframe=0,8 DO BEGIN
        dummy=0                 ;
        days4=days33[iframe]
        IF iframe NE 8 THEN days44=days33[iframe+1]-1 ELSE $
           days44=days3[N_ELEMENTS(days3)-1]
        days5=INDGEN(ABS(days44-days4)+1)+days4
        IF days44 LT days4 THEN days5=[(INDGEN(365-days4)+days4), $
                                       (INDGEN(days44))]
        ndays=N_ELEMENTS(days5)
        
        FOR iday=0, N_ELEMENTS(days5)-1 DO $
           dummy = dummy + $
           coef[*,*,0]*COS(days5[iday] *2.*!pi/365.) + $
           coef[*,*,1]*SIN(days5[iday] *2.*!pi/365.) + $
           (coef[*,*,2]*COS(days5[iday] *4.*!pi/365.) + $
            coef[*,*,3]*SIN(days5[iday] *4.*!pi/365.))*info.remove_semiannual + $
           coef[*,*,4]
        dummy = dummy/N_ELEMENTS(days5)
        
      ;;; Interpolate from lat2 onto the lat grid of the image, assume lon=lon2
        images2[*,*,iframe] = dummy

     ENDFOR
     
;;;;;;;;;;;;;;;;;;;;;;;subtract
     images=images-images2
     
     sz=SIZE(images)
     
     images=CONGRID(images, sz(1), sz(2), gg, /INTERP)
     
     range = MAX(images)-MIN(images)
     If (range eq 0) then range = 1.              ;; SIWON
     levels = MIN(images) + FINDGEN(21)/20.*range ;; contour levels
     
     XINTERANIMATE, 25, $
                    SET=[800,500,gg+3], $
                    /SHOWLOAD, $
                    /TRACK, $
                    /BLOCK, $
                    /MODAL, $
                                ;   MPEQ_QUALITY=100, $
                    CYCLE=0
     
     WINDOW, 9, XPOS=100, YPOS=100, XSIZE=800, YSIZE=470, $
             TITLE="Animation Loader"
     
     labeldays = [CONGRID(days3label, gg, /INTERP), $
                  days3label[(N_ELEMENTS(DAYS3)-1)]]
     
     timeshift=0
     
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;; BUILD ANIMATION!
;;;;;;;;;;Load Images
     
     FOR i=0, gg-1 DO BEGIN
        !p.multi=[0,1,0]
        image= images(* ,* ,i)
        day_month, day1=labeldays[i], day2=labeldays[i+1], $
                   dd1, dd2, mnth1, mnth2, timeshift
        CONTOUR, image, shiftedlon[lonbox], lat[latbox], $
                 YRANGE=[MIN(lat[latbox]), MAX(lat[latbox])], $
                 /FILL, LEVELS=levels, TITLE=animTitle + '    frame '+string(i+1)+'/12', $
                 POSITION = posit, XTITLE=plotunits, CHARSIZE=.85
        
        ;; Overplot time series box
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
        
        center = map_midpoint(minlat0, minlon0, maxlat0, maxlon0)
        
        MAP_SET, 0, center[1], $ ;P0lat must be zero for cylindrical map
                 POSITION=posit, $
                 /NOERASE, $
                 LIMIT=[minlat0,minlon0,maxlat0,maxlon0]
        MAP_CONTINENTS, /OVER, MLINETHICK=.5, $
                        COASTS=1, $
                        CONTINENTS=1, $
                        USA=info.stateflag, $
                        COUNTRIES=info.countryflag, $
                        RIVERS=info.riverflag
        
      ;;;; COLOR BAR
        CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
                 /FILL, LEVELS=levels, YSTYLE=4, $
                 POSITION=cbpos, /NORM, XMARGIN=[0,0], $
                 YMARGIN=[0,0], /NOERASE, CHARSIZE=.85
        CONTOUR, levels#(1+FLTARR(2)), levels, [0,1], $
                 /OVER, LEVELS=levels, YSTYLE=4, $
                 POSITION=cbpos, /NORM, XMARGIN=[0,0], $
                 YMARGIN=[0,0], CHARSIZE=.85
        
        XINTERANIMATE, FRAME=i, WINDOW=9
        
     ENDFOR
     
     WDELETE, 9
     
     ace_log, pInfo, 'Calling animation: will continue after you kill animation'
     
     XINTERANIMATE, 10, /BLOCK, /MODAL
     
                                ; Reset to draw in map window
     win = get_drawable_idx(info.widgets.maptlb)
     IF (win GT 0) THEN BEGIN
        WSET, win
     ENDIF ELSE BEGIN
        ace_log, pInfo, 'Failed to get drawable. Error code: ', win
     ENDELSE
     
  ENDIF ;; if info.plot_type eq 6, mean plot w/ animation
  
  LOADCT, info.prefs.colortable, /SILENT
  
  ace_log, pInfo, 'ACE_XCOMPOSITE_PLOT took: ', SYSTIME(1) - t1
  
END











