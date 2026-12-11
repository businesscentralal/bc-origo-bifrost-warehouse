# Proves the Pipeline step can see baseline product-reuse ids after the AL-Go action
# process (which owns _baselineWorkflowRunId / _baselineWorkflowSHA) has exited.
# Dot-sources the gate functions only; it does not run a stage.
$ErrorActionPreference = 'Stop'
$failures = [System.Collections.Generic.List[string]]::new()
function Fail([string] $Message) { $failures.Add($Message) }

# $Root is the gate script parameter (case-insensitive) and dot-sourcing overwrites it.
$fixture = Join-Path ([System.IO.Path]::GetTempPath()) ("baseline-reuse-handoff-" + [guid]::NewGuid().ToString('n'))
New-Item -ItemType Directory -Path (Join-Path $fixture '.buildartifacts/Apps') -Force | Out-Null
$app = Join-Path $fixture '.buildartifacts/Apps/product.app'
[System.IO.File]::WriteAllBytes($app, [byte[]](1, 2, 3, 4))
$envFile = Join-Path $fixture 'github.env'
[System.IO.File]::WriteAllText($envFile, "EXISTING=1`n", [System.Text.UTF8Encoding]::new($false))

$saved = @{
    Run = $env:_baselineWorkflowRunId
    Sha = $env:_baselineWorkflowSHA
    Run2 = $env:baselineWorkflowRunId
    Sha2 = $env:baselineWorkflowSHA
    Env = $env:GITHUB_ENV
}
try {
    $gate = Join-Path $PSScriptRoot '../Assert-AppSourceBuild.ps1'
    . $gate

    $run = '46055086410'
    $sha = '1cca463fbfe144a25137189487803e26317a39fe'
    $env:_baselineWorkflowRunId = $run
    $env:_baselineWorkflowSHA = $sha
    $env:baselineWorkflowRunId = $null
    $env:baselineWorkflowSHA = $null
    $env:GITHUB_ENV = $envFile

    $first = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -eq $first) { Fail 'env evidence returned null' }
    elseif ($first.baselineWorkflowRunId -ne $run -or $first.baselineWorkflowSHA -ne $sha) { Fail 'env evidence ids mismatch' }
    elseif ($first.packageSha256 -notmatch '^[a-f0-9]{64}$') { Fail 'env evidence hash missing' }
    $sidecar = Join-Path $fixture '.buildartifacts/AppSourceGate/Default/baseline-product-reuse.json'
    if (-not (Test-Path -LiteralPath $sidecar -PathType Leaf)) { Fail 'Finalize did not write the sidecar' }
    $envText = [System.IO.File]::ReadAllText($envFile)
    if ($envText -notmatch "_baselineWorkflowRunId=$run") { Fail 'GITHUB_ENV missing run id' }
    if ($envText -notmatch "_baselineWorkflowSHA=$sha") { Fail 'GITHUB_ENV missing sha' }

    # The Pipeline step is a new process: the action env is gone, the files remain.
    $env:_baselineWorkflowRunId = $null
    $env:_baselineWorkflowSHA = $null
    $before = $envText
    $second = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -eq $second) { Fail 'Pipeline step could not read the sidecar' }
    elseif ($second.baselineWorkflowRunId -ne $run -or $second.baselineWorkflowSHA -ne $sha) { Fail 'sidecar ids mismatch' }
    elseif ($second.packageSha256 -ne $first.packageSha256) { Fail 'sidecar package hash was not recomputed from Apps' }
    $after = [System.IO.File]::ReadAllText($envFile)
    if ($after -ne $before) { Fail 'sidecar read must not append GITHUB_ENV again' }

    Remove-Item -LiteralPath $sidecar
    $missing = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -ne $missing) { Fail 'missing env and sidecar must fail closed' }

    $env:_baselineWorkflowRunId = $run
    $env:_baselineWorkflowSHA = $sha
    $extra = Join-Path $fixture '.buildartifacts/Apps/other.app'
    [System.IO.File]::WriteAllBytes($extra, [byte[]](9))
    $ambiguous = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -ne $ambiguous) { Fail 'two Apps packages must fail closed' }
    if (Test-Path -LiteralPath $sidecar) { Fail 'ambiguous Apps must not write a sidecar' }

    Remove-Item -LiteralPath $extra
    [System.IO.File]::WriteAllText($sidecar, '{"baselineWorkflowRunId":"12","baselineWorkflowSHA":"zzzz"}', [System.Text.UTF8Encoding]::new($false))
    $env:_baselineWorkflowRunId = $null
    $env:_baselineWorkflowSHA = $null
    $bad = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -ne $bad) { Fail 'non-hex sidecar sha must fail closed' }

    [System.IO.File]::WriteAllText($sidecar, 'not-json', [System.Text.UTF8Encoding]::new($false))
    $broken = Get-BaselineProductReuseEvidence -RepositoryRoot $fixture -Mode 'Default'
    if ($null -ne $broken) { Fail 'broken sidecar must fail closed' }
}
finally {
    $env:_baselineWorkflowRunId = $saved.Run
    $env:_baselineWorkflowSHA = $saved.Sha
    $env:baselineWorkflowRunId = $saved.Run2
    $env:baselineWorkflowSHA = $saved.Sha2
    $env:GITHUB_ENV = $saved.Env
    if (Test-Path -LiteralPath $fixture) { Remove-Item -LiteralPath $fixture -Recurse -Force }
}

if ($failures.Count) {
    $failures | ForEach-Object { Write-Host "FAIL: $_" }
    exit 1
}
Write-Host 'Baseline product-reuse handoff: passed'
exit 0
