;----------------------------------------------------------------------
FUNCTION buildarray, array, string, INDENT=indent
; This function is used by the ncinfo function to build
; a string array.

   IF (KEYWORD_SET(indent)) THEN string = '  '+string
   array = [array, string]
   RETURN, array

END
;----------------------------------------------------------------------

;----------------------------------------------------------------------
FUNCTION ncinfo, file, fid
; This function reads NetCDF metadata from a file
; and returns a string array.

   ;fid = NCDF_OPEN(file)
   f = NCDF_INQUIRE(fid)

   str = 'File: '+file
   array = [str]

   array = BUILDARRAY(array, '')
   array = BUILDARRAY(array, 'Dimensions:')
   array = BUILDARRAY(array, '-----------')

   FOR i=0, f.NDIMS-1 DO BEGIN
      NCDF_DIMINQ, fid, i, DimName, DimSize
      str = DimName+': '+STRING(DimSize)
      array = BUILDARRAY(array, str)
   ENDFOR
   array = BUILDARRAY(array, '')

   array = BUILDARRAY(array, 'Global Attributes:')
   array = BUILDARRAY(array, '------------------')
   FOR i=0, f.NGATTS-1 DO BEGIN
      attname = NCDF_ATTNAME(fid, i, /GLOBAL)
      NCDF_ATTGET, fid, attname, value, /GLOBAL
      str = attname+': '+STRING(value)
      array = BUILDARRAY(array, str)
   ENDFOR
   array = BUILDARRAY(array, '')

   array = BUILDARRAY(array, 'Variables:')
   array = BUILDARRAY(array, '----------')
   FOR i=0, f.NVARS-1 DO BEGIN
      v = NCDF_VARINQ(fid, i)
      str = 'Variable Name: '+v.NAME
      array = BUILDARRAY(array, str)
      array = BUILDARRAY(array, 'Attributes:', /INDENT)
      NCDF_VARGET, fid, i, var
      FOR j=0, v.NATTS-1 DO BEGIN
         IF (attname = NCDF_ATTNAME(fid, v.NAME, j) ) THEN BEGIN
            NCDF_ATTGET, fid, v.NAME, attname, value
            str = attname+': '+STRING(value)
            array = BUILDARRAY(array, str, /INDENT)
         ENDIF
      ENDFOR
      array = BUILDARRAY(array, '')
   ENDFOR

   RETURN, array

END
;----------------------------------------------------------------------


;----------------------------------------------------------------------
FUNCTION ace_read_annwave_file, annwavefile, pInfo
; Restore the "annwavefile," build a Data_wf structure to
; hold the data, and put a pointer to the Data_wf structure
; into the pData_wf field of the Info structure.
;
;    annwavefile: string containing the name of the annwavefile
;    pInfo:       pointer to the Info structure
;
   ace_log, pInfo, 'Restoring ', annwavefile
   ; create a new Data_wf structure
   ; put a pointer to it into pInfo.pData_wf
   RESTORE, annwavefile

   ; Provide default values for the Data_wf structure if
   ; the variables were not defined in the save file.
   units     = (SIZE(units, /type) EQ 0)    ? 'unknown units' : units

   Data_wf = { ANN_COEFFS:ann_coeffs, $
               IMAGPEAKAMPS:imagpeakamps, $
               IMAGPEAKDATES:imagpeakdates, $
               IMAGPEAKPERIODS:imagpeakperiods, $
               IMAGPEAKSIGS:imagpeaksigs, $
               LAT:lat, $
               LON:lon, $
               REALPEAKAMPS:realpeakamps, $
               REALPEAKDATES:realpeakdates, $
               REALPEAKPERIODS:realpeakperiods, $
               REALPEAKSIGS:realpeaksigs, $
               UNITS:units $
             }
   (*pInfo).pData_wf = PTR_NEW(Data_wf, /NO_COPY)

   RETURN, 1
END

;----------------------------------------------------------------------
FUNCTION ace_build_annwave_file, climofile, annwavefile, pInfo
; If the annwavefile does not exist in the data directory,
; offer to build it on the fly. This may be time consuming.
;
;    climofile:   string containing the name of the dataset file
;    annwavefile: string containing the name of the annwavefile
;    pInfo:       pointer to the Info structure
;
   ace_log, pInfo, 'File ', annwavefile, ' is required, but was not found or is not readable.'
   ans = ''
   IF ( (*pInfo).interactive EQ 1) THEN BEGIN
      text = ['The file ', ' ', '       '+annwavefile, ' ', $
              'is required, but was not found or is not readable.', $
              'ACE can build this file for you, but it may take quite      ', $
              'a long time. If you choose to build the file, plan on', $
              'taking a break while ACE crunches the numbers.', $
              ' ', 'Would you like ACE to build the file now?']
      ans = DIALOG_MESSAGE(text, TITLE='Wave file not found', /QUESTION)
   ENDIF

   IF ((ans EQ 'Yes') || ((*pInfo).interactive EQ 0)) THEN BEGIN
      wavedir = FILE_DIRNAME(annwavefile)
      IF (FILE_TEST(wavedir, /WRITE)) THEN BEGIN
         ace_log, pInfo, 'Building ', annwavefile
         ace_wavelet_survey, pInfo
         ace_log, pInfo, 'Now read the wave file'
         IF ace_read_annwave_file(annwavefile, pInfo) THEN RETURN, 1 $
            ELSE RETURN, 0
      ENDIF ELSE BEGIN
         IF ( (*pInfo).interactive EQ 1) THEN BEGIN
            text = ['You do not have permission to write in the', $
               wavedir+' directory. Wavefile not created.']
            void = DIALOG_MESSAGE(text)
            RETURN, 0
         ENDIF
      ENDELSE
   ENDIF ELSE BEGIN
      RETURN, 0
   ENDELSE

END

;----------------------------------------------------------------------
FUNCTION ace_read_climo_file, climofile , pInfo
; Read or restore the "daily" dataset file, build a Data_cf structure
; hold the data, and put a pointer to the Data_cf structure
; into the pData_cf field of the Info structure.
;
;    climofile:   string containing the name of the dataset file
;    pInfo:       pointer to the Info structure
;
   ace_log, pInfo, 'Reading data from ', climofile

   ; Read the data
   IF (STRMID(climofile, 2, 3, /REVERSE) EQ '.nc') THEN BEGIN
      ; We got a NetCDF file. Open and extract the data.
      id = NCDF_OPEN(climofile)
      NCDF_CONTROL, id, /NOVERBOSE  ; Suppress NCDF library error strings

      ; Assume 'lat' variable is always there.
      varid = NCDF_VARID(id, 'lat')
      IF (varid NE -1) THEN NCDF_VARGET, id, varid, lat ELSE lat = [0]

      ; Assume 'lon' variable is always there.
      varid = NCDF_VARID(id, 'lon')
      IF (varid NE -1) THEN NCDF_VARGET, id, varid, lon ELSE lon = [0]

      ; Get data from the specified variable. The variable name
      ; comes from the name of the data file.
      varid = NCDF_VARID(id, (*pInfo).var)
      IF (varid NE -1) THEN BEGIN
         NCDF_VARGET, id, varid, data
         IF ((NCDF_ATTINQ(id, varid, 'add_offset')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'add_offset', offset
         IF ((NCDF_ATTINQ(id, varid, 'scale_factor')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'scale_factor', scale
         IF ((NCDF_ATTINQ(id, varid, 'missing_value')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'missing_value', bad
         IF ((NCDF_ATTINQ(id, varid, 'units')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'units', units
      ENDIF ELSE BEGIN
         ; Can't proceed with no data.
         ace_log, pInfo, 'Data file did not contain ', (*pInfo).var, '. Exiting.'
         NCDF_CLOSE, id
         RETURN, 0
      ENDELSE

      ; Read file metadata
      metadata = ncinfo(climofile, id)

      ; Close the NetCDF file.
      NCDF_CLOSE, id

   ENDIF ELSE BEGIN

      RESTORE, climofile

   ENDELSE

   ; Provide default values for the Data_cf structure if
   ; the variables were not defined above.
   nodata = ['Data was read from a SAVE file.', $
             'No NetCDF metadata available.']
   bad     = (SIZE(bad, /type) EQ 0)    ? 32766 : bad
   dt      = (SIZE(dt, /type) EQ 0)     ? 365/(SIZE(data))[3] : dt
   offset  = (SIZE(offset, /type) EQ 0) ? 0.0   : offset
   scale   = (SIZE(scale, /type) EQ 0)  ? 1.0   : scale
   metadata= (SIZE(metadata, /type) EQ 0)  ? nodata  : metadata
   units   = (SIZE(units, /type) EQ 0)    ? 'unknown units' : STR(units)

   ; create a new Data_cf structure
   Data_cf = { BAD:bad, $
               DATA:data, $
               DT:dt, $
               LAT:lat, $
               LON:lon, $
               OFFSET:offset, $
               SCALE:scale, $
               METADATA:metadata, $
               UNITS:units $
             }

   (*pInfo).pData_cf = PTR_NEW(Data_cf, /NO_COPY)

   RETURN, 1
END

;----------------------------------------------------------------------
PRO ace_set_data_limits, pInfo

   lon=(*((*pInfo).pData_wf)).lon
   lat=(*((*pInfo).pData_wf)).lat

   minlon = MIN(lon)
   maxlon = MAX(lon)
   minlat = MIN(lat)
   maxlat = MAX(lat)

   ; Handle datasets that are all in one hemisphere
   IF (minlon GT 180) && (maxlon GT 180) THEN BEGIN
      (*pInfo).lonshift = 0
   ENDIF ELSE BEGIN
      (*pInfo).lonshift = 180
   ENDELSE

   ; Assume that if dataset spans more than 180 degrees,
   ; it encompasses the globe.
   (*pInfo).global = ((maxlon - minlon) GT 180)

   ; Lonshift menu option should not be sensitive for
   ; datasets that do not span the globe.
   IF ((*pInfo).interactive EQ 1) THEN BEGIN
      bwid = WIDGET_INFO((*pInfo).widgets.tlb, $
         FIND_BY_UNAME='lshift')
      WIDGET_CONTROL, bwid, SENSITIVE=((*pInfo).global)
   ENDIF

   minlon = minlon-(*pInfo).lonshift
   maxlon = maxlon-(*pInfo).lonshift
   minlat = minlat
   maxlat = maxlat

   ; Calculations to preserve zoom settings ---------------------
   ;
   ; If we were zoomed in when the dataset was loaded, check
   ; to see if we can keep the same zoom settings. To do this,
   ; the old settings must be entirely inside the new min/max
   ; lat/lon settings.

   ; We must remember, however, that some datasets measure longitude
   ; using values between 0-360 (increasing east from the prime
   ; meridian), whereas others use values between -180-180, with
   ; zero at the prime meridian.
   lonadjust = ((minlon LT 0) && ((*pInfo).minlon[1] GT 0)) ? 360. : 0.
   IF (lonadjust EQ 0) THEN BEGIN
      lonadjust = ((minlon GT 0) && ((*pInfo).minlon[1] LT 0)) ? -360. : 0.
   ENDIF

   IF ( ((*pInfo).zoomed EQ 1) && $
        ((*pInfo).minlat[1] GE minlat) && $
        ((*pInfo).maxlat[1] LE maxlat) && $
        ((*pInfo).minlon[1] GE (minlon+lonadjust)) && $
        ((*pInfo).maxlon[1] LE (maxlon+lonadjust)) ) THEN BEGIN
      ace_log, pInfo, 'Keeping zoom settings'
      (*pInfo).minlon -= lonadjust
      (*pInfo).maxlon -= lonadjust
   ENDIF ELSE BEGIN
      (*pInfo).minlat[1] = minlat
      (*pInfo).maxlat[1] = maxlat
      (*pInfo).minlon[1] = minlon
      (*pInfo).maxlon[1] = maxlon
      (*pInfo).zoomed = 0
      ace_log, pInfo, 'Zoom settings do not fit in new dataset. Discarding.'
   ENDELSE
   ; End calculations to preserve zoom settings -----------------

   ; Make sure TS box is within the bounds of the data

   IF ((*pInfo).zoomed NE 1) THEN BEGIN
      (*pInfo).minlon[0]-=lonadjust
      (*pInfo).maxlon[0]-=lonadjust
   ENDIF

   (*pInfo).minlon[0] = $
      (*pInfo).minlon[0] > ((*pInfo).minlon[1] + (*pInfo).dx) $
                         < ((*pInfo).maxlon[1] - (*pInfo).dx)
   (*pInfo).maxlon[0] = $
      (*pInfo).maxlon[0] < ((*pInfo).maxlon[1] - (*pInfo).dx) $
                         > ((*pInfo).minlon[0] + (*pInfo).dx)
   (*pInfo).minlat[0] = $
      (*pInfo).minlat[0] > ((*pInfo).minlat[1] + (*pInfo).dy) $
                         < ((*pInfo).maxlat[1] - (*pInfo).dy)
   (*pInfo).maxlat[0] = $
      (*pInfo).maxlat[0] < ((*pInfo).maxlat[1] - (*pInfo).dy) $
                         > ((*pInfo).minlat[0] + (*pInfo).dy)

   ; Make sure min is less than max for TS box
   IF ((*pInfo).minlon[0] GT (*pInfo).maxlon[0]) THEN BEGIN
      (*pInfo).minlon[0]-=180
   ENDIF

   ace_log, pInfo, 'min/max lat/lon of new dataset:'
   ace_log, pInfo, (*pInfo).minlat[1], (*pInfo).maxlat[1]
   ace_log, pInfo, (*pInfo).minlon[1], (*pInfo).maxlon[1]

END
;----------------------------------------------------------------------

;----------------------------------------------------------------------
PRO ace_load_data, pInfo
; Load a dataset
;
;    pInfo:     a pointer to the info structure

   COMPILE_OPT hidden
   ON_ERROR, 2

   WIDGET_CONTROL, /HOURGLASS

   climofile = (*pInfo).yearfile

   ; Check for the existence of climofile and allow user to find
   ; it if it doesn't exist. This is useful when restoring an
   ; ACE.sav file
   ;
   ; Windows will complain if you do FILE_TEST on a filename that
   ; specifies a drive that does not exist. To work around this
   ; behavior, we set bad_win_drive to *false* if the first three
   ; characters of the climofile string match the name of one of
   ; the Windows drives returned by GET_DRIVE_LIST. Note that
   ; bad_win_drive will *always* be false on a UNIX system.
   IF (!VERSION.OS_FAMILY EQ 'Windows') THEN BEGIN
      drive_list = STRUPCASE(GET_DRIVE_LIST(/CDROM, /FIXED, /REMOTE))
      climo_drive = STRUPCASE(STRMID(climofile, 0, 2)) + '\'
      bad_win_drive = (MAX(STRMATCH(drive_list, climo_drive)) EQ 0)
   ENDIF ELSE BEGIN
      bad_win_drive = 0
   ENDELSE

   ; If *either* the Windows drive name is bad or the climofile is not
   ; found, let the user browse for it. The short-circuit behavior of
   ; the || operator lets us skip the FILE_TEST if bad_win_drive is
   ; false.
   IF (bad_win_drive || ~FILE_TEST(climofile, /READ)) THEN BEGIN
      filenotfound = 'Data file '+climofile+' not found'
      text = [filenotfound, ' ', 'Would you like to browse for it?']
      ans = DIALOG_MESSAGE(text, /QUESTION)
      IF (ans EQ 'Yes') THEN BEGIN
         ; FILE_BASENAME on UNIX doesn't understand backslashes,
         ; so convert them all to forward slashes.
         cfile = STRJOIN(STRSPLIT(climofile, '\', /EXTRACT), '/')
         cfile = FILE_BASENAME(cfile)
         titletext = 'Please locate '+cfile
         nfile = DIALOG_PICKFILE(/READ, FILE=cfile, $
            FILTER=cfile, /FIX_FILTER, GET_PATH=npath, $
            TITLE=titletext, PATH=(*pInfo).prefs.datadir, $
            DIALOG_PARENT=(*pInfo).widgets.tlb)
         IF (nfile NE '') THEN BEGIN
            IF (FILE_BASENAME(nfile) EQ cfile) THEN BEGIN
               climofile = nfile
               status = 1
            ENDIF ELSE BEGIN
               void = DIALOG_MESSAGE([FILE_BASENAME(nfile), $
                  '', $
                  'does not match your current dataset'], $
                  /INFO)
               status = 0
            ENDELSE
         ENDIF ELSE BEGIN
            status = 0
         ENDELSE
      ENDIF ELSE BEGIN
         status = 0
      ENDELSE
   ENDIF ELSE BEGIN
      status = 1
   ENDELSE

   IF (status EQ 0) THEN RETURN

   dir = FILE_DIRNAME(climofile, /MARK_DIRECTORY)
   filebits = STRSPLIT(FILE_BASENAME(climofile), '.', /EXTRACT, COUNT=c)
   IF (STREGEX(FILE_BASENAME(climofile), '.ltm.nc', /BOOLEAN) || $
      STREGEX(FILE_BASENAME(climofile), '.ltm.sav', /BOOLEAN)) THEN BEGIN
      IF (filebits[c-1] EQ 'nc') THEN BEGIN
         climoext = '.'+filebits[c-3]+'.ltm.nc'
      ENDIF ELSE BEGIN
         climoext = '.'+filebits[c-3]+'.ltm.sav'
      ENDELSE
   ENDIF ELSE BEGIN
      ace_log, pInfo , climofile, 'does not have the correct format for a data file.'
      ace_log, pInfo , 'Data was not loaded.'
      RETURN
   ENDELSE

   annwaveext = '.sav'
   basename = FILE_BASENAME(climofile, climoext)
   annwavefile = dir+basename+annwaveext

   interanndir = (*pInfo).pathdir+PATH_SEP()+'interann'+PATH_SEP()
   interannext = '.interann.nc'
   interannfile = interanndir+basename+interannext

   ; Load data we can determine from filename into info structure
   IF (c EQ 6) THEN (*pInfo).dataset = filebits[2]
   IF (c EQ 7) THEN (*pInfo).dataset = filebits[2]+'.'+filebits[3]
   (*pInfo).dataset_changed = 1
   (*pInfo).level = filebits[1]
   (*pInfo).levelpres = FIX(filebits[1])
   (*pInfo).var = filebits[0]
   (*pInfo).varstr = (*pInfo).var+'.'+(*pInfo).level+'.'+(*pInfo).dataset
   (*pInfo).wavefile = annwavefile
   (*pInfo).prefs.wavefile = annwavefile
   (*pInfo).yearfile = climofile
   (*pInfo).prefs.yearfile = climofile
   (*pInfo).interannfile = interannfile
   (*pInfo).pData_lts = PTR_NEW()
   (*pInfo).pData_wind = PTR_NEW()

   ; Read the "daily climos" data file.
   IF FILE_TEST(climofile, /READ) THEN BEGIN
      status = ace_read_climo_file(climofile, pInfo)
   ENDIF ELSE BEGIN
      ace_log, pInfo , climofile, ' was not found or is not readable. Exiting'
      status = 0
   ENDELSE

   IF (status EQ 0) THEN RETURN

   ; Read the "annwavefile"
   IF FILE_TEST(annwavefile, /READ) THEN BEGIN
      status = ace_read_annwave_file(annwavefile, pInfo)
   ENDIF ELSE BEGIN
      status = ace_build_annwave_file(climofile, annwavefile, pInfo)
   ENDELSE

   IF (status EQ 0) THEN RETURN

   ; Set some flags
   (*pInfo).interannflag = 0
   (*pInfo).drawmap = 1
   (*pInfo).drawts = 1
   (*pInfo).windflag = 0

   ; Set the min/max lat/lon from data
   IF ((*pInfo).reset_map_limits EQ 1) THEN ace_set_data_limits, pInfo

   ace_log, pInfo , 'Successfully loaded data'

   ; Now update the widget interface
   fake_event = {ID:(*pInfo).widgets.tlb, $
                 TOP:(*pInfo).widgets.tlb, $
                 HANDLER:(*pInfo).widgets.tlb}

   IF ( (*pInfo).interactive EQ 1) THEN SET_BUTTON_STATES, fake_event

   IF ((*pInfo).prefs.autoredraw EQ 1 ) THEN BEGIN
      IF PTR_VALID((*pInfo).pData_wf) THEN ACE_DRAW, fake_event
   ENDIF

END
