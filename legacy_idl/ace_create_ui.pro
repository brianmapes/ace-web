FUNCTION create_window, tlb, $ ; {{{
   EOFWIN=eofwin, $
   INTWIN=intwin, $
   LLTWIN=lltwin, $
   TSWIN=tswin

   COMMON ACE_GLOBAL, ace_winset_num

   WIDGET_CONTROL, tlb, GET_UVALUE=pInfo

   title='title'

   IF ( KEYWORD_SET(eofwin) ) THEN BEGIN ; {{{
      title = 'HF Principal Components ['+STR(ace_winset_num)+']'
      icon = 0
      base = WIDGET_BASE(COLUMN=1, $
         TLB_SIZE_EVENTS=1, $
         TLB_MOVE_EVENTS=1, $
         TLB_KILL_REQUEST_EVENTS=1, $
         GROUP_LEADER=tlb, $
         MAP=0, $
         XOFFSET = (*pInfo).prefs.eofwin_xoffset, $
         YOFFSET = (*pInfo).prefs.eofwin_yoffset, $
         TITLE=title, $
         EVENT_PRO='eofbase_handler')
      draw = WIDGET_DRAW(base, $
         UNAME='draw', $
         SCROLL=0, $
         BUTTON_EVENTS = 1, $
         KEYBOARD_EVENTS = 1, $
         XSIZE=(*pInfo).prefs.eofwin_xsize, $
         YSIZE=(*pInfo).prefs.eofwin_ysize)
      context = WIDGET_BASE(draw, /CONTEXT_MENU, $
         UNAME='context')
      button = WIDGET_BUTTON(context, $
         VALUE='Export this window to image file', $
         UNAME='exportIMG', $
         UVALUE='eofwin', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to image files', $
         UNAME='exportIMG', $
         UVALUE='all', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to PostScript file', $
         UNAME='exportPS', $
         UVALUE='eofwin', $
         EVENT_PRO='plotcontext')
      (*pInfo).widgets.eoftlb = base
   ENDIF ;}}}

   IF ( KEYWORD_SET(intwin) ) THEN BEGIN ; {{{
      title = 'Interannual Plots ['+STR(ace_winset_num)+']'
      icon = 0
      base = WIDGET_BASE(COLUMN=1, $
         TLB_SIZE_EVENTS=1, $
         TLB_MOVE_EVENTS=1, $
         TLB_KILL_REQUEST_EVENTS=1, $
         GROUP_LEADER=tlb, $
         ;MAP=0, $
         XOFFSET = (*pInfo).prefs.intwin_xoffset, $
         YOFFSET = (*pInfo).prefs.intwin_yoffset, $
         TITLE=title, $
         EVENT_PRO='intbase_handler')
      draw = WIDGET_DRAW(base, $
         UNAME='draw', $
         BUTTON_EVENTS = 1, $
         XSIZE=(*pInfo).prefs.intwin_xsize, $
         YSIZE=(*pInfo).prefs.intwin_ysize)
      context = WIDGET_BASE(draw, /CONTEXT_MENU, $
         UNAME='context')
      button = WIDGET_BUTTON(context, $
         VALUE='Export this window to image file', $
         UNAME='exportIMG', $
         UVALUE='intwin', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export this window to PostScript file', $
         UNAME='exportPS', $
         UVALUE='intwin', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Save interannual data as NetCDF file', $
         UNAME='cm_exportNetCDF', $
         UVALUE='intwin', $
         EVENT_PRO='exportNetCDF')
      (*pInfo).widgets.inttlb = base
      win = get_drawable_idx(base)
      ;void = dialog_message(['Base: '+strtrim(string(base),2), $
      ;   'Win idx in create: '+strtrim(string(win),2)])
   ENDIF ; }}}

   IF ( KEYWORD_SET(lltwin) ) THEN BEGIN ; {{{
      title = 'Latitude-time, Longitude-time ['+STR(ace_winset_num)+']'
      icon = 0
      base = WIDGET_BASE(COLUMN=1, $
         TLB_SIZE_EVENTS=1, $
         TLB_MOVE_EVENTS=1, $
         TLB_KILL_REQUEST_EVENTS=1, $
         GROUP_LEADER=tlb, $
         MAP=0, $
         XOFFSET = (*pInfo).prefs.lltwin_xoffset, $
         YOFFSET = (*pInfo).prefs.lltwin_yoffset, $
         TITLE=title, $
         EVENT_PRO='lltbase_handler')
      draw = WIDGET_DRAW(base, $
         UNAME='draw', $
         BUTTON_EVENTS = 1, $
         KEYBOARD_EVENTS = 1, $
         XSIZE=(*pInfo).prefs.lltwin_xsize, $
         YSIZE=(*pInfo).prefs.lltwin_ysize)
      context = WIDGET_BASE(draw, /CONTEXT_MENU, $
         UNAME='context')
      button = WIDGET_BUTTON(context, $
         VALUE='Export this window to image file', $
         UNAME='exportIMG', $
         UVALUE='lltwin', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to image files', $
         UNAME='exportIMG', $
         UVALUE='all', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to PostScript file', $
         UNAME='exportPS', $
         UVALUE='lltwin', $
         EVENT_PRO='plotcontext')
      (*pInfo).widgets.lltimetlb = base
   ENDIF ; }}}

   IF ( KEYWORD_SET(tswin) ) THEN BEGIN ; {{{

      title = 'Time Series ['+STR(ace_winset_num)+']'
      icon = 0
      base = WIDGET_BASE(COLUMN=1, $
         TLB_SIZE_EVENTS=1, $
         TLB_MOVE_EVENTS=1, $
         TLB_KILL_REQUEST_EVENTS=1, $
         GROUP_LEADER=tlb, $
         XOFFSET = (*pInfo).prefs.tswin_xoffset, $
         YOFFSET = (*pInfo).prefs.tswin_yoffset, $
         TITLE=title, $
         EVENT_PRO='tsbase_handler')
      draw = WIDGET_DRAW(base, $
         UNAME='draw', $
         XSIZE=(*pInfo).prefs.tswin_xsize, $
         YSIZE=(*pInfo).prefs.tswin_ysize, $
         BUTTON_EVENTS = 1, $
         MOTION_EVENTS = 1, $
         EVENT_PRO='rubberts')
      context = WIDGET_BASE(draw, /CONTEXT_MENU, $
         UNAME='context')
      button = WIDGET_BUTTON(context, $
         VALUE='Export this window to image file', $
         UNAME='exportIMG', $
         UVALUE='tswin', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to image files', $
         UNAME='exportIMG', $
         UVALUE='all', $
         EVENT_PRO='plotcontext')
      button = WIDGET_BUTTON(context, $
         VALUE='Export all windows to PostScript file', $
         UNAME='exportPS', $
         UVALUE='tswin', $
         EVENT_PRO='plotcontext')
      (*pInfo).widgets.tstlb = base

      (*pInfo).drawts = 1

   ENDIF ; }}}

   state = { tlb:tlb, draw:draw, title:title, icon:icon }

   WIDGET_CONTROL, base, SET_UVALUE=state

   RETURN, base

END ; }}}

PRO tlb_handler, event ; {{{

   CASE (TAG_NAMES(event, /STRUCTURE)) OF

      'WIDGET_KILL_REQUEST': BEGIN
         ace_quit, event
         END
      'WIDGET_BASE': BEGIN
         ;WIDGET_CONTROL, event.top, GET_UVALUE = map_state
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, (*pInfo).widgets.mapdraw, $
            DRAW_XSIZE = event.x, $
            DRAW_YSIZE = event.y
         (*pInfo).xmap = event.x
         (*pInfo).ymap = event.y
         (*pInfo).prefs.mapwin_xsize = event.x
         (*pInfo).prefs.mapwin_ysize = event.y
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.mapwin_xoffset=offset[0]
         (*pInfo).prefs.mapwin_yoffset=offset[1]
         WIDGET_CONTROL, (*pInfo).widgets.mapdraw, GET_VALUE=win
         WSET, win
         (*pInfo).drawmap = 1
         ;(*pInfo).drawts = 0
         IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
         (*pInfo).drawts = 1
         END
      'WIDGET_TLB_MOVE': BEGIN
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.mapwin_xoffset=offset[0]
         (*pInfo).prefs.mapwin_yoffset=offset[1]
         END
      'WIDGET_TIMER': BEGIN
            WIDGET_CONTROL, event.id, TIMER=0.5
         END
      ELSE:

   ENDCASE

END ; }}}

PRO tsbase_handler, event ; {{{

   WIDGET_CONTROL, event.id, GET_UVALUE=state
   WIDGET_CONTROL, state.tlb, GET_UVALUE=pInfo

   CASE (TAG_NAMES(event, /STRUCTURE)) OF

      'WIDGET_KILL_REQUEST': BEGIN
         WIDGET_CONTROL, event.id, /DESTROY
         (*pInfo).drawts = 1
         END
      'WIDGET_BASE': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = ts_state
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, ts_state.draw, $
            DRAW_XSIZE = event.x, $
            DRAW_YSIZE = event.y
         (*pInfo).xts = event.x
         (*pInfo).yts = event.y
         (*pInfo).prefs.tswin_xsize = event.x
         (*pInfo).prefs.tswin_ysize = event.y
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.tswin_xoffset=offset[0]
         (*pInfo).prefs.tswin_yoffset=offset[1]
         ;WIDGET_CONTROL, ts_state.draw, GET_VALUE=win
         ;WSET, win
         (*pInfo).drawts = 1
         (*pInfo).drawmap = 0
         IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
         (*pInfo).drawmap = 1
         END
      'WIDGET_TLB_MOVE': BEGIN
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.tswin_xoffset=offset[0]
         (*pInfo).prefs.tswin_yoffset=offset[1]
         END
      'WIDGET_TLB_ICONIFY': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = ts_state
         ts_state.icon = event.iconify
         WIDGET_CONTROL, event.top, SET_UVALUE = ts_state
         END
      ELSE:

   ENDCASE

END ; }}}

PRO eofbase_handler, event ; {{{

   pInfo = GET_PINFO(event)

   CASE (TAG_NAMES(event, /STRUCTURE)) OF

      'WIDGET_KILL_REQUEST': BEGIN
         WIDGET_CONTROL, event.top, /DESTROY
         (*pInfo).drawts = 1
         END
      'WIDGET_BASE': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = eof_state
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, eof_state.draw, $
            DRAW_XSIZE = event.x, $
            DRAW_YSIZE = event.y
         (*pInfo).prefs.eofwin_xsize = event.x
         (*pInfo).prefs.eofwin_ysize = event.y
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.eofwin_xoffset=offset[0]
         (*pInfo).prefs.eofwin_yoffset=offset[1]
         ;WIDGET_CONTROL, eof_state.draw, GET_VALUE=win
         ;WSET, win
         (*pInfo).drawts = 1
         (*pInfo).drawmap = 0
         IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
         (*pInfo).drawmap = 1
         END
      'WIDGET_DRAW': BEGIN
         ; Context menu
         IF (event.RELEASE EQ 4) THEN BEGIN
            cID = WIDGET_INFO(event.id, FIND_BY_UNAME='context')
            WIDGET_DISPLAYCONTEXTMENU, event.id, event.x, event.y, cID
         ENDIF
         END
      'WIDGET_TLB_MOVE': BEGIN
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.eofwin_xoffset=offset[0]
         (*pInfo).prefs.eofwin_yoffset=offset[1]
         END
      'WIDGET_TLB_ICONIFY': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = eof_state
         eof_state.icon = event.iconify
         WIDGET_CONTROL, event.top, SET_UVALUE = eof_state
         END
      ELSE:

   ENDCASE

END ; }}}

PRO lltbase_handler, event ; {{{


   pInfo = GET_PINFO(event)

   CASE (TAG_NAMES(event, /STRUCTURE)) OF

      'WIDGET_KILL_REQUEST': BEGIN
         WIDGET_CONTROL, event.id, /DESTROY
         (*pInfo).drawts = 1
         END
      'WIDGET_BASE': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = llt_state
         WIDGET_CONTROL, llt_state.draw, $
            DRAW_XSIZE = event.x, $
            DRAW_YSIZE = event.y
         (*pInfo).prefs.lltwin_xsize = event.x
         (*pInfo).prefs.lltwin_ysize = event.y
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.lltwin_xoffset=offset[0]
         (*pInfo).prefs.lltwin_yoffset=offset[1]
         ;WIDGET_CONTROL, llt_state.draw, GET_VALUE=win
         ;WSET, win
         (*pInfo).drawts = 1
         (*pInfo).drawmap = 0
         IF PTR_VALID((*pInfo).pData_wf) THEN ace_draw, event
         (*pInfo).drawmap = 1
         END
      'WIDGET_TLB_MOVE': BEGIN
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.lltwin_xoffset=offset[0]
         (*pInfo).prefs.lltwin_yoffset=offset[1]
         END
      'WIDGET_DRAW': BEGIN
         ; Context menu
         IF (event.RELEASE EQ 4) THEN BEGIN
            cID = WIDGET_INFO(event.id, FIND_BY_UNAME='context')
            WIDGET_DISPLAYCONTEXTMENU, event.id, event.x, event.y, cID
         ENDIF
         END
      'WIDGET_TLB_ICONIFY': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = llt_state
         llt_state.icon = event.iconify
         WIDGET_CONTROL, event.top, SET_UVALUE = llt_state
         END
       ELSE:

   ENDCASE

END ; }}}

PRO intbase_handler, event ; {{{

   pInfo = GET_PINFO(event)

   CASE (TAG_NAMES(event, /STRUCTURE)) OF

      'WIDGET_KILL_REQUEST': BEGIN
         WIDGET_CONTROL, event.id, /DESTROY
         END
      'WIDGET_BASE': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = int_state
         WIDGET_CONTROL, int_state.draw, $
            DRAW_XSIZE = event.x, $
            DRAW_YSIZE = event.y
         (*pInfo).prefs.intwin_xsize = event.x
         (*pInfo).prefs.intwin_ysize = event.y
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.intwin_xoffset=offset[0]
         (*pInfo).prefs.intwin_yoffset=offset[1]
         ;WIDGET_CONTROL, int_state.draw, GET_VALUE=win
         ;WSET, win
         plot_interannual, event
         END
      'WIDGET_TLB_MOVE': BEGIN
         ; Retrieve the pInfo structure.
         pInfo = GET_PINFO(event)
         WIDGET_CONTROL, event.top, TLB_GET_OFFSET=offset
         (*pInfo).prefs.intwin_xoffset=offset[0]
         (*pInfo).prefs.intwin_yoffset=offset[1]
         END
      'WIDGET_DRAW': BEGIN
         ; Context menu
         IF (event.RELEASE EQ 4) THEN BEGIN
            cID = WIDGET_INFO(event.id, FIND_BY_UNAME='context')
            WIDGET_DISPLAYCONTEXTMENU, event.id, event.x, event.y, cID
         ENDIF
         END
      'WIDGET_TLB_ICONIFY': BEGIN
         WIDGET_CONTROL, event.top, GET_UVALUE = int_state
         int_state.icon = event.iconify
         WIDGET_CONTROL, event.top, SET_UVALUE = int_state
         END
      ELSE:
   ENDCASE

END ; }}}

; Preferences dialog {{{

PRO prefs_dialog, event

   pInfo = GET_PINFO(event)

   base = WIDGET_BASE(TITLE = 'ACE Preferences', $
      /COLUMN, $
      /MODAL, $
      GROUP_LEADER = event.top, $
      EVENT_PRO = 'pref_handler')

   pbase = WIDGET_BASE(base, /COLUMN)

   b1 = WIDGET_BASE(pbase, /ROW)
   text = WIDGET_LABEL(b1, VALUE='Autoredraw: ', /ALIGN_LEFT)
   a1 = CW_BGROUP(b1, ['No', 'Yes'], $
      /EXCLUSIVE, $
      /ROW, $
      UNAME='autoredraw_bg')

   s = WIDGET_BASE(pbase, YSIZE=4)

   b2 = WIDGET_BASE(pbase, /ROW)
   dlabel = WIDGET_LABEL(b2, VALUE='Data directory: ', /ALIGN_LEFT)
   data = WIDGET_TEXT(b2, VALUE='', XSIZE=30, YSIZE=1, UNAME='data')
   dbut = WIDGET_BUTTON(b2, VALUE='Change', UNAME='data_button')

   b3 = WIDGET_BASE(pbase, /ROW)
   ilabel = WIDGET_LABEL(b3, VALUE='Interannual Data directory: ', /ALIGN_LEFT)
   int = WIDGET_TEXT(b3, VALUE='', XSIZE=30, YSIZE=1, UNAME='int')
   ibut = WIDGET_BUTTON(b3, VALUE='Change', UNAME='int_button')

   b4 = WIDGET_BASE(pbase, /ROW)
   olabel = WIDGET_LABEL(b4, VALUE='Output directory: ', /ALIGN_LEFT)
   out = WIDGET_TEXT(b4, VALUE='', XSIZE=30, YSIZE=1, UNAME='out')
   obut = WIDGET_BUTTON(b4, VALUE='Change', UNAME='out_button')

   iGeom = WIDGET_INFO(ilabel, /GEOMETRY)
   WIDGET_CONTROL, dlabel, XSIZE=iGeom.XSIZE
   WIDGET_CONTROL, olabel, XSIZE=iGeom.XSIZE

   b5 = WIDGET_BASE(pbase, /ROW)
   LOADCT, GET_NAMES=ctnames, /SILENT
   text = WIDGET_LABEL(b5, VALUE='Color Table: ', /ALIGN_LEFT)
   ct_select = WIDGET_DROPLIST(b5, VALUE=ctnames, UNAME='ct_select')
   ct_reset = WIDGET_BUTTON(b5, VALUE='Use Default', UNAME='ct_reset')


   b6 = WIDGET_BASE(pbase, /ROW)
   imglist = ['BMP', 'GIF', 'JPEG', 'PNG', 'TIF']
   text = WIDGET_LABEL(b6, VALUE='Image format: ', /ALIGN_LEFT)
   img = WIDGET_DROPLIST(b6, VALUE=imglist, UNAME='image_dl')

   b7 = WIDGET_BASE(pbase, /ROW)
   ptext1= WIDGET_LABEL(b7, VALUE='PostScript Output: ', /ALIGN_LEFT)
   p1 = CW_BGROUP(b7, ['Black+White', 'Color'], $
      /EXCLUSIVE, $
      /ROW, $
      UNAME='pscolor_bg')


   spacer = WIDGET_BASE(base, YSIZE=10)
   bbase = WIDGET_BASE(base, $
      /ROW, $
      /ALIGN_BOTTOM, $
      /ALIGN_LEFT)
   help_button = WIDGET_BUTTON(bbase, $
      VALUE = 'Help', $
      UNAME = 'help_button')
   spacer = WIDGET_BASE(bbase, XSIZE=30)
   ok_button = WIDGET_BUTTON(bbase, $
      VALUE = 'OK', $
      UNAME = 'ok_button')
   cancel_button = WIDGET_BUTTON(bbase, $
      VALUE = 'Cancel', $
      UNAME = 'cancel_button')

   cbGeom = WIDGET_INFO(cancel_button, /GEOMETRY)
   WIDGET_CONTROL, ok_button, XSIZE=cbGeom.XSIZE
   WIDGET_CONTROL, help_button, XSIZE=cbGeom.XSIZE
   bGeom = WIDGET_INFO(base, /GEOMETRY)
   pbGeom = WIDGET_INFO(pbase, /GEOMETRY)
   bbGeom = WIDGET_INFO(bbase, /GEOMETRY)
   space = bGeom.YSIZE-pbGeom.YSIZE-bbGeom.YSIZE-(bbGeom.YPAD*4)
   ;WIDGET_CONTROL, spacer, YSIZE = space
   b3Geom = WIDGET_INFO(b3, /GEOMETRY)
   WIDGET_CONTROL, base, XSIZE=b3Geom.XSIZE+(b3Geom.XPAD*4)

   ; Populate fields from preferences
   WIDGET_CONTROL, a1, SET_VALUE=(*pInfo).prefs.autoredraw
   WIDGET_CONTROL, ct_select, SET_DROPLIST_SELECT=(*pInfo).prefs.colortable
   WIDGET_CONTROL, data, SET_VALUE=(*pInfo).prefs.datadir
   WIDGET_CONTROL, int, SET_VALUE=(*pInfo).prefs.interanndir
   WIDGET_CONTROL, out, SET_VALUE=(*pInfo).prefs.outputdir
   WIDGET_CONTROL, p1, SET_VALUE=(*pInfo).prefs.pscolor
   WIDGET_CONTROL, img, $
      SET_DROPLIST_SELECT=WHERE(imglist EQ (*pInfo).prefs.imageformat)

   WIDGET_CONTROL, base, SET_UVALUE=(*pInfo).widgets.tlb
   WIDGET_CONTROL, base, /REALIZE

END ; End of Preferences dialog }}}

PRO pref_handler, event  ; {{{

   WIDGET_CONTROL, event.top, GET_UVALUE=tlb
   WIDGET_CONTROL, tlb, GET_UVALUE=pInfo

   uname = WIDGET_INFO(event.id, /UNAME)

   CASE uname OF
      'autoredraw_bg':
      'ct_select':BEGIN
         ct_select = WIDGET_INFO(event.top, FIND_BY_UNAME='ct_select')
         ct = WIDGET_INFO(ct_select, /DROPLIST_SELECT)
         LOADCT, ct, /SILENT
         END
      'ct_reset':BEGIN
         ct_select = WIDGET_INFO(event.top, FIND_BY_UNAME='ct_select')
         ct = 39
         WIDGET_CONTROL, ct_select, SET_DROPLIST_SELECT=ct
         LOADCT, ct, /SILENT
         END
      'data_button':BEGIN
         data = WIDGET_INFO(event.top, FIND_BY_UNAME='data')
         dir = DIALOG_PICKFILE(TITLE='Locate the Data Directory', $
            PATH=(*pInfo).datadir, /DIRECTORY, $
            DIALOG_PARENT=event.top)
         IF (dir NE '') THEN $
            WIDGET_CONTROL, data, SET_VALUE=dir
         END
      'int_button':BEGIN
         int = WIDGET_INFO(event.top, FIND_BY_UNAME='int')
         dir = DIALOG_PICKFILE(TITLE='Locate the Interannual Data Directory', $
            PATH=(*pInfo).pathdir, /DIRECTORY, $
            DIALOG_PARENT=event.top)
         IF (dir NE '') THEN $
            WIDGET_CONTROL, int, SET_VALUE=dir
         END
      'out_button':BEGIN
         out = WIDGET_INFO(event.top, FIND_BY_UNAME='out')
         dir = DIALOG_PICKFILE(TITLE='Locate the Output Directory', $
            PATH=(*pInfo).pathdir, /DIRECTORY, $
            DIALOG_PARENT=event.top)
         IF (dir NE '') THEN BEGIN
            dirInfo = FILE_INFO(dir)
            IF dirInfo.directory && dirInfo.write THEN BEGIN
               WIDGET_CONTROL, out, SET_VALUE=dir
            ENDIF ELSE BEGIN
               void = DIALOG_MESSAGE(['The directory you chose:', '', $
                 dir, '', 'either does not exist or is not writable.', $
                 '', 'Output files will be written to: ', $
                 '', (*pInfo).prefs.outputdir])
            ENDELSE
         ENDIF
         END
      'image_dl':
      'pscolor_bg':
      'help_button':BEGIN
         book = (*pInfo).resourcedir+PATH_SEP()+'ace_prefs.html'
         fInfo = FILE_INFO(book)
         IF (fInfo.EXISTS EQ 1) THEN BEGIN
            ONLINE_HELP, BOOK=book, /FULL_PATH
         ENDIF ELSE BEGIN
            ; Should never get here.
            void = DIALOG_MESSAGE('Could not find help file', $
               DIALOG_PARENT=event.top)
         ENDELSE
         END
      'ok_button':BEGIN
         autoredraw_bg = WIDGET_INFO(event.top, FIND_BY_UNAME='autoredraw_bg')
         WIDGET_CONTROL, autoredraw_bg, GET_VALUE=val
         (*pInfo).prefs.autoredraw = val
         ct_select = WIDGET_INFO(event.top, FIND_BY_UNAME='ct_select')
         val = WIDGET_INFO(ct_select, /DROPLIST_SELECT)
         (*pInfo).prefs.colortable = val
         data = WIDGET_INFO(event.top, FIND_BY_UNAME='data')
         WIDGET_CONTROL, data, GET_VALUE=val
         (*pInfo).prefs.datadir = val
         (*pInfo).datadir = val
         int = WIDGET_INFO(event.top, FIND_BY_UNAME='int')
         WIDGET_CONTROL, int, GET_VALUE=val
         (*pInfo).prefs.interanndir = val
         (*pInfo).interanndir = val
         out = WIDGET_INFO(event.top, FIND_BY_UNAME='out')
         WIDGET_CONTROL, out, GET_VALUE=val
         (*pInfo).prefs.outputdir = val
         image_dl = WIDGET_INFO(event.top, FIND_BY_UNAME='image_dl')
         WIDGET_CONTROL, image_dl, GET_VALUE=val
         idx = WIDGET_INFO(image_dl, /DROPLIST_SELECT)
         (*pInfo).prefs.imageformat = val[idx]
         pscolor_bg = WIDGET_INFO(event.top, FIND_BY_UNAME='pscolor_bg')
         WIDGET_CONTROL, pscolor_bg, GET_VALUE=val
         (*pInfo).prefs.pscolor = val
         WRITE_PREFS, pInfo
         WIDGET_CONTROL, event.top, /DESTROY
         END
      'cancel_button': WIDGET_CONTROL, event.top, /DESTROY
      ELSE:
   ENDCASE

END ; }}}


FUNCTION ace_create_ui, pInfo ; {{{

COMPILE_OPT hidden

COMMON ACE_GLOBAL, ace_winset_num

; Windows ------------------------------------------------- {{{
;
; Main Base
tlb = WIDGET_BASE(TITLE='Annual Cycle Explorer ['+STR(ace_winset_num)+']', $
   /COLUMN, $
   /TLB_KILL_REQUEST_EVENTS, $
   /TLB_MOVE_EVENTS, $
   /TLB_SIZE_EVENTS, $
   MBAR = mbar, $
   XOFFSET = (*pInfo).prefs.mapwin_xoffset, $
   YOFFSET = (*pInfo).prefs.mapwin_yoffset, $
   UVALUE = pInfo, $
   EVENT_PRO = 'tlb_handler')

; Path to ACE resource directory
rs = (*pInfo).resourcedir+PATH_SEP()

toolbar = WIDGET_BASE(tlb, /TOOLBAR, /ROW) ; {{{
   tb_open = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'open.bmp', $
      /BITMAP, $
      TOOLTIP='Load Dataset', $
      UNAME='tb_open', $
      EVENT_PRO='ace_do_load')
   tb_load = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'importf.bmp', $
      /BITMAP, $
      TOOLTIP='Load Saved ACE Session', $
      UNAME='tb_load', $
      EVENT_PRO='load_ACE_savefile')
   tb_save = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'save.bmp', $
      /BITMAP, $
      TOOLTIP='Save ACE Session', $
      UNAME='tb_save', $
      EVENT_PRO='create_ACE_savefile')
   tb_space = WIDGET_BASE(toolbar, XSIZE=10)
   tb_zoomin = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'zoom_in.bmp', $
      /BITMAP, $
      TOOLTIP='Zoom In'+((!VERSION.RELEASE GE '6.1') ? ' (Ctrl-Z)' : ''), $
      UNAME='tb_zoomin', $
      EVENT_PRO='zoomin')
   tb_zoomout = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'zoom_out.bmp', $
      /BITMAP, $
      SENSITIVE = 0, $
      TOOLTIP='Zoom Out'+((!VERSION.RELEASE GE '6.1') ? ' (Shift-Ctrl-Z)' : ''), $
      UNAME='tb_zoomout', $
      EVENT_PRO='zoomout')
   tb_space = WIDGET_BASE(toolbar, XSIZE=10)
   tb_freeze = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'colorbar.bmp', $
      /BITMAP, $
      TOOLTIP='Freeze Contour Levels', $
      UNAME='tb_freeze', $
      EVENT_PRO='freeze_contours')
   tb_space = WIDGET_BASE(toolbar, XSIZE=10)
   tb_animate = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'animate.bmp', $
      /BITMAP, $
      TOOLTIP='Animate Map Display', $
      UNAME='tb_anim_plot', $
      EVENT_PRO='animate')
   tb_space = WIDGET_BASE(toolbar, XSIZE=10)
   tb_draw = WIDGET_BUTTON(toolbar, $
      VALUE=rs+'image.bmp', $
      /BITMAP, $
      TOOLTIP='Refresh Plots'+((!VERSION.RELEASE GE '6.1') ? ' (F2)' : ''), $
      UNAME='tb_draw', $
      EVENT_PRO='ace_draw')

; End of toolbar }}}


; Map window {{{
draw = WIDGET_DRAW(tlb, $
   UNAME='draw', $
   XSIZE=(*pInfo).prefs.mapwin_xsize, $
   YSIZE=(*pInfo).prefs.mapwin_ysize, $
   BUTTON_EVENTS = 1, $
   MOTION_EVENTS = 1, $
   EVENT_PRO='rubber')
context = WIDGET_BASE(draw, /CONTEXT_MENU, $
   UNAME='context')
button = WIDGET_BUTTON(context, $
   VALUE='Export this window to image file', $
   UNAME='exportIMG', $
   UVALUE='mapwin', $
   EVENT_PRO='plotcontext')
button = WIDGET_BUTTON(context, $
   VALUE='Export all windows to image files', $
   UNAME='exportIMG', $
   UVALUE='all', $
   EVENT_PRO='plotcontext')
button = WIDGET_BUTTON(context, $
   VALUE='Export all windows to PostScript file', $
   UNAME='exportPS', $
   UVALUE='mapwin', $
   EVENT_PRO='plotcontext')
(*pInfo).widgets.tlb = tlb
(*pInfo).widgets.maptlb = tlb
(*pInfo).widgets.mapdraw = draw

; End of Map window }}}

; File menu {{{
file_menu = WIDGET_BUTTON(mbar, VALUE='File', /MENU)
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='New ACE Window Set', $
      ACCELERATOR='Ctrl+N', $
      EVENT_PRO='ace_new')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='New ACE Window Set', $
      EVENT_PRO='ace_new')
ENDELSE
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Load Dataset', $
      ACCELERATOR='Ctrl+O', $
      EVENT_PRO='ace_do_load')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Load Dataset', $
      EVENT_PRO='ace_do_load')
ENDELSE
button = WIDGET_BUTTON(file_menu, $
   VALUE='Load Saved ACE Session', $
   EVENT_PRO='load_ACE_savefile')
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Save ACE Session', $
      /SEPARATOR, $
      ACCELERATOR='Ctrl+S', $
      EVENT_PRO='create_ACE_savefile')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Save ACE Session', $
      /SEPARATOR, $
      EVENT_PRO='create_ACE_savefile')
ENDELSE
file_image = WIDGET_BUTTON(file_menu, $
   VALUE='Export to Image File', $
   /MENU)
   button = WIDGET_BUTTON(file_image, $
      VALUE='Geographical Map', $ 
      UNAME='exportIMG', $
      UVALUE='mapwin', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_image, $
      VALUE='Time Series & HF Wavelet', $
      UNAME='exportIMG', $
      UVALUE='tswin', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_image, $
      VALUE='Lat-Time/Lon-Time', $
      UNAME='exportIMG', $
      UVALUE='lltwin', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_image, $
      VALUE='HF Principal Components', $
      UNAME='exportIMG', $
      UVALUE='eofwin', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_image, $
      VALUE='All of the above', $
      UNAME='exportIMG', $
      UVALUE='all', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_image, $
      VALUE='Interannual Window (may be slow)', $
      /SEPARATOR, $
      UNAME='exportIMG', $
      UVALUE='intwin', $
      EVENT_PRO='plotcontext')
file_ps = WIDGET_BUTTON(file_menu, $
   VALUE='Export to PostScript File', $
   /MENU)
   button = WIDGET_BUTTON(file_ps, $
      VALUE='Main analysis Windows', $
      UNAME='exportPS', $
      UVALUE='all', $
      EVENT_PRO='plotcontext')
   button = WIDGET_BUTTON(file_ps, $
      VALUE='Interannual Window (may be slow)', $
      UNAME='exportPS', $
      UVALUE='intwin', $
      EVENT_PRO='plotcontext')
file_ncdf = WIDGET_BUTTON(file_menu, $
   VALUE='Save interannual data as NetCDF File', $
   UNAME='fm_exportNetCDF', $
   UVALUE='intwin', $
   SENSITIVE=0, $
   EVENT_PRO='exportNetCDF')
button = WIDGET_BUTTON(file_menu, $
   VALUE='Preferences', $
   /SEPARATOR, $
   EVENT_PRO='prefs_dialog')
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Exit', $
      /SEPARATOR, $
      ACCELERATOR='Ctrl+Q', $
      EVENT_PRO='ace_quit')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(file_menu, $
      VALUE='Exit', $
      /SEPARATOR, $
      EVENT_PRO='ace_quit')
ENDELSE

; End of File menu }}}

; Plot menu {{{
plot_menu = WIDGET_BUTTON(mbar, $
   VALUE='Plot', $
   /MENU)
plot_type = WIDGET_BUTTON(plot_menu, $
   VALUE='Plot Types', $
   /MENU)
   button = WIDGET_BUTTON(plot_type, $
      VALUE='Climatological Mean Field Over Selected Dates', $
      UNAME='plot_type6', $            ;ACE_XCOMPOSITE_PLOT
      /CHECKED_MENU, $
      EVENT_PRO = 'mean_plot')
   hf_anom = WIDGET_BUTTON(plot_type, $
      VALUE='HF Anomalies', $
      /MENU)

      hf_define = WIDGET_BUTTON(hf_anom, $
         VALUE='Define', $
         /MENU)
         noremsemi = WIDGET_BUTTON(hf_define, $
            VALUE='HF Anomalies = Mean - (Annual Harmonic)', $
            UNAME='noremsemi', $
            /CHECKED_MENU, $
            EVENT_PRO='noremsemi')
         remsemi = WIDGET_BUTTON(hf_define, $
            VALUE='HF Anomalies = Mean - (Annual Harmonic) - (SemiAnnual Harmonic)', $
            UNAME='remsemi', $
            /CHECKED_MENU, $
            EVENT_PRO='remsemi')
         WIDGET_CONTROL, remsemi, /SET_BUTTON

      button = WIDGET_BUTTON(hf_anom, $
         VALUE='Plot HF Anoms. (Mean over Selected Dates)', $
         UNAME='plot_type7', $            ;ACE_XCOMPOSITE_PLOT
         /CHECKED_MENU, $
         EVENT_PRO = 'aanom_plot')

;;; BEM Feb 2010: Disable HF curve on time series plots
      button = WIDGET_BUTTON(hf_anom, $
         VALUE='Disable/enable High Freq. line on time series plots', $
         UNAME='toggle_HF_line', $            ;ACE_XCOMPOSITE_PLOT
         /CHECKED_MENU, $
         EVENT_PRO = 'toggle_HF_line')

;      button = WIDGET_BUTTON(hf_anom, $
;         VALUE='Plot Normalized', $
;         UNAME='plot_type8', $            ;ACE_XCOMPOSITE_PLOT
;         /CHECKED_MENU, $
;         EVENT_PRO = 'nanom_plot')        ; Disable normalized HF
;         anomalies (BEM Aug 2006)

   harmonics = WIDGET_BUTTON(plot_type, $
      VALUE='Harmonics', $
      /MENU)
      button = WIDGET_BUTTON(harmonics, $
         VALUE='Annual Amplitude', $
         UNAME='plot_type1', $            ;ACE_HARMPLOT
         /CHECKED_MENU, $
         EVENT_PRO = 's1a')
      button = WIDGET_BUTTON(harmonics, $
         VALUE='Annual Phase', $
         UNAME='plot_type2', $            ;ACE_HARMPLOT
         /CHECKED_MENU, $
         EVENT_PRO = 's1p')
      button = WIDGET_BUTTON(harmonics, $
         VALUE='Semiannual Amplitude', $
         UNAME='plot_type3', $            ;ACE_HARMPLOT
         /CHECKED_MENU, $
         EVENT_PRO = 's2a')
      button = WIDGET_BUTTON(harmonics, $
         VALUE='Semiannual Phase', $
         UNAME='plot_type4', $            ;ACE_HARMPLOT
         /CHECKED_MENU, $
         EVENT_PRO = 's2p')
   wavelets = WIDGET_BUTTON(plot_type, $
      VALUE='Wavelet', $
      /MENU)
      button = WIDGET_BUTTON(wavelets, $
         VALUE='Date of HF Event (wavelet power peak)', $
         UNAME='plot_type5', $            ;ACE_ISOCHRONES
         /CHECKED_MENU, $
         EVENT_PRO = 'isos')
      button = WIDGET_BUTTON(wavelets, $
         VALUE='Map of where wavelet peaks exceed SIG threshold', $
         UNAME='plot_type0', $            ;ACE_AMPSUM
         /CHECKED_MENU, $
         EVENT_PRO = 'npeaks')

plot_overlay = WIDGET_BUTTON(plot_menu, $
   VALUE='Overlays', $
   /MENU)
   button = WIDGET_BUTTON(plot_overlay, $
      VALUE='MAP: Country Boundaries (1993)', $
      UNAME='overlay_countries', $
      /CHECKED_MENU, $
      EVENT_PRO='countries')
   button = WIDGET_BUTTON(plot_overlay, $
      VALUE='MAP: State Boundaries', $
      UNAME='overlay_states', $
      /CHECKED_MENU, $
      EVENT_PRO='states')
   button = WIDGET_BUTTON(plot_overlay, $
      VALUE='MAP: Rivers', $
      UNAME='overlay_rivers', $
      /CHECKED_MENU, $
      EVENT_PRO='rivers')
   button = WIDGET_BUTTON(plot_overlay, $
      VALUE='MAP: Wind Vectors (at level of data field if avail, or NCEP surface - careful!)', $
      UNAME='overlay_winds', $
      /CHECKED_MENU, $
      EVENT_PRO='windon')

;;; BEM Feb 2010: Disable/enable (toggle) HF curve on time series plots
      button = WIDGET_BUTTON(plot_overlay, $
         VALUE='TIME SERIES: Disable/enable High Freq. line', $
         UNAME='toggle_HF_line', $            ;ACE_XCOMPOSITE_PLOT
         /CHECKED_MENU, $
         EVENT_PRO = 'toggle_HF_line')


plot_smooth = WIDGET_BUTTON(plot_menu, $
   VALUE='Smoothing (Time domain)', /MENU)
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='11 Day Boxcar Smoothing', $
      UNAME='smooth_ts11', $
      /CHECKED_MENU, $
      EVENT_PRO='smooth_ts11')
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='9 Day Boxcar Smoothing', $
      UNAME='smooth_ts9', $
      /CHECKED_MENU, $
      EVENT_PRO='smooth_ts9')
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='7 Day Boxcar Smoothing', $
      UNAME='smooth_ts7', $
      /CHECKED_MENU, $
      EVENT_PRO='smooth_ts7')
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='5 Day Boxcar Smoothing', $
      UNAME='smooth_ts5', $
      /CHECKED_MENU, $
      EVENT_PRO='smooth_ts5')
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='3 Day Boxcar Smoothing', $
      UNAME='smooth_ts3', $
      /CHECKED_MENU, $
      EVENT_PRO='smooth_ts3')
   button = WIDGET_BUTTON(plot_smooth, $
      VALUE='No Smoothing', $
      UNAME='smooth_ts0', $
      /CHECKED_MENU, $
      EVENT_PRO='nosmooth_ts')
anim_button = WIDGET_BUTTON(plot_menu, $
   VALUE='Animate - 12 Frames between Dotted Time Limits', $
   /SEPARATOR, $
   UNAME='b_anim_plot', $
   EVENT_PRO='animate')
button = WIDGET_BUTTON(plot_menu, $
   VALUE='Time Shift 182 days', $
   /SEPARATOR, $
   UNAME='tshift', $
   /CHECKED_MENU, $
   EVENT_PRO='tshift')
button = WIDGET_BUTTON(plot_menu, $
   VALUE='Longitude Shift 180 deg (IFF NO OVERLAYS, UNZOOMED)', $
   UNAME='lshift', $
   /CHECKED_MENU, $
   EVENT_PRO='lshift')
WIDGET_CONTROL, button, SET_BUTTON=1
button = WIDGET_BUTTON(plot_menu, $
   VALUE='Freeze Contour Levels', $
   UNAME='mb_freeze', $
   EVENT_PRO='freeze_contours')
button = WIDGET_BUTTON(plot_menu, $
   VALUE='Interannual Plots', $
   /SEPARATOR, $
   UNAME='b_plot_int', $
   EVENT_PRO='plot_interannual')
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(plot_menu, $
      VALUE='Refresh Plots', $
      /SEPARATOR, $
      ACCELERATOR='F2', $
      UNAME='mb_draw', $
      EVENT_PRO='ace_draw')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(plot_menu, $
      VALUE='Refresh Plots', $
      /SEPARATOR, $
      UNAME='mb_draw', $
      EVENT_PRO='ace_draw')
ENDELSE
;button = WIDGET_BUTTON(plot_menu, $
;   VALUE='Reset All Plotting Options', $
;   EVENT_PRO='reset_map_defaults')

; End of Plot menu }}}

; Wavelet menu {{{
wavelet_menu = WIDGET_BUTTON(mbar, $
   VALUE='Wavelets', $
   /MENU)
button = WIDGET_BUTTON(wavelet_menu, $
   VALUE='Select Period Limits for Display', $
   EVENT_PRO = 'periods_ui')
wavelet_events = WIDGET_BUTTON(wavelet_menu, $
   VALUE='Select Type of Event for Event Date plot', $
   /MENU)
   button = WIDGET_BUTTON(wavelet_events, $
      VALUE='Maxima', $
      UNAME = 'pk1', $
      /CHECKED_MENU, $
      EVENT_PRO = 'pkpeak')
   button = WIDGET_BUTTON(wavelet_events, $
      VALUE='Minima', $
      UNAME = 'pk3', $
      /CHECKED_MENU, $
      EVENT_PRO = 'pkdip')
   button = WIDGET_BUTTON(wavelet_events, $
      VALUE='Falls', $
      UNAME = 'pk2', $
      /CHECKED_MENU, $
      EVENT_PRO = 'pkfall')
   button = WIDGET_BUTTON(wavelet_events, $
      VALUE='Rises', $
      UNAME = 'pk0', $
      /CHECKED_MENU, $
      EVENT_PRO = 'pkrise')
wavelet_signif = WIDGET_BUTTON(wavelet_menu, $
   VALUE='Select Significance-Index (SIG) Threshold for Display', $
   /MENU)
   button = WIDGET_BUTTON(wavelet_signif, $
      VALUE='0.99', $
      UNAME = 'sig.99', $
      /CHECKED_MENU, $
      EVENT_PRO = 'sig99')
   button = WIDGET_BUTTON(wavelet_signif, $
      VALUE='0.97', $
      UNAME = 'sig.97', $
      /CHECKED_MENU, $
      EVENT_PRO = 'sig97')
   button = WIDGET_BUTTON(wavelet_signif, $
      VALUE='0.95', $
      UNAME = 'sig.95', $
      /CHECKED_MENU, $
      EVENT_PRO = 'sig95')
   button = WIDGET_BUTTON(wavelet_signif, $
      VALUE='0.90', $
      UNAME = 'sig.90', $
      /CHECKED_MENU, $
      EVENT_PRO = 'sig90')
   button = WIDGET_BUTTON(wavelet_signif, $
      VALUE='0.80', $
      UNAME = 'sig.80', $
      /CHECKED_MENU, $
      EVENT_PRO = 'sig80')

; End of Wavelet menu }}}

; Window menu {{{
window_menu = WIDGET_BUTTON(mbar, $
   VALUE='Window', $
   /MENU)
window_zoom = WIDGET_BUTTON(window_menu, $
   VALUE='Zoom Map Window', $
   /MENU)
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(window_zoom, $
      VALUE = 'Zoom In', $
      UNAME = 'm_zoomin', $
      ACCELERATOR = 'Ctrl+Z', $
      EVENT_PRO = 'zoomin')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(window_zoom, $
      VALUE = 'Zoom In', $
      UNAME = 'm_zoomin', $
      EVENT_PRO = 'zoomin')
ENDELSE
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(window_zoom, $
      VALUE = 'Zoom Out', $
      SENSITIVE = 0, $
      UNAME = 'm_zoomout', $
      ACCELERATOR = 'Shift+Ctrl+Z', $
      EVENT_PRO = 'zoomout')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(window_zoom, $
      VALUE = 'Zoom Out', $
      SENSITIVE = 0, $
      UNAME = 'm_zoomout', $
      EVENT_PRO = 'zoomout')
ENDELSE
button = WIDGET_BUTTON(window_menu, $
   /SEPARATOR, $
   VALUE = 'Time Series', $
   UNAME = 'show_ts', $
   EVENT_PRO = 'display_window')
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(window_menu, $
      VALUE = 'Lat-Time / Lon-Time', $
      UNAME = 'show_llt', $
      ACCELERATOR = 'Shift+Ctrl+L', $
      EVENT_PRO = 'display_window')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(window_menu, $
      VALUE = 'Lat-Time / Lon-Time', $
      UNAME = 'show_llt', $
      EVENT_PRO = 'display_window')
ENDELSE
IF (!VERSION.RELEASE GE '6.1') THEN BEGIN
   button = WIDGET_BUTTON(window_menu, $
      VALUE = 'HF Anomalies', $
      UNAME = 'show_eof', $
      ACCELERATOR = 'Shift+Ctrl+H', $
      EVENT_PRO = 'display_window')
ENDIF ELSE BEGIN
   button = WIDGET_BUTTON(window_menu, $
      VALUE = 'HF Anomalies', $
      UNAME = 'show_eof', $
      EVENT_PRO = 'display_window')
ENDELSE
button = WIDGET_BUTTON(window_menu, $
   VALUE = 'Interannual Plots', $
   UNAME = 'show_interann', $
   EVENT_PRO = 'display_window')
button = WIDGET_BUTTON(window_menu, $
   VALUE = 'Dataset Information', $
   UNAME = 'show_ds_info', $
   EVENT_PRO = 'dataset_metadata')

; End of Window menu }}}

; Help menu {{{
help_menu = WIDGET_BUTTON(mbar, $
   VALUE='Help', $
   /MENU)
button = WIDGET_BUTTON(help_menu, $
   VALUE='Help with ACE', $
   UNAME='ace_help', $
   EVENT_PRO='ace_help')
button = WIDGET_BUTTON(help_menu, $
   VALUE='Display Log File', $
   UNAME='ace_log', $
   EVENT_PRO='ace_show_log')
button = WIDGET_BUTTON(help_menu, $
   VALUE='About ACE', $
   UNAME='ace_about', $
   EVENT_PRO='ace_help')

; End of Help menu }}}

; OLD MENU BASE ----------------------------------------------- {{{
;tlb = WIDGET_BASE(TITLE = 'Menus and Options', $
;   COLUMN = 2, $
;   TLB_FRAME_ATTR = 1, $
;   /TLB_KILL_REQUEST_EVENTS, $
;   MBAR = menubaseid, $
;   XOFFSET = 10, $
;   YOFFSET = 435, $
;   UVALUE = pInfo, $
;   EVENT_PRO = 'tlb_handler')

;;;;;;;;;;;WIDGETS WITHIN THE MENU BASE

; --------------------------------------------------------- }}}

; Create Windows ------------------------------------------ {{{
ts_tlb = create_window(tlb, /TSWIN)
eoftlb = create_window(tlb, /EOFWIN)
;inttlb = create_window(tlb, /INTWIN)
lltimetlb = create_window(tlb, /LLTWIN)
; --------------------------------------------------------- }}}

; --------------------------------------------------------- }}}

; When creating windows, MAP = 0 is set to prevent flashing.
; Here we map after realization.
WIDGET_CONTROL, eoftlb, /REALIZE, /ICONIFY, $
   MAP=(STRUPCASE(!VERSION.OS_FAMILY) EQ 'UNIX')
WIDGET_CONTROL, eoftlb, GET_UVALUE=state
state.icon = 1
WIDGET_CONTROL, eoftlb, SET_UVALUE=state
WIDGET_CONTROL, eoftlb, UPDATE = 1

WIDGET_CONTROL, lltimetlb, /REALIZE, /ICONIFY, $
   MAP=(STRUPCASE(!VERSION.OS_FAMILY) EQ 'UNIX')
WIDGET_CONTROL, lltimetlb, GET_UVALUE=state
state.icon = 1
WIDGET_CONTROL, lltimetlb, SET_UVALUE=state
WIDGET_CONTROL, lltimetlb, UPDATE = 1

WIDGET_CONTROL, ts_tlb, /REALIZE

WIDGET_CONTROL, tlb, /REALIZE

WIDGET_CONTROL, (*pInfo).widgets.mapdraw, GET_VALUE = win

WSET, win
col = 225
XYOUTS, .5,.8, 'WELCOME TO', $
   /NORMAL, ALIGN = .5, CHARSIZE = 3, COLOR = 50
XYOUTS, .5,.5, 'THE ANNUAL CYCLE', $
   /NORMAL, ALIGN = .5, CHARSIZE = 5, COLOR = col
XYOUTS, .5,.3, 'EXPLORER', $
   /NORMAL, ALIGN = .5, CHARSIZE = 5, COLOR = col

WIDGET_CONTROL, tlb, TIMER=0.5

RETURN, tlb

END ; }}}

