;+
; ACE_SESSIONS_TO_JSON
;
; Convert old ACE session files (*.ACE.sav, made by "Save session" in the
; IDL ACE application) into plain JSON text files, one per session, keeping
; the folder structure. The JSON holds EVERY variable saved in the file
; (normally one structure called INFO), so nothing is lost; the new web app's
; importer (aceprep sessions import-idl) picks out what it needs.
;
; Usage (paths may start with ~):
;   .compile ~/Library/CloudStorage/Box-Box/ACEworld/ACE/ace_sessions_to_json.pro
;   ace_sessions_to_json, '~/Library/CloudStorage/Box-Box/ACEworld/ACE/DVD_Apr2011/ACE/ACE/session_files', $
;      OUTDIR='~/Library/CloudStorage/Box-Box/ACEworld/ACE/session_json'
;
; Arguments
;   indir    folder searched recursively for *.ACE.sav, or a single file
;   OUTDIR=  where the .session.json files go (default: <indir>_json)
;   /OVERWRITE  replace existing outputs (default: skip them)
;
; Output: <OUTDIR>/<same subfolders>/<name>.session.json, e.g.
;   session_json/Miscellaneous/Japan_midsummer_drought.session.json
; Prints one line per file (CONVERTED / SKIPPED / FAILED) and a summary.
;
; Needs IDL 6.1 or later (IDL_Savefile object). Written for the ACE web
; port, December 2026.
;-

FUNCTION asj_tilde, path
  COMPILE_OPT idl2
  ; Expand a leading ~ (IDL file routines do not).
  IF STRMID(path, 0, 1) NE '~' THEN RETURN, path
  home = GETENV('HOME')
  IF path EQ '~' THEN RETURN, home
  IF STRMID(path, 0, 2) EQ '~/' THEN RETURN, home + STRMID(path, 1)
  RETURN, path
END

FUNCTION asj_str, s
  COMPILE_OPT idl2
  ; JSON string literal with escapes.
  out = STRJOIN(STRSPLIT(s, '\', /EXTRACT, /PRESERVE_NULL), '\\')
  out = STRJOIN(STRSPLIT(out, '"', /EXTRACT, /PRESERVE_NULL), '\"')
  out = STRJOIN(STRSPLIT(out, STRING(10B), /EXTRACT, /PRESERVE_NULL), '\n')
  out = STRJOIN(STRSPLIT(out, STRING(13B), /EXTRACT, /PRESERVE_NULL), '\r')
  out = STRJOIN(STRSPLIT(out, STRING(9B), /EXTRACT, /PRESERVE_NULL), '\t')
  IF out NE '' THEN BEGIN
    b = BYTE(out)
    bad = WHERE(b LT 32B, nbad)
    IF nbad GT 0 THEN BEGIN
      b[bad] = 32B   ; any other control character becomes a space
      out = STRING(b)
    ENDIF
  ENDIF
  RETURN, '"' + out + '"'
END

FUNCTION asj_num, x
  COMPILE_OPT idl2
  ; One number as JSON (NaN / Inf become null).
  t = SIZE(x, /TYPE)
  IF t EQ 4 OR t EQ 5 THEN BEGIN
    IF ~FINITE(x) THEN RETURN, 'null'
    RETURN, STRTRIM(STRING(x, FORMAT='(G17.9)'), 2)
  ENDIF
  IF t EQ 1 THEN RETURN, STRTRIM(FIX(x), 2)
  RETURN, STRTRIM(x, 2)
END

FUNCTION asj_json, v, depth
  COMPILE_OPT idl2
  ; Any IDL value as JSON text. Pointers are followed (to a limited depth),
  ; objects and complex numbers become null, very large arrays are summarized.
  IF N_ELEMENTS(depth) EQ 0 THEN depth = 0
  IF N_ELEMENTS(v) EQ 0 THEN RETURN, 'null'
  t = SIZE(v, /TYPE)
  n = N_ELEMENTS(v)
  isarr = SIZE(v, /N_DIMENSIONS) GT 0

  IF t EQ 8 THEN BEGIN                       ; structure (or array of them)
    IF isarr && n GT 1 THEN BEGIN
      IF n GT 200 THEN RETURN, '{"skipped_struct_array": ' + STRTRIM(n, 2) + '}'
      parts = STRARR(n)
      FOR i = 0L, n-1 DO parts[i] = asj_json(v[i], depth+1)
      RETURN, '[' + STRJOIN(parts, ',') + ']'
    ENDIF
    tags = TAG_NAMES(v)
    parts = STRARR(N_ELEMENTS(tags))
    FOR i = 0L, N_ELEMENTS(tags)-1 DO $
      parts[i] = asj_str(STRLOWCASE(tags[i])) + ':' + asj_json(v.(i), depth+1)
    RETURN, '{' + STRJOIN(parts, ',') + '}'
  ENDIF

  IF t EQ 10 THEN BEGIN                      ; pointer(s)
    IF depth GT 6 THEN RETURN, 'null'
    IF isarr && n GT 1 THEN BEGIN
      parts = STRARR(n)
      FOR i = 0L, n-1 DO parts[i] = asj_json(v[i], depth+1)
      RETURN, '[' + STRJOIN(parts, ',') + ']'
    ENDIF
    p = v[0]
    IF ~PTR_VALID(p) THEN RETURN, 'null'
    RETURN, asj_json(*p, depth+1)
  ENDIF

  IF t EQ 11 OR t EQ 6 OR t EQ 9 OR t EQ 0 THEN RETURN, 'null'

  IF n GT 5000 THEN RETURN, '{"skipped_array": ' + STRTRIM(n, 2) + '}'

  IF t EQ 7 THEN BEGIN
    IF ~isarr THEN RETURN, asj_str(v)
    parts = STRARR(n)
    FOR i = 0L, n-1 DO parts[i] = asj_str(v[i])
    RETURN, '[' + STRJOIN(parts, ',') + ']'
  ENDIF

  IF ~isarr THEN RETURN, asj_num(v)
  parts = STRARR(n)
  FOR i = 0L, n-1 DO parts[i] = asj_num(v[i])
  RETURN, '[' + STRJOIN(parts, ',') + ']'
END

FUNCTION asj_get, asj_osave__, asj_vname__
  COMPILE_OPT idl2
  ; Restore one variable from an IDL_Savefile into this scope and return it.
  ; (Argument names are deliberately odd so a restored variable cannot
  ; overwrite them.)
  asj_osave__->Restore, asj_vname__
  RETURN, SCOPE_VARFETCH(asj_vname__)
END

FUNCTION asj_convert_one, infile, outfile, relname, OVERWRITE=overwrite
  COMPILE_OPT idl2
  ; Returns 'converted', 'skipped' or 'failed: <reason>'.
  IF FILE_TEST(outfile) && ~KEYWORD_SET(overwrite) THEN RETURN, 'skipped'
  oSave = OBJ_NEW()
  lun = -1
  CATCH, err
  IF err NE 0 THEN BEGIN
    CATCH, /CANCEL
    msg = !ERROR_STATE.MSG
    IF lun GT 0 THEN FREE_LUN, lun
    IF OBJ_VALID(oSave) THEN OBJ_DESTROY, oSave
    IF FILE_TEST(outfile) THEN FILE_DELETE, outfile, /QUIET
    RETURN, 'failed: ' + msg
  ENDIF

  oSave = OBJ_NEW('IDL_Savefile', infile)
  names = oSave->Names()
  IF N_ELEMENTS(names) EQ 0 || names[0] EQ '' THEN MESSAGE, 'no variables in file'
  parts = STRARR(N_ELEMENTS(names))
  FOR i = 0L, N_ELEMENTS(names)-1 DO BEGIN
    val = asj_get(oSave, names[i])
    parts[i] = asj_str(STRLOWCASE(names[i])) + ':' + asj_json(val, 0)
  ENDFOR
  contents = oSave->Contents()
  OBJ_DESTROY, oSave

  info = FILE_INFO(infile)
  json = '{"format":"ace-idl-session/1",' + $
         '"source_file":' + asj_str(relname) + ',' + $
         '"source_file_modified":' + asj_str(SYSTIME(0, info.mtime)) + ',' + $
         '"saved_by_idl_version":' + asj_str(contents.release) + ',' + $
         '"converted":' + asj_str(SYSTIME()) + ',' + $
         '"variables":{' + STRJOIN(parts, ',') + '}}'

  FILE_MKDIR, FILE_DIRNAME(outfile)
  OPENW, lun, outfile, /GET_LUN, WIDTH=10000000L
  PRINTF, lun, json
  FREE_LUN, lun
  lun = -1
  CATCH, /CANCEL

  ; Check: the file exists and starts and ends like our JSON object.
  ck = ''
  OPENR, lun, outfile, /GET_LUN
  READF, lun, ck
  FREE_LUN, lun
  lun = -1
  ck = STRTRIM(ck, 2)
  IF STRMID(ck, 0, 10) NE '{"format":' || STRMID(ck, 0, 1, /REVERSE_OFFSET) NE '}' THEN BEGIN
    FILE_DELETE, outfile, /QUIET
    RETURN, 'failed: output check did not pass'
  ENDIF
  RETURN, 'converted'
END

PRO ace_sessions_to_json, indir, OUTDIR=outdir, OVERWRITE=overwrite
  COMPILE_OPT idl2
  IF N_ELEMENTS(indir) EQ 0 THEN MESSAGE, 'Usage: ace_sessions_to_json, folder_or_file, OUTDIR=...'
  indir = asj_tilde(indir)
  WHILE STRMID(indir, 0, 1, /REVERSE_OFFSET) EQ PATH_SEP() && STRLEN(indir) GT 1 DO $
    indir = STRMID(indir, 0, STRLEN(indir)-1)

  IF FILE_TEST(indir, /DIRECTORY) THEN BEGIN
    files = FILE_SEARCH(indir, '*.ACE.sav', COUNT=nfiles)   ; recursive
    root = indir
  ENDIF ELSE IF FILE_TEST(indir) THEN BEGIN
    files = [indir]
    nfiles = 1
    root = FILE_DIRNAME(indir)
  ENDIF ELSE MESSAGE, 'Not found: ' + indir

  IF N_ELEMENTS(outdir) EQ 0 THEN outdir = root + '_json'
  outdir = asj_tilde(outdir)
  IF nfiles EQ 0 THEN BEGIN
    PRINT, 'No *.ACE.sav files found under ' + indir
    RETURN
  ENDIF
  PRINT, 'Found ', STRTRIM(nfiles, 2), ' session files under ', root
  PRINT, 'Writing JSON to ', outdir

  nconv = 0L
  nskip = 0L
  nfail = 0L
  FOR i = 0L, nfiles-1 DO BEGIN
    rel = STRMID(files[i], STRLEN(root) + 1)
    base = STRMID(rel, 0, STRLEN(rel) - STRLEN('.ACE.sav'))
    outfile = outdir + PATH_SEP() + base + '.session.json'
    status = asj_convert_one(files[i], outfile, rel, OVERWRITE=overwrite)
    IF status EQ 'converted' THEN BEGIN
      nconv = nconv + 1
      PRINT, 'CONVERTED  ', rel
    ENDIF ELSE IF status EQ 'skipped' THEN BEGIN
      nskip = nskip + 1
      PRINT, 'SKIPPED    ', rel, '  (output exists; use /OVERWRITE)'
    ENDIF ELSE BEGIN
      nfail = nfail + 1
      PRINT, 'FAILED     ', rel, '  ', status
    ENDELSE
  ENDFOR
  PRINT, 'Done: ', STRTRIM(nconv, 2), ' converted, ', STRTRIM(nskip, 2), ' skipped, ', $
         STRTRIM(nfail, 2), ' failed.'
END
