$PastaScript = $PSScriptRoot
$ArquivoConfig = Join-Path $PastaScript "config.txt"
$DataHoraStr = Get-Date -Format "yyyyMMdd_HHmm"
$HostLocal = $env:COMPUTERNAME

$LogSucesso = Join-Path $PastaScript "Log_Agente_Sucesso_${HostLocal}_$DataHoraStr.txt"
$LogFalha = Join-Path $PastaScript "Log_Agente_Falhas_${HostLocal}_$DataHoraStr.txt"

$Config = @{}
if ([System.IO.File]::Exists($ArquivoConfig)) {
    Get-Content $ArquivoConfig | Where-Object { $_ -match "=" -and $_ -notmatch "^#" } | ForEach-Object {
        $Chave, $Valor = $_ -split "=", 2
        $Config[$Chave.Trim()] = $Valor.Trim()
    }
}

$ArquivoOrigem = if ([string]::IsNullOrWhiteSpace($Config["ArquivoOrigemAgente"])) { Join-Path $PastaScript "Agente.exe" } else { $Config["ArquivoOrigemAgente"] }
$FiltroCliente = if ([string]::IsNullOrWhiteSpace($Config["FiltroCliente"])) { "TODOS" } else { $Config["FiltroCliente"] }
$VersoesPermitidasRaw = if ([string]::IsNullOrWhiteSpace($Config["VersoesACCompativeis"])) { "8.30.2.1" } else { $Config["VersoesACCompativeis"] }

if (-not [System.IO.File]::Exists($ArquivoOrigem)) {
    Write-Host "ERRO CRÍTICO: Arquivo Agente.exe não encontrado em: $ArquivoOrigem" -ForegroundColor Red
    exit
}

$RawVer = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ArquivoOrigem).FileVersion
$VersaoNovo = if ([string]::IsNullOrWhiteSpace($RawVer)) { "Desconhecida" } else { $RawVer.Trim() }

$ShareInfo = Get-CimInstance -ClassName Win32_Share -Filter "Name='Share'" -ErrorAction SilentlyContinue
if (-not $ShareInfo -or [string]::IsNullOrWhiteSpace($ShareInfo.Path)) {
    Write-Host "ERRO CRÍTICO: Compartilhamento 'Share' não encontrado localmente em $HostLocal." -ForegroundColor Red
    exit
}

$CaminhoLocalSistemas = Join-Path $ShareInfo.Path "sistemas"
if (-not [System.IO.Directory]::Exists($CaminhoLocalSistemas)) {
    Write-Host "ERRO CRÍTICO: Pasta local '$CaminhoLocalSistemas' não encontrada." -ForegroundColor Red
    exit
}

Write-Host "=== ATUALIZAÇÃO LOCAL DE AGENTE.EXE ($HostLocal) ===" -ForegroundColor Cyan
Write-Host "Caminho físico: $CaminhoLocalSistemas | Novo Agente: v$VersaoNovo`n" -ForegroundColor Cyan

$Cronometro = [System.Diagnostics.Stopwatch]::StartNew()

$BufferSucesso = [System.Collections.Generic.List[string]]::new()
$BufferSucesso.Add("=== SUCESSOS LOCAL - AGENTE.EXE ($HostLocal - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')) ===")

$BufferFalha = [System.Collections.Generic.List[string]]::new()
$BufferFalha.Add("=== FALHAS / IGNORADOS LOCAL - AGENTE.EXE ($HostLocal - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')) ===")

$DirsClientes = [System.IO.Directory]::GetDirectories($CaminhoLocalSistemas)
if ($FiltroCliente -ne "TODOS" -and $FiltroCliente -ne "") {
    $ListaClientes = $FiltroCliente -split "," | ForEach-Object { $_.Trim() }
    $DirsClientes = $DirsClientes | Where-Object { [System.IO.Path]::GetFileName($_) -in $ListaClientes }
}

$ContSucesso = 0; $ContJaAtualizado = 0; $ContFalha = 0

foreach ($DirCliente in $DirsClientes) {
    $NomeCliente = [System.IO.Path]::GetFileName($DirCliente)
    $CaminhoAC = Join-Path $DirCliente "AC"
    $CaminhoExeAC = Join-Path $CaminhoAC "AC.exe"

    if (-not [System.IO.File]::Exists($CaminhoExeAC)) {
        $BufferFalha.Add("$NomeCliente -> IGNORADO: Pasta 'AC' ou 'AC.exe' não encontrado.")
        continue
    }

    $RawAC = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($CaminhoExeAC).FileVersion
    $VersaoAC = if ([string]::IsNullOrWhiteSpace($RawAC)) { "Desconhecida" } else { $RawAC.Trim() }

    $Compativel = $false
    if ([string]::IsNullOrWhiteSpace($VersoesPermitidasRaw) -or $VersoesPermitidasRaw -eq "TODOS") {
        $Compativel = $true
    } else {
        foreach ($Padrao in ($VersoesPermitidasRaw -split ",")) {
            if ($VersaoAC -like $Padrao.Trim()) { $Compativel = $true; break }
        }
    }

    if (-not $Compativel) {
        $Msg = "$NomeCliente -> IGNORADO (Versão incompatível: AC v$VersaoAC)"
        Write-Host $Msg -ForegroundColor DarkYellow
        $BufferFalha.Add($Msg)
        continue
    }

    $PastasAgente = [System.IO.Directory]::GetDirectories($CaminhoAC, "*Agente*")
    foreach ($PastaAg in $PastasAgente) {
        $NomePastaAg = [System.IO.Path]::GetFileName($PastaAg)
        $SubPasta = Join-Path $PastaAg "Agente"

        if (-not [System.IO.Directory]::Exists($SubPasta)) { continue }

        $DestinoExe = Join-Path $SubPasta "Agente.exe"
        $VersaoAtual = "Inexistente"
        if ([System.IO.File]::Exists($DestinoExe)) {
            $RawAtual = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($DestinoExe).FileVersion
            $VersaoAtual = if ([string]::IsNullOrWhiteSpace($RawAtual)) { "Desconhecida" } else { $RawAtual.Trim() }
        }

        if ($VersaoNovo -ne "Desconhecida" -and $VersaoAtual -eq $VersaoNovo) {
            $Msg = "$NomeCliente [AC v$VersaoAC] ($NomePastaAg\Agente) -> JÁ ATUALIZADO (v$VersaoAtual)"
            Write-Host $Msg -ForegroundColor Cyan
            $BufferSucesso.Add($Msg)
            $ContJaAtualizado++
            continue
        }

        try {
            [System.IO.File]::Copy($ArquivoOrigem, $DestinoExe, $true)
            $Msg = "$NomeCliente [AC v$VersaoAC] ($NomePastaAg\Agente) -> ATUALIZADO (v$VersaoAtual -> v$VersaoNovo)"
            Write-Host $Msg -ForegroundColor Green
            $BufferSucesso.Add($Msg)
            $ContSucesso++
        }
        catch {
            $ErroLimpo = $_.Exception.Message -replace "`r`n", " "
            $Msg = "$NomeCliente [AC v$VersaoAC] ($NomePastaAg\Agente) -> FALHA (v$VersaoAtual): $ErroLimpo"
            Write-Host $Msg -ForegroundColor Yellow
            $BufferFalha.Add($Msg)
            $ContFalha++
        }
    }
}

[System.IO.File]::WriteAllLines($LogSucesso, $BufferSucesso, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllLines($LogFalha, $BufferFalha, [System.Text.Encoding]::UTF8)
$Cronometro.Stop()

Write-Host "`n==================================================" -ForegroundColor Cyan
Write-Host "Concluído em $([math]::Round($Cronometro.Elapsed.TotalSeconds, 1))s! Atualizados: $ContSucesso | Já atualizados: $ContJaAtualizado | Falhas: $ContFalha" -ForegroundColor Cyan