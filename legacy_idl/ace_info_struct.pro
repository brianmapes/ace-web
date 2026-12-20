FUNCTION ace_info_struct, pathdir
; This routine just defines the default 'info' structure
; for ACE.  This structure contains data (or pointers to data)
; used each time a window is drawn.

COMPILE_OPT hidden
ON_ERROR, 2

ace_version='2'

; Set the base name of the default dataset here.
; Various suffixes (.sav, .day.ltm.nc, .interann.nc)
; will be appended below.
default_dataset='uwnd.200.NCEP'

; First, define a structure that will contain all of the
; widget state info we need to hold on to. Initialize all
; widget IDs to -1.

widgets = { $
           eoftlb:-1L, $                  ; EOF window ID
           inttlb:-1L, $                  ; interannual window ID
           lltimetlb:-1L, $               ; lat-time/lon-time window ID
           logwin:-1L, $                 ; ID of log viewer text widget
           maptlb:-1L, $                  ; map window ID (now = tlb)
           mapdraw:-1L, $                 ; map window draw widget ID
           tlb:-1L, $                     ; Top-level base ID
           tstlb:-1L $                    ; TS window ID
          }

; Read the preferences file, which is stored in the user's
; $HOME directory. If the file doesn't exist, create it from
; the default prefs file.
userhome = GETENV('HOME')
IF ((!VERSION.OS_FAMILY EQ 'Windows') && (userhome EQ '')) THEN $
   userhome = GETENV('USERPROFILE')

preffile = userhome+PATH_SEP()+'.ace'+ace_version+'prefs'
defaultpreffile = pathdir+PATH_SEP()+'resource'+PATH_SEP()+'ace_default.prefs'

IF (FILE_TEST(preffile) EQ 1) THEN BEGIN
   prefs = get_prefs(preffile)
   defaultprefs = get_prefs(defaultpreffile)
   ; Make sure all of the required fields are present. If a
   ; field is missing, populate it from defaultprefs
   default_names=TAG_NAMES(defaultprefs)
   FOR i=0, N_ELEMENTS(default_names)-1 DO BEGIN
      IF ( WHERE(default_names[i] EQ TAG_NAMES(prefs)) EQ -1) THEN $
         prefs=CREATE_STRUCT(prefs, default_names[i], defaultprefs.(i))
   ENDFOR
ENDIF ELSE BEGIN
   prefs = get_prefs(defaultpreffile)
ENDELSE

; Figure out where the data is. First check the prefs. If the
; data directory specified there does not exist, assume it is
; in the ACE directory.
IF (FILE_TEST(prefs.datadir, /DIRECTORY) EQ 1) THEN BEGIN
   datadir = prefs.datadir
ENDIF ELSE BEGIN
   datadir = pathdir+PATH_SEP()+'data'
   prefs.datadir = datadir
ENDELSE
       
IF (FILE_TEST(prefs.interanndir, /DIRECTORY) EQ 1) THEN BEGIN
   interanndir = prefs.interanndir
ENDIF ELSE BEGIN
   interanndir = pathdir+PATH_SEP()+'interann'
   prefs.interanndir = interanndir
ENDELSE
       
; Now build the actual info structure.
info={ace_version:ace_version, $
      Anim:0 ,$
      counter1:1, $
      counter2:1, $
      countryflag:0, $
      datadir:datadir, $
      dataset:'NCEP', $
      dataset_changed:1, $
;;;; HANDLE DATE RANGE more sensibly BEM 2009
;;;; But keep prior structures for backward compatibility
      ; dates[0] = fix( (minmonth+maxmonth)/2.*30.25 +15 ) ;; central day
      ; dates[1] = (LONGCUT + SHORTCUT)/4 ;; 1/2 the average period = SPAN
      dates:[181,41], $ ;;; central day and width of selected time period      
      ; firstday=(dates[0]-((dates[1])/2))
      ; secondday=(dates[0]+((dates[1])/2))
;;; Now the anim_begin_date and anim_end_dates (a triple wide time
;;; interval centered on central_date
      ; newdates= [(dates[0]-3*dates[1]/2), (dates[0]+3*dates[1]/2)]
;      newdates:[120,242], $
      device:!D.NAME, $
      dntplt2:0, $
      dntplt:0, $
      drawmap:1, $
      drawts:1, $
      dt:1, $
      dummystring2:STRARR(1), $
      dummystring:STRARR(1), $
      dx:2.5, $
      dy:2.5, $
      firstday:161, $
      freeze_chrones:0, $ ;; freeze the isochrone saturation for the next plot
      freeze_clevels:0, $ ;; freeze the contour levels for the next plot
      global:1, $
      gridindex:0, $
      highflag1:0, $
      highflag2:0, $
      highflag3:0, $
      image_eof:0, $
      image_int:0, $
      image_llt:0, $
      image_map:0, $
      image_ts:0, $
      increment:3, $  ;;for dates adjustments
      interactive:1, $ ; Are we in batch mode or UI mode?
      interanndir:interanndir, $
      interannfile:interanndir+PATH_SEP()+default_dataset+'.interann.nc', $
      interannflag:0, $
      level:'200', $
      levelpres:0, $
      levels:FINDGEN(21), $
      logtext:PTR_NEW(['ACE Session Log: '+SYSTIME(), '']), $
      longcut:140, $
      longstring:'', $
      lonshift:0, $   ; start off with longitude not shifted (0-360 lons)
      maxamp:20, $
      maxlat:[45.+2.5,  85.+2.5], $
      maxlon:[-80.+2.5, 177.5+2.5], $
      maxmonth:11, $
      minlat:[45.-2.5, -85.-2.5], $
      minlon:[-80.-2.5, -180.], $
      minmonth:0, $
      motx:0., $
      moty:0., $
      mydata:0, $
      ; newdates= [(dates[0]-3*dates[1]/2), (dates[0]+3*dates[1]/2)]
      newdates:[120,242], $
      nlats:73, $
      nlons:144, $
      outfilename:'', $  ; This should remain an empty string.
      pathdir:pathdir, $
      pData_cf:PTR_NEW(), $
      pData_lts:PTR_NEW(), $
      pData_wf:PTR_NEW(), $
      pData_wind:PTR_NEW(), $
      peaktype:2, $ ;; 0=rising; 1=peak; 2=falling; 3=dip
      peaktypestr:['fall','peak','rise','min'], $
      ; plot_type: 0=npeaks; 1-4 = ann&semi/ amp&phase; 5=isochrones;
      ;            6=mean; 7=anom, 8 = standardized anom in SPAN+14d window
      plot_type:6, $
      plot_typestr:['npeaks','S1a','S1p','S2a','s2p','chron', $
                    'mean','anom','norm_anom'], $
      posit:[.05,0.15,.95,.93], $ ;; main plot position on window
      posit2:[.1,.04,.9,.058], $  ;; color bar position
      preffile:preffile, $ ; Name of the user's preferences file
      prefs:prefs, $ ; This structure holds general ACE preferences
      psflag:0, $
      ps_eof:0, $
      ps_int:0, $
      ps_llt:0, $
      ps_map:0, $
      ps_ts:0, $
      remove_semiannual:1, $
      resourcedir:pathdir+PATH_SEP()+'resource', $
      reset:0, $
      reset_map_limits:1, $
      riverflag:0, $
      secondday:201, $
      seeimagpeaks:1, $
      seerealpeaks:1, $
      shortcut:25, $
      shortstring:'', $
      siglevel:'.99', $
      smoothts:0, $
      stateflag:0, $
      timelabel:'1968-96', $
      timeshift:0, $
      tsimage:0, $
      update_grid:0, $
      var:'', $
      varstr:'', $
      wavefile:datadir+PATH_SEP()+default_dataset+'.sav', $
      widgets:widgets, $ ; This structure holds widget info
      windflag:0, $
      x1:0., $
      x2:0., $
      xmap:prefs.mapwin_xsize, $ 
      xts:prefs.tswin_xsize, $ 
      y1:0., $
      y2:0., $
      yearfile:datadir+PATH_SEP()+default_dataset+'.day.ltm.nc', $
      ymap:prefs.mapwin_ysize, $ 
      yts:prefs.tswin_ysize, $ 
      zoombox:0, $
      zoomed:0, $

;;;; Tack these on the end in case order matters
;;;; CENTRAL DAY AND DATE_RANGE instead of dates[2]
      central_date:181, $ ;;; 181 = July 1
      lastday:201, $      ;;; secondday, renamed. firstday is kept
      date_range:41, $    ;;; 41 days
;;; clarify wider (animation) date range too
      anim_begin_date:120, $
      anim_end_date:242, $
;;; BEM 2009: display (or not) HF line on time series plot
      show_HF_line_on_timeseries:1 $

     }

  ; If we've got a valid dataset saved in the preferences,
  ; load it into the info structure.
  IF FILE_TEST(prefs.yearfile) && FILE_TEST(prefs.wavefile) THEN BEGIN
     info.yearfile=prefs.yearfile
     info.wavefile=prefs.wavefile
  ENDIF
  
  ; Make sure output directory is writable
  IF (prefs.outputdir EQ '') THEN $
     prefs.outputdir = pathdir+PATH_SEP()+'output'
  IF ( (FILE_TEST(prefs.outputdir, /DIRECTORY) EQ 0) || $
       (FILE_TEST(prefs.outputdir, /WRITE) EQ 0) ) THEN BEGIN
     info.prefs.outputdir = userhome
  ENDIF

RETURN, info

END
