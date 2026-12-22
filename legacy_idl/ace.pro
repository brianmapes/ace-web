;;;;;;;;;;The Annual Cycle Explorer
;;;;;;;;;;Created by Brian Mapes, widget version by Nik Buenning
;;; Copyright 2004. Contact mapes@miami.edu for more information

;;;; A set of  display settings is stored in a structure
;;;; called info, as info.xxxx . When a redraw operation takes place,
;;;; this info is implemented to create plots. Other operations like
;;;; buttons and menus all just update this info structure. Its
;;;; elements include spatial and temporal windowing, type of plot
;;;; like harmonic phases or amplitudes, means or HF anomalies,
;;;; etc. These are sufficient to produce the desired plot, and
;;;; can be saved off to a file and reloaded for returning to a
;;;; given phenomenon for further refinement.

PRO ace, INFO=info

; ACE window sets are numbered. Stash the window set number
; in a common block (that is, a global variable)
COMMON ACE_GLOBAL, ace_winset_num

; Check the input INFO keyword. If it is a structure variable,
; we're launching an ACE instance from within an existing ACE,
; so we'll re-use many existing settings.
running = (SIZE(info, /TYPE) EQ 8) ? 1 : 0

; If ACE is not already running, do some setup tasks.
IF (running EQ 0) THEN BEGIN

   ; Locate ACE and set !PATH
   baseinfo=ROUTINE_INFO('ace', /SOURCE)
   pathdir=FILE_DIRNAME(baseinfo.path)
   datadir=pathdir+PATH_SEP()+'data'
   codedir=pathdir+PATH_SEP()+'code'
   CD, pathdir
   !PATH = EXPAND_PATH(codedir) + PATH_SEP(/SEARCH_PATH) + $
           EXPAND_PATH(pathdir) + PATH_SEP(/SEARCH_PATH) + $
           !PATH

   ; These are now in !PATH, but since the ACE routine was
   ; already compiled, it doesn't know about them yet. Declare
   ; them as functions.
   FORWARD_FUNCTION ace_info_struct, ace_create_ui, create_window, $
      get_drawable_idx, get_pinfo, get_prefs, make_output_filename, $
      map_midpoint, str

   ; X-Windows systems (except for the Macintosh) tend not to
   ; provide backing store. Ask IDL to provide backing store.
   IF (!VERSION.OS_FAMILY NE 'Windows') && (!VERSION.OS NE 'MacOS') THEN $
      DEVICE, RETAIN=2

   ; Get supporting routines compiled
   ACE_PROGRAMS
   ACE_RUBBERBAND

   ; Define the info structure.
   ; This structure contains data (or pointers to data) used
   ; each time a window is drawn.
   info = ACE_INFO_STRUCT(pathdir)

ENDIF

; Put the info structure in a pointer
pInfo = PTR_NEW(info, /NO_COPY)

; Set some defaults
LOADCT, (*pInfo).prefs.colortable, /SILENT
DEVICE, DECOMPOSED=0
!X.STYLE = 1
!Y.STYLE = 1
!X.S = [0,1]
!Y.S = [0,1]
!P.FONT = -1
!P.COLOR = 255

; Window sets are numbered, and the number is stored in the
; ace_winset_num variable in the ACE_GLOBAL common block.
; Update the window set number when a new window set is
; created.
ace_winset_num = (SIZE(ace_winset_num, /TYPE) EQ 0) ? 1 : ++ace_winset_num


; Create the user interface
tlb = ACE_CREATE_UI(pInfo)

; If ACE is not already reunning, load the default dataset
; using the data loader routine. Otherwise we've already got
; a dataset in the info structure.
fake_event = {ID:(*pInfo).widgets.tlb, $
              TOP:(*pInfo).widgets.tlb, $
              HANDLER:(*pInfo).widgets.tlb}

IF (running EQ 0) THEN BEGIN
   ; If the yearfile specified in the info structure is
   ; readable, load it. Otherwise prompt.
   IF FILE_TEST((*pInfo).yearfile, /READ) THEN BEGIN
      ACE_LOAD_DATA, pInfo
   ENDIF ELSE BEGIN
      ACE_DO_LOAD, fake_event
   ENDELSE
ENDIF ELSE BEGIN
   ; Make sure the zoomout button reflects reality
   IF ((*pInfo).zoomed EQ 1) THEN BEGIN
      m_zoomout  = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='m_zoomout')
      tb_zoomout = WIDGET_INFO((*pInfo).widgets.tlb, FIND_BY_UNAME='tb_zoomout')
      WIDGET_CONTROL, m_zoomout, SENSITIVE=1
      WIDGET_CONTROL, tb_zoomout, SENSITIVE=1
   ENDIF
   ; Draw the map?
   IF ((*pInfo).prefs.autoredraw EQ 1) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ACE_DRAW, fake_event
   ENDIF
ENDELSE

; Manage the main windows
XMANAGER, 'ace', (*pInfo).widgets.tstlb, /NO_BLOCK, $
    EVENT_HANDLER='tsbase_handler'

XMANAGER, 'ace', tlb, /NO_BLOCK, EVENT_HANDLER='tlb_handler'

; Force the main ACE window to have the focus.
WIDGET_CONTROL, (*pInfo).widgets.mapdraw, /INPUT_FOCUS

END
