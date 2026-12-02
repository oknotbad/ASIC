@echo off
set XVBIN=D:\Vivado\Vivado\2017.4\bin
set HERE=%~dp0

cd /d %HERE%

call %XVBIN%\xvlog.bat -sv mult_16x16_32_sim.v tb_fir_golden.v fir_4.v parallel_20_reduced.v -i %HERE%
if errorlevel 1 goto :fail

call %XVBIN%\xelab.bat tb_fir_golden -s sim_golden -timescale 1ns/1ps
if errorlevel 1 goto :fail

call %XVBIN%\xsim.bat sim_golden -runall
if errorlevel 1 goto :fail

exit /b 0
:fail
echo SIMULATION FAILED
exit /b 1