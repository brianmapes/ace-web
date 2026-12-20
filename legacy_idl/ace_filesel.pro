;+
; NAME:
; ace_filesel
;
; PURPOSE:
;       This is a dialog for selecting an ACE data file.
;
; CALLING SEQUENCE:
;       Result = ace_filesel()
;
; OPTIONAL KEYWORDS:
;
;       PATH - Set this keyword to the initial path the widget is to start
;              in. The default is the current directory.
;
; OUTPUTS:
;       This function the full path to the selected file.
;
; MODIFICATION HISTORY:
;   Written by: Douglas G. Dirks, February 2006
;        Based on CW_FILESEL.PRO
;
;-
;

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Check if at top of directory
FUNCTION acefilesel_atTop, path

  COMPILE_OPT hidden, strictarr

  CASE !version.os_family OF
    'Windows': atTop = (STRMID(path, STRLEN(path)-2) EQ ':\')
    else:  atTop = (path EQ '/')
  ENDCASE
  RETURN, atTop

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; This function will return a string array of all the directories and
;; files matching the filter for the current dir

FUNCTION acefilesel_GetFiles, FILTER = filter

   COMPILE_OPT hidden, strictarr

   WIDGET_CONTROL,/HOURGLASS

   ; Return only directories, with the trailing path separator.
   ; Don't rely on FILE_SEARCH to sort, since it always does case sensitive.
   dirs = FILE_SEARCH(COUNT=dcount, /MATCH_INITIAL_DOT, $
      /MARK_DIRECTORY, /NOSORT, /TEST_DIRECTORY)
   ; Use a case-insensitive sort on Windows, otherwise case sensitive.
   s = SORT((!VERSION.os_family eq 'Windows') ? STRUPCASE(dirs) : dirs)
   dirs = dirs[s]
   CD, CURRENT=topCheck
   atTop = acefilesel_atTop(topCheck)
   IF ~atTop THEN dirs = [PATH_SEP(/PARENT)+PATH_SEP(), dirs] & dcount++
   dirs = dirs[WHERE(dirs NE '')]

   ; Return only files.
   ; Don't rely on FILE_SEARCH to sort, since it always does case sensitive.
   files = FILE_SEARCH(count=fcount, /MATCH_INITIAL_DOT, $
      /NOSORT, /TEST_REGULAR)
   ; Use a case-insensitive sort on Windows, otherwise case sensitive.
   s = SORT((!VERSION.os_family eq 'Windows') ? STRUPCASE(files) : files)
   files = files[s]

   IF (fcount GT 0) THEN BEGIN
      ; Show the filtered file list
      files = FILE_SEARCH(filter)
      fcount = (SIZE(files[0], /TYPE) eq 7) ? N_ELEMENTS(files) : 0
   ENDIF

   IF (dcount && fcount) THEN $
      RETURN, [dirs, files]
   IF (dcount GT 0) THEN $
      RETURN, dirs
   IF (fcount GT 0) THEN $
      RETURN, files

   RETURN, -1

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Make sure path ends in correct character
FUNCTION acefilesel_fixPath, path

   COMPILE_OPT hidden, strictarr

   ;pathsep = PATH_SEP()
   ;IF (STRMID(path, STRLEN(path)-1) NE pathsep) THEN $
   ;   path += pathsep
   ;RETURN, path

   RETURN, FILE_DIRNAME(path+PATH_SEP()+'junk', /MARK_DIRECTORY)

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Update file listing
;
; This routine updates the file listing after the filter
; pulldowns have been changed.
PRO acefilesel_update_list, state

   COMPILE_OPT hidden, strictarr

   ; Change to our working directory
   CD, state.path

   ; Refresh the list of files that match the filter
   PTR_FREE, state.dFiles
   dFiles = acefilesel_GetFiles(FILTER=state.filter)
   state.dFiles = PTR_NEW(dFiles)
   IF (SIZE(dFiles, /TYPE) NE 7) THEN $
      WIDGET_CONTROL, state.fileList, SENSITIVE=0, $
      SET_VALUE='' $
   ELSE $
      WIDGET_CONTROL, state.fileList, SET_VALUE=dFiles, $
      SENSITIVE=1
   state.filename = ''

   ; Update the text field
   WIDGET_CONTROL, state.fnameText, SET_VALUE=state.filename

   ; Return to original directory
   CD, state.oldpath

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Event handler
;
; This is the event handler used for the OK and Cancel buttons.
; We need this because XMANAGER wants a procedure for its event
; handler. Events for all other widgets go through the acefilesel_event
; function which packages up new event structures and passes them
; along.
;
PRO ace_filesel_event, ev

  WIDGET_CONTROL, ev.TOP, GET_UVALUE=state;, /NO_COPY

  CASE (ev.ID) OF

      state.openBut: BEGIN
         ; If the user clicked OK, just destroy the widgets.
         ; The cleanup routine handles returning the current
         ; filename value.
         WIDGET_CONTROL, ev.TOP, /DESTROY
      END

      state.cancBut: BEGIN
         ; If the user clicked Cancel, clear the filename
         ; value and destroy the widgets.
         state.filename = ''
         state.path = ''
         WIDGET_CONTROL, ev.TOP, SET_UVALUE=state
         WIDGET_CONTROL, ev.TOP, /DESTROY
      END

      state.helpBut: BEGIN
         book = state.helpdir+PATH_SEP()+'ace_datasets.html'
         fInfo = FILE_INFO(book)
         IF (fInfo.EXISTS EQ 1) THEN BEGIN
            ONLINE_HELP, BOOK=book, /FULL_PATH
         ENDIF ELSE BEGIN
            ; Should never get here.
            void = DIALOG_MESSAGE('Could not find help file')
         ENDELSE
      END
      ELSE:
  ENDCASE

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Event handler
;
; This is where most of the event handling for the internal
; widgets takes place. Any widget that uses this handler has
; it explictly set upon creation.

FUNCTION acefilesel_event, ev

  COMPILE_OPT HIDDEN, STRICTARR

   ; Remember settings bewtween invocations of the file selection
   ; dialog within a single ACE session.
   COMMON afs_com, fname, dtIdx, lvIdx, dsIdx, fs_filter



  WIDGET_CONTROL,/HOURGLASS
  filename=''
  WIDGET_CONTROL, ev.TOP, GET_UVALUE=state, /NO_COPY

  ; Error handling
  report_error = 1
  CATCH, error_status
  IF (error_status NE 0) THEN BEGIN
     IF report_error THEN BEGIN
        result=DIALOG_MESSAGE(!ERROR_STATE.msg,/ERROR)
        WIDGET_CONTROL, ev.TOP, GET_UVALUE=state, /NO_COPY
        RETURN, 0
     ENDIF
  ENDIF

  new_event = 0  ; assume no event passed on

  CASE (ev.ID) OF

      state.dirSel: BEGIN
         ; This is the directory selection button
         newdir = DIALOG_PICKFILE(/DIRECTORY, $
            DIALOG_PARENT=ev.TOP)
         state.path = (newdir NE '') ? newdir : state.path
         CD, state.path
         dFiles = acefilesel_GetFiles(FILTER=state.filter)
         state.dFiles = PTR_NEW(dFiles)
         IF (SIZE(dFiles, /TYPE) NE 7) THEN $
            WIDGET_CONTROL, state.fileList, SENSITIVE=0, SET_VALUE='' $
         ELSE $
            WIDGET_CONTROL, state.fileList, SET_VALUE=dFiles, SENSITIVE=1
         WIDGET_CONTROL, state.pathLab, SET_VALUE=state.path
         CD, state.oldPath
      END

      state.pathLab: BEGIN
         ; The user can also type a path in the path display
         WIDGET_CONTROL, state.pathLab, GET_VALUE=newPath
         IF (newPath[0] NE state.path) THEN BEGIN
            WIDGET_CONTROL, state.pathLab, SET_VALUE=state.path
            report_error = 0   ; turn off "can't change directory" warning
            CD, newPath[0]
            report_error = 1   ; turn on error messages
            CD, CURRENT=topCheck
            state.path = topCheck
            WIDGET_CONTROL, state.pathLab, SET_VALUE=state.path
            atTop = acefilesel_atTop(topCheck)
            acefilesel_update_list, state
            CD, state.oldPath
         ENDIF
      END

      state.fileList: BEGIN
         ; The user can select either directories or files
         ; in the file list.

         ; If the user clicks on a directory, clear the current
         ; filename.
         isDirectory = STRPOS((*state.dFiles)[ev.index], PATH_SEP()) ne -1
         IF isDirectory THEN BEGIN
            WIDGET_CONTROL, state.fnameText, $
               SET_VALUE=''
            state.filename = ''
         ENDIF

         CASE (ev.clicks) OF
            1: BEGIN  ; single click
               IF (isDirectory) THEN BREAK
               ; If user clicks on a file, make it the
               ; current file selection.
               WIDGET_CONTROL, state.fnameText, $
               SET_VALUE=(*state.dFiles)[ev.index]
               state.filename = (*state.dFiles)[ev.index]
               filename = state.filename
               path=state.path
               path = acefilesel_fixPath(path)
               new_event = {AFS_EVENT, ev.top, ev.top, 0L, $
                  path+filename, 0L, state.filter}
            END  ; single-click
            2: BEGIN  ; double-click
               ; If user double-clicks a directory, change to it.
               IF (isDirectory) THEN BEGIN
                  ; If user double-clicks a directory, change to it.
                  CD, state.path
                  CD, (*state.dFiles)[ev.index]
                  CD, CURRENT=currDir
                  state.path = currDir
                  WIDGET_CONTROL, state.pathLab, SET_VALUE=state.path
                  acefilesel_update_list, state
               ENDIF ELSE BEGIN
                  ; If user double-clicks a file, treat it like the
                  ; OK button was clicked.
                  state.filename = (*state.dFiles)[ev.index]
                  filename = state.filename
                  path = state.path
                  path = acefilesel_fixPath(path)
                  WIDGET_CONTROL, state.pathLab, SET_VALUE=state.path
                  new_event = {AFS_EVENT, state.openbut, ev.top, 0L, $
                     path+filename, 1L, state.filter}
               ENDELSE
            END  ; double-click
         ENDCASE  ; ev.click
      END

      state.fnameText: BEGIN
          ; If the user edits the filename field manually, accept
          ; the value as the current filename.
          WIDGET_CONTROL, ev.id, GET_VALUE=filename
          state.filename = filename
      END

      state.dataset: BEGIN
         ; Handle events from the dataset pulldown menu,
         ; updating the file listing based on the selected
         ; filter value.

         ; Stash the selection index in the afs_com COMMON block
         dsIdx = ev.INDEX

         ; NOTE: strings in the CASE statement must match
         ;       those in the datasets array defined in the
         ;       ace_filesel routine.
         WIDGET_CONTROL, ev.ID, GET_VALUE=dataset
         ds = dataset[ev.INDEX]
         CASE (ds) OF
            'Any'                       : ds = '*'
            'CMAP'                      : ds = 'CMAP'
            'NOAA OLR'                  : ds = 'NOAA'
            'Rainguage'                 : ds = '{cpc,nam,sa}'
            '   USA'                    : ds = 'cpc'
            '   North America'          : ds = 'nam'
            '   South America'          : ds = 'sa'
            'NCEP Reanalysis'           : ds = 'NCEP'
            'NH SLP charts'             : ds = 'slp????'
            'AMIP Models'               : ds = '{ens,cola,dnm,geos,gfdl2,iap,iitm,iprc,mri,ncar,snu,suny}'
            '   Ensemble mean'          : ds = 'ens'
            '   cola'                   : ds = 'cola'
            '   dnm'                    : ds = 'dnm'
            '   geos'                   : ds = 'geos'
            '   gfdl'                   : ds = 'gfdl2'
            '   iap'                    : ds = 'iap'
            '   iitm'                   : ds = 'iitm'
            '   iprc'                   : ds = 'iprc'
            '   mri'                    : ds = 'mri'
            '   ncar'                   : ds = 'ncar'
            '   snu'                    : ds = 'snu'
            '   suny'                   : ds = 'suny'
            'ENSO Composite'            : ds = 'W-C'
            'CCM3 - CSM1.3 Model'       : ds = '{CCM3,CSM130,CSM.CO2,CSM.MOD52}'
            '   CCM3'                   : ds = 'CCM3'
            '   CSM130'                 : ds = 'CSM130'
            '   2xCO2'                  : ds = 'CSM.CO2'
            '   Modern - Preindustrial' : ds = 'CSM.MOD52'
            'GFDL 600 year'             : ds = 'GFDL*'
            'Forecast errors'           : ds = '*fcst'
            Else     :
         ENDCASE
         WIDGET_CONTROL, state.dsText, SET_VALUE=state.dsDesc[ev.INDEX]
         filt = STRSPLIT(state.filter, '.', /EXTRACT)
         filt[2] = ds
         state.filter = STRJOIN(filt, '.')
         acefilesel_update_list, state
         new_event = {AFS_EVENT, ev.top, ev.top, 0L, $
            '', 0L, state.filter}
      END

      state.level: BEGIN
         ; Handle events from the level pulldown menu,
         ; updating the file listing based on the selected
         ; filter value.
         
         ; Stash the selection index in the afs_com COMMON block
         lvIdx = ev.INDEX

         ; NOTE: strings in the CASE statement must match
         ;       those in the levels array defined in the
         ;       ace_filesel routine.
         IF (ev.INDEX eq -1) THEN BEGIN
            lv = ev.STR
         ENDIF ELSE BEGIN
            WIDGET_CONTROL, ev.ID, GET_VALUE=level
            lv = level[ev.INDEX]
         ENDELSE
         CASE (lv) OF
            'Any'        : lv = '*'
            '2D (sfc, etc- called 0 mb)'    : lv = '0'
            '1-99 mb'    : lv = '??'
            '100-199 mb' : lv = '1??'
            '200-299 mb' : lv = '2??'
            '300-399 mb' : lv = '3??'
            '400-499 mb' : lv = '4??'
            '500-599 mb' : lv = '5??'
            '600-699 mb' : lv = '6??'
            '700-799 mb' : lv = '7??'
            '800-899 mb' : lv = '8??'
            '900-999 mb' : lv = '9??'
            '1000 mb'    : lv = '1000'
            Else         :
         ENDCASE
         ;IF (lv EQ 'Any') THEN lv = '*'
         ;IF (lv EQ 'Surface (0 mb)') THEN lv = '0'
         filt = STRSPLIT(state.filter, '.', /EXTRACT)
         filt[1] = lv
         state.filter = STRJOIN(filt, '.')
         acefilesel_update_list, state
         new_event = {AFS_EVENT, ev.top, ev.top, 0L, $
            '', 0L, state.filter}
      END

      state.type: BEGIN
         ; Handle events from the type pulldown menu,
         ; updating the file listing based on the selected
         ; filter value.
         
         ; Stash the selection index in the afs_com COMMON block
         dtIdx = ev.INDEX

         ; NOTE: strings in the CASE statement must match
         ;       those in the dsType array defined in the
         ;       ace_filesel routine.
         WIDGET_CONTROL, ev.ID, GET_VALUE=type
         tp = type[ev.INDEX]
         CASE (tp) OF
            'Any'                     : tp = '*'
            'Temperature'             : tp = '{air,skt}*'
            'Velocity Potential'      : tp = 'chi*'
            'Divergence'              : tp = 'div*'
            'SLP decadal differences' : tp = 'dslp*'
            'Heating'                 : tp = 'heating'
            'Heights'                 : tp = 'hgt'
            'OLR'                     : tp = 'olr*'
            'Omega'                   : tp = 'omega*'
            'pr* - Rain, PW, etc.'    : tp = 'pr*'
            'Stream Function'         : tp = 'psi*'
            'Relative Humidity'       : tp = 'rhum*'
            'Specific Humidity'       : tp = 'shum*'
            'Sea Level Pressure'      : tp = 'slp*'
            'Tropopause Pressure'     : tp = 'trp*'
            'Eddy (<N day) v stdev.'  : tp = 'v?d*'
            'Vorticity'               : tp = 'vort*'
            'Wind Components'         : tp = '?wnd*'
            ELSE                      : tp = tp +'*'
         ENDCASE
         filt = STRSPLIT(state.filter, '.', /EXTRACT)
         filt[0] = tp
         state.filter = STRJOIN(filt, '.')
         acefilesel_update_list, state
         new_event = {AFS_EVENT, ev.top, ev.top, 0L, $
            '', 0L, state.filter}
      END

      ELSE: BEGIN
         ; If we get here, something is wrong.
         result=DIALOG_MESSAGE('Unknown event.',/ERROR)
      END

   ENDCASE

   ; Stash the filter in the afs_com COMMON block
   fs_filter = state.filter

   ; Restore the state structure and return the new event.
   WIDGET_CONTROL, ev.TOP, SET_UVALUE=state, /NO_COPY
   RETURN, new_event

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; We got a kill request. Clean up and return the filename.
PRO acefilesel_kill, id

   COMPILE_OPT hidden, strictarr

   ; Remember settings bewtween invocations of the file selection
   ; dialog within a single ACE session.
   COMMON afs_com, fname, dtIdx, lvIdx, dsIdx, fs_filter

   ;Retrieve the state information.
   WIDGET_CONTROL, id, GET_UVALUE=state, /NO_COPY

   ; Leave us where we started
   CD, state.oldPath

   ; Clean up pointers
   PTR_FREE, state.dFiles

   ; Return the full path to the selected file.
   IF (state.filename NE '') THEN BEGIN
     fname=state.path + PATH_SEP() + state.filename
   ENDIF ELSE BEGIN
     fname=''
   ENDELSE

END

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; Main function
FUNCTION ace_filesel, PATH = path, HOME = home

COMPILE_OPT strictarr, hidden
ON_ERROR, 2

   ; Remember settings bewtween invocations of the file selection
   ; dialog within a single ACE session.
   COMMON afs_com, fname, dtIdx, lvIdx, dsIdx, fs_filter

   ; Set the default value of the file selection filter.
   IF (SIZE(fs_filter, /TYPE) EQ 0) THEN fs_filter = '*.*.*.*.ltm.*'

   IF (~KEYWORD_SET(HOME)) THEN BEGIN
      baseinfo = ROUTINE_INFO('ace_filesel', /FUNCTIONS, /SOURCE)
      home=FILE_DIRNAME(FILE_DIRNAME(baseinfo.path))
   ENDIF

   ; Dataset descriptions.
   dsDesc = ['Pick a datafile at right, or use pulldown menus above to shorten the list. ' + $
             'Much free data from cdc.noaa.gov, Thanks CDC! (now PSD)' , $
             'CMAP (Xie-Arkin) global precip (pentad)', $
             'NOAA Interpolated OLR (outgoing longwave) from satellites', $
             'Gridded rainguage datasets', $
             'CPC US 0.25 degree grid, 1948-1998', $
             'CPC US-Mexico gridded set', $
             'South American gauge rain (courtesy Brant.Liebmann@noaa.gov)', $
             'NCEP/NCAR reanalysis data, 1969-96 daily climatology', $
             '20th century NH Sea Level Pressure from digitized charts (NCAR-Trenberth dataset)', $
             'AMIP Model outputs (Kang et al. 2002)', $
             'ensemble mean of 10 models', $
             'COLA model', $
             'DNM model (German I think?)', $
             'GEOS model (NASA)', $
             'GFDL model', $
             'IAP model (Chinese)', $
             'IITM model (Indian)', $
             'IPRC model (an ECHAM version)', $
             'MRI model (Japan)', $
             'NCAR model (CCM3 I think?)', $
             'SNU model (Korea)', $
             'SUNY model (a GISS version I think?)', $
             'ENSO (Nino minus Nina) composite seasonal cycle from daily NCEP reanalysis', $
             'NCAR CCM3 (atm+land only) - CSM1.3 (coupled ocean+ice) model data: ', $
             'CCM3 data (NCAR land+atm model, about 30 years daily climo)', $
             'CSM130 - NCAR CSM1.3 coupled model, 130 years daily climo', $
             'CSM-CO2: difference data, doubled-CO2 minus preindustrial', $
             'CSM-MOD52: the latest 52 years of a coupled model run, minus preindustrial', $
             '600 years (!) from an old GFDL GCM (DTEPOGA runs, ref Alexander, Scott)', $
             'Reforecast model (like NCEP reanalysis model) errors climo (forecast - verification)' $
            ]
   ; Define the filesel event structure.
   defining = {AFS_EVENT, $
               ID: 0L, $
               TOP: 0L, $
               HANDLER: 0L, $
               VALUE: '', $
               DONE: 0L, $
               FILTER: '' $
              }

   ; Define the state structure.
   state = {dirSel:   0L, $
           helpBut:   0L, $
           openBut:   0L, $
           cancBut:   0L, $
           fileList:  0L, $
           pathLab:   0L, $
           fnameText: 0L, $
           filter:    fs_filter, $
           dFiles:     PTR_NEW(), $
           oldPath:   '', $
           path:      '', $
           helpdir:   home+PATH_SEP()+'resource', $
           filename:  '', $
           dataset:   0L, $
           level:     0L, $
           type:      0L, $
           dsText:    0L, $
           dsDesc:    dsDesc $
          }

   ;ON_ERROR, 2

   ; Our top-level base
   tlb = WIDGET_BASE(/COLUMN, $
      TITLE='Choose an ACE dataset', $
      TLB_FRAME_ATTR=1)

   ; Some inside bases
   midbase = WIDGET_BASE(tlb, /ROW)
   lbase = WIDGET_BASE(midbase, /COLUMN)
   rbase = WIDGET_BASE(midbase, /COLUMN)

   ; Handle a user-specified path
   IF ((N_ELEMENTS(path) GT 0) && (FILE_TEST(path, /DIRECTORY)) ) THEN BEGIN
      CD, CURRENT=oldPath, path
      state.oldPath = oldPath
      state.path = path
   ENDIF ELSE BEGIN
      CD, CURRENT=path
      state.path = path
      state.oldPath = path
   ENDELSE

   ; Get the initial file listing
   PTR_FREE, state.dFiles
   dFiles = acefilesel_GetFiles(FILTER=state.filter)
   IF (SIZE(dFiles, /TYPE) NE 7) THEN dFiles=''
   state.dFiles = PTR_NEW(dFiles)

   ; Bitmap for directory chooser button.
   bitmap_filename = FILEPATH('open.bmp', $
      SUBDIRECTORY = ['resource','bitmaps'])

   ; Build the path label display row
   pathLabBase = WIDGET_BASE(rbase, /ROW, XPAD=0)

   ; Path listing
   state.pathLab = WIDGET_TEXT(pathLabBase, $
      VALUE=path, $
      EVENT_FUNC='acefilesel_event', $
      XSIZE=28, $
      YSIZE=1, $
      /EDITABLE)

   ; Button to select a new directory
   state.dirSel = WIDGET_BUTTON(pathLabBase, $
      VALUE=bitmap_filename, $
      EVENT_FUNC='acefilesel_event', $
      UVALUE='dirSel', $
      /BITMAP, $
      /DYNAMIC_RESIZE, $
      TOOLTIP='Select a data directory')

   ; File list for current directory
   state.fileList = WIDGET_LIST(rbase, VALUE=dFiles, $
      UVALUE='fileList',$
      EVENT_FUNC='acefilesel_event', $
      UNAME='ace_filesel_FILELIST', $
      YSIZE=8)

   ; Build a base for the filname display
   fileBase = WIDGET_BASE(rbase, COLUMN=2, XPAD=0)

   fileLabel = WIDGET_LABEL(fileBase, $
      VALUE='Filename: ', $
      /ALIGN_LEFT, $
      FRAME=0)

   pathGeom = WIDGET_INFO(pathLabBase, /GEOMETRY)
   fileLabelGeom = WIDGET_INFO(fileLabel, /GEOMETRY)

   state.fnameText = WIDGET_TEXT(fileBase, $
      EVENT_FUNC='acefilesel_event', $
      /EDITABLE, $
      SCR_XSIZE=pathGeom.XSIZE-fileLabelGeom.XSIZE, $
      /ALL_EVENTS, $
      VALUE=state.filename, $
      UNAME='ace_filesel_FILENAME')

   expLabel = WIDGET_LABEL(lBase, $
      VALUE = 'Use the pulldown menus', $
      FRAME=0)
   expLabel = WIDGET_LABEL(lBase, $
      VALUE = 'to select a dataset', $
      FRAME=0)
   spacer = WIDGET_BASE(lBase, YSIZE=10)

   ; Get the size of the longest label, so we can line
   ; things up nicely.

   ; Datatype pulldown menu
   dtBase = WIDGET_BASE(lBase, /ROW)
   dsTypes = ['Any', $
              'Divergence', $
              'Eddy (<N day) v stdev.', $
              'Heating', $
              'Heights', $
              'OLR', $
              'Omega', $
              'pr* - Rain, PW, etc.', $
              'Relative Humidity', $
              'Sea Level Pressure', $
              'SLP decadal differences', $
              'Stream Function', $
              'Specific Humidity', $
              'Temperature', $
              'Tropopause Pressure', $
              'Velocity Potential', $
              'Vorticity', $
              'Wind Components' $
             ]
   ; NOTE: The strings in the dsTypes array must match the strings
   ;       in the state.types CASE statement in acefilesel_event.
   dtLabel = WIDGET_LABEL(dtBase, $
      VALUE='Variable: ', $
      XSIZE = labelSize, $
      /ALIGN_RIGHT, $
      FRAME=0)
   state.type = WIDGET_DROPLIST(dtBase, $
      VALUE=dsTypes, $
      EVENT_FUNC='acefilesel_event', $
      UVALUE='tpPull')

   ; Set the droplist value from the afs_com COMMON block
   WIDGET_CONTROL, state.type, SET_DROPLIST_SELECT=dtIdx

   ; Level pulldown menu
   lvBase = WIDGET_BASE(lBase, /ROW)
   levels = ['Any', $
             '2D (sfc, etc- called 0 mb)', $
             '1-99 mb', '100-199 mb', '200-299 mb', $
             '300-399 mb', '400-499 mb', '500-599 mb', '600-699 mb', $
             '700-799 mb', '800-899 mb', '900-999 mb', '1000 mb']
   ; NOTE: The strings in the levels array must match the strings
   ;       in the state.levels CASE statement in acefilesel_event.
   lvLabel = WIDGET_LABEL(lvBase, $
      VALUE='Level: ', $
      XSIZE = labelSize, $
      /ALIGN_RIGHT, $
      FRAME=0)

   state.level = WIDGET_DROPLIST(lvBase, $
      VALUE=levels, $
      EVENT_FUNC='acefilesel_event', $
      UVALUE='lvPull')

   ; Set the droplist value from the afs_com COMMON block
   WIDGET_CONTROL, state.level, SET_DROPLIST_SELECT=lvIdx

   ; Dataset pulldown menu
   dsBase = WIDGET_BASE(lBase, /ROW)
   datasets = ['Any', $
               'CMAP', $
               'NOAA OLR', $
               'Rainguage', $
               '   USA', $
               '   North America', $
               '   South America', $
               'NCEP Reanalysis', $
               'NH SLP Decades', $
               'AMIP Models', $
               '   Ensemble mean', $
               '   cola', $
               '   dnm', $
               '   geos', $
               '   gfdl2', $
               '   iap', $
               '   iitm', $
               '   iprc', $
               '   mri', $
               '   ncar', $
               '   snu', $
               '   suny', $
               'ENSO Composite', $
               'CCM3 - CSM1.3 Model', $
               '   CCM3', $
               '   CSM130', $
               '   2xCO2', $
               '   Modern - Preindustrial', $
               'GFDL 600 year', $
               'Forecast errors' $
              ]
   ; NOTE: The strings in the datasets array must match the strings
   ;       in the state.datasets CASE statement in acefilesel_event.
   ; NOTE: Dataset descriptions are in the dsDesc array, defined
   ;       elsewhere in this routine.

   dsLabel = WIDGET_LABEL(dsBase, $
      VALUE='Dataset: ', $
      /ALIGN_RIGHT, $
      FRAME=0)
   state.dataset = WIDGET_DROPLIST(dsBase, $
     VALUE=datasets, $
     EVENT_FUNC='acefilesel_event', $
     UVALUE='dsPull')

   ; Set the droplist value from the afs_com COMMON block
   WIDGET_CONTROL, state.dataset, SET_DROPLIST_SELECT=dsIdx

   ; Get the maximum size of the label.
   labelSize = (WIDGET_INFO(dtLabel, /GEOMETRY)).scr_xsize

   WIDGET_CONTROL, dsLabel, XSIZE=labelSize
   WIDGET_CONTROL, lvLabel, XSIZE=labelSize

   ; Get the size of the variable pulldown menu, so we can
   ; make all the pulldowns the same size.
   dsGeom = WIDGET_INFO(state.dataset, /GEOMETRY)

   WIDGET_CONTROL, state.level, XSIZE=dsGeom.XSIZE
   WIDGET_CONTROL, state.type, XSIZE=dsGeom.XSIZE

   dsBase = WIDGET_BASE(lBase, /ROW)
   state.dsText = WIDGET_TEXT(dsBase, $
      SCR_XSIZE=labelSize+dsGeom.XSIZE, $
      FRAME=1, $
      YSIZE=4, $
      WRAP=1, $
      VALUE=dsDesc[0])

   ; Grab some geometry to help with alignment.
   lbGeom = WIDGET_INFO(lbase, /GEOMETRY)
   rbGeom = WIDGET_INFO(rbase, /GEOMETRY)

   ; This spacer will help align the OK and Cancel buttons.
   spacer = WIDGET_BASE(rBase)

   ; Base for OK and Cancel buttons. Note that these use
   ; the "main" event handler.
   buttonBase = WIDGET_BASE(rbase, /ROW, /ALIGN_RIGHT)
   state.helpBut = WIDGET_BUTTON(buttonBase, $
      VALUE='Help', $
      UVALUE='helpBut', $
      UNAME='ace_filesel_HELP')
   bspace = WIDGET_BASE(buttonBase, XSIZE=40)
   state.openBut = WIDGET_BUTTON(buttonBase, $
      VALUE='  OK  ', $
      UVALUE='openBut', $
      UNAME='ace_filesel_OPEN')
   bspace = WIDGET_BASE(buttonBase, XSIZE=5)
   state.cancBut = WIDGET_BUTTON(buttonBase, $
      VALUE='Cancel', $
      UVALUE='cancBut', $
      UNAME='ace_filesel_CANCEL')

   ; Do some geometry figuring to get the OK and Cancel
   ; buttons to align correctly.
   IF (!VERSION.OS_FAMILY EQ 'Windows') THEN BEGIN
      bbGeom = WIDGET_INFO(buttonBase, /GEOMETRY)
      WIDGET_CONTROL, spacer, $
         YSIZE=lbGeom.YSIZE-rbGeom.YSIZE-bbGeom.YSIZE-bbGeom.YPAD
   ENDIF

   cbGeom = WIDGET_INFO(state.cancBut, /GEOMETRY)
   WIDGET_CONTROL, state.openBut, XSIZE=cbGeom.XSIZE
   WIDGET_CONTROL, state.helpBut, XSIZE=cbGeom.XSIZE


   ; Leave ourselves where we started
   CD, state.oldPath

   ; Realize widgets and store the state structure
   WIDGET_CONTROL, tlb, /REALIZE
   WIDGET_CONTROL, tlb, SET_UVALUE = state, /NO_COPY

   ; Xmanager takes care of everything.
   XMANAGER, 'ace_filesel', tlb, CLEANUP='acefilesel_kill'

   ; Return the full path to the selected file.
   RETURN, fname

END
