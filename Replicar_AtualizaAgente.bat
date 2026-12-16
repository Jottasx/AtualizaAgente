@echo off
chcp 65001 > nul
title Replicar C:\AtualizaAgente para os Servidores

set "ORIGEM=C:\AtualizaAgente"
set "SERVIDORES=fortes-rps-01 fortes-rps-02 fort-cnt-rep-03 fort-cnt-rep-04 fort-cnt-rep-05 fort-cnt-rep-06 FORT-CNT-REP-07 fort-cnt-fs-8 FORT-CNT-FS-9"

echo Iniciando replicacao a partir de %COMPUTERNAME% (%ORIGEM%)...
echo.

for %%H in (%SERVIDORES%) do (
    if /I not "%%H"=="%COMPUTERNAME%" (
        echo Replicando para %%H...
        robocopy "%ORIGEM%" "\\%%H\C$\AtualizaAgente" /E /IS /IT /R:2 /W:2 /NP /NFL /NDL > nul
        
        if !errorlevel! lss 8 (
            echo [OK] Replicado para %%H
        ) else (
            echo [ERRO] Falha ao replicar para %%H
        )
    )
)

echo.
echo Processo concluido!
pause