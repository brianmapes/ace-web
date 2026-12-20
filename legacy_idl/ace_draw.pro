; Here we get the info structure out of a pointer and
; copy it into a regular structure variable. This structure
; variable is passed to the draw routines.
; Why use a pointer at all if we're turning it back into
; a regular variable?  Using a pointer allows us to
; (a) only have one "real" copy of the info stucture, and
; (b) not worry about setting the uvalues in the correct
; places later. There may be a better way to do this, but
; his is a first step.

PRO ace_draw, event

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
pInfo = GET_PINFO(event)
ace_log, pInfo, 'Executing ACE_DRAW'

WIDGET_CONTROL, /HOURGLASS

COMMON COLORS, R_orig, G_orig, B_orig, R_curr, G_curr, B_curr

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

; Make sure we've got data before attempting to draw.
IF ~PTR_VALID((*pInfo).pData_wf) THEN RETURN

; Always refresh everything if it's not an autoredraw.
uname = WIDGET_INFO(event.id, /UNAME)
IF ((uname EQ 'mb_draw') || (uname EQ 'tb_draw')) THEN BEGIN
   (*pInfo).drawmap = 1
   (*pInfo).drawts = 1
ENDIF

; Make a local copy of the info structure.
info = (*pInfo)

outfilename = MAKE_OUTPUT_FILENAME(pInfo)

; If the outfilename value is defined in the info structure,
; that means it was specified by the user interactively. Use
; the specified value, then set the value in info to a null
; string.
IF (info.outfilename NE '') THEN outfilename = info.outfilename
info.outfilename = ''


; If we're making Postscript, set it up now.
IF ((info.psflag EQ 1) && (info.interannflag EQ 0)) THEN BEGIN
   set_up_postscript, outfilename, pInfo
ENDIF

;;;;;;;;;;;;;;; When changing datasets, 
;;; to something with different dx, dy resolution
;;; we may need to set update_grid = 1 to make sure
;;; the boundaries of the zoom box and time series box 
;;; align with the grid of the new dataset. 
 
;;; BEM 2009 - please write a better update_grid so it can be
;;; BEM 2009  harmlessly called every time (even if grid is same) 

dumindex = 0.

IF (STRMID(info.dataset, 0,4) EQ 'GFDL') THEN dumindex = 4.
IF (STRMID(info.dataset, 0,3) EQ 'CCM') OR $
   (STRMID(info.dataset, 0,3) EQ 'CSM') THEN dumindex = 3.
IF ((STRMID(info.dataset, 0,3) EQ 'NCEP') OR $
   (STRMID(info.dataset, 0,3) EQ 'W-C'))  AND $
   info.var EQ 'precip' THEN dumindex = 1.
IF ((STRMID(info.dataset, 0,3) EQ 'NCEP') OR $
   (STRMID(info.dataset, 0,3) EQ 'W-C')) AND $
   info.var EQ 'heating' THEN dumindex = 6.
IF ((STRMID(info.dataset, 0,3) EQ 'NCEP') OR $
   (STRMID(info.dataset, 0,3) EQ 'W-C')) AND $
   (info.var EQ 'skt' OR info.var EQ 'prate') THEN dumindex = 2.
IF (((STRMID(info.dataset, 0,3) EQ 'NCEP') OR $
   (STRMID(info.dataset, 0,3) EQ 'W-C')) AND $
   info.var NE 'skt' AND info.var NE 'prate' AND $
   info.var NE 'precip' AND info.var NE 'heating') THEN dumindex = 0.
IF info.dataset EQ 'sa15' THEN dumindex = 5.
IF info.dataset EQ 'cola' THEN dumindex = 7.
IF info.dataset EQ 'dnm' THEN dumindex = 8.
IF info.dataset EQ 'geos' THEN dumindex = 9.
IF info.dataset EQ 'gfdl2' THEN dumindex = 10.
IF info.dataset EQ 'iap' THEN dumindex = 11.
IF info.dataset EQ 'iitm' AND info.var NE 'prate' THEN dumindex = 12.
IF info.dataset EQ 'iitm' AND info.var EQ 'prate' THEN dumindex = 12.5
IF info.dataset EQ 'iprc' OR info.dataset EQ 'iprc5' OR $
   info.dataset EQ 'iprc51' THEN dumindex = 13.
IF info.dataset EQ 'mri' THEN dumindex = 14.
IF info.dataset EQ 'ncar' THEN dumindex = 15.
IF info.dataset EQ 'snu' THEN dumindex = 16.
IF info.dataset EQ 'suny' THEN dumindex = 17.
IF info.dataset EQ 'ens' THEN dumindex = 18.
IF info.dataset EQ 'cpc' THEN dumindex = 19.
IF info.dataset EQ 'nam' THEN dumindex = 20.
IF info.dataset EQ 'slp0030' THEN dumindex = 21
IF (info.dataset EQ 'slp4070' OR info.dataset EQ 'slp7003') AND $
   info.var NE 'slp' THEN dumindex = 21
IF (info.dataset EQ 'slp4070' OR info.dataset EQ 'slp7003') AND $
   info.var EQ 'slp' THEN dumindex = 22

IF (dumindex NE info.gridindex) THEN info.update_grid = 1

;;;;;;; NOW DO THE MOP UP - fix up lat and lon boxes for new grid

IF (info.dataset_changed EQ 1) THEN BEGIN
   info.gridindex = dumindex
   old_nlons = info.nlons
   old_nlats = info.nlats
   lon=(*(info.pData_wf)).lon
   lat=(*(info.pData_wf)).lat
   dumlon = lon-info.lonshift
   info.nlons = N_ELEMENTS(lon)
   info.nlats = N_ELEMENTS(lat)
   info.dx = MEAN(ABS(DERIV(lon)))
   info.dy = MEAN(ABS(DERIV(lat)))
   info.dataset_changed = 0

   lonbox = WHERE(dumlon GT info.minlon[tsbox] AND dumlon LT info.maxlon[tsbox])

   IF ( N_ELEMENTS(lonbox) LT 2 && (info.update_grid)) THEN BEGIN
     ace_log, pInfo, 'updating grid'
     FOR i = 0,1 DO BEGIN
       info.minlon[i] = min(dumlon) + info.DX*FIX( $
      (info.minlon[i]-min(dumlon)-info.DX/2.)/info.DX ) +info.DX/2.
       info.maxlon[i] = min(dumlon) + info.DX*FIX( $
      (info.maxlon[i]-min(dumlon)-info.dx/2.)/info.dx ) +3*info.dx/2. <360
       info.minlat[i] = min(lat) + info.DY*FIX( $
      (info.minlat[i]-min(lat)-info.DY/2.)/info.DY ) +info.DY/2. > (-85)
       info.maxlat[i] = min(lat) + info.DY*FIX( $
      (info.maxlat[i]-min(lat)-info.DY/2.)/info.DY ) +3*info.DY/2. <85
       info.update_grid = 0
     ENDFOR ;; i = 0,1
   ENDIF ; grid changed
   ace_log, pInfo, 'updated lat/lon:'
   ace_log, pInfo, info.minlat, info.maxlat, info.minlon, info.maxlon

   (*pInfo) = info
ENDIF

; ----------------------------------------------------------------
; Draw the map window
;
; Only draw the map window if drawmap=1. This allows us
; to turn off the map window draw when map data isn't changing.
IF (info.drawmap NE 0) THEN BEGIN

   ; Refresh our copy of the info structure
   pInfo = GET_PINFO(event)
   info = (*pInfo)

   ; If we're not making PostScript, we need a window or buffer.
   IF (info.psflag EQ 0) THEN BEGIN
      win = get_drawable_idx(info.widgets.maptlb)
      IF (win GT 0) THEN BEGIN
         WSET, win
      ENDIF ELSE BEGIN
         ace_log, pInfo, 'Failed to get drawable. Error code: ', win
      ENDELSE
      ; If we're exporting an image file, use Z buffer.
      IF (info.image_map EQ 1) THEN BEGIN
         xSize = !D.x_size
         ySize = !D.y_size
         SET_PLOT, 'Z', /COPY
         DEVICE, SET_RESOLUTION=[xsize, ysize]
      ENDIF
   ENDIF ELSE BEGIN
      ; PostScript output is set up at the top of ace_draw.pro.
   ENDELSE

   ; Erase the map window
   IF (info.psflag NE 1) THEN ERASE

   IF (info.plot_type EQ 0) THEN $
      ACE_AMPSUM, pInfo, OUT_LEVELS=levels

   IF (info.plot_type ge 1 AND info.plot_type le 4) THEN $
      ACE_HARMPLOT, pInfo, OUT_LEVELS=levels

   ;;;;;;;; Isochrones
   IF (info.plot_type EQ 5) THEN BEGIN
      ACE_ISOCHRONES, pInfo, OUT_MAXAMPP=maxamp
      info.maxamp = maxamp
   ENDIF

   ;;;;;;;; Composite (mean OR anomaly)
   IF ( info.plot_type ge 6 ) THEN $
      ACE_XCOMPOSITE_PLOT, pInfo, OUT_LEVELS = levels

   IF N_ELEMENTS(levels) EQ 21 THEN info.levels = levels

   ;;;;;;;;Wind Vectors
   IF ((info.plot_type GE 6) && (info.windflag EQ 1)) THEN BEGIN
      ACE_LOAD_WINDDATA, event
      ; LOAD_WINDDATA puts data into the info structure pointed
      ; at by pInfo, so we must retrieve it again to pass the
      ; current info structure to WIND.
      pInfo = GET_PINFO(event)
      IF PTR_VALID((*pInfo).pData_wind) THEN ACE_WIND, pInfo
   ENDIF

   IF (info.image_map EQ 1) THEN BEGIN
      ; We were writing to an image file. Save the file
      ; and restore defaults.
      image = TVRD()
      ofilename = outfilename+'_map.'+STRLOWCASE(info.prefs.imageformat)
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

ENDIF ; Finished drawing map window

; ----------------------------------------------------------------
; Draw the Time Series window

; Only draw the TS window if either the data, the zoom, or the
; TS rubberband have changed. OR if any of the subsidiary widgets
; have been destroyed, and need to be recreated.

; Refresh our copy of the info structure
pInfo = GET_PINFO(event)
info = (*pInfo)

IF ( (~WIDGET_INFO(info.widgets.eoftlb, /VALID)) OR $
     (~WIDGET_INFO(info.widgets.lltimetlb, /VALID)) ) THEN BEGIN
   info.drawts = 1
ENDIF

; Don't redraw TS, EOF, or Lat/Lon windows if we're drawing the
; Interannual window.
IF (info.interannflag EQ 1) THEN info.drawts = 0

IF (info.drawts EQ 1) THEN BEGIN

   ;;; Don't plot this if it's an amplitude/phase joint plot
   ;;; (1 OR 3, psflag = 1)

   IF ( (info.psflag EQ 0) || $
      ((info.plot_type NE 1) && (info.plot_type NE 3))) THEN BEGIN

      pInfo = GET_PINFO(event)
      ACE_WAVELET_CALC, pInfo, /PLOTFLAG, OUTFILENAME=outfilename
      ; ACE_WAVELET_CALC may update pInfo
      pInfo = GET_PINFO(event)
      info = (*pInfo)
      ;info.drawts = 0

   ENDIF

ENDIF

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;; Call INTERANNUAL time series display of current lat, lon box
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

; Check for the interannual file
IF (info.interannflag NE 0) THEN BEGIN
   status = ACE_CHECK_INTERANNFILE(pInfo)
   IF (status EQ 0) THEN BEGIN
      info.interannflag=0
      void = DIALOG_MESSAGE('Skipping interannual plotting', /INFO, $
         DIALOG_PARENT=info.widgets.tlb)
   ENDIF ELSE BEGIN
      info = *pInfo
      ;msgtext = 'Using interannual data file '+info.interannfile
      ;void = DIALOG_MESSAGE(msgtext, /INFO)
   ENDELSE
ENDIF

IF (info.interannflag NE 0) THEN BEGIN
   lon=(*(info.pData_wf)).lon
   lat=(*(info.pData_wf)).lat
   ann_coeffs=(*(info.pData_wf)).ann_coeffs
   dumlon = lon-info.lonshift

   !p.multi = [0,1,2]
   ace_log, pInfo, 'interannual work'

   ;;; Remove the mean annual cycle's 2 first harmonics, as did FOR climo

   latbox2 = WHERE(lat GT info.minlat[tsbox] AND lat LT info.maxlat[tsbox])
   lonbox2 = WHERE(dumlon GT info.minlon[tsbox] AND dumlon LT info.maxlon[tsbox])
   nlons = N_ELEMENTS(lon)

   IF info.lonshift EQ 180 THEN BEGIN
     lonbox2 = lonbox2+(nlons/2)
     FOR i = 0, N_ELEMENTS(lonbox2)-1 DO $
     IF lonbox2[i] GT nlons-1 THEN lonbox2[i] = lonbox2[i]-nlons
     lonbox2 = lonbox2(SORT(lonbox2))
   ENDIF

   coslat = (1+FLTARR(N_ELEMENTS(lon))) # COS( lat *!pi/180. )

   coslatbox = coslat(lonbox2,*) & coslatbox = coslatbox(*,latbox2)
   boxsize = TOTAL(coslatbox)

   time = FINDGEN(365/(*info.pData_cf).dt)*(*info.pData_cf).dt
   harm2 = TOTAL(ann_coeffs[lonbox2,latbox2,4]*coslatbox)/boxsize + $
      TOTAL(ann_coeffs[lonbox2,latbox2,0]*coslatbox)/boxsize * $
      COS(time/365. *2*!pi) + $
         TOTAL(ann_coeffs[lonbox2,latbox2,1]*coslatbox)/boxsize * $
      SIN(time/365. *2*!pi) + $
           TOTAL(ann_coeffs[lonbox2,latbox2,2]*coslatbox)/boxsize * $
      COS(time/365. *4*!pi) + $
         TOTAL(ann_coeffs[lonbox2,latbox2,3]*coslatbox)/boxsize * $
      SIN(time/365. *4*!pi)

   ace_log, pInfo, 'Reading individual years: (a little slow)'

   IF (info.interannflag EQ 1) THEN BEGIN

      ACE_LOAD_INTERANNDATA, pInfo, $
         YEAR1=1948, $
         YEAR2=2003, $
         REMOVE_TS=harm2

      ; PLOT_INDIVIDUAL_YEARS puts data into the info structure
      ; pointed at by pInfo, so we must retrieve it again to pass
      ; the current info structure to the routines below
      pInfo = GET_PINFO(event)
      info = *pInfo

      ace_log, pInfo, 'done with individual years'

      ;;;; Interannual signal processing
      !p.multi = [0,1,2]

      dummystr = info.dataset+'.'+info.var+'.'+info.level+'.'+ $
         str(FIX(info.minlat[tsbox]))+'-'+str(FIX(info.maxlat[tsbox])) +$
         '.'+str(FIX(info.minlon[tsbox]-360*(info.minlon[tsbox] GT 180)))+'-'+ $
         str(FIX(info.maxlon[tsbox])-360*(info.maxlon[tsbox] GT 180))

      smoothscale = (( (info.SHORTCUT/4) /2)*2+1)>1 ;; has to be odd, >1

      ACE_INTERANNUAL, pInfo, smoothscale, dummystr, OUTFILENAME=outfilename

      ; ACE_INTERANNUAL puts data into the info structure
      ; pointed at by pInfo, so we must retrieve it again to pass
      ; the current info structure to the routines below
      pInfo = GET_PINFO(event)
      info = *pInfo

   ENDIF

   info.interannflag = 0 ;; default to no interannual part next time
   ace_log, pInfo, 'Interannual graphing: OFF'
ENDIF

;IF ( (*pInfo).interactive EQ 1 ) THEN BEGIN
;   tb_freeze = WIDGET_INFO(info.widgets.tlb, FIND_BY_UNAME='tb_freeze')
;   WIDGET_CONTROL, tb_freeze, SENSITIVE=1, TOOLTIP='Freeze Contours'
;ENDIF

info.drawmap = 1
info.drawts = 1
info.Anim = 0
IF (N_ELEMENTS(levels) NE 0) THEN info.levels = levels

; Put info back into the pointer.
*pInfo = info

ace_log, pInfo, 'ACE_DRAW took: ', SYSTIME(1) - t1

END
