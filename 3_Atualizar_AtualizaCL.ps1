$PastaScript = $PSScriptRoot
$ArquivoConfig = Join-Path $PastaScript "config.txt"
$DataHoraStr = Get-Date -Format "yyyyMMdd_HHmm"
$HostLocal = $env:COMPUTERNAME

$LogSucesso = Join-Path $PastaScript "Log_AtualizaCL_Sucesso_${HostLocal}_$DataHoraStr.txt"
$LogFalha = Join-Path $PastaScript "Log_AtualizaCL_Falhas_${HostLocal}_$DataHoraStr.txt"

$Config = @{}
if ([System.IO.File]::Exists($ArquivoConfig)) {
    Get-Content $ArquivoConfig | Where-Object { $_ -match "=" -and $_ -notmatch "^#" } | ForEach-Object {
        $Chave, $Valor = $_ -split "=", 2
        $Config[$Chave.Trim()] = $Valor.Trim()
    }
}

$ArquivoOrigemCL = if ([string]::IsNullOrWhiteSpace($Config["ArquivoOrigemAtualizaCL"])) { Join-Path $PastaScript "AtualizaCL.exe" } else { $Config["ArquivoOrigemAtualizaCL"] }
$FiltroCliente = if ([string]::IsNullOrWhiteSpace($Config["FiltroCliente"])) { "TODOS" } else { $Config["FiltroCliente"] }
$VersoesPermitidasRaw = if ([string]::IsNullOrWhiteSpace($Config["VersoesACCompativeis"])) { "8.30.2.1" } else { $Config["VersoesACCompativeis"] }

if (-not [System.IO.File]::Exists($ArquivoOrigemCL)) {
    Write-Host "ERRO CRÍTICO: Arquivo AtualizaCL.exe não encontrado em: $ArquivoOrigemCL" -ForegroundColor Red
    exit
}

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

Write-Host "=== CORREÇÃO LOCAL AGENTE$$$ E ATUALIZACL.EXE ($HostLocal) ===" -ForegroundColor Cyan
Write-Host "Caminho físico: $CaminhoLocalSistemas`n" -ForegroundColor Cyan

$Cronometro = [System.Diagnostics.Stopwatch]::StartNew()

$BufferSucesso = [System.Collections.Generic.List[string]]::new()
$BufferSucesso.Add("=== SUCESSOS LOCAL - CORREÇÃO AGENTE$$$ E ATUALIZACL.EXE ($HostLocal - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')) ===")

$BufferFalha = [System.Collections.Generic.List[string]]::new()
$BufferFalha.Add("=== FALHAS / IGNORADOS LOCAL - ATUALIZACL.EXE ($HostLocal - $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')) ===")

$DirsClientes = [System.IO.Directory]::GetDirectories($CaminhoLocalSistemas)
if ($FiltroCliente -ne "TODOS" -and $FiltroCliente -ne "") {
    $ListaClientes = $FiltroCliente -split "," | ForEach-Object { $_.Trim() }
    $DirsClientes = $DirsClientes | Where-Object { [System.IO.Path]::GetFileName($_) -in $ListaClientes }
}

$ContCLSucesso = 0; $ContRecuperados = 0; $ContFalha = 0

foreach ($DirCliente in $DirsClientes) {
    $NomeCliente = [System.IO.Path]::GetFileName($DirCliente)
    $CaminhoAC = Join-Path $DirCliente "AC"
    $CaminhoExeAC = Join-Path $CaminhoAC "AC.exe"

    if (-not [System.IO.File]::Exists($CaminhoExeAC)) { continue }

    $RawAC = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($CaminhoExeAC).FileVersion
    $VersaoAC = if ([string]::IsNullOrWhiteSpace($RawAC)) { "Desconhecida" } else { $RawAC.Trim() }

    $ACCompativel = $false
    if ([string]::IsNullOrWhiteSpace($VersoesPermitidasRaw) -or $VersoesPermitidasRaw -eq "TODOS") {
        $Compativel = $true
    } else {
        foreach ($Padrao in ($VersoesPermitidasRaw -split ",")) {
            if ($VersaoAC -like $Padrao.Trim()) { $ACCompativel = $true; break }
        }
    }

    $PastasAgente = [System.IO.Directory]::GetDirectories($CaminhoAC, "*Agente*")
    foreach ($PastaAg in $PastasAgente) {
        $NomePastaAg = [System.IO.Path]::GetFileName($PastaAg)
        $SubPasta = Join-Path $PastaAg "Agente"
        if (-not [System.IO.Directory]::Exists($SubPasta)) { continue }

        $ArquivoTempAgente = Join-Path $SubPasta 'Agente$$$.$$$'
        $TemBugTemp = [System.IO.File]::Exists($ArquivoTempAgente)

        if (-not $ACCompativel -and -not $TemBugTemp) {
            $Msg = "$NomeCliente ($NomePastaAg) -> IGNORADO (AC v$VersaoAC incompatível e sem bug)"
            Write-Host $Msg -ForegroundColor DarkYellow
            $BufferFalha.Add($Msg)
            continue
        }

        $TagExcecao = if (-not $ACCompativel -and $TemBugTemp) { " [EXCEÇÃO: AC v$VersaoAC incompatível, mas bug detectado]" } else { "" }
        $DestinoExeAgente = Join-Path $SubPasta 'Agente.exe'
        $StatusRecuperacao = ""

        if ($TemBugTemp) {
            try {
                Move-Item -LiteralPath $ArquivoTempAgente -Destination $DestinoExeAgente -Force -ErrorAction Stop
                $StatusRecuperacao = " [RECUPERADO: Agente`$`$`$.`$`$`$ -> Agente.exe]"
                $ContRecuperados++
            }
            catch {
                $ErroAg = $_.Exception.Message -replace "`r`n", " "
                $StatusRecuperacao = " [FALHA AO RENOMEAR Agente`$`$`$.`$`$`$: $ErroAg]"
                $ContFalha++
            }
        }

        $DestinoExeCL = Join-Path $SubPasta "AtualizaCL.exe"
        try {
            [System.IO.File]::Copy($ArquivoOrigemCL, $DestinoExeCL, $true)
            $Cor = if ($TemBugTemp) { "Magenta" } else { "Green" }
            $Msg = "$NomeCliente [AC v$VersaoAC] ($NomePastaAg\Agente) -> ATUALIZACL SUBSTITUÍDO$StatusRecuperacao$TagExcecao"
            Write-Host $Msg -ForegroundColor $Cor
            $BufferSucesso.Add($Msg)
            $ContCLSucesso++
        }
        catch {
            $ErroLimpo = $_.Exception.Message -replace "`r`n", " "
            $Msg = "$NomeCliente [AC v$VersaoAC] ($NomePastaAg\Agente) -> FALHA NO ATUALIZACL: $ErroLimpo$StatusRecuperacao$TagExcecao"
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
Write-Host "Concluído em $([math]::Round($Cronometro.Elapsed.TotalSeconds, 1))s! AtualizaCL: $ContCLSucesso | Recuperados: $ContRecuperados | Falhas: $ContFalha" -ForegroundColor Cyan