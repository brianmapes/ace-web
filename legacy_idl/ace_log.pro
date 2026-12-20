PRO ace_log, pInfo, arg0, arg1, arg2, arg3, arg4, arg5, arg6, arg7, arg8, arg9
; This routine writes its arguments to an ACE log file

COMPILE_OPT hidden
;ON_ERROR, 2

; Build a single string from the input arguments

newstring = ((SIZE(arg0, /TYPE) NE 0) ?     STR(arg0) : '') + $
            ((SIZE(arg1, /TYPE) NE 0) ? ' '+STR(arg1) : '') + $
            ((SIZE(arg2, /TYPE) NE 0) ? ' '+STR(arg2) : '') + $
            ((SIZE(arg3, /TYPE) NE 0) ? ' '+STR(arg3) : '') + $
            ((SIZE(arg4, /TYPE) NE 0) ? ' '+STR(arg4) : '') + $
            ((SIZE(arg5, /TYPE) NE 0) ? ' '+STR(arg5) : '') + $
            ((SIZE(arg6, /TYPE) NE 0) ? ' '+STR(arg6) : '') + $
            ((SIZE(arg7, /TYPE) NE 0) ? ' '+STR(arg7) : '') + $
            ((SIZE(arg8, /TYPE) NE 0) ? ' '+STR(arg8) : '') + $
            ((SIZE(arg9, /TYPE) NE 0) ? ' '+STR(arg9) : '')

; If we've got a valid pointer to the info structure, do some updates
IF (PTR_VALID(pInfo)) THEN BEGIN
   
   ; Get the current log text
   logtext = (*(*pInfo).logtext)

   ; Add the new string
   logtext = [logtext, newstring]

   ; If we've got an existing log window, update it.
   IF (WIDGET_INFO((*pInfo).widgets.logwin, /VALID_ID)) THEN BEGIN
      WIDGET_CONTROL, (*pInfo).widgets.logwin, SET_VALUE=logtext
      nscreens = N_ELEMENTS(logtext) / 24  ; XDISPLAYFILE is 24 lines high
      WIDGET_CONTROL, (*pInfo).widgets.logwin, SET_TEXT_TOP_LINE=nscreens*24
   ENDIF

   ; Update the log text in the info structure
   (*(*pInfo).logtext) = logtext

ENDIF

; If the !ACE_DEBUG system variable is defined and set to 1,
; also print the specified strings to the IDL output log.

; First, check to see if !ACE_DEBUG is defined at all
DEFSYSV, '!ACE_DEBUG', EXISTS=exists

; If it is, print to the output log.
IF (exists && (!ACE_DEBUG EQ 1)) THEN PRINT, newstring

END

