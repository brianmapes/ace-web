;+
; NAME:
;    ACE_WAVEFILE_TO_NETCDF
;
; PURPOSE:
;    Convert ACE "wave files" (the per-gridpoint harmonic and wavelet-peak
;    survey written by ACE_WAVELET_SURVEY as an IDL SAVE file) to NetCDF,
;    so that Python and other tools can read them. Python's IDL reader
;    (scipy.io.readsav) cannot open these files.
;
;    Every value is copied exactly, with no recomputation. After writing,
;    each file is read back and compared with the original arrays.
;
; CALLING SEQUENCE:
;    IDL> .compile /Users/bmapes/GitHub/ace-web/tools/idl/ace_wavefile_to_netcdf.pro
;    IDL> ace_wavefile_to_netcdf, '/Users/bmapes/GitHub/ace-web/sample_data'
;
;    Other forms:
;    IDL> ace_wavefile_to_netcdf, '/path/to/uwnd.200.NCEP.sav'
;    IDL> ace_wavefile_to_netcdf, '/path/to/data', OUTDIR='/path/to/wave_nc'
;    IDL> ace_wavefile_to_netcdf, '/path/to/data/*.NCEP.sav', /OVERWRITE
;
;    Paths may start with ~/ (expanded to the home directory).
;
; INPUTS:
;    input: a directory (every *.sav in it is tried), or one or more file
;           names or wildcard patterns. Files named *.ACE.sav (sessions)
;           and *.ltm.sav (climatologies) are ignored. Any other .sav that
;           lacks the wave-file variables is reported and skipped.
;
; KEYWORDS:
;    OUTDIR:    where to write the NetCDF files. Default: next to each input.
;    OVERWRITE: replace NetCDF files that already exist. Default: skip them.
;
; OUTPUT:
;    <base>.wave.nc for each <base>.sav, e.g. uwnd.200.NCEP.wave.nc
;
;    Variables (dimension order as ncdump and Python show it, which is
;    the reverse of IDL's order):
;      lon(lon), lat(lat)
;      ann_coeffs(coef, lat, lon)
;      realpeakperiods, realpeakdates, realpeakamps, realpeaksigs
;                                       (real_peak, lat, lon)
;      imagpeakperiods, imagpeakdates, imagpeakamps, imagpeaksigs
;                                       (imag_peak, lat, lon)
;
; REQUIRES:
;    IDL 6.1 or later (IDL_Savefile, SCOPE_VARFETCH).
;
; MODIFICATION HISTORY:
;    Written Dec 2026 for the ace-web port.
;-

;----------------------------------------------------------------------
FUNCTION awn_tilde, paths
; Expand a leading ~ to the home directory. IDL's FILE_TEST,
; FILE_MKDIR and NCDF_CREATE do not do this themselves.
   COMPILE_OPT idl2, hidden
   out = paths
   home = GETENV('HOME')
   FOR i = 0, N_ELEMENTS(out)-1 DO BEGIN
      IF (out[i] EQ '~') THEN out[i] = home $
      ELSE IF (STRMID(out[i], 0, 2) EQ '~/') THEN $
         out[i] = home + STRMID(out[i], 1)
   ENDFOR
   RETURN, out
END

;----------------------------------------------------------------------
FUNCTION awn_get, oSave, name
; Restore one variable from the SAVE file into this routine's scope
; and return its value.
   COMPILE_OPT idl2, hidden
   oSave->Restore, name
   RETURN, SCOPE_VARFETCH(name)
END

;----------------------------------------------------------------------
FUNCTION awn_ncready, a
; Convert types that classic NetCDF cannot store exactly to ones it can.
   COMPILE_OPT idl2, hidden
   CASE SIZE(a, /TYPE) OF
      1: RETURN, FIX(a)       ; IDL byte is unsigned, NetCDF byte is signed
      2: RETURN, a
      3: RETURN, a
      4: RETURN, a
      5: RETURN, a
      ELSE: RETURN, DOUBLE(a)
   ENDCASE
END

;----------------------------------------------------------------------
FUNCTION awn_defvar, ncid, name, dims, value
; Define a NetCDF variable whose type matches the IDL value.
   COMPILE_OPT idl2, hidden
   CASE SIZE(value, /TYPE) OF
      2: vid = NCDF_VARDEF(ncid, name, dims, /SHORT)
      3: vid = NCDF_VARDEF(ncid, name, dims, /LONG)
      4: vid = NCDF_VARDEF(ncid, name, dims, /FLOAT)
      ELSE: vid = NCDF_VARDEF(ncid, name, dims, /DOUBLE)
   ENDCASE
   RETURN, vid
END

;----------------------------------------------------------------------
FUNCTION awn_same, a, b
; True if a and b hold the same values in the same order. Dimensions
; may differ (e.g. a dropped trailing size-1 dimension). NaNs must
; match in position.
   COMPILE_OPT idl2, hidden
   IF (N_ELEMENTS(a) NE N_ELEMENTS(b)) THEN RETURN, 0
   fa = FINITE(a)
   fb = FINITE(b)
   IF ~ARRAY_EQUAL(fa, fb) THEN RETURN, 0
   w = WHERE(fa, count)
   IF (count EQ 0) THEN RETURN, 1
   RETURN, ARRAY_EQUAL(a[w], b[w])
END

;----------------------------------------------------------------------
FUNCTION awn_convert_one, file, outfile, OVERWRITE=overwrite, MSG=msg
; Convert one SAVE file. Returns 'converted', 'skipped' or 'failed',
; with an explanation (or warnings) in MSG.
   COMPILE_OPT idl2, hidden

   msg      = ''
   ncid     = -1L
   created  = 0
   cleaning = 0
   oSave    = OBJ_NEW()
   pdata    = PTRARR(8)

   CATCH, err
   IF (err NE 0) THEN BEGIN
      ; Clean up after any error. If closing the file errors too,
      ; we land here again with cleaning=1 and skip the close.
      IF ~cleaning THEN BEGIN
         cleaning = 1
         msg = !ERROR_STATE.MSG
         IF (ncid GE 0) THEN NCDF_CLOSE, ncid
      ENDIF
      CATCH, /CANCEL
      IF created THEN FILE_DELETE, outfile, /QUIET
      IF OBJ_VALID(oSave) THEN OBJ_DESTROY, oSave
      PTR_FREE, pdata
      RETURN, 'failed'
   ENDIF

   ;--- Open the SAVE file and check that it is a wave file --------------
   oSave = OBJ_NEW('IDL_Savefile', file)
   names = STRUPCASE(oSave->Names())

   pnames = ['REALPEAKPERIODS', 'REALPEAKDATES', 'REALPEAKAMPS', $
             'REALPEAKSIGS', 'IMAGPEAKPERIODS', 'IMAGPEAKDATES', $
             'IMAGPEAKAMPS', 'IMAGPEAKSIGS']
   required = ['ANN_COEFFS', 'LAT', 'LON', pnames]

   missing = ''
   FOR i = 0, N_ELEMENTS(required)-1 DO $
      IF (TOTAL(names EQ required[i]) EQ 0) THEN missing += ' '+required[i]
   IF (missing NE '') THEN BEGIN
      msg = 'not a wave file (missing:' + missing + ')'
      OBJ_DESTROY, oSave
      RETURN, 'skipped'
   ENDIF

   IF FILE_TEST(outfile) && ~KEYWORD_SET(overwrite) THEN BEGIN
      msg = 'output already exists (use /OVERWRITE to replace it)'
      OBJ_DESTROY, oSave
      RETURN, 'skipped'
   ENDIF

   ; Note anything in the SAVE file that this script does not copy.
   extras = ''
   FOR i = 0, N_ELEMENTS(names)-1 DO $
      IF (TOTAL(required EQ names[i]) EQ 0) && (names[i] NE 'UNITS') THEN $
         extras += ' '+names[i]

   ;--- Read everything ---------------------------------------------------
   lon  = awn_ncready(awn_get(oSave, 'LON'))
   lat  = awn_ncready(awn_get(oSave, 'LAT'))
   coef = awn_ncready(awn_get(oSave, 'ANN_COEFFS'))
   nlon = N_ELEMENTS(lon)
   nlat = N_ELEMENTS(lat)
   npix = LONG(nlon) * nlat

   IF (N_ELEMENTS(coef) NE npix*5L) THEN $
      MESSAGE, 'ANN_COEFFS has ' + STRTRIM(N_ELEMENTS(coef),2) + $
         ' values; expected lon x lat x 5 = ' + STRTRIM(npix*5L,2)

   units = 'unknown units'
   IF (TOTAL(names EQ 'UNITS') GT 0) THEN BEGIN
      u = awn_get(oSave, 'UNITS')
      units = STRTRIM(STRING(u[0]), 2)
   ENDIF

   ; Peak arrays are lon x lat x npeaks. If npeaks is 1, IDL may have
   ; dropped the last dimension, so count values instead of using SIZE.
   npk = LONARR(8)
   FOR i = 0, 7 DO BEGIN
      a = awn_ncready(awn_get(oSave, pnames[i]))
      npk[i] = N_ELEMENTS(a) / npix
      IF (npk[i] LT 1) || (npk[i]*npix NE N_ELEMENTS(a)) THEN $
         MESSAGE, pnames[i] + ' has ' + STRTRIM(N_ELEMENTS(a),2) + $
            ' values, not a whole multiple of lon x lat = ' + STRTRIM(npix,2)
      pdata[i] = PTR_NEW(a, /NO_COPY)
   ENDFOR
   IF (MAX(npk[0:3]) NE MIN(npk[0:3])) THEN $
      MESSAGE, 'REALPEAK* arrays have different peak counts'
   IF (MAX(npk[4:7]) NE MIN(npk[4:7])) THEN $
      MESSAGE, 'IMAGPEAK* arrays have different peak counts'

   OBJ_DESTROY, oSave

   ; ACE_WAVELET_CALC stores only [cos1, sin1, mean] when the semiannual
   ; harmonic is not removed, so the mean lands in slot 2, not 4.
   ; Detect that layout and warn.
   layout = 'cos1, sin1, cos2, sin2, mean'
   c4 = coef[npix*4L : npix*5L-1]
   c3 = coef[npix*3L : npix*4L-1]
   IF (MAX(ABS(c4)) EQ 0) && (MAX(ABS(c3)) EQ 0) THEN BEGIN
      layout = 'cos1, sin1, mean, 0, 0 (built with 1 harmonic removed)'
      msg = 'WARNING: slots 3-4 of ann_coeffs are all zero; ' + $
            'this file looks like a 1-harmonic build (mean in slot 2)'
   ENDIF

   ;--- Write the NetCDF file ---------------------------------------------
   ncid = NCDF_CREATE(outfile, /CLOBBER)
   created = 1
   NCDF_CONTROL, ncid, /NOFILL

   dlon = NCDF_DIMDEF(ncid, 'lon', nlon)
   dlat = NCDF_DIMDEF(ncid, 'lat', nlat)
   dcof = NCDF_DIMDEF(ncid, 'coef', 5)
   dre  = NCDF_DIMDEF(ncid, 'real_peak', npk[0])
   dim  = NCDF_DIMDEF(ncid, 'imag_peak', npk[4])

   vlon = awn_defvar(ncid, 'lon', [dlon], lon)
   NCDF_ATTPUT, ncid, vlon, 'units', 'degrees_east'
   vlat = awn_defvar(ncid, 'lat', [dlat], lat)
   NCDF_ATTPUT, ncid, vlat, 'units', 'degrees_north'

   vcof = awn_defvar(ncid, 'ann_coeffs', [dlon, dlat, dcof], coef)
   NCDF_ATTPUT, ncid, vcof, 'units', units
   NCDF_ATTPUT, ncid, vcof, 'coef_order', layout
   NCDF_ATTPUT, ncid, vcof, 'description', $
      'Harmonic fit of the 365-day climatology. The amplitude convention ' + $
      'varies by file and is copied as stored. Most ACE wave files (2004 ' + $
      'builds) hold FULL amplitudes: fit(t) = mean + cos1*cos(w t) + ' + $
      'sin1*sin(w t) + cos2*cos(2 w t) + sin2*sin(2 w t), with w = 2 pi / 365 ' + $
      'and t = day index 0..364 (0 = Jan 1). Files built with the later ' + $
      'HARMFIT2 hold HALF-amplitudes (each cos/sin term doubled in the fit). ' + $
      'Verify against the climatology before use.'

   pdims = [[dlon, dlat, dre], [dlon, dlat, dim]]
   pdesc = ['Fourier period of the wavelet peak (days). 0 = padding.', $
            'Day index of the peak, 0..364 (0 = Jan 1, no leap days).', $
            'Signed wavelet amplitude at the peak.', $
            'Significance index: chi-square CDF (1 dof) of peak power ' + $
               'against local red noise.']
   punits = ['days', 'day of year (0-based)', units, '1']
   pvid = LONARR(8)
   FOR i = 0, 7 DO BEGIN
      part = (i LT 4) ? 'real' : 'imaginary'
      pvid[i] = awn_defvar(ncid, STRLOWCASE(pnames[i]), $
                           pdims[*, i/4], *pdata[i])
      NCDF_ATTPUT, ncid, pvid[i], 'units', punits[i MOD 4]
      NCDF_ATTPUT, ncid, pvid[i], 'description', $
         pdesc[i MOD 4] + ' Peaks of the ' + part + ' part of the Paul ' + $
         'wavelet transform. Unused slots are zero.'
   ENDFOR

   finfo = FILE_INFO(file)
   NCDF_ATTPUT, ncid, /GLOBAL, 'title', $
      'ACE wave file (per-gridpoint harmonic and wavelet-peak survey)'
   NCDF_ATTPUT, ncid, /GLOBAL, 'source_file', FILE_BASENAME(file)
   NCDF_ATTPUT, ncid, /GLOBAL, 'source_file_modified', $
      SYSTIME(0, finfo.mtime)
   NCDF_ATTPUT, ncid, /GLOBAL, 'history', $
      SYSTIME() + ': converted unchanged from IDL SAVE by ' + $
      'ace_wavefile_to_netcdf.pro'
   IF (extras NE '') THEN $
      NCDF_ATTPUT, ncid, /GLOBAL, 'source_variables_not_copied', $
         STRTRIM(extras, 2)

   NCDF_CONTROL, ncid, /ENDEF

   NCDF_VARPUT, ncid, vlon, lon
   NCDF_VARPUT, ncid, vlat, lat
   NCDF_VARPUT, ncid, vcof, coef
   FOR i = 0, 7 DO NCDF_VARPUT, ncid, pvid[i], *pdata[i]

   NCDF_CLOSE, ncid
   ncid = -1L

   ;--- Read it back and compare -----------------------------------------
   ncid = NCDF_OPEN(outfile)
   bad = ''
   NCDF_VARGET, ncid, NCDF_VARID(ncid, 'lon'), v
   IF ~awn_same(v, lon) THEN bad += ' lon'
   NCDF_VARGET, ncid, NCDF_VARID(ncid, 'lat'), v
   IF ~awn_same(v, lat) THEN bad += ' lat'
   NCDF_VARGET, ncid, NCDF_VARID(ncid, 'ann_coeffs'), v
   IF ~awn_same(v, coef) THEN bad += ' ann_coeffs'
   FOR i = 0, 7 DO BEGIN
      NCDF_VARGET, ncid, NCDF_VARID(ncid, STRLOWCASE(pnames[i])), v
      IF ~awn_same(v, *pdata[i]) THEN bad += ' '+STRLOWCASE(pnames[i])
   ENDFOR
   NCDF_CLOSE, ncid
   ncid = -1L

   PTR_FREE, pdata
   CATCH, /CANCEL

   IF (bad NE '') THEN BEGIN
      msg = 'read-back mismatch in:' + bad
      FILE_DELETE, outfile, /QUIET
      RETURN, 'failed'
   ENDIF

   info = STRTRIM(nlon,2) + ' lon x ' + STRTRIM(nlat,2) + ' lat, ' + $
          STRTRIM(npk[0],2) + ' real + ' + STRTRIM(npk[4],2) + $
          ' imag peak slots, units: ' + units
   msg = (msg EQ '') ? info : info + '; ' + msg
   RETURN, 'converted'
END

;----------------------------------------------------------------------
PRO ace_wavefile_to_netcdf, input, OUTDIR=outdir, OVERWRITE=overwrite

   COMPILE_OPT idl2

   IF (N_ELEMENTS(input) EQ 0) THEN BEGIN
      PRINT, 'Usage: ace_wavefile_to_netcdf, dir_or_files [, OUTDIR=dir] [, /OVERWRITE]'
      RETURN
   ENDIF

   input = awn_tilde(input)
   IF (N_ELEMENTS(outdir) GT 0) THEN outdir = awn_tilde(outdir)

   ;--- Collect candidate files ------------------------------------------
   IF (N_ELEMENTS(input) EQ 1) && FILE_TEST(input[0], /DIRECTORY) THEN $
      files = FILE_SEARCH(FILEPATH('*.sav', ROOT_DIR=input[0]), COUNT=nfiles) $
   ELSE $
      files = FILE_SEARCH(input, COUNT=nfiles)

   IF (nfiles EQ 0) THEN BEGIN
      PRINT, 'No files found matching: ', input
      RETURN
   ENDIF

   keep = ~STRMATCH(files, '*.ACE.sav', /FOLD_CASE) AND $
          ~STRMATCH(files, '*.ltm.sav', /FOLD_CASE)
   w = WHERE(keep, nfiles)
   IF (nfiles EQ 0) THEN BEGIN
      PRINT, 'No candidate wave files (only sessions or climatologies found).'
      RETURN
   ENDIF
   files = files[w]

   IF (N_ELEMENTS(outdir) GT 0) THEN BEGIN
      IF ~FILE_TEST(outdir, /DIRECTORY) THEN FILE_MKDIR, outdir
   ENDIF

   ;--- Convert ------------------------------------------------------------
   nconv = 0 & nskip = 0 & nfail = 0
   PRINT, 'Converting ', STRTRIM(nfiles,2), ' candidate file(s)...'
   FOR i = 0, nfiles-1 DO BEGIN
      file = files[i]
      odir = (N_ELEMENTS(outdir) GT 0) ? outdir : FILE_DIRNAME(file)
      outfile = FILEPATH(FILE_BASENAME(file, '.sav') + '.wave.nc', $
                         ROOT_DIR=odir)
      status = awn_convert_one(file, outfile, OVERWRITE=overwrite, MSG=msg)
      CASE status OF
         'converted': nconv++
         'skipped':   nskip++
         ELSE:        nfail++
      ENDCASE
      PRINT, STRUPCASE(status), ': ', FILE_BASENAME(file), $
         (status EQ 'converted') ? ' -> ' + outfile : '', ''
      IF (msg NE '') THEN PRINT, '    ', msg
   ENDFOR

   PRINT, ''
   PRINT, 'Done: ', STRTRIM(nconv,2), ' converted, ', STRTRIM(nskip,2), $
      ' skipped, ', STRTRIM(nfail,2), ' failed.'
END
