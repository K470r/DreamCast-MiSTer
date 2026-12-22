@echo off
rem Places the core with several fitter seeds after one synthesis, and keeps each seed's reports and RBF.
rem Run it in the project's folder (Windows), giving Quartus's bin64 folder and the seeds:
rem   tools\timing\semillas.bat "C:\intelFPGA_lite\17.0\quartus\bin64" 1 2 3 4
rem Each seed's files go to output_files\semilla_N\ (Dreamcast.fit.summary, Dreamcast.sta.rpt, Dreamcast.rbf);
rem output_files\semillas.txt gets each seed's setup slack per clock.
setlocal
set "QB=%~1"
if "%QB%"=="" (echo Falta la carpeta bin64 de Quartus & exit /b 1)
shift
"%QB%\quartus_sh" -t sys\build_id.tcl compile Dreamcast Dreamcast || exit /b 1
"%QB%\quartus_map" Dreamcast -c Dreamcast || exit /b 1
:loop
if "%~1"=="" goto end
echo ==== semilla %~1 ====
"%QB%\quartus_fit" Dreamcast -c Dreamcast --seed=%~1 || goto next
"%QB%\quartus_asm" Dreamcast -c Dreamcast
"%QB%\quartus_sta" Dreamcast -c Dreamcast
if not exist output_files\semilla_%~1 mkdir output_files\semilla_%~1
copy /y output_files\Dreamcast.fit.summary output_files\semilla_%~1\ >nul
copy /y output_files\Dreamcast.sta.rpt output_files\semilla_%~1\ >nul
if exist output_files\Dreamcast.rbf copy /y output_files\Dreamcast.rbf output_files\semilla_%~1\ >nul
echo semilla %~1 >> output_files\semillas.txt
findstr /C:"Worst-case setup slack" /C:"    Info (332119):  " output_files\Dreamcast.sta.rpt >> output_files\semillas.txt
:next
shift
goto loop
:end
endlocal
