;+
; NAME:
;   ACE_BATCH
;
; PURPOSE:
;   Process data files using ACE (the Annual Cycle Explorer) without
;   displaying the interface. Generally used to produce PostScript
;   file output.
;
; CALLING SEQUENCE:
;   ACE_BATCH, savefile, datafile, [/MAKE_WAVEFILE]
;
; INPUTS:
;   savefile: A .sav file created by ACE. File name must match
;            *.ACE.sav. Most settings (min/max latitude/longitude,
;            plot type, other plotting parameters) will be taken
;            from the savefile.
;
;   datafile: a NetCDF file containing ACE data. File name must match
;            *.ltm.nc. Data from this file will be combined with the
;            settings from the savefile to create new plots.
;
; KEYWORD PARAMETERS:
;   MAKE_WAVEFILE: Set this keyword to create an annual wave file from
;                  datafile. WARNING: this may take a long time. No
;                  PostScript files are produced
;
;-

PRO ace_batch, savefile, yearfile, MAKE_WAVEFILE=make_wavefile

;ON_ERROR, 2

build_wavefile = 0

; First, do error checking on the command line ----------------------

;IF (ARG_PRESENT(savefile)) THEN BEGIN   ;;; DOESNT SEEM TO WORK BEM 2009
   IF (FILE_TEST(savefile, /READ) NE 1) THEN BEGIN
      PRINT, 'The ACE savefile you specified:'
      PRINT, ''
      PRINT, '     '+savefile
      PRINT, ''
      PRINT, 'does not exist or is not readable.'
      RETURN
   ENDIF
   IF (STRMATCH(savefile, '*.ACE.sav', /FOLD_CASE) NE 1) THEN BEGIN
      PRINT, 'The ACE savefile you specified:'
      PRINT, ''
      PRINT, '     '+savefile
      PRINT, ''
      PRINT, 'does not have the correct name format (*.ACE.sav).'
      RETURN
   ENDIF
;ENDIF ELSE BEGIN
;   print, 'savefile not present', savefile
;   DOC_LIBRARY, 'ace_batch'
;   RETURN
;ENDELSE

;IF (ARG_PRESENT(yearfile)) THEN BEGIN
   IF (FILE_TEST(yearfile, /READ) NE 1) THEN BEGIN
      PRINT, 'The ACE data file you specified:'
      PRINT, ''
      PRINT, '     '+yearfile
      PRINT, ''
      PRINT, 'does not exist or is not readable.'
      RETURN
   ENDIF
   IF (STRMATCH(yearfile, '*.ltm.nc', /FOLD_CASE) NE 1) THEN BEGIN
      PRINT, 'The ACE data file you specified:'
      PRINT, ''
      PRINT, '     '+yearfile
      PRINT, ''
      PRINT, 'does not have the correct name format (*.ltm.nc).'
      RETURN
   ENDIF
;ENDIF ELSE BEGIN
;   print, 'yearfile argument not present', yearfile
;   DOC_LIBRARY, 'ace_batch'
;   RETURN
;ENDELSE

temp = STRSPLIT(yearfile, '.', /EXTRACT)
wavefile = STRJOIN(temp[0:2], '.')+'.sav'

IF (FILE_TEST(wavefile, /READ) NE 1) THEN BEGIN
   IF (KEYWORD_SET(make_wavefile) EQ 1) THEN BEGIN
      PRINT, 'Building wavefile'
      build_wavefile = 1
   ENDIF ELSE BEGIN
      PRINT, 'The ACE data file you specified:'
      PRINT, ''
      PRINT, '     '+yearfile
      PRINT, ''
      PRINT, 'exists, but corresponding file'
      PRINT, ''
      PRINT, '     '+wavefile
      PRINT, ''
      PRINT, 'does not. You can use the MAKE_WAVEFILE keyword to ACE_BATCH'
      PRINT, 'to create the missing file, but it takes time.'
      RETURN
   ENDELSE
ENDIF

; End of command-line error checking --------------------------------

print, ''
print, 'OK, proceeding'
print, ''

; Make sure we're in the right place. The ace_batch.pro file
; must be in the ACE directory (alongside the ace.pro file).
baseinfo=ROUTINE_INFO('ace_batch', /SOURCE)
pathdir=FILE_DIRNAME(baseinfo.path)
CD, pathdir

; Make sure we have a full ACE code distribution.
codedir=pathdir+PATH_SEP()+'code'
IF (FILE_TEST(codedir, /DIRECTORY) NE 1) THEN BEGIN
   PRINT, 'The ace_batch routine requires a full ACE .pro code'
   PRINT, 'distribution in the code subdirectory.'
   RETURN
ENDIF

; Set !PATH so we can find the ACE routines.
!PATH = EXPAND_PATH(codedir) + PATH_SEP(/SEARCH_PATH) + $
        EXPAND_PATH(pathdir) + PATH_SEP(/SEARCH_PATH) + $
        !PATH

; These are now in !PATH, but since the ACE routine was
; already compiled, it doesn't know about them yet. Declare
; them as functions.
FORWARD_FUNCTION ace_info_struct, ace_create_ui, create_window, $
   get_drawable_idx, get_pinfo, get_prefs, make_output_filename, $
   map_midpoint, str, ace_build_annwave_file

; Get supporting routines compiled
ACE_PROGRAMS
ACE_RUBBERBAND
RESOLVE_ROUTINE, 'ACE_LOAD_DATA'

; Create info structure and put it in a pointer
info = ace_info_struct(pathdir)
pInfo = PTR_NEW(info, /NO_COPY)

; We're in batch mode
(*pInfo).interactive=0

; Set some defaults
LOADCT, (*pInfo).prefs.colortable, /SILENT
DEVICE, DECOMPOSED=0
!X.STYLE = 1
!Y.STYLE = 1
!X.S = [0,1]
!Y.S = [0,1]
!P.FONT = -1
!P.COLOR = 255

; What should we draw?
(*pInfo).prefs.autoredraw=0
(*pInfo).ps_map = 1
(*pInfo).psflag = 1

base = WIDGET_BASE(UVALUE=pInfo)

fake_event = {ID:base, TOP:base, HANDLER:base}

load_ace_savefile, PINFO=pInfo, SAVEFILE=savefile

(*pInfo).yearfile=yearfile
(*pInfo).wavefile=wavefile
(*pInfo).reset_map_limits=0

;;;;;; THIS automatically makes the wavefile (spectral coeffs) 
ACE_LOAD_DATA, pInfo

;;;;;; So this part is not necessary for wavefile building
;;;;;; (might have to reactivate for plot making BEM 2009)
IF (build_wavefile EQ 1) THEN BEGIN
;   status = ace_build_annwave_file(yearfile, wavefile, pInfo)
;   IF (status EQ 1) THEN BEGIN
;      PRINT, 'Built ', wavefile
;   ENDIF ELSE BEGIN
;      PRINT, 'Error: ', wavefile, ' not built'
;   ENDELSE
ENDIF ELSE BEGIN
   ACE_DRAW, fake_event
   IF (ARG_PRESENT(wavefile) EQ 1) THEN BEGIN
      PRINT, 'Annwavefile written to ', wavefile
   ENDIF ELSE BEGIN
      PRINT, 'Postscript written to ', make_output_filename(pInfo)+'.ps'
   ENDELSE
ENDELSE

END
