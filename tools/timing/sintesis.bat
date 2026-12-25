@echo off
rem Synthesis only (quartus_map, minutes, no fitter): the estimate of ALMs and each big module's ALUTs and registers,
rem to compare a change before spending a fit (about 40 minutes) on it. Run it in the project's folder (Windows):
rem   tools\timing\sintesis.bat "C:\intelFPGA_lite\17.0\quartus\bin64"
rem It writes output_files\sintesis.txt (appended, one block a run). For reference (docs/ESTADO.md, "El ajuste de la
rem fase 2"): 52b9413's synthesis estimated 39,462 ALMs and its fit needed 42,242 of 41,910.
setlocal
set "QB=%~1"
if "%QB%"=="" (echo Falta la carpeta bin64 de Quartus & exit /b 1)
"%QB%\quartus_sh" -t sys\build_id.tcl compile Dreamcast Dreamcast || exit /b 1
"%QB%\quartus_map" Dreamcast -c Dreamcast || exit /b 1
set "OUT=output_files\sintesis.txt"
echo ==== %DATE% %TIME% ==== >> %OUT%
git log --oneline -1 >> %OUT% 2>nul
findstr /C:"Estimate of Logic utilization" /C:"Total registers    " /C:"Total DSP Blocks" output_files\Dreamcast.map.rpt >> %OUT%
findstr /R /C:"^;    |emu:emu| " /C:"^;       |aw_sys:u_sys| " /C:"^;       |dc_" /C:"^;          |[a-z0-9_]*:u_[a-z0-9_]*| " output_files\Dreamcast.map.rpt >> %OUT%
type %OUT%
endlocal
