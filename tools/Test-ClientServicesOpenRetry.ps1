# Behavioral tests for .AL-Go/RunTestsInBcContainer.ps1 (#1022).
# The AL-Go hook is loaded with -ExportFunctionsOnly. Run-TestsInBcContainer and Start-Sleep
# are mocked in this process. The production pause remains 20 seconds and is not shortened.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$failures = [Collections.Generic.List[string]]::new()
function Assert([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { $failures.Add($Message) }
}
$script:assertions = 0

$hook = Join-Path (Split-Path -Parent $PSScriptRoot) '.AL-Go/RunTestsInBcContainer.ps1'
. $hook -ExportFunctionsOnly

$script:calls = 0
$script:sleeps = 0
$script:behavior = { }

function Start-Sleep {
    param(
        [int] $Seconds,
        [int] $Milliseconds
    )
    if ($PSBoundParameters.ContainsKey('Milliseconds') -and -not $PSBoundParameters.ContainsKey('Seconds')) { return }
    $script:sleeps++
    $script:lastSleep = $Seconds
    if ($Seconds -ne 20 -and $Seconds -ne 30) { throw "ClientServices pause must stay 20 seconds, or 30 before a test-list retry (was $Seconds)." }
}

function Run-TestsInBcContainer {
    param(
        $JUnitResultFileName,
        $XUnitResultFileName,
        $renewClientContextBetweenTests
    )
    $script:calls++
    & $script:behavior
}

function New-Record([string] $Message, [string] $Details, [Exception] $Inner) {
    $exception = if ($null -ne $Inner) { [Exception]::new($Message, $Inner) } else { [Exception]::new($Message) }
    $record = [System.Management.Automation.ErrorRecord]::new(
        $exception,
        'BifrostClientServicesTest',
        [System.Management.Automation.ErrorCategory]::NotSpecified,
        $null)
    if ($Details) {
        $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new($Details)
    }
    return $record
}

function Invoke-Hook([scriptblock] $Behavior, [Hashtable] $Parameters) {
    $script:calls = 0
    $script:sleeps = 0
    $script:behavior = $Behavior
    Invoke-BifrostClientServicesOpenRetry -Parameters $Parameters
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ('bifrost-open-retry-' + [guid]::NewGuid().ToString('n'))
New-Item -ItemType Directory -Path $temp | Out-Null
$missing = Join-Path $temp 'missing-results.xml'
$failureFile = Join-Path $temp 'failure.xml'
$malformedFile = Join-Path $temp 'malformed.xml'
$startedFile = Join-Path $temp 'started.xml'
$emptyFile = Join-Path $temp 'empty.xml'
Set-Content -LiteralPath $failureFile -Encoding utf8 -Value @'
<?xml version="1.0" encoding="utf-8"?>
<testsuites>
  <testsuite name="Foundation" tests="1" failures="1">
    <testcase name="Real AL failure"><failure message="Assert.Fail">expected</failure></testcase>
  </testsuite>
</testsuites>
'@
Set-Content -LiteralPath $malformedFile -Encoding utf8 -Value 'this is not xml <<<'
Set-Content -LiteralPath $startedFile -Encoding utf8 -Value @'
<?xml version="1.0" encoding="utf-8"?>
<testsuite name="Foundation" tests="2">
  <testcase name="First" />
  <testcase name="Second" />
</testsuite>
'@
Set-Content -LiteralPath $emptyFile -Encoding utf8 -Value @'
<?xml version="1.0" encoding="utf-8"?>
<testsuites tests="0">
  <testsuite name="Foundation" tests="0" failures="0" />
</testsuites>
'@

try {
    $openParameters = @{ JUnitResultFileName = $missing; XUnitResultFileName = $missing }
    $successParameters = @{ JUnitResultFileName = $emptyFile }
    Invoke-Hook { } $successParameters
    Assert ($script:calls -eq 1 -and $script:sleeps -eq 0) 'Success must call the test runner once and must not sleep.'
    Assert (-not $successParameters.ContainsKey('renewClientContextBetweenTests') -and -not $successParameters.ContainsKey('interactionTimeout')) 'Caller parameters and the helper timeout default must remain unchanged.'

    $script:recoveries = 0
    Invoke-Hook {
        $script:recoveries++
        if ($script:recoveries -eq 1) {
            throw (New-Record 'ClientSession State is InError (Wait time 15 seconds) at Set-ExtensionId' $null $null)
        }
    } $openParameters
    Assert ($script:calls -eq 2 -and $script:sleeps -eq 1) 'Open transport ClientSession with no result file must recover on the second attempt.'

    $thrown = $false
    $thrownMessage = ''
    try {
        Invoke-Hook { throw (New-Record 'ClientSession State is InError (Wait time 15 seconds)' $null $null) } @{ JUnitResultFileName = $failureFile }
    }
    catch {
        $thrown = $true
        $thrownMessage = [string]$_.Exception.Message
    }
    Assert ($thrown -and $script:calls -eq 1 -and $script:sleeps -eq 0) 'A recorded AL failure must not be retried.'
    Assert ($thrownMessage -match 'ClientSession State is InError') 'The original AL-runner exception must be preserved.'

    $thrown = $false
    try {
        Invoke-Hook { throw (New-Record 'Cannot open page 130455' $null $null) } @{ JUnitResultFileName = $malformedFile }
    }
    catch { $thrown = $true }
    Assert ($thrown -and $script:calls -eq 1 -and $script:sleeps -eq 0) 'A malformed result file must fail closed with no retry.'

    $thrown = $false
    try {
        Invoke-Hook { throw (New-Record 'ClientSession State is InError (Wait time 15 seconds) at Set-ExtensionId' $null $null) } $openParameters
    }
    catch { $thrown = $true }
    Assert ($thrown -and $script:calls -eq 3 -and $script:sleeps -eq 2) 'Terminal exhaustion is three attempts and two 20 second pauses.'

    $thrown = $false
    try {
        Invoke-Hook { throw (New-Record 'ClientSession State is InError (Wait time 15 seconds)' $null $null) } @{ JUnitResultFileName = $startedFile }
    }
    catch { $thrown = $true }
    Assert ($thrown -and $script:calls -eq 1 -and $script:sleeps -eq 0) 'ClientSession InError after a test has started must not retry.'

    $thrown = $false
    try {
        Invoke-Hook { throw (New-Record 'ClientSession State is InError (Wait time 0 seconds)' $null $null) } @{ JUnitResultFileName = $missing }
    }
    catch { $thrown = $true }
    Assert ($thrown -and $script:calls -eq 1 -and $script:sleeps -eq 0) 'A missing results file plus a mid-suite ClientSession InError must fail with no retry.'
    $missingInError = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'ClientSession State is InError (Wait time 0 seconds)' $null $null) -Parameters @{ JUnitResultFileName = $missing }
    Assert ($missingInError.Decision -eq 'Fail' -and $missingInError.Reason -eq 'UnknownResult' -and -not $missingInError.ZeroTestsProved) 'A missing results file plus a mid-suite InError must not be classified as ZeroTests.'

    $thrown = $false
    try {
        Invoke-Hook { throw (New-Record 'The server has rejected the client credentials.' $null $null) } $openParameters
    }
    catch { $thrown = $true }
    Assert ($thrown -and $script:calls -eq 1 -and $script:sleeps -eq 0) 'Credential rejection is not an open retry.'

    $nullDetails = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'ClientSession State is InError (Wait time 15 seconds)' $null $null) -Parameters @{ JUnitResultFileName = $emptyFile }
    Assert ($nullDetails.Decision -eq 'Retry' -and $nullDetails.Reason -eq 'ZeroTests') 'Null ErrorDetails must not mask a zero-test ClientSession retry.'

    $detailsOnly = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'outer wrapper' 'ClientSession State is InError (Wait time 15 seconds)' $null) -Parameters @{ JUnitResultFileName = $emptyFile }
    Assert ($detailsOnly.Decision -eq 'Retry' -and $detailsOnly.Reason -eq 'ZeroTests') 'ErrorDetails.Message must be inspected when it is present.'

    $inner = [Exception]::new('An error occurred while sending the request.')
    $innerDecision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'wrapper' $null $inner) -Parameters @{ JUnitResultFileName = $emptyFile }
    Assert ($innerDecision.Decision -eq 'Fail' -and $innerDecision.Reason -eq 'NotRetryable' -and $innerDecision.Message -match 'An error occurred while sending the request') 'The inner transport exception must remain visible, and a CommunicationError retries only when the test tool is opening.'

    $transportOpen = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'CommunicationError: An error occurred while sending the request. Cannot open page 130455' $null $null) -Parameters @{ JUnitResultFileName = $missing }
    Assert ($transportOpen.Decision -eq 'Retry' -and $transportOpen.Reason -eq 'OpenScope') 'A CommunicationError during the test-tool open may still retry when the results file is missing.'

    $unknown = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'ClientSession State is InError (Wait time 15 seconds)' $null $null) -Parameters @{ XUnitResultFileName = $malformedFile }
    Assert ($unknown.Decision -eq 'Fail' -and $unknown.Reason -eq 'UnknownResult') 'Unknown prior results fail closed.'

    $noPath = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'ClientSession State is InError (Wait time 15 seconds)' $null $null) -Parameters @{}
    Assert ($noPath.Decision -eq 'Fail' -and $noPath.Reason -eq 'TestsStarted' -and -not $noPath.ZeroTestsProved) 'ClientSession without a result path does not prove that zero tests started.'

    $toolOpen = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord (New-Record 'ClientSession State is InError at Set-ExtensionId' $null $null) -Parameters @{ JUnitResultFileName = $startedFile }
    Assert ($toolOpen.Decision -eq 'Retry' -and $toolOpen.Reason -eq 'OpenScope') 'Set-ExtensionId remains the authorized test-tool open scope.'

    # #1977: one test-list budget of two fresh-session retries per test job, then the job fails
    # with the original exception and preserves genuine available results without fabricating test cases.
    $script:lastSleep = 0
    $listMessage = ''
    $listFile = Join-Path $temp 'list-budget-results.xml'
    try {
        Invoke-Hook { throw (New-Record 'BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)' $null $null) } @{ JUnitResultFileName = $listFile }
    }
    catch { $listMessage = $_.Exception.Message }
    Assert ($listMessage -match 'BifrostTestListLoad' -and $listMessage -match 'ClientSession State is InError' -and $script:calls -eq 3 -and $script:sleeps -eq 2 -and $script:lastSleep -eq 30) 'A persistent test-list load failure gets two fresh-session retries after 30 seconds each and keeps the original exception.'
    Assert (-not (Test-Path $listFile)) 'A terminal list error must not fabricate executed AL tests; the original exception fails the job.'

    $script:lastSleep = 0
    $recoveredLate = $false
    try {
        Invoke-Hook {
            if ($script:calls -le 2) { throw (New-Record 'BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)' $null $null) }
        } @{ JUnitResultFileName = (Join-Path $temp 'list-late-results.xml') }
        $recoveredLate = $true
    }
    catch { $recoveredLate = $false }
    Assert ($recoveredLate -and $script:calls -eq 3 -and $script:sleeps -eq 2 -and -not (Test-Path -LiteralPath (Join-Path $temp 'list-late-results.xml'))) 'The second fresh-session retry may still recover, and a recovered list writes no failure result.'

    $script:lastSleep = 0
    $recovered = $false
    try {
        Invoke-Hook {
            if ($script:calls -eq 1) { throw (New-Record 'BifrostTestListLoad: CommunicationError: An error occurred while sending the request.' $null $null) }
        } @{ JUnitResultFileName = $emptyFile }
        $recovered = $true
    }
    catch { $recovered = $false }
    Assert ($recovered -and $script:calls -eq 2 -and $script:sleeps -eq 1 -and $script:lastSleep -eq 30) 'The second test-list load runs after one 30-second backoff.'


    # The actual hook may be invoked for another test app in the same Test job.
    # Its budget must survive that invocation, including an unsuccessful open.
    & {
        Remove-Variable BifrostWarehouseRecoveryBudget -Scope Global -ErrorAction SilentlyContinue
        try {
            $script:calls = 0; $script:sleeps = 0
            $script:behavior = { if ($script:calls -eq 1) { throw 'CommunicationError: Cannot open page 130455' } }
            . $hook -Parameters @{ JUnitResultFileName = (Join-Path $temp 'job-first.xml') }
            Assert ($script:calls -eq 2 -and $global:BifrostWarehouseRecoveryBudget.Used -eq 1) 'The first hook invocation must charge its opening recovery.'
            $script:calls = 0
            $script:behavior = { if ($script:calls -eq 1) { throw 'BifrostTestListLoad: ClientSession State is InError' } }
            . $hook -Parameters @{ JUnitResultFileName = (Join-Path $temp 'job-second.xml') }
            Assert ($script:calls -eq 2 -and $global:BifrostWarehouseRecoveryBudget.Used -eq 2) 'A second hook invocation must use the remaining shared job budget.'
            $script:calls = 0
            $script:behavior = { throw 'CommunicationError: Cannot open page 130455' }
            $message = ''
            try { . $hook -Parameters @{ JUnitResultFileName = (Join-Path $temp 'job-third.xml') } }
            catch { $message = $_.Exception.Message }
            Assert ($message -and $script:calls -eq 1 -and $script:sleeps -eq 2) 'A third drop must fail without opening a fourth client session.'
        }
        finally { Remove-Variable BifrostWarehouseRecoveryBudget -Scope Global -ErrorAction SilentlyContinue }
    }
}
finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}

if ($failures.Count) { throw ("ClientServices open-retry behavior failed:`n- " + ($failures -join "`n- ")) }
Write-Host "ClientServices open-retry behavior passed: $script:assertions assertions; success, open recovery, AL failure, malformed result, exhaustion, mid-suite, missing results, credentials, ErrorDetails and job-wide shared budget."
