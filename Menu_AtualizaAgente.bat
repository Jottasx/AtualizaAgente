@echo off
title Gerenciador Fortes AC - %COMPUTERNAME%
mode con: cols=140 lines=40
cd /d "%~dp0"

:MENU
cls
echo ========================================================
echo    GERENCIADOR FORTES AC - SERVIDOR: %COMPUTERNAME%
echo ========================================================
echo.
echo   [1] Mapear Clientes (1_Mapear_Clientes.ps1)
echo   [2] Atualizar Agente.exe (2_Atualizar_Agente.ps1)
echo   [3] Corrigir Agente$$$ e AtualizaCL (3_Atualizar_AtualizaCL.ps1)
echo.
echo   [4] Replicar pasta para os outros servidores
echo   [0] Sair
echo.
echo ========================================================
set /p "OPCAO=Escolha uma opcao: "

if "%OPCAO%"=="1" goto SCRIPT1
if "%OPCAO%"=="2" goto SCRIPT2
if "%OPCAO%"=="3" goto SCRIPT3
if "%OPCAO%"=="4" goto REPLICAR
if "%OPCAO%"=="0" exit

echo.
echo Opcao invalida! Tente novamente.
timeout /t 2 > nul
goto MENU

:SCRIPT1
cls
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(850); & '%~dp01_Mapear_Clientes.ps1'"
echo.
pause
goto MENU

:SCRIPT2
cls
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(850); & '%~dp02_Atualizar_Agente.ps1'"
echo.
pause
goto MENU

:SCRIPT3
cls
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "[Console]::OutputEncoding = [System.Text.Encoding]::GetEncoding(850); & '%~dp03_Atualizar_AtualizaCL.ps1'"
echo.
pause
goto MENU

:REPLICAR
cls
if exist "%~dp0Replicar_AtualizaAgente.bat" (
    call "%~dp0Replicar_AtualizaAgente.bat"
) else (
    echo Arquivo Replicar_AtualizaAgente.bat nao encontrado na pasta!
    pause
)
goto MENU