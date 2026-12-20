FUNCTION ace_read_windfiles, ufile, vfile , pInfo
; Read or restore the wind vector files, build a Data_wind structure
; hold the data, and put a pointer to the Data_wind structure
; into the pData_wind field of the Info structure.
;
;    ufile:   string containing the name of the uwnd file
;    vfile:   string containing the name of the vwnd file
;    pInfo:   pointer to the Info structurie
;
   ace_log, pInfo, 'Reading data from ', ufile
   ace_log, pInfo, 'Reading data from ', vfile

   ; Read the data
   IF (STRMID(ufile, 2, 3, /REVERSE) EQ '.nc') THEN BEGIN
      ; We got a NetCDF file. Open and extract the data.
      id = NCDF_OPEN(ufile)
      NCDF_CONTROL, id, /NOVERBOSE  ; Suppress NCDF library error strings

      ; Assume 'lat' variable is always there.
      varid = NCDF_VARID(id, 'lat')
      IF (varid NE -1) THEN NCDF_VARGET, id, varid, ulat ELSE ulat = [0]

      ; Assume 'lon' variable is always there.
      varid = NCDF_VARID(id, 'lon')
      IF (varid NE -1) THEN NCDF_VARGET, id, varid, ulon ELSE ulon = [0]

      ; Get data
      varid = NCDF_VARID(id, 'uwnd')
      IF (varid NE -1) THEN BEGIN
         NCDF_VARGET, id, varid, udata
         IF ((NCDF_ATTINQ(id, varid, 'add_offset')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'add_offset', uoffset ELSE $
            uoffset = 0.0
         IF ((NCDF_ATTINQ(id, varid, 'scale_factor')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'scale_factor', uscale ELSE $
            uscale = 1.0
      ENDIF ELSE BEGIN
         ; Can't proceed with no data.
         ace_log, pInfo, 'Data file did not contain uwnd variable. Exiting.'
         NCDF_CLOSE, id
         RETURN, 0
      ENDELSE

      ; Close the NetCDF file.
      NCDF_CLOSE, id

      ; Now the vwnd file
      id = NCDF_OPEN(vfile)
      NCDF_CONTROL, id, /NOVERBOSE  ; Suppress NCDF library error strings

      ; Get data
      varid = NCDF_VARID(id, 'vwnd')
      IF (varid NE -1) THEN BEGIN
         NCDF_VARGET, id, varid, vdata
         IF ((NCDF_ATTINQ(id, varid, 'add_offset')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'add_offset', voffset ELSE $
            voffset = 0.0
         IF ((NCDF_ATTINQ(id, varid, 'scale_factor')).(0) NE 'UNKNOWN') THEN $
            NCDF_ATTGET, id, varid , 'scale_factor', vscale ELSE $
            vscale = 1.0
      ENDIF ELSE BEGIN
         ; Can't proceed with no data.
         ace_log, pInfo, 'Data file did not contain vwnd variable. Exiting.'
         NCDF_CLOSE, id
         RETURN, 0
      ENDELSE

      ; Close the NetCDF file.
      NCDF_CLOSE, id

   ENDIF ELSE BEGIN
      RESTORE, ufile
      udata    = TEMPORARY(data)
      ulat     = TEMPORARY(lat)
      ulon     = TEMPORARY(lon)
      uoffset  = (SIZE(offset, /type) EQ 0) ? 0.0   : TEMPORARY(offset)
      uscale   = (SIZE(scale, /type) EQ 0)  ? 1.0   : TEMPORARY(scale)
      RESTORE, vfile
      vdata    = TEMPORARY(data)
      voffset  = (SIZE(offset, /type) EQ 0) ? 0.0   : TEMPORARY(offset)
      vscale   = (SIZE(scale, /type) EQ 0)  ? 1.0   : TEMPORARY(scale)

   ENDELSE

   ; create a new Data_wind structure
   Data_wind = { UFILE:ufile, $
                 UDATA:udata, $
                 ULAT:ulat, $
                 ULON:ulon, $
                 UOFFSET:uoffset, $
                 USCALE:uscale, $
                 VFILE:vfile, $
                 VDATA:vdata, $
                 VOFFSET:voffset, $
                 VSCALE:vscale $
                }

   (*pInfo).pData_wind = PTR_NEW(Data_wind, /NO_COPY)

   RETURN, 1
END

;----------------------------------------------------------------------
PRO ace_load_winddata, ev

COMPILE_OPT hidden
ON_ERROR, 2
t1 = SYSTIME(1)
pInfo = GET_PINFO(ev)
ace_log, pInfo, 'Executing ACE_LOAD_WINDDATA'

datadir = FILE_DIRNAME((*pInfo).yearfile, /MARK_DIRECTORY)

; Find the wind files, based on the current dataset name.
;
temp = STRSPLIT((*pInfo).yearfile, '.', /EXTRACT)
temp[0] = 'uwnd'
ufile   = datadir+STRJOIN(temp, '.')
temp[0] = 'vwnd'
vfile   = datadir+STRJOIN(temp, '.')

; But, the NOAA dataset is special...put on surface NCEP winds

IF ((*pInfo).yearfile EQ datadir+'olr.0.NOAA.day.ltm.nc') THEN BEGIN
   vfile = datadir+'vwnd.0.NCEP.day.ltm.nc'
   ufile = datadir+'uwnd.0.NCEP.day.ltm.nc'
ENDIF

; Make sure wind files exist.
IF (~FILE_TEST(ufile, /READ)) THEN BEGIN
   void = DIALOG_MESSAGE(ufile+' not found. Exiting')
   RETURN
ENDIF
IF (~FILE_TEST(vfile, /READ)) THEN BEGIN
   void = DIALOG_MESSAGE(vfile+' not found. Exiting')
   RETURN
ENDIF

IF PTR_VALID((*pInfo).pData_wind) THEN BEGIN
   ; If we already have the right wind data loaded, just return
   IF (*((*pInfo).pData_wind)).ufile EQ ufile THEN RETURN
ENDIF ELSE BEGIN
   IF (ace_read_windfiles(ufile, vfile , pInfo)) THEN BEGIN
      ace_log, pInfo, 'Loaded uwnd and vwnd'
      ;WIDGET_CONTROL, ev.TOP, SET_UVALUE=pInfo
   ENDIF ELSE BEGIN
      ace_log, pInfo, 'Problem loading uwnd and vwnd'
   ENDELSE
ENDELSE

ace_log, pInfo, 'ACE_LOAD_WINDDATA took: ', SYSTIME(1) - t1

END
