PRO ace_do_load, event
; Handle putting up the file selection dialog and passing
; the selected file to the loader routine.
   COMPILE_OPT hidden
   ON_ERROR, 2

   WIDGET_CONTROL, /HOURGLASS
   
   ; Retrieve the pInfo structure.
   pInfo = GET_PINFO(event)

   ; Select a file to load
   yearfile = ACE_FILESEL(PATH=(*pInfo).datadir, HOME=(*pInfo).pathdir)

   IF (FILE_TEST(yearfile)) THEN BEGIN

      ; Populate the yearfile and datadir fields
      (*pInfo).yearfile = yearfile
      (*pInfo).datadir = FILE_DIRNAME((*pInfo).yearfile)
      
      ; Load the data
      ACE_LOAD_DATA, pInfo

   ENDIF ELSE BEGIN

      IF (yearfile EQ '') THEN BEGIN
         void = DIALOG_MESSAGE('No file selected', $
            DIALOG_PARENT=(*pInfo).widgets.tlb)
      ENDIF ELSE BEGIN
         void = DIALOG_MESSAGE(yearfile + ' is not a valid file', $
            DIALOG_PARENT=(*pInfo).widgets.tlb)
      ENDELSE

   ENDELSE

END
