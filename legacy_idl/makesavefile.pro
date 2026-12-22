; MAKESAVEFILE
;
; Makes a Save file containing the compiled ACE routines.
; This routine must be run under IDL 6.0 in order for the
; Save file to restore properly on IDL 6.0 and later.
PRO makesavefile

IF (!VERSION.RELEASE NE 6.0) THEN BEGIN
   void=DIALOG_MESSAGE('ACE must be compiled under IDL 6.0')
   RETURN
ENDIF

rInfo = ROUTINE_INFO('makesavefile', /SOURCE)
dir = FILE_DIRNAME(rInfo.Path, /MARK_DIRECTORY)

PRINT, 'working in: ', dir

cd, dir
savefile = dir+"ace.sav"

!PATH = !PATH+PATH_SEP(/SEARCH)+dir+'code'

routinelist = FILE_SEARCH(['.'+PATH_SEP()+'code'], '*.pro', /FULLY_QUALIFY)
routinelist = FILE_BASENAME(routinelist, '.pro')
routinelist = routinelist[WHERE(routinelist NE 'makesavefile')]

PRINT, 'there are ', N_ELEMENTS(routinelist), ' files:'
FOR i=0, N_ELEMENTS(routinelist)-1 DO PRINT, routinelist[i]

RESOLVE_ROUTINE, 'ace', /EITHER, /COMPILE_FULL_FILE

FOR i=0, N_ELEMENTS(routinelist)-1 DO $
   RESOLVE_ROUTINE, routinelist[i], /EITHER, /COMPILE_FULL_FILE

RESOLVE_ALL, RESOLVE_EITHER='ace'

SAVE, FILE=savefile, /ROUTINES

END
