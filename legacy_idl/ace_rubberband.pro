;;;;;;;;;;;RUBBERBAND
;;;;;;;;;;;The best way to resize lat and lon boxes(so far)
PRO rubber, event

   dontplot = 0

   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   info = *pInfo

   ; Make sure we've got data loaded
   IF ~PTR_VALID((*pInfo).pData_wf) THEN RETURN
   
   lon = (*(info.pData_wf)).lon
   lat = (*(info.pData_wf)).lat

   info.dx = MEAN(ABS(DERIV(lon)))
   info.dy = MEAN(ABS(DERIV(lat)))

   ; Only draw the rubberband box with the left mouse button
   IF ( (event.TYPE EQ 2) || $
        (event.PRESS EQ 1) || $
        (event.RELEASE EQ 1) ) THEN BEGIN

      IF (event.type EQ 0) THEN BEGIN      ; Button press event
         info.x1 = FLOAT(event.x)/info.xmap ;;; normalized coords
         info.y1 = FLOAT(event.y)/info.ymap
         info.reset = 1
         dontplot = 1
         info.dntplt = 1
         rebox = 0
      ENDIF

      IF (event.type EQ 1) THEN BEGIN      ; Button release event

         info.x2 = FLOAT(event.x)/info.xmap ;;; normalized location in window
         info.y2 = FLOAT(event.y)/info.ymap

         col = !D.N_COLORS -1
         xmin = MIN([info.x1, info.x2]) & ymin = MIN([info.y1, info.y2])
         xmax = MAX([info.x1, info.x2]) & ymax = MAX([info.y1, info.y2])

         IF info.dntplt NE 1 THEN BEGIN  ;;;; plot box on window
            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORM, $  
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY                   ;Decwindow bug
         ENDIF

         DEVICE,SET_GRAPHICS = 3

         rebox = 1
         info.reset = 0

      ENDIF

      IF (event.type EQ 2) THEN BEGIN    ; Motion event

         IF (info.reset EQ 1) THEN BEGIN
            col = !D.N_COLORS -1
            xmin = MIN([info.x1, info.motx]) & ymin = MIN([info.y1, info.moty])
            xmax = MAX([info.x1, info.motx]) & ymax = MAX([info.y1, info.moty])

            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORMAL, $
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY                   ;Decwindow bug
         ENDIF

         info.motx = FLOAT(event.x)/info.xmap
         info.moty = FLOAT(event.y)/info.ymap

         rebox = 0
         info.dntplt = 0

      ENDIF ;; motion event

      IF info.reset EQ 1 THEN BEGIN

         DEVICE,  SET_GRAPHICS = 6
         col = !D.N_COLORS -1

         ; Set the drawable.
         win = GET_DRAWABLE_IDX(info.widgets.maptlb)
         IF (win GT 0) THEN BEGIN
            WSET, win
         ENDIF ELSE BEGIN
            ace_log, pInfo, 'Failed to get drawable. Error code: ', win
         ENDELSE

         xmin = MIN([info.x1, info.motx]) & ymin = MIN([info.y1, info.moty])
         xmax = MAX([info.x1, info.motx]) & ymax = MAX([info.y1, info.moty])

         IF dontplot EQ 0 THEN BEGIN
            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORMAL, $
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY
         ENDIF

      ENDIF

      IF (rebox EQ 1) THEN BEGIN

         dumlon = lon - info.lonshift
         x3 = (MIN([info.x1,info.x2]))
         x4 = (MAX([info.x1,info.x2]))

;;; Compute the lat and lon from x1 x2 y1 y2

         IF (info.y1 LT (.93) AND info.y1 GE 0.15) AND $
            (info.x1 LT .95 AND info.x1 GE .05) THEN BEGIN

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

;;;; Zooming: disallow if region is too small. 
            min_y=(MIN([info.y1,info.y2])-0.15)* $
               (info.maxlat[zoombox]-info.minlat[zoombox])/0.78 + $
               info.minlat[zoombox] >info.minlat[zoombox] <info.maxlat[zoombox]
            max_y=(MAX([info.y1,info.y2])-0.15)* $
               (info.maxlat[zoombox]-info.minlat[zoombox])/0.78 + $
               info.minlat[zoombox] >info.minlat[zoombox] <info.maxlat[zoombox]
            min_x=((x3-.05)*(info.maxlon[zoombox]-info.minlon[zoombox])/.9 + $
               info.minlon[zoombox] >info.minlon[zoombox] <info.maxlon[zoombox] ) MOD 360
            max_x=((x4-.05)*(info.maxlon[zoombox]-info.minlon[zoombox])/.9 + $
               info.minlon[zoombox] >info.minlon[zoombox] <info.maxlon[zoombox] ) MOD 360

            IF ((ABS(max_y-min_y)) LT 5 OR (ABS(max_x-min_x)) LT 5) AND $
               info.zoombox EQ 1 THEN BEGIN

               text = ['Zoom Box too small.', $
                       'Must be 5deg x 5deg minimum.', $
                       'Try again.']
               void = DIALOG_MESSAGE(text, $
                  DIALOG_PARENT=(*pInfo).widgets.tlb)

            ENDIF ELSE BEGIN

               ;;; Mop up to info.dx/DY (2.5 degree?) resolution
               info.minlon[info.zoombox] = MIN(dumlon) + info.dx* $
                  FIX( (min_x-MIN(dumlon)-info.dx/2.)/info.dx ) +info.dx/2. >(-180)
               info.maxlon[info.zoombox] = MIN(dumlon) + info.dx* $
                  FIX( (max_x-MIN(dumlon)-info.dx/2.)/info.dx ) +3*info.dx/2. <360
               info.minlat[info.zoombox] = MIN(lat) + info.DY* $
                  FIX( (min_y-MIN(lat)-info.DY/2.)/info.DY ) +info.DY/2. > (-85)
               info.maxlat[info.zoombox] = MIN(lat) + info.DY* $
                  FIX( (max_y-MIN(lat)-info.DY/2.)/info.DY ) +3*info.DY/2. <85
               ace_log, pInfo, 'Time series box redefined'
               DEVICE, /CURSOR_CROSSHAIR ; This undoes the work of zoom_cursor

    ; Don't automatically redraw the TS window if the
    ; rubberband box hasn't changed.
               info.drawts = 1

     ;; No boxes across lon = 0/360 ---- 
     ;; implement +180 LONSHIFT someday

               IF (info.maxlon[info.zoombox] LT info.minlon[info.zoombox]) THEN $
                  info.maxlon[info.zoombox] = MAX(dumlon) + info.dx/2.

               IF info.zoombox EQ 1 THEN info.zoombox = 0

            ENDELSE
    ; Undo the zoom cursor, if we've go it.
            DEVICE, /CURSOR_CROSSHAIR

         ENDIF

      ENDIF

      IF info.y1 GE .04 AND info.y1 LE .058 AND info.x1 GE .1 AND $
         info.x1 LE .9  AND event.type EQ 0 THEN BEGIN

         FREEZE_CONTOURS, event

      ENDIF

   ENDIF ELSE BEGIN ; Done with rubberband box draw
      ; Context menu stuff goes here
      IF (event.RELEASE EQ 4) THEN BEGIN
         cID = WIDGET_INFO(event.id, FIND_BY_UNAME='context')
         WIDGET_DISPLAYCONTEXTMENU, event.id, event.x, event.y, cID
      ENDIF

   ENDELSE

   ; Report selection and map extent in a nice format
   IF (event.type EQ 1) THEN BEGIN

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

      latrange = str(info.minlat[tsbox], F=2)+'-'+str(info.maxlat[tsbox], F=2)
      lonrange = str(info.minlon[tsbox], F=2)+'-'+str(info.maxlon[tsbox], F=2)
      ace_log, pInfo, 'Selected area: '+latrange+' lat, '+lonrange+' lon'
      latrange = str(info.minlat[zoombox], F=2)+'-'+str(info.maxlat[zoombox], F=2)
      lonrange = str(info.minlon[zoombox], F=2)+'-'+str(info.maxlon[zoombox], F=2)
      ace_log, pInfo, 'Map extent:    '+latrange+' lat, '+lonrange+' lon'
   ENDIF

   *pInfo = info 

   ; If autoredraw, on button release, call draw
   IF ((event.type EQ 1) && $
       (event.RELEASE EQ 1) && $
       (info.prefs.autoredraw EQ 1) )THEN BEGIN
      IF PTR_VALID(info.pData_wf) THEN ACE_DRAW, event
   ENDIF

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;;;;;;RUBBERBAND THE TIMESERIES
;;;;;;;;;;;;;;;;;;;;;;;;
PRO rubberts, event

   dontplot2 = 0

   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   info = *pInfo
   info.drawts = 1
   
   ; Only draw the rubberband box with the left mouse button
   IF ( (event.TYPE EQ 2) || $
        (event.PRESS EQ 1) || $
        (event.RELEASE EQ 1) ) THEN BEGIN

      IF (event.type EQ 0) THEN BEGIN      ; Button press event
         info.x1 = FLOAT(event.x)/info.xts
         info.y1 = FLOAT(event.y)/info.yts
         info.reset = 1
         rebox = 0
         dontplot2 = 1
         info.dntplt2 = 1
      ENDIF

      IF (event.type EQ 1) THEN BEGIN      ; Button release event
         info.x2 = FLOAT(event.x)/info.xts
         info.y2 = FLOAT(event.y)/info.yts
         info.reset = 0
         col = !D.N_COLORS -1
         xmin = MIN([info.x1, info.x2]) & ymin = MIN([info.y1, info.y2])
         xmax = MAX([info.x1, info.x2]) & ymax = MAX([info.y1, info.y2])
         IF (info.dntplt2 NE 1) THEN BEGIN
            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORMAL, $
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY                   ;Decwindow bug
         ENDIF

         DEVICE, SET_GRAPHICS = 3
         rebox = 1
      ENDIF

      IF (event.type EQ 2) THEN BEGIN    ; Motion event
         
         IF info.reset EQ 1 THEN BEGIN
            col = !D.N_COLORS -1
            xmin = MIN([info.x1, info.motx]) & ymin = MIN([info.y1, info.moty])
            xmax = MAX([info.x1, info.motx]) & ymax = MAX([info.y1, info.moty])

            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORMAL, $
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY                   ;Decwindow bug

         ENDIF
         info.motx = FLOAT(event.x)/info.xts
         info.moty = FLOAT(event.y)/info.yts
         rebox = 0
         info.dntplt2 = 0
      ENDIF

      IF (info.reset EQ 1) THEN BEGIN

         DEVICE,  SET_GRAPHICS = 6
         col = !D.N_COLORS -1

         ; Set the drawable.
         win = GET_DRAWABLE_IDX(info.widgets.tstlb)
         IF (win GT 0) THEN BEGIN
            WSET, win
         ENDIF ELSE BEGIN
            ace_log, pInfo, 'Failed to get drawable. Error code: ', win
         ENDELSE

         xmin = MIN([info.x1, info.motx]) & ymin = MIN([info.y1, info.moty])
         xmax = MAX([info.x1, info.motx]) & ymax = MAX([info.y1, info.moty])

         IF dontplot2 EQ 0 THEN BEGIN
            PLOTS, $
               [xmin, xmax, xmax, xmin, xmin], $
               [ymin, ymin, ymax, ymax, ymin], $
               /NORMAL, $
               COLOR = col, $
               THICK = 1, $
               LINESTYLE = 0
            EMPTY
         ENDIF

      ENDIF

      IF (rebox EQ 1) THEN BEGIN        ;;;;;;;redefining dates

         x3 = (MIN([info.x1,info.x2]));*info.xts
         x4 = (MAX([info.x1,info.x2]));*info.xts
         x3 = FIX(((x3-.12)*365)/.86)
         x4 = FIX(((x4-.12)*365)/.86)

         IF x3 LT 0 THEN x3 =0
         IF x4 LT 0 THEN x4 =0
         IF x3 GT 364 THEN x3 =364
         IF x4 GT 364 THEN x4 =364
         info.dates[0] = MEAN([x3,x4])
         info.dates[1] = ABS(x4-x3)
         info.newdates[0] = info.dates[0]-3*info.dates[1]/2
         info.newdates[1] = info.dates[0]+3*info.dates[1]/2
         IF info.newdates[0] GT 364 THEN info.newdates[0] = 364
         IF info.newdates[1] GT 364 THEN info.newdates[1] = 364
         IF info.newdates[0] LT 0 THEN info.newdates[0] = 0
         IF info.newdates[1] LT 0 THEN info.newdates[1] = 0

;;; Updated date naming convention BEM 2009
         info.anim_begin_date = info.newdates[0]
         info.anim_end_date = info.newdates[1]
         info.firstday = x3 & info.lastday = x4
         info.central_date = info.dates[0]
         info.date_range  = info.dates[1]

;;; Back to ugly but working old code
         dummy1 = info.firstday & dummy2 = info.lastday
         dummy3 = info.newdates
         IF info.timeshift EQ 182 THEN BEGIN
            dummy3 = dummy3+182
            dummy1 = dummy1+182 & dummy2 = dummy2+182
            IF dummy1 GT 364 THEN dummy1 = dummy1-365
            IF dummy2 GT 364 THEN dummy2 = dummy2-365
         ENDIF

         IF dummy3[0] GT 364 THEN dummy3[0] = dummy3[0]-365
         IF dummy3[1] GT 364 THEN dummy3[1] = dummy3[1]-365

         ; Report selected dates in a nice format
         months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', $
                       'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec']
         CALDAT, JULDAY(1, dummy1, 1900, 0, 0, 0), m1, d1
         CALDAT, JULDAY(1, dummy2, 1900, 0, 0, 0), m2, d2
         CALDAT, JULDAY(1, dummy3[0], 1900, 0, 0, 0), m3, d3
         CALDAT, JULDAY(1, dummy3[1], 1900, 0, 0, 0), m4, d4
         date1 = months[m1]+STR(d1)+' (day '+STR(dummy1)+')'
         date2 = months[m2]+STR(d2)+' (day '+STR(dummy2)+')'
         date3 = months[m3]+STR(d3)+' (day '+STR(dummy3[0])+')'
         date4 = months[m4]+STR(d4)+' (day '+STR(dummy3[1])+')'
         ace_log, pInfo, 'Selected date range: ', date1, ' - ', date2
         ace_log, pInfo, 'Padded date range:   ', date3, ' - ',  date4
      ENDIF

   ENDIF ELSE BEGIN ; Done with rubberband box draw
      ; Context menu stuff goes here
      IF (event.RELEASE EQ 4) THEN BEGIN
         cID = WIDGET_INFO(event.id, FIND_BY_UNAME='context')
         WIDGET_DISPLAYCONTEXTMENU, event.id, event.x, event.y, cID
      ENDIF
   ENDELSE

   *pInfo = info 

   ; If autoredraw, on button release, call draw
   IF ((event.type EQ 1) && $
       (event.RELEASE EQ 1) && $
       (info.prefs.autoredraw EQ 1) )THEN BEGIN
      IF PTR_VALID(info.pData_wf) THEN ACE_DRAW, event
   ENDIF
   ;(*pInfo).drawmap = 1
   (*pInfo).drawts = 1

END

PRO ace_rubberband
   ; Dummy procedure to get all of the above compiled
   COMPILE_OPT hidden
END
