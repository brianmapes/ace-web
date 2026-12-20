pro day_month, day1=day1, day2=day2, dd1,dd2,mnth1,mnth2, timeshift

COMPILE_OPT hidden
ON_ERROR, 2

;;;;;;;set up string array for months
months = strarr(13)
months = ['o','Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct',$
'Nov', 'Dec']

day1=day1+1
day2=day2+1

day1=day1+timeshift
day2=day2+timeshift

if day1 gt 365 then day1 =day1-365
if day1 gt 365 then day1 =day1-365



mnth1=strarr(1)
mnth2=strarr(1)
if day2 gt 365 then day2=day2-365

	if (day1 le 31) then begin 
		mnth1=months(1)
		dd1= day1
	endif
	if (day1 gt 31 and day1 le 59) then begin
		mnth1=months(2)
		dd1=  day1 -31
	endif
	if (day1 gt 59 and day1 le 90) then begin
		mnth1=months(3)
		dd1= day1  -59
	endif
	if (day1 gt 90 and day1 le 120) then begin
		mnth1=months(4)
		dd1= day1 -90
	endif
	if (day1 gt 120 and day1 le 151) then begin 
		mnth1=months(5)
		dd1= day1 -120
	endif
	if (day1 gt 151 and day1 le 181) then begin
		mnth1=months(6)
		dd1= day1  -151
	endif
	if (day1 gt 181 and day1 le 212) then begin
		mnth1=months(7)
		dd1= day1  -181
	endif
	if (day1 gt 212 and day1 le 243) then begin
		mnth1=months(8)
		dd1 =day1 -212 
	endif
	if (day1 gt 243 and day1 le 273) then begin
		mnth1=months(9)
		dd1 =day1 -243 
	endif
	if (day1 gt 273 and day1 le 304) then begin
		mnth1=months(10)
		dd1=day1 -273 
	endif
	if (day1 gt 304 and day1 le 334) then begin
		mnth1=months(11)
		dd1=day1 -304 
	endif
	if (day1 gt 334 and day1 le 365) then begin
		mnth1=months(12)
		dd1=day1 -334
	endif

;;;;;;;;;;;;last day

	if (day2 le 31) then begin 
		mnth2=months(1)
		dd2= day2
	endif
	if (day2 gt 31 and day2 le 59) then begin
		mnth2=months(2)
		dd2=  day2 -31
	endif
	if (day2 gt 59 and day2 le 90) then begin
		mnth2=months(3)
		dd2= day2  -59
	endif
	if (day2 gt 90 and day2 le 120) then begin
		mnth2=months(4)
		dd2= day2 -90
	endif
	if (day2 gt 120 and day2 le 151) then begin 
		mnth2=months(5)
		dd2= day2 -120
	endif
	if (day2 gt 151 and day2 le 181) then begin
		mnth2=months(6)
		dd2= day2  -151
	endif
	if (day2 gt 181 and day2 le 212) then begin
		mnth2=months(7)
		dd2= day2  -181
	endif
	if (day2 gt 212 and day2 le 243) then begin
		mnth2=months(8)
		dd2 =day2 -212 
	endif
	if (day2 gt 243 and day2 le 273) then begin
		mnth2=months(9)
		dd2 =day2 -243 
	endif
	if (day2 gt 273 and day2 le 304) then begin
		mnth2=months(10)
		dd2=day2 -273 
	endif
	if (day2 gt 304 and day2 le 334) then begin
		mnth2=months(11)
		dd2=day2 -304 
	endif
	if (day2 gt 334 and day2 le 365) then begin
		mnth2=months(12)
		dd2=day2 -334
	endif

end
