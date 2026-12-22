"""aceprep: build the ACE (Annual Cycle Explorer) browser database from
(lat, lon, 365) daily climatologies.

Pipeline per pixel: harmonic fit (annual + semiannual) -> Paul wavelet of the
residual -> local maxima of Re^2 and Im^2 -> local red-noise significance.
Ported from the IDL routines in legacy_idl/ (ace_wavelet_calc.pro, wavelet.pro,
harmfit2.pro).
"""

__version__ = "0.1.0"
