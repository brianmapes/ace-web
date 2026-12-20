FUNCTION ace_check_interannfile, pInfo
; Check for the existence of the file specified by
; info.interannfile. If the file does not exist in the
; specified directory, give the user the chance to locate it.
;
; Note that the name of the interannfile *must* match the
; name of the current dataset as specified in info.yearfile.

   COMPILE_OPT hidden
   ON_ERROR, 2
   t1 = SYSTIME(1)
   ace_log, pInfo, 'Executing ACE_CHECK_INTERANNFILE'

   file = (*pInfo).interannfile
   dir = FILE_DIRNAME(file)

   IF (FILE_TEST(file)) THEN BEGIN
      status = 1
   ENDIF ELSE BEGIN
      status = 0
      ; Here is where we prompt the user to select a new interann
      ; file.
      filenotfound = 'Interannual file '+file+' not found'
      text = [filenotfound, ' ', 'Would you like to browse for it?']
      ans = DIALOG_MESSAGE(text, /QUESTION, DIALOG_PARENT=(*pInfo).widgets.tlb)
      IF (ans EQ 'Yes') THEN BEGIN
         titletext = 'Please locate '+FILE_BASENAME(file)
         nfile = DIALOG_PICKFILE(/READ, FILE=file, $
            FILTER=file, /FIX_FILTER, GET_PATH=npath, $
            TITLE=titletext, PATH=dir, DIALOG_PARENT=(*pInfo).widgets.tlb)
         IF (nfile NE '') THEN BEGIN
            IF (FILE_BASENAME(nfile) EQ FILE_BASENAME(file)) THEN BEGIN
               (*pInfo).interannfile = nfile
               status = 1
            ENDIF ELSE BEGIN
               void = DIALOG_MESSAGE([FILE_BASENAME(nfile), $
                  '', $
                  'does not match your current dataset'], $
                  /INFO, DIALOG_PARENT=(*pInfo).widgets.tlb)
               status = 0
            ENDELSE
         ENDIF ELSE BEGIN
            status = 0
         ENDELSE
      ENDIF ELSE BEGIN
         ;void = DIALOG_MESSAGE('Skipping interannual plotting')
      ENDELSE
   ENDELSE

RETURN, status

ace_log, pInfo, 'ACE_CHECK_INTERANNFILE took: ', SYSTIME(1) - t1

END
