# TagKeep Windows PowerShell 5.1 / 7+ Wrapper Module
# Usage: Import-Module .\wrappers\powershell\TagKeep.psm1 -Force

Set-StrictMode -Version Latest

# PowerShell 7 uses HTTP_PROXY even for 127.0.0.1; version 5.1 does not know -NoProxy
$script:NoProxy = if ($PSVersionTable.PSVersion.Major -ge 6) { @{ NoProxy = $true } } else { @{} }

function Assert-TagKeepLoopback {
    param(
        [Parameter(Mandatory = $true)][string]$Url,
        [switch]$AllowRemote
    )
    if ($AllowRemote) { return }
    $uri = [System.Uri]$Url
    if ($uri.Scheme -notin @('http', 'https')) {
        throw "Invalid URL scheme for TagKeep: $Url"
    }
    $h = $uri.Host.ToLowerInvariant()
    if ($h -notin @('127.0.0.1', 'localhost', '::1', '[::1]')) {
        throw "Refusing non-loopback TagKeep URL $Url (pass -AllowRemote to override)."
    }
}

function Resolve-TagKeepRoot {
    param([string]$RootPath = '')
    if ($RootPath -and (Test-Path $RootPath)) {
        return (Resolve-Path $RootPath).Path
    }
    $scriptDir = Split-Path -Parent $PSCommandPath
    return (Resolve-Path (Join-Path $scriptDir '..\..')).Path
}

function Test-TagKeepHealth {
    [CmdletBinding()]
    param(
        [string]$BaseUrl = 'http://127.0.0.1:8765',
        [switch]$AllowRemote,
        [int]$TimeoutSec = 5
    )
    Assert-TagKeepLoopback -Url $BaseUrl -AllowRemote:$AllowRemote
    $uri = "$($BaseUrl.TrimEnd('/'))/api/v1/health"
    return Invoke-RestMethod -Uri $uri -Method Get -TimeoutSec $TimeoutSec @script:NoProxy
}

function Wait-TagKeepReady {
    [CmdletBinding()]
    param(
        [string]$BaseUrl = 'http://127.0.0.1:8765',
        [switch]$AllowRemote,
        [int]$TimeoutSec = 30
    )
    Assert-TagKeepLoopback -Url $BaseUrl -AllowRemote:$AllowRemote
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
    throw "TagKeep server at $BaseUrl did not become ready within ${TimeoutSec}s."
}

function Invoke-TagKeepCli {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string[]]$Arguments,
        [string]$RootPath = ''
    )
    $root = Resolve-TagKeepRoot -RootPath $RootPath
    $py = Join-Path $root '.venv\Scripts\python.exe'
    if (-not (Test-Path $py)) {
        $py = 'python'
    }
    $oldPythonPath = $env:PYTHONPATH
    $ErrorActionPreference = 'Continue'  # 5.1 turns every line on stderr into an exception otherwise
    try {
        $env:PYTHONPATH = $root  # works from every folder, and relative PDF paths stay valid
        $all = @(& $py -m tagkeep @Arguments 2>&1)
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

function Invoke-TagKeepAudit {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$PdfPath,
        [switch]$NoVeraPdf,
        [string]$ApiUrl = '',
        [switch]$AllowRemote
    )
    if ($ApiUrl) { Assert-TagKeepLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
    $argsList = @('audit', $PdfPath)
    if ($NoVeraPdf) { $argsList += '--no-verapdf' }
    if ($ApiUrl) { $argsList += @('--api-url', $ApiUrl) }
    if ($AllowRemote) { $argsList += '--allow-remote' }
    $res = Invoke-TagKeepCli -Arguments $argsList
    if ($res.ExitCode -ne 0) {
        throw "TagKeep audit failed (exit $($res.ExitCode)): $($res.Output)"
    }
    return ($res.Output | ConvertFrom-Json)
}

function Invoke-TagKeepRepair {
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
    if ($ApiUrl) { Assert-TagKeepLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
    $argsList = @('repair', $TargetPdf, '--out', $OutPdf, '--lang', $Lang)
    if ($RefV1) { $argsList += @('--ref-v1', $RefV1) }
    if ($MergeSplitSpans) { $argsList += '--merge-split-spans' }
    if ($NoVeraPdf) { $argsList += '--no-verapdf' }
    if ($ApiUrl) { $argsList += @('--api-url', $ApiUrl) }
    if ($AllowRemote) { $argsList += '--allow-remote' }
    $res = Invoke-TagKeepCli -Arguments $argsList
    if ($res.ExitCode -ne 0) {
        throw "TagKeep repair failed (exit $($res.ExitCode)): $($res.Output)"
    }
    return ($res.Output | ConvertFrom-Json)
}

function Test-TagKeepCiGate {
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
    if ($ApiUrl) { Assert-TagKeepLoopback -Url $ApiUrl -AllowRemote:$AllowRemote }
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
    return Invoke-TagKeepCli -Arguments $argsList
}

Export-ModuleMember -Function @(
    'Assert-TagKeepLoopback',
    'Resolve-TagKeepRoot',
    'Test-TagKeepHealth',
    'Wait-TagKeepReady',
    'Invoke-TagKeepCli',
    'Invoke-TagKeepAudit',
    'Invoke-TagKeepRepair',
    'Test-TagKeepCiGate'
)
