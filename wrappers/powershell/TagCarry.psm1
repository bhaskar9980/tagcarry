# TagCarry Windows PowerShell 5.1 / 7+ Wrapper Module
# Usage: Import-Module .\wrappers\powershell\TagCarry.psm1 -Force

Set-StrictMode -Version Latest

# PowerShell 7 uses HTTP_PROXY even for 127.0.0.1; version 5.1 does not know -NoProxy
$script:NoProxy = if ($PSVersionTable.PSVersion.Major -ge 6) { @{ NoProxy = $true } } else { @{} }

function Assert-TagCarryLoopback {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [switch]$AllowRemote
    )
    if ($AllowRemote) { return }
    $uri = [System.Uri]$Url
    if ($uri.Scheme -notin @('http', 'https')) {
        throw "Invalid URL scheme for TagCarry: $Url"
    }
    $h = $uri.Host.ToLowerInvariant()
    if ($h -notin @('127.0.0.1', 'localhost', '::1', '[::1]')) {
        throw "Refusing non-loopback TagCarry URL $Url (pass -AllowRemote to override)."
    }
}

function Resolve-TagCarryRoot {
    param([string]$RootPath = '')
    if ($RootPath -and (Test-Path $RootPath)) {
        return (Resolve-Path $RootPath).Path
    }
    $scriptDir = Split-Path -Parent $PSCommandPath
    return (Resolve-Path (Join-Path $scriptDir '..\..')).Path
}

function Test-TagCarryHealth {
    [CmdletBinding()]
    param(
        [string]$BaseUrl = 'http://127.0.0.1:8765',
        [switch]$AllowRemote,
        [int]$TimeoutSec = 5
    )
    Assert-TagCarryLoopback -Url $BaseUrl -AllowRemote:$AllowRemote
    $uri = "$($BaseUrl.TrimEnd('/'))/api/v1/health"
    return Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec $TimeoutSec @script:NoProxy
}

function Wait-TagCarryReady {
    [CmdletBinding()]
    param(
        [string]$BaseUrl = 'http://127.0.0.1:8765',
        [switch]$AllowRemote,
        [int]$TimeoutSec = 30
    )
    Assert-TagCarryLoopback -Url $BaseUrl -AllowRemote:$AllowRemote
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    $uri = "$($BaseUrl.TrimEnd('/'))/readyz"
    while ((Get-Date) -lt $deadline) {
        try {
            $res = Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec 2 @script:NoProxy
            if ($res.status -eq 'ready') {
                return $res
            }
        } catch {
            Start-Sleep -Milliseconds 300
        }
    }
    throw "TagCarry server at $BaseUrl did not become ready within ${TimeoutSec}s."
}

function Invoke-TagCarryCli {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$RootPath = ''
    )
    $root = Resolve-TagCarryRoot -RootPath $RootPath
    $py = Join-Path $root '.venv\Scripts\python.exe'
    if (-not (Test-Path $py)) {
        $py = 'python'
    }
    $oldPythonPath = $env:PYTHONPATH
    $ErrorActionPreference = 'Continue'  # 5.1 turns every line on stderr into an exception otherwise
    try {
        $env:PYTHONPATH = $root  # works from every folder, and relative PDF paths stay valid
        $all = @(& $py -m tagcarry @Arguments 2>&1)
        $code = $LASTEXITCODE
    } finally {
        $env:PYTHONPATH = $oldPythonPath
    }
    # A warning must not corrupt the JSON output, but the reason of a failure belongs into the message
    $out = @($all | Where-Object { $code -ne 0 -or $_ -isnot [System.Management.Automation.ErrorRecord] })
    return [PSCustomObject]@{
        ExitCode = $code
        Output   = ($out -join "`n")
    }
}

function Invoke-TagCarryAudit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$PdfPath,
        [switch]$NoVeraPdf,
        [string]$ApiUrl = '',
        [switch]$AllowRemote
    )
    if ($ApiUrl) { Assert-TagCarryLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
    $argsList = @('audit', $PdfPath)
    if ($NoVeraPdf) { $argsList += '--no-verapdf' }
    if ($ApiUrl) { $argsList += @('--api-url', $ApiUrl) }
    if ($AllowRemote) { $argsList += '--allow-remote' }
    $res = Invoke-TagCarryCli -Arguments $argsList
    if ($res.ExitCode -ne 0) {
        throw "TagCarry audit failed (exit $($res.ExitCode)): $($res.Output)"
    }
    return ($res.Output | ConvertFrom-Json)
}

function Invoke-TagCarryRepair {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$TargetPdf,
        [Parameter(Mandatory = $true)][string]$OutPdf,
        [string]$RefV1 = '',
        [string]$Lang = 'en-US',
        [switch]$MergeSplitSpans,
        [switch]$NoVeraPdf,
        [string]$ApiUrl = '',
        [switch]$AllowRemote
    )
    if ($ApiUrl) { Assert-TagCarryLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
    $argsList = @('repair', $TargetPdf, '--out', $OutPdf, '--lang', $Lang)
    if ($RefV1) { $argsList += @('--ref-v1', $RefV1) }
    if ($MergeSplitSpans) { $argsList += '--merge-split-spans' }
    if ($NoVeraPdf) { $argsList += '--no-verapdf' }
    if ($ApiUrl) { $argsList += @('--api-url', $ApiUrl) }
    if ($AllowRemote) { $argsList += '--allow-remote' }
    $res = Invoke-TagCarryCli -Arguments $argsList
    if ($res.ExitCode -ne 0) {
        throw "TagCarry repair failed (exit $($res.ExitCode)): $($res.Output)"
    }
    return ($res.Output | ConvertFrom-Json)
}

function Test-TagCarryCiGate {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$TargetPdf,
        [string]$RefV1 = '',
        [int]$MaxRegressions = 0,
        [int]$MaxMechErrors = 0,
        [switch]$RequireZeroDrift,
        [switch]$RequireVeraPdf,
        [string]$OutPdf = '',
        [string]$SarifOut = '',
        [string]$JUnitOut = '',
        [string]$ApiUrl = '',
        [switch]$AllowRemote
    )
    if ($ApiUrl) { Assert-TagCarryLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
    $argsList = @(
        'ci-gate', $TargetPdf,
        '--max-regressions', "$MaxRegressions",
        '--max-mech-errors', "$MaxMechErrors"
    )
    if ($RefV1) { $argsList += @('--ref-v1', $RefV1) }
    if ($OutPdf) { $argsList += @('--out-pdf', $OutPdf) }
    if ($RequireZeroDrift) { $argsList += '--require-zero-drift' }
    if ($RequireVeraPdf) { $argsList += '--require-verapdf' } else { $argsList += '--no-verapdf' }
    if ($SarifOut) { $argsList += @('--sarif', $SarifOut) }
    if ($JUnitOut) { $argsList += @('--junit', $JUnitOut) }
    if ($ApiUrl) { $argsList += @('--api-url', $ApiUrl) }
    if ($AllowRemote) { $argsList += '--allow-remote' }
    return Invoke-TagCarryCli -Arguments $argsList
}

Export-ModuleMember -Function @(
    'Assert-TagCarryLoopback',
    'Resolve-TagCarryRoot',
    'Test-TagCarryHealth',
    'Wait-TagCarryReady',
    'Invoke-TagCarryCli',
    'Invoke-TagCarryAudit',
    'Invoke-TagCarryRepair',
    'Test-TagCarryCiGate'
)
