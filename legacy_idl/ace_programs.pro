;;; This is a collection OF programs to implement button actions

;;;;;;QUITTING
PRO ace_quit, event
   pInfo = GET_PINFO(event)
   WIDGET_CONTROL, /HOURGLASS
   WRITE_PREFS, pInfo            ;;; write prefs file when quitting
   free_pinfo_pointers, pInfo
   WAIT, 0.2  ; Give IDL time to clean up. Prevents X protocol errors on Linux.
   WIDGET_CONTROL, event.top, /DESTROY
   ace_log, pInfo, 'Goodbye'
END

PRO free_pinfo_pointers, pInfo
   ; There used to be more here, but it is no longer needed.
   ; Leave routine in place in case there is more to clean up.
   PTR_FREE, pInfo
END

; Load up a new ACE session
PRO ace_new, event
   pInfo = GET_PINFO(event)
   info = *pInfo
   ace, INFO = info
END

PRO ace_help, event
   pInfo = GET_PINFO(event)
   uname = WIDGET_INFO(event.id, /UNAME)

   CASE uname OF
      'ace_help':BEGIN
         book = (*pInfo).resourcedir+PATH_SEP()+'ace.html'
         ONLINE_HELP, BOOK=book, /FULL_PATH
         END
      'ace_about':BEGIN
         text = ['ACE 2.0 beta', $
                 'Copyright 2006 Brian Mapes, University of Miami.', $
                 'All rights reserved.', $
                 '', $
                 'Using IDL from: '+STRTRIM(STRING(!DIR),2)]
         void = DIALOG_MESSAGE(text, $
            TITLE='Annual Cycle Explorer', $
            /INFO)
         END
      ELSE:
   ENDCASE

END

PRO ace_show_log, event

   pInfo = GET_PINFO(event)
   XDISPLAYFILE, '', $
      /EDITABLE, $
      DONE='Done', $
      GROUP=(*pInfo).widgets.tlb, $
      TITLE='ACE Log', $
      HEIGHT=24, $
      WTEXT=logwin
   WIDGET_CONTROL, logwin, SET_VALUE=(*(*pInfo).logtext)
   (*pInfo).widgets.logwin = logwin

END

PRO reset_map_defaults, event
   pInfo = GET_PINFO(event)

   ; Reset default values.
   (*pInfo).countryflag = 0
   (*pInfo).stateflag = 0
   (*pInfo).riverflag = 0
   (*pInfo).windflag = 0
   (*pInfo).plot_type = 6
   (*pInfo).peaktype = 2
   (*pInfo).smoothts = 0
   (*pInfo).siglevel = '.99'

   set_button_states, event

   drawts = (*pInfo).drawts
   drawmap = (*pInfo).drawmap
   (*pInfo).drawts = 1
   (*pInfo).drawmap = 1
   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
   (*pInfo).drawmap = drawmap
   (*pInfo).drawts = drawts

END

FUNCTION map_midpoint, minlat, minlon, maxlat, maxlon

IF minlat GT maxlat THEN $
   void = DIALOG_MESSAGE('Minlat must be less than Maxlat')

IF (maxlat GT 0) THEN BEGIN
   IF (minlat GE 0) THEN BEGIN
      latrange = maxlat - minlat
   ENDIF ELSE BEGIN
      latrange = maxlat + ABS(minlat)
   ENDELSE
ENDIF ELSE BEGIN
   IF (minlat GE 0) THEN BEGIN
      ; can't get here
   ENDIF ELSE BEGIN
      latrange = ABS(minlat) - ABS(maxlat)
   ENDELSE
ENDELSE

IF minlon GT maxlon THEN $
   void = DIALOG_MESSAGE('Minlon must be less than Maxlon')

IF (maxlon GT 0) THEN BEGIN
   IF (minlon GE 0) THEN BEGIN
      lonrange = maxlon - minlon
   ENDIF ELSE BEGIN
      lonrange = maxlon + ABS(minlon)
   ENDELSE
ENDIF ELSE BEGIN
   IF (minlon GE 0) THEN BEGIN
      ; can't get here
   ENDIF ELSE BEGIN
      lonrange = ABS(minlon) - ABS(maxlon)
   ENDELSE
ENDELSE

latmid = minlat + latrange/2
lonmid = minlon + lonrange/2

RETURN, [latmid, lonmid]

END

PRO ace_map_draw, event

   pInfo = GET_PINFO(event)

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      drawmap = (*pInfo).drawmap
      drawts  = (*pInfo).drawts
      (*pInfo).drawmap = 1
      (*pInfo).drawts = 1
      IF PTR_VALID((*pInfo).pData_wf) THEN ACE_DRAW, event
      (*pInfo).drawmap = drawmap
      (*pInfo).drawts = drawts
   ENDIF

END

FUNCTION make_output_filename, pInfo

   info = *pInfo

   ; Create a filename to use with output files (image or PS)

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

   outfilename = info.var+'.'+info.level+'.'+ $
      str(FIX(info.minlat[tsbox]))+'-'+ $
      str(FIX(info.maxlat[tsbox]))+'.'+ $
      str(FIX(info.minlon[tsbox]))+'-'+ $
      str(FIX(info.maxlon[tsbox]))+'.'+ $
      info.dataset+'.'+ $
      info.plot_typestr(info.plot_type)
   IF (info.plot_typestr(info.plot_type) EQ 'chrons') THEN $
      outfilename =  outfilename+'.'+info.peaktypestr(info.peaktype)
   IF (info.plot_type ge 5) THEN $
      outfilename = outfilename+'.'+ $
         str(info.central_date)+'.'+ $
         str(info.date_range)

   IF (STRMID(info.prefs.outputdir, 0, 1, /REVERSE) NE PATH_SEP()) THEN $
      info.prefs.outputdir = info.prefs.outputdir+PATH_SEP()

   outfilename = info.prefs.outputdir+outfilename

   RETURN, outfilename

END

;;;; Context menus for draw windows
PRO plotcontext, event

   pInfo = GET_PINFO(event)

   WIDGET_CONTROL, event.id, GET_UVALUE=wintype
   uname = WIDGET_INFO(event.id, /UNAME)

   drawts = (*pInfo).drawts
   drawmap = (*pInfo).drawmap
   (*pInfo).drawts = 1
   (*pInfo).drawmap = 0

   IF (uname EQ 'exportIMG') THEN BEGIN

      CASE wintype OF
         'eofwin':(*pInfo).image_eof = 1
         'intwin':BEGIN
            (*pInfo).image_int = 1
            plot_interannual, event
            END
         'lltwin':(*pInfo).image_llt = 1
         'tswin':(*pInfo).image_ts = 1
         'mapwin':BEGIN
            (*pInfo).image_map = 1
            (*pInfo).drawmap = 1
            END
         'all':BEGIN
            (*pInfo).drawmap = 1
            (*pInfo).image_eof = 1
            ;(*pInfo).image_int = 1
            (*pInfo).image_llt = 1
            (*pInfo).image_map = 1
            (*pInfo).image_ts = 1
            (*pInfo).interactive = 0

            ofilename = DIALOG_PICKFILE(/WRITE, $
               PATH=(*pInfo).prefs.outputdir, $
               FILE=MAKE_OUTPUT_FILENAME(pInfo), $
               DIALOG_PARENT=(*pInfo).widgets.tlb)
            IF (ofilename NE '') THEN BEGIN
               writedir = FILE_DIRNAME(ofilename)
               IF FILE_TEST(writedir, /DIRECTORY) && $
                  FILE_TEST(writedir, /WRITE) THEN BEGIN
                  (*pInfo).outfilename = ofilename
               ENDIF ELSE BEGIN
                  text = ['The directory you chose:', '', $
                          writedir, '', $
                          'does not exist, or you do not have',$
                          'permission to write files there.', '', $
                          'Please select another directory.']
                  void = DIALOG_MESSAGE(text, /WARNING)
                  (*pInfo).outfilename = ''
               ENDELSE
            ENDIF ELSE BEGIN
               RETURN
            ENDELSE

            END
      ENDCASE

   ENDIF

   IF (uname EQ 'exportPS') THEN BEGIN
      (*pInfo).psflag = 1

      CASE wintype OF
         'intwin':BEGIN
            (*pInfo).ps_int = 1
            plot_interannual, event
            END
         ELSE: BEGIN
            (*pInfo).drawmap = 1
            (*pInfo).ps_eof = 1
            (*pInfo).ps_llt = 1
            (*pInfo).ps_map = 1
            (*pInfo).ps_ts = 1
            END
      ENDCASE

   ENDIF

   ; Export the images. If we're dong the Interannual signals,
   ; don't call draw here, since it's called in plot_interannual.
   IF ( PTR_VALID((*pInfo).pData_wf) && $
        (*pInfo).ps_int EQ 0) THEN ACE_DRAW, event

   ; Reset flags.
   (*pInfo).ps_eof = 0
   (*pInfo).ps_int = 0
   (*pInfo).ps_llt = 0
   (*pInfo).ps_map = 0
   (*pInfo).ps_ts = 0
   (*pInfo).image_eof = 0
   (*pInfo).image_int = 0
   (*pInfo).image_llt = 0
   (*pInfo).image_map = 0
   (*pInfo).image_ts = 0
   (*pInfo).psflag = 0
   (*pInfo).drawts = drawts
   (*pInfo).drawmap = drawmap
   ;(*pInfo).interactive = 1

END

;;;; Export NetCDF file of Data_lts structure
PRO exportNetCDF, event

   pInfo = GET_PINFO(event)

   ; Get a file to write data into
   ofilename = DIALOG_PICKFILE(/WRITE, PATH=(*pInfo).prefs.outputdir, $
      FILE='interannual_signals.nc', $
      FILTER='*.nc', DIALOG_PARENT=(*pInfo).widgets.inttlb)
   writedir = FILE_DIRNAME(ofilename)
   IF FILE_TEST(writedir, /DIRECTORY) && $
      FILE_TEST(writedir, /WRITE) THEN BEGIN
      ncFile = ofilename
   ENDIF ELSE BEGIN
      text = ['The directory you chose:', '', $
              writedir, '', $
              'does not exist, or you do not have',$
              'permission to write files there.', '', $
              'Please select another directory.']
      void = DIALOG_MESSAGE(text, /WARNING)
      ncFile = ''
   ENDELSE

   ; Write NetCDF file
   IF PTR_VALID((*pInfo).pData_lts) && (ncFile NE '') THEN BEGIN

      ; Create a new NetCDF file
      id = NCDF_CREATE(ncFile, /CLOBBER)
      NCDF_CONTROL, id, /NOFILL

      ; Define dimensions
      ltsDim = NCDF_DIMDEF(id, 'ltsDim', $
         N_ELEMENTS((*(*pInfo).pData_lts).longts))
      rmtsDim = NCDF_DIMDEF(id, 'rmtsDim', $
         N_ELEMENTS((*(*pInfo).pData_lts).remove_ts))

      ; Define variables
      ltsId  = NCDF_VARDEF(id, 'Long_ts', [ltsDim], /DOUBLE)
      rmtsId = NCDF_VARDEF(id, 'remove_ts', [rmtsDim], /FLOAT)

      ; Define attributes
      NCDF_ATTPUT, id, ltsId, 'Year1', (*(*pInfo).pData_lts).year1, /SHORT
      NCDF_ATTPUT, id, ltsId, 'Year2', (*(*pInfo).pData_lts).year2, /SHORT
      NCDF_ATTPUT, id, ltsId, 'units', (*(*pInfo).pData_lts).units, /CHAR

      ; Put file in data mode:
      NCDF_CONTROL, id, /ENDEF

      ; Insert the data:
      NCDF_VARPUT, id, ltsId,  (*(*pInfo).pData_lts).longts
      NCDF_VARPUT, id, rmtsId, (*(*pInfo).pData_lts).remove_ts

      ; Close the file
      NCDF_CLOSE, id

   ENDIF ELSE BEGIN
      void = DIALOG_MESSAGE(['Invalid interannual data or no output file', $
                             'selected. NetCDF file not created.'])
   ENDELSE

END



;;; Dataset metadata
PRO dataset_metadata, event

   pInfo = GET_PINFO(event)

   XDISPLAYFILE, '', TEXT=(*(*pInfo).pData_cf).metadata, $
      FONT='courier*13', TITLE='NetCDF File Metadata'

END

PRO set_up_postscript, defaultfilename, pInfo

   info = *pInfo

   ofilename = defaultfilename+'.ps'
   ; If we're not in batch mode, give the user the chance to
   ; change the output filename or cancel.
   IF (info.interactive EQ 1) THEN BEGIN
      ofilename = DIALOG_PICKFILE(/WRITE, PATH=info.prefs.outputdir, $
         FILE=FILE_BASENAME(ofilename), FILTER='*.ps', $
         /FIX_FILTER, DIALOG_PARENT=info.widgets.tlb)
      writedir = FILE_DIRNAME(ofilename)
      IF FILE_TEST(writedir, /DIRECTORY) && $
         FILE_TEST(writedir, /WRITE) THEN BEGIN
         file = ofilename
      ENDIF ELSE BEGIN
         text = ['The directory you chose:', '', $
                 writedir, '', $
                 'does not exist, or you do not have',$
                 'permission to write files there.', '', $
                 'Please select another directory.']
         void = DIALOG_MESSAGE(text, /WARNING)
         file = ''
      ENDELSE
   ENDIF ELSE BEGIN
      file = ofilename
   ENDELSE

   IF (file NE '') THEN BEGIN
      !P.FONT = 0
      SET_PLOT, 'PS'
      DEVICE, /COLOR, BITS_PER_PIXEL = 8
      DEVICE, YSIZE = 25, YOFFSET = 2, XSIZE=19, XOFFSET=1, /PORTRAIT
      DEVICE, ENCAPSULATED=0
      DEVICE, /SCHOOLBOOK
      DEVICE, FONT_SIZE = 12
      DEVICE, FILENAME = file
      IF (info.prefs.pscolor EQ 1) THEN BEGIN
         LOADCT, info.prefs.colortable, /SILENT
      ENDIF ELSE BEGIN
         LOADCT, 1, /SILENT
      ENDELSE
   ENDIF ELSE BEGIN
      ; We get here if output file selected by the user is invalid
      ; for some reason.
      info.drawmap = 0
      info.drawts = 0
      info.psflag = 0
      SET_PLOT, info.device
      win = get_drawable_idx(info.widgets.maptlb)
      IF (win GT 0) THEN WSET, win
      *pInfo = info
      !P.MULTI=0
   ENDELSE

END

PRO display_window, event

   pInfo = GET_PINFO(event)
   uname = WIDGET_INFO(event.id, /UNAME)

   CASE uname OF
      'show_ts':wid=(*pInfo).widgets.tstlb
      'show_llt':wid=(*pInfo).widgets.lltimetlb
      'show_eof':wid=(*pInfo).widgets.eoftlb
      'show_interann':wid=(*pInfo).widgets.inttlb
   ENDCASE

   IF (WIDGET_INFO(wid, /VALID)) THEN BEGIN
      WIDGET_CONTROL, wid, GET_UVALUE=state
      IF (state.icon EQ 1) THEN BEGIN
         WIDGET_CONTROL, wid, /SHOW, ICONIFY=0
         state.icon = 0
         WIDGET_CONTROL, wid, SET_UVALUE=state
         WIDGET_CONTROL, state.draw, /INPUT_FOCUS
      ENDIF ELSE BEGIN
         WIDGET_CONTROL, wid, ICONIFY=1
         state.icon = 1
         WIDGET_CONTROL, wid, SET_UVALUE=state
      ENDELSE
   ENDIF ELSE BEGIN
      ; If wid was not valid, create a window here
      CASE uname OF
         'show_ts':BEGIN
            wid=create_window((*pInfo).widgets.tlb, /TSWIN)
            (*pInfo).widgets.tstlb=wid
            END
         'show_llt':BEGIN
            wid=create_window((*pInfo).widgets.tlb, /LLTWIN)
            (*pInfo).widgets.lltimetlb=wid
            END
         'show_eof':BEGIN
            wid=create_window((*pInfo).widgets.tlb, /EOFWIN)
            (*pInfo).widgets.eoftlb=wid
            END
         'show_interann':BEGIN
            wid=create_window((*pInfo).widgets.tlb, /INTWIN)
            (*pInfo).widgets.inttlb=wid
            END
      ENDCASE
      WIDGET_CONTROL, wid, /REALIZE, /SHOW, ICONIFY=0
   ENDELSE

END

;;;;;;;;;;;;;;;;;;;;;;;;;INTERANNUAL
PRO plot_interannual, event
   pInfo = GET_PINFO(event)
   ; Since we call this routine from both a menu and from
   ; the intbase event handler, check to see where the
   ; event came from, and set interannflag accordingly
   ; to prevent recursion.
   ;uname = WIDGET_INFO(event.id, /UNAME)
   ;(*pInfo).interannflag = (uname EQ 'b_plot_int') ? 1 : 0
   (*pInfo).interannflag = 1
   drawmap = (*pInfo).drawmap
;; temporary value of 0 for drawts
   drawts = (*pInfo).drawts
   (*pInfo).drawmap = 0
;; temporary value of 0 for drawts
   (*pInfo).drawts = 0
   IF PTR_VALID((*pInfo).pData_wf) THEN ACE_DRAW, event
   (*pInfo).interannflag = 0
   (*pInfo).drawmap = drawmap
;; restore temporary value of 0 for drawts
   (*pInfo).drawts = drawts
END

; Save the current info structure.
PRO create_ACE_savefile, event

   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   ; Get name of file to save into
   default_filename = (*pInfo).varstr+'.ACE.sav'
   titlestring = 'Select a file to save ACE data into. '
   titlestring = titlestring+'The filename must match *.ACE.sav'
   sessionpath = (*pInfo).pathdir+PATH_SEP()+'session_files'

   sfile = DIALOG_PICKFILE(FILE=default_filename, $
      /WRITE, /OVERWRITE_PROMPT, TITLE=titlestring, $
      PATH=sessionpath, $
      DIALOG_PARENT=(*pInfo).widgets.tlb)

   IF (sfile NE '') THEN BEGIN
      dirinfo = FILE_INFO(FILE_DIRNAME(sfile))
      IF dirInfo.directory && dirInfo.write THEN BEGIN
         ; Everything is okay
      ENDIF ELSE BEGIN
         IF (info.interactive EQ 1) THEN BEGIN
            void = DIALOG_MESSAGE(['The file cannot be written to', $
               'the specified directory. Data not saved.'])
         ENDIF
         RETURN
      ENDELSE
   ENDIF

   IF (STRMATCH(sfile, '*.ACE.sav')) THEN BEGIN
      info = *pInfo
      ; We don't want to save actual data, just the description
      ; of the data, so we remove the pointers to data.
      info.pData_cf   = PTR_NEW()
      info.pData_lts  = PTR_NEW()
      info.pData_wf   = PTR_NEW()
      info.pData_wind = PTR_NEW()
      SAVE, FILE=sfile, info
      ;help, (*pInfo).pData_wf
   ENDIF ELSE BEGIN
      IF (sfile NE '') THEN BEGIN
         void = DIALOG_MESSAGE('The filename must match *.ACE.sav', /INFO)
      ENDIF
   ENDELSE

END

;;; Load a saved dataset
PRO load_ACE_savefile, event, PINFO=pInfo, SAVEFILE=savefile

   IF (N_ELEMENTS(event) NE 0) THEN BEGIN
      ; Retrieve the pInfo structure.
      pInfo = GET_PINFO(event)
   ENDIF ELSE BEGIN
      IF (N_ELEMENTS(pInfo) EQ 0) THEN RETURN
   ENDELSE

   ; Save the Widget ID of the tlb
   tlb = (*pInfo).widgets.tlb

   IF (N_ELEMENTS(savefile) EQ 0) THEN BEGIN
      filter = '*.ACE.sav'
      titletext = 'Choose an ACE.sav file'
      sessionpath = (*pInfo).pathdir+PATH_SEP()+'session_files'
      sfile = DIALOG_PICKFILE(/READ, $
         FILTER=filter, /FIX_FILTER, $
         PATH=sessionpath, $
         TITLE=titletext, DIALOG_PARENT=(*pInfo).widgets.tlb)

      ; Make sure the user didn't override the filter.
      IF (~STRMATCH(sfile, filter)) THEN BEGIN
         IF (sfile NE '') THEN BEGIN
            void = DIALOG_MESSAGE(sfile+' is not an ACE savefile', /INFO)
         ENDIF
         RETURN
      ENDIF
   ENDIF ELSE BEGIN
      ; DD: Need error checking here.
      IF (FILE_TEST(savefile, /READ)) THEN BEGIN
         sfile = savefile
      ENDIF ELSE BEGIN
         RETURN
      ENDELSE
   ENDELSE

   RESTORE, sfile

   ; Here we figure out whether the restored file is a
   ; new-style save file (which contains an info structure)
   ; or an old-style save file (which contains a bunch of
   ; loose variables.

   struct = 0
   IF (N_ELEMENTS(info) GT 0) && (SIZE(info, /TYPE) EQ 8) THEN struct = 1

;;; fill info if it is an old type save file 

   (*pInfo).Anim = (struct) ? info.Anim : Anim
   (*pInfo).dataset = (struct) ? info.dataset : dataset
   (*pInfo).dates = (struct) ? info.dates : dates
   (*pInfo).interannfile = (struct) ? info.interannfile : interannfile
   (*pInfo).level = (struct) ? info.level : level
   (*pInfo).levelpres = (struct) ? info.levelpres : levelpres
   (*pInfo).longcut = (struct) ? info.longcut : longcut
   (*pInfo).lonshift = (struct) ? info.lonshift : lonshift
   (*pInfo).maxlat = (struct) ? info.maxlat : maxlat
   (*pInfo).maxlon = (struct) ? info.maxlon : maxlon
   (*pInfo).maxmonth = (struct) ? info.maxmonth : maxmonth
   (*pInfo).minlat = (struct) ? info.minlat : minlat
   (*pInfo).minlon = (struct) ? info.minlon : minlon
   (*pInfo).minmonth = (struct) ? info.minmonth : minmonth
   (*pInfo).newdates = (struct) ? info.newdates : newdates
   (*pInfo).peaktype = (struct) ? info.peaktype : peaktype
   (*pInfo).plot_type = (struct) ? info.plot_type : plot_type
   (*pInfo).remove_semiannual = (struct) ? info.remove_semiannual : $
      remove_semiannual
   (*pInfo).shortcut = (struct) ? info.shortcut : shortcut
   (*pInfo).siglevel = (struct) ? info.siglevel : siglevel
   (*pInfo).smoothts = (struct) ? info.smoothts : smoothts
   (*pInfo).timeshift = (struct) ? info.timeshift : timeshift
   (*pInfo).var = (struct) ? info.var : var
   (*pInfo).varstr = (struct) ? info.varstr : varstr
   (*pInfo).wavefile = (struct) ? info.wavefile : wavefile
   (*pInfo).windflag = (struct) ? info.windflag : windflag
   (*pInfo).yearfile = (struct) ? info.yearfile : yearfile

   ; Find the wave/yearfile on the current system. The path
   ; stored in the save file will almost always be wrong.
   wavefile = (*pInfo).wavefile
   yearfile = (*pInfo).yearfile

   wfbase = FILE_BASENAME(wavefile)
   wavefile = (*pInfo).prefs.datadir + PATH_SEP() + wfbase
   (*pInfo).wavefile = wavefile

   yfbase = FILE_BASENAME(yearfile)
   yearfile = (*pInfo).prefs.datadir + PATH_SEP() + yfbase
   (*pInfo).yearfile = yearfile


   ; Skip this if we're not interacive.
   IF ((*pInfo).interactive EQ 1) THEN BEGIN
      ; Check to see if we're already zoomed in and adjust the
      ; zoom menu buttons accordingly
      m_zoomout  = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='m_zoomout')
      tb_zoomout = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_zoomout')

      IF ( ( ((*pInfo).minlon)[1] GT -180. ) || $
           ( ((*pInfo).maxlon)[1] LT  178. ) || $
           ( ((*pInfo).minlat)[1] GT  -86. ) || $
           ( ((*pInfo).maxlat)[1] LT   86. ) ) THEN BEGIN
        WIDGET_CONTROL, m_zoomout, SENSITIVE=1
        WIDGET_CONTROL, tb_zoomout, SENSITIVE=1
      ENDIF

   ENDIF

   ; Don't reset the map limits this time
   (*pInfo).reset_map_limits = 0

   ; If we're interactive, really populate the info structure now.
   ; (Otherwise we make more changes to pInfo in ACE_BATCH before
   ; loading the data.)
   IF ((*pInfo).interactive EQ 1) THEN ACE_LOAD_DATA, pInfo

   ; Reset the map limits next time
   (*pInfo).reset_map_limits = 1

END


;;;;;;;;Enter wavelet periods

PRO periods_ui, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   periodstlb = WIDGET_BASE(TITLE = 'Set Wavelet Periods', $
      TLB_FRAME_ATTR = 3, $
      MODAL = 1, $
      GROUP_LEADER = (*pInfo).widgets.tlb, $
      COLUMN = 1)
   line1 = WIDGET_BASE(periodstlb, ROW = 1)
   l = WIDGET_LABEL(line1, VALUE = 'Enter the Lower Limit:', /ALIGN_CENTER)
   per_ll = WIDGET_TEXT(line1, $
      /ALL_EVENTS, $
      /KBRD_FOCUS_EVENTS, $
      /EDITABLE, $
      XSIZE = 3, $
      VALUE = STRTRIM(STRING((*pInfo).shortcut), 2), $
      UNAME = 'per_ll', $
      EVENT_PRO = 'periods_handler')
   l1 = WIDGET_LABEL(line1, VALUE = ' days', /ALIGN_RIGHT)

   line2 = WIDGET_BASE(periodstlb, ROW = 1)
   l = WIDGET_LABEL(line2, VALUE = 'Enter the Upper Limit:', /ALIGN_CENTER)
   per_ul = WIDGET_TEXT(line2, $
      /ALL_EVENTS, $
      /KBRD_FOCUS_EVENTS, $
      /EDITABLE, $
      XSIZE = 3, $
      VALUE = STRTRIM(STRING((*pInfo).longcut), 2), $
      UNAME = 'per_ul', $
      EVENT_PRO = 'periods_handler')
   l2 = WIDGET_LABEL(line2, VALUE = ' days', /ALIGN_RIGHT)

   line3 = WIDGET_BASE(periodstlb, ROW = 1, /ALIGN_RIGHT)
   slb = WIDGET_BUTTON(line3, VALUE = 'Set Limits', $
      /TRACKING_EVENTS, $
      UNAME = 'per_set', $
      EVENT_PRO = 'periods_handler')
   cb = WIDGET_BUTTON(line3, VALUE='Cancel', $
      /TRACKING_EVENTS, $
      UNAME = 'per_cancel', $
      EVENT_PRO = 'periods_handler')
   slGeom = WIDGET_INFO(slb, /GEOMETRY)
   WIDGET_CONTROL, cb, XSIZE=slGeom.XSIZE

   per_info = {tlb:(*pInfo).widgets.tlb, per_ll:per_ll,  per_ul:per_ul }

   WIDGET_CONTROL, periodstlb, SET_UVALUE = per_info
   WIDGET_CONTROL, periodstlb, /realize

   XMANAGER, 'periods_ui', periodstlb, /NO_BLOCK

END

PRO periods_update, event
   WIDGET_CONTROL, event.top, GET_UVALUE = per_info

   WIDGET_CONTROL, per_info.per_ll, GET_VALUE=val
   val = ROUND(FLOAT(val))
   val = (val LT 0) ? 0 : val
   val = (val GT 180) ? 180 : val
   WIDGET_CONTROL, per_info.per_ll, SET_VALUE=STRTRIM(STRING(val),2)
   WIDGET_CONTROL, per_info.per_ul, GET_VALUE=val
   val = ROUND(FLOAT(val))
   val = (val LT 0) ? 0 : val
   val = (val GT 180) ? 180 : val
   WIDGET_CONTROL, per_info.per_ul, SET_VALUE=STRTRIM(STRING(val),2)

   WIDGET_CONTROL, event.top, SET_UVALUE = per_info
END

PRO periods_handler, event
   WIDGET_CONTROL, event.top, GET_UVALUE = per_info
   uname = WIDGET_INFO(event.id, /UNAME)
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   CASE uname OF
      'per_ll': BEGIN
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_KBRD_FOCUS') THEN BEGIN
            IF (event.ENTER EQ 0) THEN BEGIN
               periods_update, event
            ENDIF
         ENDIF
         END
      'per_ul': BEGIN
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_KBRD_FOCUS') THEN BEGIN
            IF (event.ENTER EQ 0) THEN BEGIN
               periods_update, event
            ENDIF
         ENDIF
         END
      'per_set': BEGIN
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_TRACKING') THEN BEGIN
            IF (event.ENTER EQ 1) THEN BEGIN
               periods_update, event
            ENDIF
         ENDIF
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_BUTTON') THEN BEGIN
            WIDGET_CONTROL, per_info.per_ll, GET_VALUE=ll
            WIDGET_CONTROL, per_info.per_ul, GET_VALUE=ul
            IF (FIX(ll) GE FIX(ul)) THEN BEGIN
               void = DIALOG_MESSAGE(DIALOG_PARENT=event.id, $
                  'Upper limit must be greater than lower limit')
               BREAK
            ENDIF
            (*pInfo).shortcut = FIX(ll)
            (*pInfo).longcut = FIX(ul)
            ace_log, pInfo, 'New limits set: ', (*pInfo).shortcut, (*pInfo).longcut
            WIDGET_CONTROL, event.top, /DESTROY
         ENDIF
         END
      'per_cancel': BEGIN
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_TRACKING') THEN BEGIN
            IF (event.ENTER EQ 1) THEN BEGIN
               periods_update, event
            ENDIF
         ENDIF
         IF (TAG_NAMES(event, /STRUCTURE) EQ 'WIDGET_BUTTON') THEN BEGIN
            WIDGET_CONTROL, event.top, /DESTROY
         ENDIF
         END
      ELSE:
   ENDCASE

END

FUNCTION STR, indat, nchars, FLOAT=float

   ; TIRED OF MAKING A NON-BLANK-PADDED STRING BY HAND

   ; Only process if input is not already a string
   IF (SIZE(indat, /TYPE) NE 7) THEN BEGIN
      outstr = STRTRIM(STRING(indat),2)
      IF (N_ELEMENTS(nchars) EQ 1) THEN outstr = STRMID(outstr, 0, nchars)

      IF (N_ELEMENTS(float) EQ 1) THEN BEGIN
         outstr = STRMID(outstr, 0, STRPOS(outstr, '.')+1+float)
      ENDIF
   ENDIF ELSE BEGIN
      outstr=indat
   ENDELSE

   RETURN, outstr

END

;;;;;;;;;;;;;;;VIEW (STATES, COUNTRIES, RIVERS)

PRO countries, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   IF (*pInfo).countryflag EQ 1 THEN BEGIN
      (*pInfo).countryflag = 0
      ace_log, pInfo, 'country boundaries off'
   ENDIF ELSE BEGIN
      IF ((*pInfo).zoomed NE 1) && ((*pInfo).global EQ 1) THEN BEGIN
         (*pInfo).countryflag = 1
         ace_log, pInfo, 'country boundaries on'
         ; Must have lonshift=180 if this flag is set
         autoredraw=(*pInfo).prefs.autoredraw
         (*pInfo).prefs.autoredraw=0
         (*pInfo).lonshift = 0 & lshift, event
         (*pInfo).prefs.autoredraw=autoredraw
      ENDIF ELSE BEGIN
         text = ['Country boundaries can only be turned on when', $
                 'the entire globe is visible.', $
                 'You can, however, zoom in *after* country boundaries', $
                 'are showing.']
         void = DIALOG_MESSAGE(text)
      ENDELSE
   ENDELSE
   WIDGET_CONTROL, event.id, SET_BUTTON=(*pInfo).countryflag
   SET_BUTTON_STATES, event

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO states, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   IF (*pInfo).stateflag EQ 1 THEN BEGIN
      (*pInfo).stateflag = 0
      ace_log, pInfo, 'state boundaries off'
   ENDIF ELSE BEGIN
      IF ((*pInfo).zoomed NE 1) && ((*pInfo).global EQ 1) THEN BEGIN
         (*pInfo).stateflag = 1
         ace_log, pInfo, 'state boundaries on'
         ; Must have lonshift=180 if this flag is set
         autoredraw=(*pInfo).prefs.autoredraw
         (*pInfo).prefs.autoredraw=0
         (*pInfo).lonshift = 0 & lshift, event
         (*pInfo).prefs.autoredraw=autoredraw
      ENDIF ELSE BEGIN
         text = ['State boundaries can only be turned on when', $
                 'the entire globe is visible.', $
                 'You can, however, zoom in *after* state boundaries', $
                 'are showing.']
         void = DIALOG_MESSAGE(text)
      ENDELSE
   ENDELSE
   WIDGET_CONTROL, event.id, SET_BUTTON=(*pInfo).stateflag
   SET_BUTTON_STATES, event

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO rivers, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   IF (*pInfo).riverflag EQ 1 THEN BEGIN
      (*pInfo).riverflag = 0
      ace_log, pInfo, 'rivers off'
   ENDIF ELSE BEGIN
      IF ((*pInfo).zoomed NE 1) && ((*pInfo).global EQ 1) THEN BEGIN
         (*pInfo).riverflag = 1
         ace_log, pInfo, 'rivers on'
         ; Must have lonshift=180 if this flag is set
         autoredraw=(*pInfo).prefs.autoredraw
         (*pInfo).prefs.autoredraw=0
         (*pInfo).lonshift = 0 & lshift, event
         (*pInfo).prefs.autoredraw=autoredraw
      ENDIF ELSE BEGIN
         text = ['Rivers can only be turned on when', $
                 'the entire globe is visible.', $
                 'You can, however, zoom in *after* rivers', $
                 'are showing.']
         void = DIALOG_MESSAGE(text)
      ENDELSE
   ENDELSE
   WIDGET_CONTROL, event.id, SET_BUTTON=(*pInfo).riverflag
   SET_BUTTON_STATES, event

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO freeze_contours, event

   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   ; Toggle freeze parameters
   (*pinfo).freeze_chrones = ( (*pInfo).freeze_chrones EQ 1 ) ? 0 : 1
   (*pInfo).freeze_clevels = ( (*pInfo).freeze_clevels EQ 1 ) ? 0 : 1

   tb_freeze = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_freeze')
   mb_freeze = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='mb_freeze')

   IF (*pInfo).freeze_clevels EQ 1 THEN BEGIN
      ace_log, pInfo, ((*pInfo).plot_type NE 5 ) ? 'CONTOURS: Frozen' : $
         'ISOCHRONE SATURATION: Frozen'
      WIDGET_CONTROL, tb_freeze, TOOLTIP='Unfreeze Contour Levels'
      WIDGET_CONTROL, tb_freeze, /BITMAP, $
         SET_VALUE=(*pInfo).resourcedir+PATH_SEP()+'colorbar_frozen.bmp'
      WIDGET_CONTROL, mb_freeze, SET_VALUE='Unfreeze Contour Levels'
   ENDIF ELSE BEGIN
      ace_log, pInfo, ((*pInfo).plot_type NE 5 ) ? 'CONTOURS: Not Frozen' : $
         'ISOCHRONE SATURATION: Not Frozen'
      WIDGET_CONTROL, tb_freeze, TOOLTIP='Freeze Contour Levels'
      WIDGET_CONTROL, tb_freeze, /BITMAP, $
         SET_VALUE=(*pInfo).resourcedir+PATH_SEP()+'colorbar.bmp'
      WIDGET_CONTROL, mb_freeze, SET_VALUE='Freeze Contour Levels'
   ENDELSE

END

PRO zoomin, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).zoombox = 1
   (*pInfo).zoomed = 1
   m_zoomout = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='m_zoomout')
   tb_zoomout = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_zoomout')
   WIDGET_CONTROL, m_zoomout, SENSITIVE = 1
   WIDGET_CONTROL, tb_zoomout, SENSITIVE = 1
   SET_BUTTON_STATES, event
   zoom_cursor
END

PRO zoomout, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   (*pInfo).zoombox = 0
   (*pInfo).zoomed = 0

   ; Zoomed out limits depend on dataset and lonshift

   IF (*pInfo).dataset NE 'sa15' or (*pInfo).dataset NE 'cpc' THEN BEGIN
      IF (*pInfo).lonshift EQ 180 THEN BEGIN
        (*pInfo).minlat[1] =  -85.-(*pInfo).dx/2
        (*pInfo).maxlat[1] =  85.+(*pInfo).dx/2
        (*pInfo).minlon[1] =  -180.
        (*pInfo).maxlon[1] = 177.5+(*pInfo).DY/2
      ENDIF ELSE BEGIN
        (*pInfo).minlat[1] = -85.-(*pInfo).dx/2
        (*pInfo).maxlat[1] = 85.+(*pInfo).dx/2
        (*pInfo).minlon[1] = 0.-(*pInfo).dy/2
        (*pInfo).maxlon[1] = 357.5+(*pInfo).dy/2
      ENDELSE
   ENDIF

   IF (*pInfo).dataset EQ 'sa15' THEN BEGIN
      (*pInfo).minlon[1] = 270.
      (*pInfo).maxlon[1] = 330.
      (*pInfo).minlat[1] = -50.
      (*pInfo).maxlat[1] = 20.
   ENDIF

   IF (*pInfo).dataset EQ 'cpc' THEN BEGIN
      (*pInfo).minlon[1] = 232.5
      (*pInfo).maxlon[1] = 296.
      (*pInfo).minlat[1] = 22.
      (*pInfo).maxlat[1] = 52.
   ENDIF


   IF ((*pInfo).dataset EQ 'slp4070' OR $
      (*pInfo).dataset EQ 'slp7003') AND $
      (*pInfo).var EQ 'slp' THEN BEGIN
         (*pInfo).minlat[1] = 17.5
         (*pInfo).maxlat[1] = 77.5
   ENDIF

   IF (*pInfo).dataset EQ 'slp0030' OR $
      ((*pInfo).var EQ 'dslp' AND (*pInfo).dataset NE 'NCEP') OR $
      (*pInfo).var EQ 'slp_ltm' THEN BEGIN
         (*pInfo).minlat[1] = 17.5
         (*pInfo).maxlat[1] = 87.5
   ENDIF

   IF (*pInfo).dataset EQ 'nam' THEN BEGIN
      (*pInfo).minlon[1] = 220.
      (*pInfo).maxlon[1] = 300.
      (*pInfo).minlat[1] = 10.
      (*pInfo).maxlat[1] = 60.
   ENDIF

   ; Desensitize Zoom Out buttons
   WIDGET_CONTROL, event.id, SENSITIVE = 0
   tb_zoomout = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_zoomout')
   WIDGET_CONTROL, tb_zoomout, SENSITIVE = 0
   SET_BUTTON_STATES, event

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ACE_DRAW, event
   ENDIF

END

;;;;;;;;;;PLOT TYPES

PRO npeaks, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 0
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to summed amplitudes'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO s1a, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 1
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to annual cycle amplitude'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO s1p, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 2
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to annual cycle phase'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO s2a, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 3
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to semi-annual amplitude'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO s2p, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 4
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to semi-annual phase'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO isos, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 5
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to isochrones'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO mean_plot, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 6
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to the mean'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO aanom_plot, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 7
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to harmonic fit anomalies'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

;;; BEM 2009: disable HF curve on time series plot
PRO toggle_HF_line, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   ; Toggle values
   (*pinfo).show_HF_line_on_timeseries = $
      ( (*pInfo).show_HF_line_on_timeseries EQ 1 ) ? 0 : 1
   ace_log, pInfo, 'Toggling HF line display to: '+ $
            str((*pInfo).show_HF_line_on_timeseries)
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO nanom_plot, event, plot_type = plot_type
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).plot_type = 8
   (*pInfo).anim = 0
   ace_log, pInfo, 'plot set to norm. HF anomalies'
   UNSET_SIBLING_BUTTONS, event.id
   SET_BUTTON_STATES, event
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO animate, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   IF (*pInfo).plot_type EQ 6 THEN (*pInfo).anim = 1
   IF (*pInfo).plot_type EQ 7 THEN (*pInfo).anim = 2
   IF (*pInfo).plot_type EQ 8 THEN (*pInfo).anim = 2

   ace_map_draw, event
END

;;;;;;;;;;;;;;;;;;;;;;;;WAVE FEATURES

PRO pkfall, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).peaktype = 2
   ace_log, pInfo, 'wave falling'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO pkpeak, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).peaktype = 1
   ace_log, pInfo, 'wave peak'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO pkrise, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).peaktype = 0
   ace_log, pInfo, 'wave rising'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

PRO pkdip, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).peaktype = 3
   ace_log, pInfo, 'wave dip'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

;;;;;;;;;;;;;;;;WIND VECTORS

PRO windon, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   IF ((*pInfo).windflag EQ 0) THEN BEGIN
      (*pInfo).windflag = 1
      ace_log, pInfo, 'wind vectors: ON'
   ENDIF ELSE BEGIN
      (*pInfo).windflag = 0
      ace_log, pInfo, 'wind vecotrs: OFF'
   ENDELSE
   WIDGET_CONTROL, event.id, SET_BUTTON=(*pInfo).windflag

   ; If autoredraw is on, redraw the map window.
   ace_map_draw, event
END

;;;;;;;;;;;;;;;;;;;;;;;;SHIFTING longitude lonshift
;;; New philosophy BEM DEC 2009 (Jan 2010): When a global dataset is
;;; read in, its longitudes are shifted all positive like NCEP
;;; reanalysis. (MERRA gets shifted, NCEP doesn't) and lonshift
;;; is set to 0. ace_set_data_limits is the place. 
;;; Then when lonshift = 180, that is the code for
;;; shifting the data and lon arrays, and subtracting 180 from the lon
;;; values, so that 0 is in the middle of the plot. All the other
;;; lonshifts sprinkled throughout xcomposite_plot, wavelet_calc,
;;; etc. can be eradiacted: the array in memory is either all positive
;;; longitudes (when lopnshift=0), or centered on 0 (when
;;; lonshift=180). 

PRO lshift, event     ;;;; lonshift is requested
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   dum = (*pInfo).lonshift
   lshift = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='lshift')

;;; Toggle: if the lonshift was 0, set it to 180 and do the shifting
;;; of all the data arrays and revaluing of the lon array. 
   IF dum EQ 0 THEN BEGIN

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

      (*pInfo).lonshift = 180
      WIDGET_CONTROL, lshift, SET_BUTTON=1
      IF (*pInfo).minlon[tsbox] GT 180 THEN $
         (*pInfo).minlon[tsbox] = (*pInfo).minlon[tsbox]-360
      IF (*pInfo).maxlon[tsbox] GT 180 THEN $
         (*pInfo).maxlon[tsbox] = (*pInfo).maxlon[tsbox]-360
      (*pInfo).minlon[1] =  -180
      (*pInfo).maxlon[1] =  177.5+(*pInfo).DY/2




;;;;;;;;;; GLOBAL -180 to 180 needs adjustment upon read-in BEM 2009
;   if( (minlon lt -90) and (maxlon gt 90) ) then begin ;;; global 180 -- BEM2009
;
;;;; Periodic shifts BEM 2009
;      NLONS = n_elements(lon) 
;;;; Climo file
;      (*((*pInfo).pdata_cf)).data = shift((*((*pInfo).pdata_cf)).data, NLONS/2,0,0)
;      (*((*pInfo).pdata_cf)).lon  = shift((*((*pInfo).pdata_cf)).lon, NLONS/2)
;;;; Wave file (sperctral coefficients)
;      (*((*pInfo).pdata_wf)).lon  = shift((*((*pInfo).pdata_cf)).lon, NLONS/2)
;      (*((*pInfo).pdata_wf)).ANN_COEFFS = shift((*((*pInfo).pdata_wf)).ANN_COEFFS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKAMPS = shift((*((*pInfo).pdata_wf)).IMAGPEAKAMPS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKDATES = shift((*((*pInfo).pdata_wf)).IMAGPEAKDATES, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKPERIODS = shift((*((*pInfo).pdata_wf)).IMAGPEAKPERIODS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKSIGS = shift((*((*pInfo).pdata_wf)).IMAGPEAKSIGS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKAMPS = shift((*((*pInfo).pdata_wf)).REALPEAKAMPS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKDATES = shift((*((*pInfo).pdata_wf)).REALPEAKDATES, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKPERIODS = shift((*((*pInfo).pdata_wf)).REALPEAKPERIODS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKSIGS = shift((*((*pInfo).pdata_wf)).REALPEAKSIGS, NLONS/2,0,0)
;
;;;; Adjust values ...180,-179,... becomes ...180,181...   BEM 2009
;      (*((*pInfo).pdata_cf)).lon  = (*((*pInfo).pdata_cf)).lon + $
;                             360 * ((*((*pInfo).pdata_cf)).lon lt 0) 
;      (*((*pInfo).pdata_wf)).lon  = (*((*pInfo).pdata_wf)).lon + $
;                             360 * ((*((*pInfo).pdata_wf)).lon lt 0)
;
;;;; Grab arrays again for next steps      
;      lon=(*((*pInfo).pData_wf)).lon
;      lat=(*((*pInfo).pData_wf)).lat      
;      minlon = MIN(lon)
;      maxlon = MAX(lon)
;
;   endif ;;; i fglobal -180 to 180 BEM 2009
;




   ENDIF

;;; Toggle: if the lonshift was 180, set it to 0 and do the shifting
;;; of all the data arrays and revaluing of the lon array. 
   IF dum EQ 180 THEN BEGIN

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

      (*pInfo).lonshift = 0
      WIDGET_CONTROL, lshift, SET_BUTTON=0
      IF (*pInfo).minlon[tsbox] LT 0 THEN $
         (*pInfo).minlon[tsbox] = (*pInfo).minlon[tsbox]+360
      IF (*pInfo).maxlon[tsbox] LT 0 THEN $
         (*pInfo).maxlon[tsbox] = (*pInfo).maxlon[tsbox]+360
      (*pInfo).minlon[1] = 0.-(*pInfo).dy/2
      (*pInfo).maxlon[1] = 357.5+(*pInfo).dy/2



;;;;;;;;; GLOBAL -180 to 180 needs adjustment upon read-in BEM 2009
;   if( (minlon lt -90) and (maxlon gt 90) ) then begin ;;; global 180 -- BEM2009
;
;;;; Periodic shifts BEM 2009
;      NLONS = n_elements(lon) 
;;;; Climo file
;      (*((*pInfo).pdata_cf)).data = shift((*((*pInfo).pdata_cf)).data, NLONS/2,0,0)
;      (*((*pInfo).pdata_cf)).lon  = shift((*((*pInfo).pdata_cf)).lon, NLONS/2)
;;;; Wave file (sperctral coefficients)
;      (*((*pInfo).pdata_wf)).lon  = shift((*((*pInfo).pdata_cf)).lon, NLONS/2)
;      (*((*pInfo).pdata_wf)).ANN_COEFFS = shift((*((*pInfo).pdata_wf)).ANN_COEFFS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKAMPS = shift((*((*pInfo).pdata_wf)).IMAGPEAKAMPS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKDATES = shift((*((*pInfo).pdata_wf)).IMAGPEAKDATES, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKPERIODS = shift((*((*pInfo).pdata_wf)).IMAGPEAKPERIODS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).IMAGPEAKSIGS = shift((*((*pInfo).pdata_wf)).IMAGPEAKSIGS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKAMPS = shift((*((*pInfo).pdata_wf)).REALPEAKAMPS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKDATES = shift((*((*pInfo).pdata_wf)).REALPEAKDATES, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKPERIODS = shift((*((*pInfo).pdata_wf)).REALPEAKPERIODS, NLONS/2,0,0)
;      (*((*pInfo).pdata_wf)).REALPEAKSIGS = shift((*((*pInfo).pdata_wf)).REALPEAKSIGS, NLONS/2,0,0)
;
;;;; Adjust values ...180,-179,... becomes ...180,181...   BEM 2009
;      (*((*pInfo).pdata_cf)).lon  = (*((*pInfo).pdata_cf)).lon + $
;                             360 * ((*((*pInfo).pdata_cf)).lon lt 0) 
;      (*((*pInfo).pdata_wf)).lon  = (*((*pInfo).pdata_wf)).lon + $
;                             360 * ((*((*pInfo).pdata_wf)).lon lt 0)
;
;;;; Grab arrays again for next steps      
;      lon=(*((*pInfo).pData_wf)).lon
;      lat=(*((*pInfo).pData_wf)).lat      
;      minlon = MIN(lon)
;      maxlon = MAX(lon)
;
;   endif ;;; i fglobal -180 to 180 BEM 2009
;




   ENDIF

tsbox = 0      ;;; BEM 2009: for clarity replace [0] with [tsbox]
zoombox = 1    ;;; BEM 2009: for clarity replace [1] with [zoombox]

   MIN = (*pInfo).minlon[tsbox]
   MAX = (*pInfo).maxlon[tsbox]
   (*pInfo).minlon[tsbox] = MIN([MIN,MAX])
   (*pInfo).maxlon[tsbox] = MAX([MIN,MAX])

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
   ace_log, pInfo, 'lonshift= ', (*pInfo).lonshift
END

PRO tshift, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   dum = (*pInfo).timeshift
   tshift = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tshift')
   IF dum EQ 0 THEN BEGIN
      (*pInfo).timeshift = 182
      WIDGET_CONTROL, tshift, SET_BUTTON=1
   ENDIF
   IF dum EQ 182 THEN BEGIN
      (*pInfo).timeshift = 0
      WIDGET_CONTROL, tshift, SET_BUTTON=0
   ENDIF
   (*pInfo).drawts = 1
   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
   ace_log, pInfo, 'timeshift= ', (*pInfo).timeshift
END

;;;;;;;;;;;;;;;;;;SIGNIF
PRO sig99, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).siglevel = '.99'
   ace_log, pInfo, 'sig: ', (*pInfo).siglevel
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO sig97, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).siglevel = '.97'
   ace_log, pInfo, 'sig: ', (*pInfo).siglevel
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO sig95, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).siglevel = '.95'
   ace_log, pInfo, 'sig: ', (*pInfo).siglevel
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO sig90, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).siglevel = '.90'
   ace_log, pInfo, 'sig: ', (*pInfo).siglevel
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO sig80, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).siglevel = '.80'
   ace_log, pInfo, 'sig: ', (*pInfo).siglevel
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

;;;;;;;;;;;;;;;;;;CHANGE IN WAVELET PERIODS
; Note: None of the following are currently used
;
;PRO enter_shortcut, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;
;   IF event.type EQ 3 THEN BEGIN
;      (*pInfo).highflag2 = 1
;   ENDIF
;
;   IF event.type EQ 2 THEN BEGIN
;      dumlength = strlen((*pInfo).shortstring)
;      (*pInfo).shortstring = strmid((*pInfo).shortstring, 0, dumlength-1)
;      IF (*pInfo).highflag2 EQ 1 THEN BEGIN
;         (*pInfo).shortstring = ''
;         (*pInfo).highflag2 = 0
;      ENDIF
;      ;WIDGET_CONTROL, event.top, SET_UVALUE = info
;   ENDIF
;
;   IF event.type EQ 0 THEN BEGIN
;      IF (event.ch) NE 10 THEN BEGIN
;        (*pInfo).shortstring = (*pInfo).shortstring+str(event.ch)
;        IF (*pInfo).highflag2 EQ 1 THEN BEGIN
;           (*pInfo).shortstring = event.ch
;           (*pInfo).highflag2 = 0
;        ENDIF
;        ;WIDGET_CONTROL, event.top, SET_UVALUE = info
;      ENDIF ELSE BEGIN
;        (*pInfo).shortcut = float((*pInfo).shortstring)
;        ace_log, pInfo, 'Lower Limit = ' , (*pInfo).shortcut
;      ENDELSE
;   ENDIF
;
;END
;
;PRO enter_longcut, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;
;   IF event.type EQ 3 THEN BEGIN
;      (*pInfo).highflag1 = 1
;   ENDIF
;
;   IF event.type EQ 2 THEN BEGIN
;      dumlength = strlen((*pInfo).longstring)
;      (*pInfo).longstring = strmid((*pInfo).longstring, 0, dumlength-1)
;      IF (*pInfo).highflag1 EQ 1 THEN BEGIN
;         (*pInfo).longstring = ''
;         (*pInfo).highflag1 = 0
;      ENDIF
;      ;WIDGET_CONTROL, event.top, SET_UVALUE = info
;   ENDIF
;
;   IF event.type EQ 0 THEN BEGIN
;      IF (event.ch) NE 10 THEN BEGIN
;        (*pInfo).longstring = (*pInfo).longstring+str(event.ch)
;        IF (*pInfo).highflag1 EQ 1 THEN BEGIN
;           (*pInfo).longstring = event.ch
;           (*pInfo).highflag1 = 0
;        ENDIF
;        ;WIDGET_CONTROL, event.top, SET_UVALUE = info
;      ENDIF ELSE BEGIN
;        (*pInfo).longcut = float((*pInfo).longstring)
;        ace_log, pInfo, 'Upper Limit = ' , (*pInfo).longcut
;      ENDELSE
;   ENDIF
;   ace_log, pInfo, (*pInfo).longstring
;END
;
;PRO shortdown, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).shortcut = (*pInfo).shortcut-10
;   (*pInfo).increment = (*pInfo).shortcut/8
;   ace_log, pInfo, 'Lower Limit: ', str((*pInfo).shortcut), ' days'
;   ace_log, pInfo, 'Increment= ', str((*pInfo).increment)
;END
;
;PRO shortup, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).shortcut = (*pInfo).shortcut+10
;   (*pInfo).increment = (*pInfo).shortcut/8
;   ace_log, pInfo, 'Lower Limit: ', str((*pInfo).shortcut), ' days'
;   ace_log, pInfo, 'Increment= ', str((*pInfo).increment)
;END
;
;PRO longdown, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).longcut = (*pInfo).longcut-20
;   ace_log, pInfo, 'Upper Limit: ', str((*pInfo).longcut), ' days'
;END
;
;PRO longup, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).longcut = (*pInfo).longcut+20
;   ace_log, pInfo, 'Upper Limit: ', str((*pInfo).longcut), ' days'
;END
;
; END OF WAVELET PERIODS
;
;;;;;;;;;;;;;;;;REAL/IMAG/BOTH
;PRO realpks, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;
;   (*pInfo).seerealpeaks = 1
;   (*pInfo).seeimagpeaks = 0
;   ace_log, pInfo, 'see real peaks'
;END
;
;PRO imagpks, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).seerealpeaks = 0
;   (*pInfo).seeimagpeaks = 1
;   ace_log, pInfo, 'see imaginary peaks'
;END
;
;PRO bothpks, event
;   ; Retrieve the pInfo structure.
;   pInfo = GET_PINFO(event)
;   (*pInfo).seerealpeaks = 1
;   (*pInfo).seeimagpeaks = 1
;   ace_log, pInfo, 'see both peaks'
;END
;
; Note: None of the above currently used.

PRO smooth_ts11, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 11
   ace_log, pInfo, 'Time Series Smooth: 11 day'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO smooth_ts9, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 9
   ace_log, pInfo, 'Time Series Smooth: 9 day'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO smooth_ts7, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 7
   ace_log, pInfo, 'Time Series Smooth: 7 day'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO smooth_ts5, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 5
   ace_log, pInfo, 'Time Series Smooth: 5 day'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO smooth_ts3, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 3
   ace_log, pInfo, 'Time Series Smooth: 3 day'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO nosmooth_ts, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).smoothts = 0
   ace_log, pInfo, 'Time Series Smooth: OFF'
   UNSET_SIBLING_BUTTONS, event.id
   WIDGET_CONTROL, event.id, SET_BUTTON=1

   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
   ENDIF
END

PRO noremsemi, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).remove_semiannual = 0
   remsemi = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='remsemi')
   WIDGET_CONTROL, remsemi, SET_BUTTON=0
   WIDGET_CONTROL, event.id, SET_BUTTON=1
   ace_log, pInfo, 'Not Removing the Semi-Annual Harmonic'
END

PRO remsemi, event
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)
   (*pInfo).remove_semiannual = 1
   noremsemi = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='noremsemi')
   WIDGET_CONTROL, noremsemi, SET_BUTTON=0
   WIDGET_CONTROL, event.id, SET_BUTTON=1
   ace_log, pInfo, 'Removing the Semi-Annual Harmonic'
END


PRO set_button_states, event
; This routine sets the checkmarks on various menu buttons when
; a new info structure is loaded. Here 'event' may be a fake event,
; as long as event.top points to something with the pInfo pointer
; as its uvalue (such as the tlb).

   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   ; File menu
   uname = 'fm_exportNetCDF' 
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
   WIDGET_CONTROL, bwid, SENSITIVE=PTR_VALID((*pInfo).pData_lts)

   ; Plot Type menu
   uname = 'plot_type'+STRTRIM(STRING((*pInfo).plot_type),2)
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
   UNSET_SIBLING_BUTTONS, bwid
   WIDGET_CONTROL, bwid, /SET_BUTTON

   ; Animate button only avail for two plot types
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='b_anim_plot')
   tbwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_anim_plot')
   IF ((*pInfo).plot_type EQ 6 || (*pInfo).plot_type EQ 7 || $
         (*pInfo).plot_type EQ 8) THEN BEGIN
         WIDGET_CONTROL, bwid, SENSITIVE=1
         WIDGET_CONTROL, tbwid, SENSITIVE=1
   ENDIF ELSE BEGIN
         WIDGET_CONTROL, bwid, SENSITIVE=0
         WIDGET_CONTROL, tbwid, SENSITIVE=0
   ENDELSE

   ; Overlay menu
   ; This menu is *not* exclusive
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='overlay_countries')
   WIDGET_CONTROL, bwid, SET_BUTTON=(*pInfo).countryflag
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='overlay_states')
   WIDGET_CONTROL, bwid, SET_BUTTON=(*pInfo).stateflag
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='overlay_rivers')
   WIDGET_CONTROL, bwid, SET_BUTTON=(*pInfo).riverflag
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='overlay_winds')
   WIDGET_CONTROL, bwid, SET_BUTTON=(*pInfo).windflag

   ; Lonshift menu item
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, $
      FIND_BY_UNAME='lshift')
   WIDGET_CONTROL, bwid, SET_BUTTON = ((*pInfo).lonshift EQ 180)
   IF ((*pInfo).stateflag) || $
      ((*pInfo).riverflag) || $
      ((*pInfo).countryflag) || $
      ((*pInfo).zoomed) THEN BEGIN
      WIDGET_CONTROL, bwid, SENSITIVE=0
   ENDIF ELSE BEGIN
      WIDGET_CONTROL, bwid, SENSITIVE=1
   ENDELSE

   ; Smooth menu
   uname = 'smooth_ts'+STRTRIM(STRING((*pInfo).smoothts),2)
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
   UNSET_SIBLING_BUTTONS, bwid
   WIDGET_CONTROL, bwid, /SET_BUTTON

   ; Wavelet Events
   uname = 'pk'+STRTRIM(STRING((*pInfo).peaktype),2)
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
   UNSET_SIBLING_BUTTONS, bwid
   WIDGET_CONTROL, bwid, /SET_BUTTON

   ; Wavelet Significance
   uname = 'sig'+STRTRIM(STRING((*pInfo).siglevel),2)
   bwid = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME=uname)
   UNSET_SIBLING_BUTTONS, bwid
   WIDGET_CONTROL, bwid, /SET_BUTTON

END

PRO unset_sibling_buttons, id
; This routine unsets all of the sibling buttons of
; a given button in a menu. Useful for faking exclusive
; base behavior
   parent = WIDGET_INFO(id, /PARENT)
   sib = WIDGET_INFO(parent, /CHILD)
   sibs = sib
   WHILE (sib NE 0) DO BEGIN
      sib = WIDGET_INFO(sib, /SIBLING)
      IF (sib NE 0) THEN sibs = [sibs, sib]
   ENDWHILE
   nsibs = N_ELEMENTS(sibs)
   IF (nsibs GT 0) THEN BEGIN
      FOR i = 0, nsibs-1 DO WIDGET_CONTROL, sibs[i], SET_BUTTON=0
   ENDIF

   ; If the button being set is for a plot type, unset the
   ; parent's siblings, if grandparent is a button.
   IF (STRMID(WIDGET_INFO(id, /UNAME), 0, 9) EQ 'plot_type') THEN BEGIN
      grandparent = WIDGET_INFO(parent, /PARENT)
      IF (WIDGET_INFO(grandparent, /TYPE) EQ 1) THEN BEGIN
         sib = WIDGET_INFO(grandparent, /CHILD)
         sibs = sib
         WHILE (sib NE 0) DO BEGIN
            sib = WIDGET_INFO(sib, /SIBLING)
            IF (sib NE 0) THEN sibs = [sibs, sib]
         ENDWHILE
         nsibs = N_ELEMENTS(sibs)
         IF (nsibs GT 0) THEN BEGIN
            FOR i = 0, nsibs-1 DO WIDGET_CONTROL, sibs[i], SET_BUTTON=0
         ENDIF
      ENDIF
   ENDIF
END

FUNCTION get_drawable_idx, base
; This function retrieves the drawable ID of a draw widget
; contained in a specified top-level base widget. The
; draw widget is assumed to have UNAME='draw'.
;
; The return value is the window index of the drawable,
; for use by WSET. If no valid drawable index is available
; for any reason, an integer less than -1 is returned.

   IF (WIDGET_INFO(base, /VALID_ID)) THEN BEGIN

      ; First make sure tlb has been realized.
      IF (~WIDGET_INFO(base, /REALIZED)) THEN $
         WIDGET_CONTROL, base, /REALIZE

      ; Now get the widget ID of the contained draw widget
      draw = WIDGET_INFO(base, FIND_BY_UNAME='draw')

      ; Check to make sure we got a valid draw widget
      IF ( WIDGET_INFO(draw, /VALID) ) THEN BEGIN
         ; Retrieve the window index
         WIDGET_CONTROL, draw, GET_VALUE=idx

      ENDIF ELSE BEGIN
         ; Draw widget not found in tlb
         idx = -2
      ENDELSE

   ENDIF ELSE BEGIN
      ; tlb is not valid
      idx = -3
   ENDELSE

   RETURN, idx

END

FUNCTION get_pinfo, event
; This function provides a generic way to retrieve the
; pInfo structure, no matter where the event comes from.
; This is useful since only the tlb has pInfo stored in
; its UVALUE; other bases have a structure with a field
; pointing to tlb.

   WIDGET_CONTROL, event.TOP, GET_UVALUE = pInfo
   IF ( SIZE(pInfo, /TYPE) EQ 10) THEN BEGIN
      ; Got a pointer. Just pass it along.
   ENDIF ELSE BEGIN
      ; Got a structure. Retrieve the pointer and derefernce.
      WIDGET_CONTROL, pInfo.tlb, GET_UVALUE=pInfo
   ENDELSE

   RETURN, pInfo

END

FUNCTION get_prefs, file
; This function reads an ACE preferences file and returns
; a structure variable consisting of the key-value pairs.

   OPENR, unit, file, /GET_LUN

   str = ''
   struct = CREATE_STRUCT('Null', 0)

   WHILE (~EOF(unit)) DO BEGIN
      READF, unit, str
      arr = STRSPLIT(str, '=', /EXTRACT, COUNT=count)
      IF (~STRMATCH(arr[0], '#*') && (count GT 1)) THEN BEGIN
         struct = CREATE_STRUCT(struct, STRTRIM(arr[0],2), $
            STRTRIM(arr[1],2))
      ENDIF
   ENDWHILE

   FREE_LUN, unit

   RETURN, struct

END

PRO write_prefs, pInfo
; This procedure modifies an ACE preferences file, replacing
; any values in the file that are also specified in the provided
; structure variable.

   ; Path to preferences file
   userhome = GETENV('HOME')
   IF ((!VERSION.OS_FAMILY EQ 'Windows') && (userhome EQ '')) THEN $
      userhome = GETENV('USERPROFILE')
   preffile = userhome+PATH_SEP()+'.ace'+(*pInfo).ace_version+'prefs'
   ; File to write the revised prefs to
   newfile = preffile+'.new'

   ; Input prefs structure
   struct = (*pInfo).prefs

   ; Names of the tags in the input structure.
   tnames = TAG_NAMES(struct)

   IF (FILE_TEST(preffile) NE 1) THEN BEGIN
      file = (*pInfo).pathdir+PATH_SEP()+'resource'+PATH_SEP()+'ace_default.prefs'
      OPENR, unit1, file, /GET_LUN
   ENDIF ELSE BEGIN
      OPENR, unit1, preffile, /GET_LUN
   ENDELSE

   ; Open the output file
   OPENW, unit2, newfile, /GET_LUN

   ; Variables to read/write into
   str = ''
   written = ['']

   ; Read the existing prefs file. Write out comments and other
   ; lines that don't contain '=' as they are. Replace preference
   ; values with values from the input structure. Keep track of which
   ; values we've written out in the 'written' array.
   WHILE (~EOF(unit1)) DO BEGIN
      READF, unit1, str
      arr = STRSPLIT(str, '=', /EXTRACT, /PRESERVE_NULL, COUNT=count)
      IF (STRMATCH(arr[0], '#*') || (count LT 2)) THEN BEGIN
         PRINTF, unit2, str
      ENDIF ELSE BEGIN
         FOR i=0, N_ELEMENTS(tnames)-1 DO BEGIN
            IF STRCMP(STRUPCASE(STRTRIM(arr[0],2)), tnames[i]) THEN BEGIN
               arr[1] = STRTRIM(STRING(struct.(i)),2)
               str = STRUPCASE(STRTRIM(arr[0],2))+' = '+arr[1]
               PRINTF, unit2, str
               written = [written, tnames[i]]
            ENDIF
         ENDFOR
      ENDELSE
   ENDWHILE

   ; Now find all of the elements in the input structure that we
   ; *didn't* write, and write them at the end of the file. This
   ; allows us to add preferences to an existing prefs file.
   extras = 0
   FOR i=0, N_ELEMENTS(tnames)-1 DO $
      extras = [extras, WHERE(STRCMP(written, tnames[i]) NE 0)]
   extras = extras[1:N_ELEMENTS(extras)-1]
   index_extras = WHERE(extras EQ -1)
   extras = tnames(index_extras)

   FOR i=0, N_ELEMENTS(extras)-1 DO BEGIN
      index = WHERE(extras[i] EQ tnames)
      str = tnames[index]+' = '+STRTRIM(STRING(struct.(index)),2)
   ENDFOR

   ; Free the file units
   FREE_LUN, unit1, unit2

   ; Replace the original prefs file with the rewritten one.
   FILE_MOVE, newfile, preffile, /OVERWRITE

END

PRO zoom_cursor
; Cursor used when in zoom mode.
   strArray = [ $
           '. .  .    .  . .', $
           ' ####      #### ', $
           '.##. .    . .##.', $
           ' #.#.      .#.# ', $
           ' #. #.    .# .# ', $
           '. . .#.  .#. . .', $
           '     .#..#.     ', $
           '      .$#.      ', $
           '      .##.      ', $
           '     .#..#.     ', $
           '. . .#.  .#. . .', $
           ' #. #.    .# .# ', $
           ' #.#.      .#.# ', $
           '.##. .    . .##.', $
           ' ####      #### ', $
           '. .  .    .  . .']
   cur = CREATE_CURSOR(strarray, MASK=mask, HOTSPOT=hotspot)
   DEVICE, CURSOR_IMAGE=cur, CURSOR_MASK=mask, CURSOR_XY=hotspot
END

PRO ace_programs
   ; Dummy procedure to get all of the above compiled
   COMPILE_OPT hidden
END
