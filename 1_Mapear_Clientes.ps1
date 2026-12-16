$PastaScript = Split-Path -Parent $MyInvocation.MyCommand.Definition
$ArquivoConfig = Join-Path $PastaScript "config.txt"
$HostLocal = $env:COMPUTERNAME
$ArquivoSaida = Join-Path $PastaScript ("Mapeamento_Local_{0}_{1}.txt" -f $HostLocal, (Get-Date -Format "yyyyMMdd_HHmm"))

$Config = @{}
if ([System.IO.File]::Exists($ArquivoConfig)) {
    Get-Content $ArquivoConfig | Where-Object { $_ -match "=" -and $_ -notmatch "^#" } | ForEach-Object {
        $Partes = $_ -split "=", 2
        $Config[$Partes[0].Trim()] = $Partes[1].Trim()
    }
}

$OrigemAgente = if ([string]::IsNullOrEmpty($Config["ArquivoOrigemAgente"])) { Join-Path $PastaScript "Agente.exe" } else { $Config["ArquivoOrigemAgente"] }
$OrigemAtualizaCL = if ([string]::IsNullOrEmpty($Config["ArquivoOrigemAtualizaCL"])) { Join-Path $PastaScript "AtualizaCL.exe" } else { $Config["ArquivoOrigemAtualizaCL"] }
$FiltroCliente = if ([string]::IsNullOrEmpty($Config["FiltroCliente"])) { "TODOS" } else { $Config["FiltroCliente"] }
$VersoesPermitidasRaw = if ([string]::IsNullOrEmpty($Config["VersoesACCompativeis"])) { "8.30.2.1" } else { $Config["VersoesACCompativeis"] }

$VerAgenteNovo = "Desconhecida"
if ([System.IO.File]::Exists($OrigemAgente)) {
    $Raw = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($OrigemAgente).FileVersion
    if (-not [string]::IsNullOrEmpty($Raw)) { $VerAgenteNovo = $Raw.Trim() }
}

$VerCLNovo = "Desconhecida"
if ([System.IO.File]::Exists($OrigemAtualizaCL)) {
    $Raw = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($OrigemAtualizaCL).FileVersion
    if (-not [string]::IsNullOrEmpty($Raw)) { $VerCLNovo = $Raw.Trim() }
}

# Get-WmiObject funciona em PowerShell 2.0 (Server 2008 R2) e superiores
$ShareInfo = Get-WmiObject -Class Win32_Share -Filter "Name='Share'" -ErrorAction SilentlyContinue
if (-not $ShareInfo -or [string]::IsNullOrEmpty($ShareInfo.Path)) {
    Write-Host "ERRO CRITICO: Compartilhamento 'Share' nao encontrado localmente em $HostLocal." -ForegroundColor Red
    exit
}

$CaminhoLocalSistemas = Join-Path $ShareInfo.Path "sistemas"
$DirsClientes = [System.IO.Directory]::GetDirectories($CaminhoLocalSistemas)

if ($FiltroCliente -ne "TODOS" -and $FiltroCliente -ne "") {
    $ListaClientes = $FiltroCliente -split "," | ForEach-Object { $_.Trim() }
    $DirsClientes = $DirsClientes | Where-Object { $ListaClientes -contains [System.IO.Path]::GetFileName($_) }
}

Write-Host "=== MAPEAMENTO PARALELO LOCAL ($HostLocal) ===" -ForegroundColor Cyan
Write-Host "Clientes na fila: $($DirsClientes.Count) | Threads: 8 | Aguarde..." -ForegroundColor Cyan

$Cronometro = [System.Diagnostics.Stopwatch]::StartNew()

$Worker = {
    param($DirCliente, $VersoesPermitidasRaw, $VerAgenteNovo, $VerCLNovo)

    $NomeCliente = [System.IO.Path]::GetFileName($DirCliente)
    $CaminhoAC = Join-Path $DirCliente "AC"

    if (-not [System.IO.Directory]::Exists($CaminhoAC)) {
        return New-Object PSObject -Property @{ Linha = "  - $NomeCliente | [SEM PASTA AC]"; Mapeados = 0; AgDesat = 0; CLDesat = 0; Bugs = 0; Alerta = $false }
    }

    $CaminhoExeAC = Join-Path $CaminhoAC "AC.exe"
    $Compativel = $false
    $StatusVersao = "AC.exe nao encontrado"

    if ([System.IO.File]::Exists($CaminhoExeAC)) {
        $RawAC = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($CaminhoExeAC).FileVersion
        $VersaoAC = if ([string]::IsNullOrEmpty($RawAC)) { "Desconhecida" } else { $RawAC.Trim() }

        if ([string]::IsNullOrEmpty($VersoesPermitidasRaw) -or $VersoesPermitidasRaw -eq "TODOS") {
            $Compativel = $true
        } else {
            foreach ($Padrao in ($VersoesPermitidasRaw -split ",")) {
                if ($VersaoAC -like $Padrao.Trim()) { $Compativel = $true; break }
            }
        }
        $StatusVersao = if ($Compativel) { "AC v$VersaoAC [COMPATIVEL]" } else { "AC v$VersaoAC [INCOMPATIVEL]" }
    }

    $PastasAgente = [System.IO.Directory]::GetDirectories($CaminhoAC, "*Agente*")
    if ($PastasAgente.Count -eq 0) {
        return New-Object PSObject -Property @{ Linha = "  - $NomeCliente | $StatusVersao | [SEM PASTA AGENTE]"; Mapeados = 0; AgDesat = 0; CLDesat = 0; Bugs = 0; Alerta = $false }
    }

    $Mapeados = 0; $AgDesat = 0; $CLDesat = 0; $Bugs = 0
    $Detalhes = foreach ($PastaAg in $PastasAgente) {
        $NomePastaAg = [System.IO.Path]::GetFileName($PastaAg)
        $SubPasta = Join-Path $PastaAg "Agente"

        if (-not [System.IO.Directory]::Exists($SubPasta)) {
            "$NomePastaAg [SEM SUBPASTA \Agente]"
            continue
        }

        $Mapeados++
        $ExeAgente = Join-Path $SubPasta "Agente.exe"
        $ExeCL = Join-Path $SubPasta "AtualizaCL.exe"
        $ArquivoBug = Join-Path $SubPasta 'Agente$$$.$$$'

        $InfoAg = "Agente: AUSENTE"
        if ([System.IO.File]::Exists($ExeAgente)) {
            $RawAg = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExeAgente).FileVersion
            $VAg = if ([string]::IsNullOrEmpty($RawAg)) { "?" } else { $RawAg.Trim() }
            if ($VerAgenteNovo -ne "Desconhecida" -and $VAg -eq $VerAgenteNovo) {
                $InfoAg = "Agente: v$VAg (OK)"
            } else {
                $InfoAg = "Agente: v$VAg (DESATUALIZADO)"
                if ($Compativel) { $AgDesat++ }
            }
        } elseif ($Compativel) { $AgDesat++ }

        $InfoCL = "AtualizaCL: AUSENTE"
        if ([System.IO.File]::Exists($ExeCL)) {
            $RawCL = [System.Diagnostics.FileVersionInfo]::GetVersionInfo($ExeCL).FileVersion
            $VCL = if ([string]::IsNullOrEmpty($RawCL)) { "?" } else { $RawCL.Trim() }
            if ($VerCLNovo -ne "Desconhecida" -and $VCL -eq $VerCLNovo) {
                $InfoCL = "AtualizaCL: v$VCL (OK)"
            } else {
                $InfoCL = "AtualizaCL: v$VCL (DESATUALIZADO)"
                if ($Compativel) { $CLDesat++ }
            }
        } elseif ($Compativel) { $CLDesat++ }

        $TagBug = ""
        if ([System.IO.File]::Exists($ArquivoBug)) {
            $TagBug = ' | [BUG: Agente$$$.$$$ ENCONTRADO]'
            $Bugs++
        }

        "$NomePastaAg\Agente [$InfoAg | $InfoCL$TagBug]"
    }

    $TemAlerta = ($Bugs -gt 0 -or $AgDesat -gt 0 -or $CLDesat -gt 0)
    return New-Object PSObject -Property @{
        Linha = "  - $NomeCliente | $StatusVersao | $($Detalhes -join ', ')"
        Mapeados = $Mapeados; AgDesat = $AgDesat; CLDesat = $CLDesat; Bugs = $Bugs; Alerta = $TemAlerta
    }
}

$Pool = [runspacefactory]::CreateRunspacePool(1, 8)
$Pool.Open()
$Jobs = New-Object System.Collections.ArrayList

foreach ($Dir in $DirsClientes) {
    $PS = [powershell]::Create().AddScript($Worker)
    [void]$PS.AddArgument($Dir)
    [void]$PS.AddArgument($VersoesPermitidasRaw)
    [void]$PS.AddArgument($VerAgenteNovo)
    [void]$PS.AddArgument($VerCLNovo)
    $PS.RunspacePool = $Pool
    [void]$Jobs.Add((New-Object PSObject -Property @{ Pipe = $PS; Handle = $PS.BeginInvoke() }))
}

$BufferSaida = New-Object System.Collections.ArrayList
[void]$BufferSaida.Add("=== RELATORIO DE MAPEAMENTO LOCAL - $HostLocal ($(Get-Date -Format 'dd/MM/yyyy HH:mm:ss')) ===")

$TotalMapeados = 0; $TotalAgDesat = 0; $TotalCLDesat = 0; $TotalBugs = 0

foreach ($Job in $Jobs) {
    $Res = $Job.Pipe.EndInvoke($Job.Handle)
    $Job.Pipe.Dispose()

    [void]$BufferSaida.Add($Res.Linha)
    if ($Res.Alerta) {
        $Cor = if ($Res.Bugs -gt 0) { "Red" } else { "Yellow" }
        Write-Host $Res.Linha -ForegroundColor $Cor
    }

    $TotalMapeados += $Res.Mapeados
    $TotalAgDesat += $Res.AgDesat
    $TotalCLDesat += $Res.CLDesat
    $TotalBugs += $Res.Bugs
}

$Pool.Close()
$Pool.Dispose()
$Cronometro.Stop()

$Resumo = @"

==================================================
RESUMO GERAL - $HostLocal (Tempo: $([math]::Round($Cronometro.Elapsed.TotalSeconds, 1))s)
==================================================
Total de pastas \Agente mapeadas:                $TotalMapeados
Clientes com bug 'Agente`$`$`$.`$`$`$' encontrado:    $TotalBugs
Clientes compativeis com Agente desatualizado:   $TotalAgDesat
Clientes compativeis com AtualizaCL desatualizado: $TotalCLDesat
==================================================
"@

[void]$BufferSaida.Add($Resumo)
[System.IO.File]::WriteAllLines($ArquivoSaida, [string[]]$BufferSaida.ToArray([string]), [System.Text.Encoding]::UTF8)

Write-Host $Resumo -ForegroundColor Cyan
Write-Host "Relatorio completo salvo em: $ArquivoSaida" -ForegroundColor Cyan