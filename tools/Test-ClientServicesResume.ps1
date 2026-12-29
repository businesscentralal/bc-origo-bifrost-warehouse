# Behavioral tests for #1198. No BC connection, licence mutation or sleep.
param([string] $HelperSourcePath)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path (Split-Path -Parent $PSScriptRoot) '.AL-Go/RunTestsInBcContainer.ps1') -ExportFunctionsOnly
$adapterImplementation = ${function:Enable-BifrostTestProgressAdapter}
$script:assertions = 0
function Assert([bool] $Condition, [string] $Message) {
    $script:assertions++
    if (-not $Condition) { throw $Message }
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ('bifrost-resume-test-' + [guid]::NewGuid().ToString('n'))
New-Item -ItemType Directory -Path $temp | Out-Null
$priorProgress = $env:BIFROST_TEST_PROGRESS
$script:inventory = @(
    @{ Id = '100'; Name = 'First'; Tests = @('A', 'B') },
    @{ Id = '300'; Name = 'Second'; Tests = @('C') },
    @{ Id = '200'; Name = 'Last'; Tests = @('D') }
)
function Get-Tests { $script:inventory | ConvertTo-Json -Depth 10 }
function New-Progress([string] $Path) {
    Save-BifrostTestProgress -Path $Path -Progress ([pscustomobject]@{
        Phase = 'OpeningTestTool'; Initialized = $false; Inventory = @(); Completed = @(); Passed = 0
        PriorTestCounts = @{ XUnitResultFileName = 0; JUnitResultFileName = 0 }
        RecordedFailure = $false; UnknownResult = $false; Drops = @()
    })
}
function New-Result([string] $Id, [int] $Outcome = 2) {
    $unit = $script:inventory | Where-Object { $_.Id -eq $Id }
    [pscustomobject]@{
        codeUnit = $Id; name = $unit.Name; result = $Outcome
        testResults = @($unit.Tests | ForEach-Object { [pscustomobject]@{ method = $_; result = $Outcome } })
    }
}
function Add-Result($Result) {
    foreach ($test in $Result.testResults) {
        if ($script:xpath) {
            $node = $script:xdoc.CreateElement('test'); $node.SetAttribute('method', $test.method)
            $node.SetAttribute('result', $(if ($test.result -eq 2) { 'Pass' } else { 'Fail' }))
            if ($test.result -eq 1) { $node.AppendChild($script:xdoc.CreateElement('failure')) | Out-Null }
            $script:xdoc.DocumentElement.AppendChild($node) | Out-Null
        }
        if ($script:jpath) {
            $node = $script:jdoc.CreateElement('testcase'); $node.SetAttribute('name', $test.method)
            if ($test.result -eq 1) { $node.AppendChild($script:jdoc.CreateElement('failure')) | Out-Null }
            $script:jdoc.DocumentElement.AppendChild($node) | Out-Null
        }
    }
    Complete-BifrostTestCodeunit -Progress $script:progress -Result $Result -XUnitDoc $script:xdoc -XUnitPath $script:xpath -JUnitDoc $script:jdoc -JUnitPath $script:jpath
}
function Start-Sleep {
    param([int] $Seconds, [int] $Milliseconds)
    if ($PSBoundParameters.ContainsKey('Milliseconds') -and -not $PSBoundParameters.ContainsKey('Seconds')) { return }
    if ($Seconds -eq 20 -or $Seconds -eq 30) { $script:sleeps++ }
    elseif ($Seconds -ne 0 -and $Seconds -ne 2) { Assert $false "Retry backoff changed ($Seconds)." }
}
function Enable-BifrostTestProgressAdapter {
    param([Hashtable] $Parameters, [switch] $UnrangedInventory)
    $path = Join-Path $temp 'source.ps1'
    Set-Content -LiteralPath $path -Value 'patched'
    $progressPath = Join-Path $temp 'progress.json'
    New-Progress $progressPath
    [pscustomobject]@{ Path = $path; OriginalBytes = [Text.Encoding]::UTF8.GetBytes('original'); ProgressPath = $progressPath }
}
function Run-TestsInBcContainer {
    param($JUnitResultFileName, $XUnitResultFileName, $renewClientContextBetweenTests, $interactionTimeout,
        $testCodeunitRange, $AppendToXUnitResultFile, $AppendToJUnitResultFile)
    $script:calls++
    Assert (-not $renewClientContextBetweenTests) 'Proactive renewal must remain disabled.'
    if ($script:mode -like 'open-*' -or $script:mode -like 'list-*') {
        if ($script:mode -like 'list-*' -and $script:calls -eq 1) {
            Add-BifrostTestListTrace 'ListFailed' 'ClientSession State is InError (Wait time 0 seconds)'
            throw 'BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)'
        }
        if ($script:mode -eq 'open-credentials') { throw 'The server rejected credentials.' }
        if ($script:calls -eq 1 -or $script:mode -eq 'open-exhaustion') {
            # #1176 / run40831208043 attempt5, Test job123595987822:
            # SaveValue in Set-RunFalseOnDisabledTests; the outer helper rethrows
            # only this message, without the original opening-function stack.
            throw 'ClientSession State is InError (Wait time 34 seconds)'
        }
        if ($script:mode -like 'list-*') {
            Assert (-not (Test-Path $JUnitResultFileName)) 'Diagnostics before list recovery must not create a failure-only result marker.'
        }
        Assert (-not $testCodeunitRange) 'A pre-suite drop must retain the full original selection.'
        $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
        Start-BifrostTestExecution $script:progress
        foreach ($id in @('100', '300', '200')) { Add-Result (New-Result $id) }
        return
    }
    if ($script:calls -eq 1) {
        $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
        Start-BifrostTestExecution -Progress $script:progress -XUnitDoc $script:xdoc -XUnitPath $script:xpath -JUnitDoc $script:jdoc -JUnitPath $script:jpath
        if ($script:mode -ne 'first-drop') { Add-Result (New-Result '100') }
        if ($script:mode -eq 'iceland-drop') { Add-Result (New-Result '300') }
        if ($script:mode -eq 'observed-failure') {
            Save-BifrostObservedTestFailure -Progress $script:progress -Result (New-Result '300' 1)
            # Transport dies after AL returned failure, before XML/checkpoint output.
            throw 'ClientSession State is InError (Wait time 0 seconds)'
        }
        if ($script:mode -eq 'failure') { Add-Result (New-Result '300' 1) }
        if ($script:mode -eq 'unknown') {
            $partial = New-Result '300'; $partial.testResults = @()
            Complete-BifrostTestCodeunit -Progress $script:progress -Result $partial -XUnitDoc $script:xdoc -XUnitPath $script:xpath -JUnitDoc $script:jdoc -JUnitPath $script:jpath
        }
        if ($script:mode -eq 'credentials') { throw 'The server rejected credentials.' }
        if ($script:mode -eq 'iceland-drop') {
            # Iceland PR389: CommunicationError was logged, but the outer helper
            # kept only its final InError message after N completed codeunits.
            Write-Host 'CommunicationError: An error occurred while sending the request.'
            throw 'ClientSession State is InError (Wait time 0 seconds)'
        }
        throw 'CommunicationError: An error occurred while sending the request. ClientSession State is InError'
    }
    $expectedRange = $(if (($script:mode -eq 'multiple-drops' -and $script:calls -eq 3) -or $script:mode -eq 'iceland-drop') { '200' } elseif ($script:mode -eq 'first-drop') { '100|300|200' } else { '300|200' })
    Assert ($testCodeunitRange -eq $expectedRange) 'Resume must use only remaining inventory IDs, including the interrupted codeunit, without assuming ID order.'
    Assert (-not $script:xpath -or $AppendToXUnitResultFile) 'xUnit completed results must be retained.'
    Assert (-not $script:jpath -or $AppendToJUnitResultFile) 'JUnit completed results must be retained.'
    if ($script:mode -eq 'exhaustion') { throw 'ClientSession State is InError' }
    if ($script:mode -eq 'resume-open-drop' -and $script:calls -eq 2) { throw 'ClientSession State is InError at Set-ExtensionId' }
    $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
    if ($script:xpath) { [xml]$script:xdoc = Get-Content $script:xpath -Raw }
    if ($script:jpath) { [xml]$script:jdoc = Get-Content $script:jpath -Raw }
    if ($script:mode -eq 'first-drop') { Add-Result (New-Result '100') }
    if (($script:calls -eq 2 -or $script:mode -eq 'resume-open-drop') -and $script:mode -ne 'iceland-drop') { Add-Result (New-Result '300') }
    if ($script:mode -eq 'multiple-drops' -and $script:calls -eq 2) { throw 'ClientSession State is InError' }
    Add-Result (New-Result '200')
}

try {
    foreach ($format in @('both', 'xunit', 'junit')) {
        foreach ($mode in @('open-recover', 'open-exhaustion', 'open-credentials')) {
            $script:mode = $mode; $script:calls = 0; $script:sleeps = 0
            $script:xpath = $(if ($format -ne 'junit') { Join-Path $temp 'open-xunit.xml' } else { '' })
            $script:jpath = $(if ($format -ne 'xunit') { Join-Path $temp 'open-junit.xml' } else { '' })
            foreach ($path in @($script:xpath, $script:jpath)) {
                if ($path -and (Test-Path $path)) { Remove-Item $path }
            }
            [xml]$script:xdoc = '<assemblies />'; [xml]$script:jdoc = '<testsuites />'
            $parameters = @{}
            if ($script:xpath) { $parameters.XUnitResultFileName = $script:xpath }
            if ($script:jpath) { $parameters.JUnitResultFileName = $script:jpath }
            $message = ''
            try { Invoke-BifrostClientServicesOpenRetry -Parameters $parameters }
            catch { $message = $_.Exception.Message }
            if ($mode -eq 'open-recover') {
                Assert (-not $message -and $script:calls -eq 2 -and $script:sleeps -eq 1) 'Attempt-5 opening drop must reconnect once and run the original suite.'
                Assert ($script:progress.Passed -eq 4 -and @($script:progress.Completed).Count -eq 3) 'Opening recovery must execute and retain the entire selected suite.'
                Assert ($script:progress.Phase -eq 'RunningTests') 'Opening proof must be cleared before tests can run.'
            }
            elseif ($mode -eq 'open-exhaustion') {
                Assert ($script:calls -eq 3 -and $script:sleeps -eq 2 -and $message -eq 'ClientSession State is InError (Wait time 34 seconds)') 'Opening drops must share the two-reconnect bound and preserve the terminal exception.'
            }
            else {
                Assert ($script:calls -eq 1 -and $script:sleeps -eq 0 -and $message -eq 'The server rejected credentials.') 'An opening phase must never turn credentials into a retry.'
            }
            Assert ((Get-Content (Join-Path $temp 'source.ps1') -Raw) -eq 'original') 'Opening recovery/exhaustion must restore the helper source.'
        }
    }

    foreach ($format in @('both', 'xunit', 'junit')) {
        foreach ($mode in @('recover', 'first-drop', 'iceland-drop', 'multiple-drops', 'resume-open-drop', 'observed-failure', 'failure', 'unknown', 'credentials', 'exhaustion')) {
            $script:mode = $mode; $script:calls = 0; $script:sleeps = 0
            $script:xpath = $(if ($format -ne 'junit') { Join-Path $temp 'xunit.xml' } else { '' })
            $script:jpath = $(if ($format -ne 'xunit') { Join-Path $temp 'junit.xml' } else { '' })
            [xml]$script:xdoc = '<assemblies />'; [xml]$script:jdoc = '<testsuites />'
            $parameters = @{}
            if ($script:xpath) { $parameters.XUnitResultFileName = $script:xpath }
            if ($script:jpath) { $parameters.JUnitResultFileName = $script:jpath }
            $message = ''
            try { Invoke-BifrostClientServicesOpenRetry -Parameters $parameters }
            catch { $message = $_.Exception.Message }
            if ($mode -in @('recover', 'first-drop', 'iceland-drop', 'multiple-drops', 'resume-open-drop')) {
                Assert (-not $message) "Resume failed ($format): $message"
                $expectedCalls = $(if ($mode -in @('multiple-drops','resume-open-drop')) { 3 } else { 2 })
                Assert ($script:calls -eq $expectedCalls -and $script:sleeps -eq ($expectedCalls - 1)) 'Each transport drop must use one fresh invocation, within the shared bound.'
                Assert ($script:progress.Passed -eq 4 -and @($script:progress.Completed).Count -eq 3) 'Resumed counts must include each selected test exactly once.'
                [xml]$recorded = Get-Content $(if ($script:jpath) { $script:jpath } else { $script:xpath }) -Raw
                Assert (@($recorded.SelectNodes('//comment()')).Count -eq ($expectedCalls - 1)) 'Actual test results must retain transport-drop and resumed-count metadata.'
            }
            elseif ($mode -eq 'exhaustion') {
                Assert ($script:calls -eq 3 -and $script:sleeps -eq 2 -and $message -eq 'ClientSession State is InError') 'Unavailable transport must stop after three total attempts and preserve its exception.'
                Assert ($script:progress.Passed -eq 2) 'A repeated drop must not count retained tests twice.'
            }
            else {
                Assert ($message -ne '' -and $script:calls -eq 1 -and $script:sleeps -eq 0) "Must fail without retry for $mode ($format)."
            }
            Assert ((Get-Content (Join-Path $temp 'source.ps1') -Raw) -eq 'original') 'Helper source must be restored after success and failure.'
            Assert (-not $parameters.ContainsKey('testCodeunitRange') -and -not $parameters.ContainsKey('AppendToJUnitResultFile') -and -not $parameters.ContainsKey('AppendToXUnitResultFile')) 'Resume selection must not leak into another app invocation through the caller parameter table.'
            $resultPath = $(if ($script:jpath) { $script:jpath } else { $script:xpath })
            Assert (Test-Path ((Get-BifrostDiagnosticsBase -ResultPath $resultPath) + '.progress.json')) 'Terminal and resumed progress must remain beside test results.'
            $archived = Get-Content ((Get-BifrostDiagnosticsBase -ResultPath $resultPath) + '.progress.json') -Raw | ConvertFrom-Json
            if ($mode -eq 'exhaustion') { Assert (@($archived.Drops).Count -eq 3 -and -not $archived.Drops[-1].WillRetry) 'All drops, including terminal exhaustion, must be retained.' }
        }
    }

    $positionProgress = [pscustomobject]@{ Phase = 'RunningTests'; Initialized = $true; Inventory = $script:inventory; Completed = @('100'); InFlight = $null }
    $position = Get-BifrostRecoveryPosition $positionProgress
    Assert ($position -match 'last completed codeunit=100' -and $position -match 'next pending codeunit=300' -and $position -match 'start not confirmed') 'Between-codeunit exhaustion names the durable boundary without inventing a started codeunit.'
    $positionProgress.InFlight = '300'
    Assert ((Get-BifrostRecoveryPosition $positionProgress) -match 'in-flight codeunit=300') 'An observed in-flight codeunit must be named.'
    $positionProgress.InFlight = $null; $positionProgress.Completed = @('100','300','200')
    Assert ((Get-BifrostRecoveryPosition $positionProgress) -match 'post-suite failure') 'A post-suite drop must not invent an interrupted codeunit.'
    $positionProgress.Completed = @('100'); $positionProgress | Add-Member NoteProperty Unsuccessful @('300')
    $position = Get-BifrostRecoveryPosition $positionProgress
    Assert ($position -match 'failed or skipped tests=300' -and $position -match 'next pending codeunit=200') 'A failed codeunit that ran must be named as failed, not as next pending.'
    $unreadableList = Join-Path $temp 'unreadable-list.xml'; Set-Content $unreadableList '<broken'
    $badListDecision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord ([Management.Automation.ErrorRecord]::new([Exception]::new('BifrostTestListLoad: ClientSession State is InError'), 'Transport', 'NotSpecified', $null)) -Parameters @{ JUnitResultFileName = $unreadableList }
    Assert ($badListDecision.Decision -eq 'Fail' -and $badListDecision.Reason -eq 'UnknownResult') 'A recognized list wrapper cannot override unreadable prior results.'

    # Warehouse #209: one pass, original timeout, and a single budget shared by
    # opening, list loading and execution. These cases need no isolation groups.
    & {
        function Run-TestsInBcContainer {
            param($JUnitResultFileName, $XUnitResultFileName, $interactionTimeout,
                $testCodeunitRange, $AppendToXUnitResultFile, $AppendToJUnitResultFile)
            Assert ($interactionTimeout.TotalMinutes -eq 17) 'The caller timeout must survive every recovery phase.'
            $action = $script:actions[$script:calls]
            $script:calls++
            if ($action -eq 'open') { throw 'CommunicationError: Cannot open page 130455' }
            if ($action -eq 'list') { throw 'BifrostTestListLoad: ClientSession State is InError' }
            $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
            foreach ($format in @('x', 'j')) {
                $path = Get-Variable -Name ($format + 'path') -Scope Script -ValueOnly
                $doc = if (Test-Path $path) { [xml](Get-Content $path -Raw) }
                    elseif ($format -eq 'x') { [xml]'<assemblies />' } else { [xml]'<testsuites />' }
                Set-Variable -Name ($format + 'doc') -Scope Script -Value $doc
            }
            Start-BifrostTestExecution -Progress $script:progress -XUnitDoc $script:xdoc -XUnitPath $script:xpath -JUnitDoc $script:jdoc -JUnitPath $script:jpath
            if ($action -eq 'failed-drop') {
                Add-Result (New-Result '100' 1)
                throw 'ClientSession State is InError'
            }
            foreach ($id in @('100', '300', '200')) {
                if ($id -in @($script:progress.Completed)) { continue }
                if ($id -eq '300' -and $action -in @('inside', 'between', 'missing')) {
                    if ($action -eq 'missing') { return }
                    # Inside means AL started this codeunit but its reply never
                    # arrived. There is no complete result to commit yet.
                    if ($action -eq 'inside') { $script:started += $id }
                    throw 'ClientSession State is InError'
                }
                $script:started += $id
                Add-Result (New-Result $id)
            }
            if ($action -eq 'unreadable') { Set-Content $JUnitResultFileName '<broken' }
        }
        $scenarios = @(
            @{ Name = 'inside-codeunit'; Actions = @('inside', 'pass'); Pass = $true; Started = '100,300,300,200' },
            @{ Name = 'between-codeunits'; Actions = @('between', 'pass'); Pass = $true; Started = '100,300,200' },
            @{ Name = 'open-list-recover'; Actions = @('open', 'list', 'pass'); Pass = $true; Started = '100,300,200' },
            @{ Name = 'list-run-recover'; Actions = @('list', 'inside', 'pass'); Pass = $true; Started = '100,300,300,200' },
            @{ Name = 'run-open-recover'; Actions = @('inside', 'open', 'pass'); Pass = $true; Started = '100,300,300,200' },
            @{ Name = 'three-phase-exhaustion'; Actions = @('open', 'list', 'inside'); Pass = $false; Started = '100,300' },
            @{ Name = 'real-failure-before-drop'; Actions = @('failed-drop'); Pass = $false; Started = '' },
            @{ Name = 'missing-codeunit'; Actions = @('missing'); Pass = $false; Started = '100' },
            @{ Name = 'unreadable-result'; Actions = @('unreadable'); Pass = $false; Started = '100,300,200' },
            @{ Name = 'no-drop'; Actions = @('pass'); Pass = $true; Started = '100,300,200' }
        )
        foreach ($scenario in $scenarios) {
            $script:calls = 0; $script:sleeps = 0; $script:started = @(); $script:actions = $scenario.Actions
            $script:xpath = Join-Path $temp ($scenario.Name + '-x.xml')
            $script:jpath = Join-Path $temp ($scenario.Name + '-j.xml')
            $parameters = @{ XUnitResultFileName = $script:xpath; JUnitResultFileName = $script:jpath; interactionTimeout = [timespan]::FromMinutes(17) }
            $budget = New-BifrostRecoveryBudget
            $message = ''
            try { Invoke-BifrostClientServicesOpenRetry -Parameters $parameters -RecoveryBudget $budget }
            catch { $message = $_.Exception.Message }
            Assert ([bool](-not $message) -eq $scenario.Pass) ("Unexpected outcome for $($scenario.Name): $message")
            Assert ($script:calls -eq $scenario.Actions.Count -and $script:sleeps -eq ($script:calls - 1)) "Wrong attempt count for $($scenario.Name)."
            Assert ($budget.Used -eq ($script:calls - 1) -and $budget.Used -le 2) "The phases reset the budget in $($scenario.Name)."
            Assert (($script:started -join ',') -eq $scenario.Started) "Completed codeunits replayed or an interrupted codeunit omitted in $($scenario.Name)."
            if ($scenario.Pass) {
                [xml]$saved = Get-Content $script:jpath -Raw
                $names = @($saved.SelectNodes('//testcase') | ForEach-Object { [string]$_.name })
                Assert ($names.Count -eq 4 -and @($names | Select-Object -Unique).Count -eq 4) "A resumed test result is missing or duplicated in $($scenario.Name)."
            }
            if ($scenario.Name -in @('three-phase-exhaustion', 'missing-codeunit')) {
                $journal = Get-Content ((Get-BifrostDiagnosticsBase $script:jpath) + '.progress.json') -Raw | ConvertFrom-Json
                $position = Get-BifrostRecoveryPosition $journal
                Assert ($position -like '*last completed codeunit=100; next pending codeunit=300 (start not confirmed)*') 'Exhaustion and an early return must identify the durable boundary without inventing an in-flight codeunit.'
            }
            if ($scenario.Name -eq 'real-failure-before-drop') {
                [xml]$failed = Get-Content $script:jpath -Raw
                Assert (@($failed.SelectNodes('//failure')).Count -eq 2) 'A transport drop must retain the genuine AL failures without retry.'
            }
            Assert (-not $parameters.ContainsKey('testCodeunitRange')) 'Recovery must not mutate caller parameters.'
        }
    }

    # An XML count different from the journal cannot grant resume.
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'mismatch.json'; New-Progress $env:BIFROST_TEST_PROGRESS
    $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @() }
    Start-BifrostTestExecution $script:progress
    $script:progress.Completed = @('100'); $script:progress.Passed = 2
    Save-BifrostTestProgress $script:progress $env:BIFROST_TEST_PROGRESS
    Set-Content (Join-Path $temp 'mismatch.xml') '<testsuites><testcase name="A"/></testsuites>'
    $errorRecord = [Management.Automation.ErrorRecord]::new([Exception]::new('ClientSession State is InError'), 'Transport', 'NotSpecified', $null)
    $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $errorRecord -Parameters @{ JUnitResultFileName = (Join-Path $temp 'mismatch.xml') } -ProgressPath $env:BIFROST_TEST_PROGRESS
    Assert ($decision.Decision -eq 'Fail') 'Mismatched durable results must fail closed.'

    # A recorded codeunit failure without function rows cannot be reclassified as
    # a zero-test/open failure just because its XML has no failure child node.
    $script:progress.RecordedFailure = $true
    Save-BifrostTestProgress $script:progress $env:BIFROST_TEST_PROGRESS
    Set-Content (Join-Path $temp 'mismatch.xml') '<testsuites tests="0"/>'
    $openError = [Management.Automation.ErrorRecord]::new([Exception]::new('Cannot open page 130455'), 'Open', 'NotSpecified', $null)
    $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $openError -Parameters @{ JUnitResultFileName = (Join-Path $temp 'mismatch.xml') } -ProgressPath $env:BIFROST_TEST_PROGRESS
    Assert ($decision.Decision -eq 'Fail') 'Journaled AL failure must defeat even an open/zero-tests retry.'
    Set-Content (Join-Path $temp 'mismatch.xml') '<testsuites tests="1" failures="1"/>'
    $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $openError -Parameters @{ JUnitResultFileName = (Join-Path $temp 'mismatch.xml') }
    Assert ($decision.Decision -eq 'Fail') 'Summary-only AL failures must not be retried.'

    # Opening evidence is independent of missing result files and is consumed
    # before the first test request. Corruption or other execution cannot grant it.
    $phasePath = Join-Path $temp 'opening-phase.json'
    $phaseXml = Join-Path $temp 'opening-phase.xml'
    $phaseError = [Management.Automation.ErrorRecord]::new([Exception]::new('ClientSession State is InError (Wait time 34 seconds)'), 'Transport', 'NotSpecified', $null)
    foreach ($case in @('opening', 'running', 'no-phase', 'malformed-xml', 'extra-result', 'prior-failure', 'prior-skip')) {
        New-Progress $phasePath
        $phase = Get-Content $phasePath -Raw | ConvertFrom-Json
        if ($case -eq 'running') { $phase.Phase = 'RunningTests'; $phase.Initialized = $true }
        if ($case -eq 'no-phase') { $phase.PSObject.Properties.Remove('Phase') }
        Save-BifrostTestProgress $phase $phasePath
        if (Test-Path $phaseXml) { Remove-Item $phaseXml }
        if ($case -eq 'malformed-xml') { Set-Content $phaseXml 'not XML <<' }
        if ($case -eq 'extra-result') { Set-Content $phaseXml '<testsuites><testcase name="Unjournaled"/></testsuites>' }
        if ($case -eq 'prior-failure') { Set-Content $phaseXml '<testsuites failures="1"/>' }
        if ($case -eq 'prior-skip') { Set-Content $phaseXml '<testsuites skipped="1"/>' }
        $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $phaseError -Parameters @{ JUnitResultFileName = $phaseXml } -ProgressPath $phasePath
        Assert ($decision.Decision -eq $(if ($case -eq 'opening') { 'Retry' } else { 'Fail' })) "Opening phase must fail closed for $case."
    }

    # Existing disabled-method selection is carried through unchanged.
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'disabled.json'; New-Progress $env:BIFROST_TEST_PROGRESS
    $selected = Initialize-BifrostTestProgress -Selection @{ disabledTests = @(@{ codeunitName = 'First'; method = '*' }) }
    Assert (@($selected.Inventory).Count -eq 2 -and '100' -notin @($selected.Inventory.Id)) 'Inventory must preserve existing explicit disabled-method policy.'

    $script:inventory += @{ Id = '400'; Name = 'Unknown methods'; Tests = @() }
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'empty-unit.json'; New-Progress $env:BIFROST_TEST_PROGRESS
    $rejected = $false
    try { Initialize-BifrostTestProgress -Selection @{ disabledTests = @() } | Out-Null } catch { $rejected = $true }
    Assert $rejected 'A codeunit with unknown methods must fail closed rather than become a new exclusion.'
    $script:inventory = @($script:inventory | Where-Object { $_.Id -ne '400' })

    $oldContext = @{}
    foreach ($name in @('_buildMode', '_token', 'ALPACA_BACKEND_URL', 'BIFROST_CONTAINER_ID')) {
        $oldContext[$name] = [Environment]::GetEnvironmentVariable($name)
    }
    try {
        $env:_buildMode = 'Test'; $env:_token = 'fixture-token-not-a-credential'
        $env:ALPACA_BACKEND_URL = 'https://alpaca.example.invalid/'
        $env:BIFROST_CONTAINER_ID = 'fixture1198'
        $script:diagnosticCalls = 0; $script:diagnosticFailure = $false; $script:diagnosticInvalid = $false
        function Invoke-WebRequest {
            param($Uri, $Method, $Headers, $OutFile, $TimeoutSec, $MaximumRetryCount)
            $script:diagnosticCalls++
            Assert ($Method -eq 'Get' -and $Uri -eq 'https://alpaca.example.invalid/api/alpaca/release/Container/Exec/fixture1198/eventlog') 'Diagnostics must read only the current job container event log.'
            Assert ($TimeoutSec -eq 30 -and $MaximumRetryCount -eq 0) 'Failure diagnostics must be bounded and must not introduce another retry loop.'
            if ($script:diagnosticFailure) {
                $response = [Net.Http.HttpResponseMessage]::new([Net.HttpStatusCode]::NotFound)
                throw [Microsoft.PowerShell.Commands.HttpResponseException]::new('fixture-token-not-a-credential must not be echoed', $response)
            }
            if ($script:diagnosticInvalid) {
                [IO.File]::WriteAllText($OutFile, '<html>not an event log</html>')
                return
            }
            [IO.File]::WriteAllBytes($OutFile, [Text.Encoding]::ASCII.GetBytes("ElfFile`0fixture"))
        }
        $diagnosticPath = Join-Path $temp 'diagnostic.xml'
        Save-BifrostTestFailureDiagnostics @{ JUnitResultFileName = $diagnosticPath }
        $diagnosticBase = Join-Path (Join-Path $temp '.buildartifacts') 'diagnostic.xml'
        $receipt = Get-Content ($diagnosticBase + '.diagnostics.json') -Raw | ConvertFrom-Json
        Assert ($receipt.captured -and $script:diagnosticCalls -eq 1) 'Successful capture must retain a genuine event-log receipt.'
        Assert ((Test-Path ($diagnosticBase + '.eventlog.evtx')) -and -not (Test-Path ($diagnosticPath + '.diagnostics.json'))) '#1882: diagnostics live in .buildartifacts under the TestResults.xml.* prefix the workflow uploads.'
        Assert ($receipt.memoryCaptured -eq $false -and $receipt.memoryTried -and $receipt.memoryReason) '#1882: memoryCaptured=false must say what was tried and why.'
        [xml]$marker = Get-Content $diagnosticPath -Raw
        Assert (@($marker.SelectNodes('//testcase|//test')).Count -eq 0 -and $marker.OuterXml.Contains('NOT a suite pass')) 'Pre-result failure must produce a zero-case diagnostic marker, never a fabricated test/pass.'
        Set-Content $diagnosticPath '<testsuites><testsuite><testcase name="Existing AL failure"><failure/></testcase></testsuite></testsuites>'
        $existingResults = [IO.File]::ReadAllText($diagnosticPath)
        $script:diagnosticFailure = $true
        $warnings = Save-BifrostTestFailureDiagnostics @{ JUnitResultFileName = $diagnosticPath } 3>&1 | Out-String
        $receiptText = Get-Content ($diagnosticBase + '.diagnostics.json') -Raw
        Assert (-not ($receiptText | ConvertFrom-Json).captured) 'Capture failure cannot claim an event log was captured.'
        Assert ([IO.File]::ReadAllText($diagnosticPath) -eq $existingResults) 'Diagnostics must never overwrite existing partial results or AL failures.'
        Assert (-not $warnings.Contains('fixture-token-not-a-credential') -and -not $receiptText.Contains('fixture-token-not-a-credential')) 'Diagnostic failure must never expose bearer context.'

        # The production job supplies a host root, with or without a trailing slash.
        # Compare both to Alpaca v2.11 API-Helper's /api/alpaca/release route contract.
        $script:diagnosticFailure = $false
        $env:ALPACA_BACKEND_URL = 'https://alpaca.example.invalid'
        $rootReceipt = Save-BifrostContainerEventLog -Base $diagnosticBase -Label 'root-host'
        Assert $rootReceipt.captured 'The host root without a trailing slash must reach the same API route.'
        $script:diagnosticInvalid = $true
        $invalidReceipt = Save-BifrostContainerEventLog -Base $diagnosticBase -Label 'invalid-payload'
        Assert (-not $invalidReceipt.captured -and -not (Test-Path ($diagnosticBase + '.invalid-payload.evtx'))) 'An invalid event-log response must not survive as a captured event log.'
        $script:diagnosticInvalid = $false

        foreach ($captureFails in @($false, $true)) {
            $script:diagnosticFailure = $captureFails
            $script:diagnosticCalls = 0; $script:mode = 'list-recover'; $script:calls = 0; $script:sleeps = 0
            $script:xpath = ''; $script:jpath = Join-Path $temp ('recovered-' + $captureFails + '.xml')
            [xml]$script:xdoc = '<assemblies />'; [xml]$script:jdoc = '<testsuites />'
            $global:BifrostTestListTrace = [Collections.Generic.List[object]]::new()
            $global:BifrostEventLogSnapshots = @()
            $recoveryParameters = @{ JUnitResultFileName = $script:jpath }
            Invoke-BifrostClientServicesOpenRetry -Parameters $recoveryParameters
            $recoveryBase = Get-BifrostDiagnosticsBase -ResultPath $script:jpath
            $recoveryText = Get-Content ($recoveryBase + '.diagnostics.json') -Raw
            $recovery = $recoveryText | ConvertFrom-Json
            Assert ($script:calls -eq 2 -and $script:sleeps -eq 1 -and $script:diagnosticCalls -eq 1) 'Recovered list drop must persist its one bounded capture before the single retry.'
            Assert ($script:progress.Passed -eq 4 -and @($script:progress.Completed).Count -eq 3) 'Recovered list loading must still execute all selected tests.'
            [xml]$recoveryResults = Get-Content $script:jpath -Raw
            Assert ($recoveryResults.SelectNodes('//testcase').Count -eq 4 -and $recoveryResults.SelectNodes('//failure').Count -eq 0) 'Recovered diagnostics must leave genuine successful suite results intact.'
            Assert ($recovery.reason -eq 'test-list-drop' -and $recovery.captured -eq (-not $captureFails)) 'Recovery must persist the real capture outcome.'
            Assert ($recovery.memoryCaptured -eq $false -and $recovery.memoryTried -and $recovery.memoryReason) 'Recovered diagnostics must retain the memory availability explanation.'
            Assert ($recovery.testListTrace.Count -eq 1 -and $recovery.testListTrace[0].event -eq 'ListFailed' -and $recovery.testListTrace[0].at) 'Recovery must persist the timestamped list-failure trace.'
            Assert ($recovery.eventLogSnapshots.Count -eq 1 -and $recovery.eventLogSnapshots[0].captured -eq (-not $captureFails)) 'Recovery must persist its capture receipt.'
            Assert (-not $recoveryText.Contains('fixture-token-not-a-credential')) 'Recovered diagnostics must redact bearer context.'
            Assert ((Test-Path ($recoveryBase + '.eventlog-list-drop-1.evtx')) -eq (-not $captureFails)) 'Only a successful recovery capture may leave an event log artifact.'
            if ($captureFails) { Assert ($recovery.eventLog.httpStatus -eq 404) 'A failed recovery capture must retain its HTTP status.' }
        }
    }
    finally {
        foreach ($name in $oldContext.Keys) { [Environment]::SetEnvironmentVariable($name, $oldContext[$name]) }
        Remove-Item Function:Invoke-WebRequest
    }

    if ($HelperSourcePath) {
        # Optional integration against the genuine pinned upstream helper, without
        # installing BcContainerHelper or requiring Windows/BC assemblies.
        $moduleDir = Join-Path $temp 'BcContainerHelper'; New-Item -ItemType Directory -Path (Join-Path $moduleDir 'AppHandling') -Force | Out-Null
        Copy-Item $HelperSourcePath (Join-Path $moduleDir 'AppHandling/PsTestFunctions.ps1')
        Set-Content (Join-Path $moduleDir 'BcContainerHelper.psm1') 'function Run-TestsInBcContainer {}'
        New-ModuleManifest -Path (Join-Path $moduleDir 'BcContainerHelper.psd1') -RootModule 'BcContainerHelper.psm1' -ModuleVersion '6.1.21' -FunctionsToExport 'Run-TestsInBcContainer'
        Remove-Item Function:Run-TestsInBcContainer
        Import-Module (Join-Path $moduleDir 'BcContainerHelper.psd1') -Force
        Assert ((Get-Command Run-TestsInBcContainer).Module.Version -eq [version]'6.1.21') 'The genuine-helper fixture must resolve Run-TestsInBcContainer from BcContainerHelper 6.1.21, without a shadowing mock.'
        $xunitPath = Join-Path $temp 'real-xunit.xml'; $junitPath = Join-Path $temp 'real-junit.xml'
        Set-Content $xunitPath '<assemblies><assembly name="50 Prior app" total="1" passed="1" failed="0" skipped="0"><collection name="Prior app"><test method="Prior" result="Pass"/></collection></assembly></assemblies>'
        Set-Content $junitPath '<testsuites><testsuite name="50 Prior app" tests="1" failures="0" errors="0" skipped="0"><testcase name="Prior"/></testsuite></testsuites>'
        $adapter = & $adapterImplementation @{
            compilerFolder = $temp; extensionId = 'test-app'; XUnitResultFileName = $xunitPath; JUnitResultFileName = $junitPath
            AppendToXUnitResultFile = $true; AppendToJUnitResultFile = $true
        }
        Assert ($null -ne $adapter) 'The real AL-Go append-enabled call must activate the progress adapter.'
        try {
            $adapted = Get-Content $adapter.Path -Raw
            $tokens = $null; $errors = $null
            $ast = [Management.Automation.Language.Parser]::ParseInput($adapted, [ref]$tokens, [ref]$errors)
            Assert ($errors.Count -eq 0) ('Adapted genuine upstream helper must parse: ' + ($errors | Out-String))
            $run = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Run-Tests' }, $true))[0]
            Assert ($run.Extent.Text.Contains('Initialize-BifrostTestProgress') -and $run.Extent.Text.Contains('Complete-BifrostTestCodeunit')) 'Progress must be wired into the actual Run-Tests function.'
            $loops = @($run.FindAll({ param($n) $n -is [Management.Automation.Language.WhileStatementAst] -and $n.Extent.Text.Contains('"RunNextTest"') }, $true))
            Assert ($loops.Count -eq 1 -and $loops[0].Extent.Text.Contains('Complete-BifrostTestCodeunit')) 'Checkpoint must be inside the fast codeunit loop.'

            # Execute that genuine fast loop with a fake transport, not a mirror of
            # its implementation. The first session drops at its second codeunit;
            # its second invocation must append only the remaining selection.
            & {
                Set-StrictMode -Off # upstream helper does not opt into StrictMode
                . ([scriptblock]::Create($run.Extent.Text.Replace('[ClientContext]', '[object]')))
                function Set-ExtensionId { }
                function Set-TestCodeunitRange { param($testCodeunitRange); $script:upstreamRange = $testCodeunitRange }
                function Set-TestRunnerCodeunitId { }
                function Set-RunFalseOnDisabledTests {
                    if ($script:upstreamAttempt -eq 0) { throw 'ClientSession State is InError (Wait time 34 seconds)' }
                }
                $script:failAfterResult = $false
                $script:midOutcome = 2
                $script:emptyResultAt = $null
                function GetDT {
                    param($val)
                    if ($script:failAfterResult) { throw 'ClientSession State is InError (Wait time 0 seconds)' }
                    if ($val -is [datetime]) { $val }
                    else { [datetime]::Parse($val) }
                }
                $script:upstreamAttempt = 1; $script:upstreamIndex = 0; $script:upstreamJson = ''
                $script:upstreamRan = @()
                $context = [pscustomobject]@{}
                $context | Add-Member ScriptMethod OpenForm { param($page); [pscustomobject]@{ validationResults = $null } }
                $context | Add-Member ScriptMethod CloseForm { param($form) }
                $context | Add-Member ScriptMethod SaveValue { param($control, $value) }
                $context | Add-Member ScriptMethod GetActionByName { param($form, $name); $name }
                $context | Add-Member ScriptMethod GetControlByName { param($form, $name); [pscustomobject]@{ StringValue = $script:upstreamJson } }
                $context | Add-Member ScriptMethod InvokeAction {
                    param($action)
                    if ($action -eq 'ClearTestResults') { $script:upstreamIndex = 0; return }
                    $ids = $(if ($script:upstreamRange) { @($script:upstreamRange.Split('|')) } else { @('100', '300', '200') })
                    if ($script:upstreamIndex -ge $ids.Count) { $script:upstreamJson = 'All tests executed.'; return }
                    # The pinned loop breaks on an empty result text without an exception.
                    if ($ids[$script:upstreamIndex] -eq $script:emptyResultAt) { $script:upstreamJson = ''; return }
                    $id = $ids[$script:upstreamIndex++]; $script:upstreamRan += $id
                    if ($script:upstreamAttempt -eq 1 -and $id -eq '300') { throw 'ClientSession State is InError' }
                    $result = New-Result $id $(if ($script:failAfterResult -or ($id -eq '300' -and $script:midOutcome -eq 1)) { 1 } elseif ($id -eq '300' -and $script:midOutcome -eq 3) { 3 } else { 2 })
                    $result | Add-Member NoteProperty startTime '2026-10-29T09:00:00Z'
                    $result | Add-Member NoteProperty finishTime '2026-10-29T09:00:01Z'
                    foreach ($test in $result.testResults) {
                        $test | Add-Member NoteProperty startTime '2026-10-29T09:00:00Z'
                        $test | Add-Member NoteProperty finishTime '2026-10-29T09:00:01Z'
                        if ($test.result -eq 1) {
                            $test | Add-Member NoteProperty message 'Assert failed.'
                            $test | Add-Member NoteProperty stackTrace 'Fixture line 1'
                        }
                    }
                    $script:upstreamJson = $result | ConvertTo-Json -Depth 10 -Compress
                }
                $env:BIFROST_TEST_PROGRESS = $adapter.ProgressPath
                $parameters = @{
                    clientContext = $context; testPage = 130455; extensionId = 'test-app'; connectFromHost = $true
                    XUnitResultFileName = $xunitPath; JUnitResultFileName = $junitPath
                    AppendToXUnitResultFile = $true; AppendToJUnitResultFile = $true
                }
                # Replay the actual attempt-5 opening location in the genuine
                # helper and the message-only rethrow of its outer wrapper.
                $script:upstreamAttempt = 0
                $openFailure = $null
                try { Run-Tests @parameters | Out-Null }
                catch { $openFailure = [Management.Automation.ErrorRecord]::new([Exception]::new($_.Exception.Message), 'Transport', 'NotSpecified', $null) }
                Assert ($null -ne $openFailure -and $openFailure.Exception.Message -eq 'ClientSession State is InError (Wait time 34 seconds)') 'Genuine helper must reproduce the attempt-5 setup failure.'
                $opening = Get-Content $adapter.ProgressPath -Raw | ConvertFrom-Json
                Assert ($opening.Phase -eq 'OpeningTestTool' -and $script:upstreamRan.Count -eq 0) 'No test may have run before the attempt-5 opening failure.'
                $openDecision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $openFailure -Parameters $parameters -ProgressPath $adapter.ProgressPath
                Assert ($openDecision.Decision -eq 'Retry' -and $openDecision.Reason -eq 'OpenScope') 'Pinned phase evidence must recover the message-only opening error with prior-app aggregate results.'
                $script:upstreamAttempt = 1
                $message = ''
                try { Run-Tests @parameters | Out-Null }
                catch { $message = $_.Exception.Message }
                Assert ($message -match 'ClientSession State is InError') ('Real fast loop must reach the injected transport drop: ' + $message)
                $resume = Get-BifrostRemainingTestRange $adapter.ProgressPath
                Assert ($resume.Range -eq '300|200' -and $resume.PassedTests -eq 2) 'Real fast loop must checkpoint complete first codeunit before the drop.'
                Add-BifrostTestTransportDrop -ProgressPath $adapter.ProgressPath -Parameters $parameters -Resume $resume -Attempt 1 -WillRetry $true
                [xml]$partial = Get-Content $parameters.JUnitResultFileName -Raw
                Assert (@($partial.SelectNodes('//testcase')).Count -eq 3) 'Real helper must flush actual JUnit results and preserve the prior app before the drop.'
                $transport = [Management.Automation.ErrorRecord]::new([Exception]::new('ClientSession State is InError'), 'Transport', 'NotSpecified', $null)
                $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $transport -Parameters $parameters -ProgressPath $adapter.ProgressPath
                Assert ($decision.Decision -eq 'Resume') 'Aggregate results must prove current-app progress without counting the prior app as its cursor.'
                $script:upstreamAttempt = 2
                $parameters.testCodeunitRange = $resume.Range
                $parameters.AppendToJUnitResultFile = $true; $parameters.AppendToXUnitResultFile = $true
                $passed = Run-Tests @parameters
                Assert ([bool]$passed) 'Real upstream resumed loop must return success.'
                Assert-BifrostTestProgressComplete $adapter.ProgressPath
                [xml]$complete = Get-Content $parameters.JUnitResultFileName -Raw
                Assert (@($complete.SelectNodes('//testcase')).Count -eq 5) 'Final real JUnit must contain four current tests plus the earlier app test.'
                Assert (@($complete.SelectNodes('//comment()')).Count -eq 1) 'Real helper append must retain transport diagnostic metadata.'
                Assert (($script:upstreamRan -join ',') -eq '100,300,300,200') 'Completed codeunit must not execute twice; interrupted codeunit must be attempted again.'
                $getTests = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Get-Tests' }, $true))
                Assert ($getTests.Count -eq 1 -and $getTests[0].Extent.Text.Contains('Wait-BifrostTestListReady')) 'The pinned helper must wait for the test repeater before it walks the list.'
                foreach ($attribute in @('failures', 'skipped')) {
                    $priorSuite = $complete.SelectSingleNode('//testsuite[@name="50 Prior app"]')
                    $priorSuite.SetAttribute($attribute, '1'); $complete.Save($parameters.JUnitResultFileName)
                    $rejected = $false
                    try { Assert-BifrostTestProgressComplete -ProgressPath $adapter.ProgressPath -Parameters $parameters } catch { $rejected = $true }
                    Assert $rejected "A prior app's summary-only $attribute must prevent aggregate success."
                    $priorSuite.SetAttribute($attribute, '0')
                }
                # Simulate a transport exception during post-result formatting,
                # before the genuine helper can write any failure XML/checkpoint.
                Set-Content $xunitPath '<assemblies />'; Set-Content $junitPath '<testsuites />'
                New-Progress $adapter.ProgressPath
                $script:upstreamRange = ''; $parameters.Remove('testCodeunitRange')
                $script:failAfterResult = $true
                $lateDrop = $null
                try { Run-Tests @parameters | Out-Null } catch { $lateDrop = $_ }
                Assert ($null -ne $lateDrop -and $lateDrop.Exception.Message -match 'ClientSession State is InError') 'Genuine helper must drop after reading a failed AL result.'
                $latched = Get-Content $adapter.ProgressPath -Raw | ConvertFrom-Json
                Assert ($latched.RecordedFailure -and @($latched.Completed).Count -eq 0) 'AL failure must reach the journal before the completed-codeunit checkpoint.'
                $lateDecision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $lateDrop -Parameters $parameters -ProgressPath $adapter.ProgressPath
                Assert ($lateDecision.Decision -eq 'Fail' -and $lateDecision.Reason -eq 'RecordedFailure') 'Received AL failure must defeat recovery even when transport dies before XML records it.'
                $script:failAfterResult = $false

                # #420 review: a failed or skipped test without a drop. The genuine loop runs
                # every codeunit; the suite is finished and not passed, never incomplete.
                foreach ($outcome in @(1, 3)) {
                    $script:midOutcome = $outcome
                    Set-Content $xunitPath '<assemblies />'; Set-Content $junitPath '<testsuites />'
                    New-Progress $adapter.ProgressPath
                    $script:upstreamRange = ''; $script:upstreamRan = @()
                    $returned = Run-Tests @parameters
                    Assert (($script:upstreamRan -join ',') -eq '100,300,200') "Genuine helper must run every codeunit after outcome $outcome."
                    Assert ([bool]$returned -eq ($outcome -eq 3)) 'The genuine helper returns false for a failure and true for a skip alone.'
                    $finished = Get-Content $adapter.ProgressPath -Raw | ConvertFrom-Json
                    Assert ($finished.RecordedFailure -and -not $finished.UnknownResult -and (@($finished.Unsuccessful) -join ',') -eq '300' -and (@($finished.Completed) -join ',') -eq '100,200') "The journal must name the finished unsuccessful codeunit for outcome $outcome."
                    Assert (Test-BifrostTestSuiteFinishedUnsuccessfully -ProgressPath $adapter.ProgressPath -Parameters $parameters) "Outcome $outcome must be a finished, unsuccessful suite."
                    Assert ($null -eq (Get-BifrostRemainingTestRange $adapter.ProgressPath)) 'A finished unsuccessful suite must never be resumable.'
                    $rejected = $false
                    try { Assert-BifrostTestProgressComplete -ProgressPath $adapter.ProgressPath -Parameters $parameters } catch { $rejected = $true }
                    Assert $rejected 'A finished unsuccessful suite must never be a full-suite pass.'
                    [xml]$short = Get-Content $junitPath -Raw
                    $case = $short.SelectSingleNode('//testcase'); [void]$case.ParentNode.RemoveChild($case); $short.Save($junitPath)
                    Assert (-not (Test-BifrostTestSuiteFinishedUnsuccessfully -ProgressPath $adapter.ProgressPath -Parameters $parameters)) 'A missing saved result must not count as a finished suite.'
                }
                $script:midOutcome = 2

                # #209: the whole hook around the genuine loop. A list drop resumes at the failed
                # block with every codeunit once, a caller range is never widened, and a helper
                # that returns early without an exception fails the job and names the position.
                & {
                    $script:upstreamAttempt = 2
                    $script:hookProgress = Join-Path $temp 'genuine-hook.json'
                    function Enable-BifrostTestProgressAdapter {
                        param([Hashtable] $Parameters, [switch] $UnrangedInventory)
                        New-Progress $script:hookProgress
                        $path = Join-Path $temp 'genuine-hook-adapter.ps1'; Set-Content $path 'patched'
                        [pscustomobject]@{ Path = $path; OriginalBytes = [Text.Encoding]::UTF8.GetBytes('original'); ProgressPath = $script:hookProgress }
                    }
                    function Run-TestsInBcContainer {
                        param($clientContext, $testPage, $extensionId, $connectFromHost, $testCodeunitRange,
                            $XUnitResultFileName, $JUnitResultFileName, $AppendToXUnitResultFile, $AppendToJUnitResultFile)
                        $script:calls++
                        $script:upstreamRange = ''
                        Run-Tests @PSBoundParameters
                    }
                    function Get-BifrostTestListBlocks { param($Selection) if ($Selection['testCodeunitRange']) { return @() }; return $script:hookBlocks }
                    function Get-Tests {
                        param($testCodeunitRange, [switch] $ignoreGroups, $disabledTests, $extensionId, $clientContext, $testPage, $testSuite, $testCodeunit, $requiredTestIsolation, $testType, $testRunnerCodeunitId, $connectFromHost)
                        $script:listCalls += "$($script:calls):$testCodeunitRange"
                        if (-not $ignoreGroups -or $extensionId -ne 'test-app') { throw 'The list mock did not receive the selection of the adapter.' }
                        if ($script:calls -eq 1 -and $testCodeunitRange -eq $script:dropBlock) { throw 'ClientSession State is InError (Wait time 0 seconds)' }
                        $listed = @($script:inventory | Where-Object {
                            $id = [int]$_.Id
                            @($testCodeunitRange.Split('|') | Where-Object {
                                $bounds = @($_ -split '\.\.')
                                $id -ge [int]$bounds[0] -and $id -le [int]$bounds[-1]
                            }).Count
                        })
                        ConvertTo-Json -InputObject $listed -Depth 10
                    }
                    $hookScenarios = @(
                        @{ Name = 'single-block-drop'; Blocks = @('100..399'); Drop = '100..399'; Lists = '1:100..399,2:100..399'; Ran = '100,300,200'; Tests = 'A,B,C,D'; Calls = 2 },
                        @{ Name = 'later-block-drop'; Blocks = @('100..199', '200..399'); Drop = '200..399'; Lists = '1:100..199,1:200..399,2:200..399'; Ran = '100,300,200'; Tests = 'A,B,C,D'; Calls = 2 },
                        @{ Name = 'caller-range'; Blocks = @('100..399'); Range = '100|200'; Lists = '1:100|200'; Ran = '100,200'; Tests = 'A,B,D'; Calls = 1 },
                        @{ Name = 'early-return'; Blocks = @('100..399'); EmptyAt = '300'; Lists = '1:100..399'; Ran = '100'; Tests = 'A,B'; Calls = 1; Incomplete = $true }
                    )
                    foreach ($scenario in $hookScenarios) {
                        $script:hookBlocks = $scenario.Blocks; $script:dropBlock = $scenario['Drop']; $script:emptyResultAt = $scenario['EmptyAt']
                        $script:calls = 0; $script:sleeps = 0; $script:listCalls = @(); $script:upstreamRan = @()
                        $hookX = Join-Path $temp "genuine-$($scenario.Name)-x.xml"; $hookJ = Join-Path $temp "genuine-$($scenario.Name)-j.xml"
                        Set-Content $hookX '<assemblies />'; Set-Content $hookJ '<testsuites />'
                        $hookParameters = @{
                            clientContext = $context; testPage = 130455; extensionId = 'test-app'; connectFromHost = $true
                            XUnitResultFileName = $hookX; JUnitResultFileName = $hookJ; AppendToXUnitResultFile = $true; AppendToJUnitResultFile = $true
                        }
                        if ($scenario['Range']) { $hookParameters.testCodeunitRange = $scenario.Range }
                        $budget = New-BifrostRecoveryBudget
                        $script:hookFailure = ''
                        $hookOutput = & {
                            try { Invoke-BifrostClientServicesOpenRetry -Parameters $hookParameters -RecoveryBudget $budget }
                            catch { $script:hookFailure = $_.Exception.Message }
                        } 6>&1 | Out-String
                        $detail = "$($scenario.Name): $($script:hookFailure)"
                        Assert ($script:calls -eq $scenario.Calls -and $script:sleeps -eq ($scenario.Calls - 1) -and $budget.Used -eq ($scenario.Calls - 1)) "Wrong number of sessions in $detail"
                        Assert (($script:listCalls -join ',') -eq $scenario.Lists) "Wrong list selection in $detail"
                        Assert (($script:upstreamRan -join ',') -eq $scenario.Ran) "Wrong codeunits executed in $detail"
                        $journal = Get-Content ((Get-BifrostDiagnosticsBase $hookJ) + '.progress.json') -Raw | ConvertFrom-Json
                        $expectedIds = $(if ($scenario['Incomplete']) { '100,300,200' } else { $scenario.Ran })
                        $actualIds = @($journal.Inventory.Id) -join ','
                        Assert ((@($actualIds.Split(',') | Sort-Object) -join ',') -eq (@($expectedIds.Split(',') | Sort-Object) -join ',')) "Wrong inventory $actualIds in $detail"
                        [xml]$hookJUnit = Get-Content $hookJ -Raw; [xml]$hookXUnit = Get-Content $hookX -Raw
                        $savedJ = @($hookJUnit.SelectNodes('//testcase') | ForEach-Object { $_.GetAttribute('name') } | Sort-Object) -join ','
                        $savedX = @($hookXUnit.SelectNodes('//test') | ForEach-Object { $_.GetAttribute('method') } | Sort-Object) -join ','
                        Assert ($savedJ -eq $scenario.Tests -and $savedX -eq $scenario.Tests) "Each executed test must be saved exactly once ($savedJ / $savedX) in $detail"
                        if ($scenario['Incomplete']) {
                            Assert ($script:hookFailure -eq 'Bifrost: selected suite did not complete successfully; partial results are not a full-suite pass.') "An early return must fail the job in $detail"
                            Assert ($hookOutput -like '*last completed codeunit=100; next pending codeunit=300 (start not confirmed)*') 'An early return must name the last completed and the next pending codeunit.'
                        }
                        else { Assert (-not $script:hookFailure) "The selected suite must pass in $detail" }
                    }
                    $script:emptyResultAt = $null
                }
            }
        }
        finally { [IO.File]::WriteAllBytes($adapter.Path, $adapter.OriginalBytes) }
        $guardParameters = @{ compilerFolder = $temp; extensionId = 'test-app'; JUnitResultFileName = $junitPath }
        try {
            [IO.File]::AppendAllText($adapter.Path, "`n# changed upstream source")
            $rejection = ''
            try { & $adapterImplementation $guardParameters | Out-Null } catch { $rejection = $_.Exception.Message }
            Assert ($rejection -eq 'Bifrost: PsTestFunctions.ps1 changed; refusing an unverified progress adapter.') 'An unexpected helper source must fail closed before adaptation.'
        }
        finally { [IO.File]::WriteAllBytes($adapter.Path, $adapter.OriginalBytes) }
        Remove-Module BcContainerHelper -Force
        New-ModuleManifest -Path (Join-Path $moduleDir 'BcContainerHelper.psd1') -RootModule 'BcContainerHelper.psm1' -ModuleVersion '6.1.20' -FunctionsToExport 'Run-TestsInBcContainer'
        Import-Module (Join-Path $moduleDir 'BcContainerHelper.psd1') -Force
        $rejection = ''
        try { & $adapterImplementation $guardParameters | Out-Null } catch { $rejection = $_.Exception.Message }
        Assert ($rejection -eq 'Bifrost: mid-suite resume requires the verified BcContainerHelper 6.1.21 adapter.') 'An unexpected helper version must fail closed even with matching source bytes.'
        Remove-Module BcContainerHelper -Force
    }
    # #1829 test-list readiness: happy (stable rows), invalid (session already InError), edge (count grows, then settles).
    $script:refreshes = 0
    $readyRepeater = [pscustomobject]@{ Offset = 0; DefaultViewport = @(1, 2, 3) }
    $readyContext = [pscustomobject]@{ clientSession = [pscustomobject]@{ State = 'Ready' } }
    $readyContext | Add-Member ScriptMethod Refresh { param($Repeater) $script:refreshes++ }
    Wait-BifrostTestListReady -ClientContext $readyContext -Repeater $readyRepeater -TimeoutSeconds 30 -SettleSeconds 0
    Assert ($script:refreshes -eq 2) 'A stable non-empty repeater is ready after two Refresh round trips and no scroll.'

    $script:refreshes = 0
    $deadContext = [pscustomobject]@{ clientSession = [pscustomobject]@{ State = 'InError' } }
    $deadContext | Add-Member ScriptMethod Refresh { param($Repeater) $script:refreshes++ }
    $dead = ''
    try { Wait-BifrostTestListReady -ClientContext $deadContext -Repeater $readyRepeater -TimeoutSeconds 30 -SettleSeconds 0 }
    catch { $dead = $_.Exception.Message }
    Assert ($dead -match 'client session is InError' -and $script:refreshes -eq 0) 'An InError session is not a ready test list and must not be refreshed.'

    $script:refreshes = 0
    $script:viewportCounts = @(0, 4, 4)
    $script:viewportIndex = 0
    $growing = [pscustomobject]@{ Offset = 0 }
    $growing | Add-Member ScriptProperty DefaultViewport {
        $n = $script:viewportCounts[[Math]::Min($script:viewportIndex, $script:viewportCounts.Count - 1)]
        $script:viewportIndex++
        if ($n -le 0) { return @() }
        return @(1..$n)
    }
    $growingContext = [pscustomobject]@{ clientSession = [pscustomobject]@{ State = 'Ready' } }
    $growingContext | Add-Member ScriptMethod Refresh { param($Repeater) $script:refreshes++ }
    Wait-BifrostTestListReady -ClientContext $growingContext -Repeater $growing -TimeoutSeconds 30 -SettleSeconds 0
    Assert ($script:refreshes -eq 3 -and $script:viewportIndex -eq 3) 'An empty repeater that then fills must be waited out until the row count is stable.'

    # #1882: the list is read one codeunit-ID block at a time and merged.
    $blockRoot = Join-Path $temp 'blockroot'; New-Item -ItemType Directory -Path (Join-Path $blockRoot 'tools'), (Join-Path $blockRoot 'tapp'), (Join-Path $blockRoot 'other') -Force | Out-Null
    Set-Content (Join-Path $blockRoot 'tapp/app.json') '{"id":"guid-test","idRanges":[{"from":200,"to":349},{"from":100,"to":150}]}'
    Set-Content (Join-Path $blockRoot 'other/app.json') '{"id":"guid-other","idRanges":[{"from":1,"to":10}]}'
    Copy-Item (Join-Path $PSScriptRoot 'ClientServicesResume.ps1') (Join-Path $blockRoot 'tools/ClientServicesResume.ps1')
    $blockScope = & {
        . (Join-Path $blockRoot 'tools/ClientServicesResume.ps1')
        [pscustomobject]@{
            Blocks = @(Get-BifrostTestListBlocks -Selection @{ extensionId = 'guid-test' })
            Ranged = @(Get-BifrostTestListBlocks -Selection @{ extensionId = 'guid-test'; testCodeunitRange = '5|6' })
            Unknown = @(Get-BifrostTestListBlocks -Selection @{ extensionId = 'guid-none' })
        }
    }
    Assert (($blockScope.Blocks -join ',') -eq '100..150,200..299,300..349') 'Blocks must cover every ID of every app range, in order, and nothing else.'
    Assert ($blockScope.Ranged.Count -eq 0 -and $blockScope.Unknown.Count -eq 0) 'A caller range or an unknown app falls back to the whole-list read.'
    $originalGetTests = ${function:Get-Tests}
    $script:blockCalls = @()
    function Get-Tests { param($testCodeunitRange, [switch] $ignoreGroups, $disabledTests, $extensionId, $clientContext, $testPage, $testSuite, $testCodeunit, $requiredTestIsolation, $testType, $testRunnerCodeunitId, $connectFromHost)
        $script:blockCalls += $testCodeunitRange
        if ($testCodeunitRange -eq '300..349') { throw 'ClientSession State is InError (Wait time 0 seconds)' }
        '[{"Id":"' + ($testCodeunitRange -replace '\..*$', '') + '","Name":"Block ' + $testCodeunitRange + '","Tests":["T1"]}]' }
    $global:BifrostTestListTrace = $null
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'blocks.json'; New-Progress $env:BIFROST_TEST_PROGRESS
    $blockFailure = ''
    $blockSelection = @{ disabledTests = @(); extensionId = 'guid-test' }
    function Get-BifrostTestListBlocks { param($Selection) return @('100..150', '200..299', '300..349') }
    try { Initialize-BifrostTestProgress -Selection $blockSelection | Out-Null } catch { $blockFailure = $_.Exception.Message }
    Assert ($blockFailure -like 'BifrostTestListLoad:*' -and ($script:blockCalls -join ',') -eq '100..150,200..299,300..349') 'A failed block must fail the read as a test-list transport error, never drop a block.'
    Assert (@($global:BifrostTestListTrace | Where-Object { $_.event -eq 'ListFailed' }).Count -eq 1 -and @($global:BifrostTestListTrace | Where-Object { $_.event -eq 'BlockDone' }).Count -eq 2) 'The trace must show which block finished and which failed.'
    $script:blockCalls = @()
    function Get-Tests { param($testCodeunitRange, [switch] $ignoreGroups, $disabledTests, $extensionId, $clientContext, $testPage, $testSuite, $testCodeunit, $requiredTestIsolation, $testType, $testRunnerCodeunitId, $connectFromHost)
        $script:blockCalls += $testCodeunitRange
        '[{"Id":"' + ($testCodeunitRange -replace '\..*$', '') + '","Name":"Block ' + $testCodeunitRange + '","Tests":["T1"]}]' }
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'blocks-ok.json'; New-Progress $env:BIFROST_TEST_PROGRESS
    $merged = Initialize-BifrostTestProgress -Selection $blockSelection
    Assert ((@($merged.Inventory.Id) -join ',') -eq '100,200,300') 'Every block must be merged into the inventory.'
    Remove-Item Function:Get-BifrostTestListBlocks
    . (Join-Path $PSScriptRoot 'ClientServicesResume.ps1')
    Set-Item -Path Function:Get-Tests -Value $originalGetTests
    $global:BifrostTestListTrace = $null
    function Get-Tests { throw 'ClientSession State is InError (Wait time 0 seconds)' }
    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'list-load.json'
    New-Progress $env:BIFROST_TEST_PROGRESS
    $wrapped = ''
    try { Initialize-BifrostTestProgress -Selection @{ disabledTests = @() } | Out-Null }
    catch { $wrapped = $_.Exception.Message }
    Assert ($wrapped -eq 'BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)') 'A test-list transport failure must keep a token the helper cannot strip.'
    function Get-Tests { throw 'Bifrost: cannot prove the methods of a selected codeunit; refusing incomplete inventory.' }
    $plain = ''
    try { Initialize-BifrostTestProgress -Selection @{ disabledTests = @() } | Out-Null }
    catch { $plain = $_.Exception.Message }
    Assert ($plain -eq 'Bifrost: cannot prove the methods of a selected codeunit; refusing incomplete inventory.') 'An inventory refusal is not a test-list transport retry.'
    Set-Item -Path Function:Get-Tests -Value $originalGetTests

    $env:BIFROST_TEST_PROGRESS = Join-Path $temp 'list-decision.json'
    New-Progress $env:BIFROST_TEST_PROGRESS
    $listDecision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord ([Management.Automation.ErrorRecord]::new([Exception]::new('BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)'), 'Transport', 'NotSpecified', $null)) -Parameters @{ JUnitResultFileName = (Join-Path $temp 'list-missing.xml') } -ProgressPath $env:BIFROST_TEST_PROGRESS
    Assert ($listDecision.Decision -eq 'Retry' -and $listDecision.Reason -eq 'TestListLoad') 'The test-list token retries even when no result file exists yet.'
    $phase = Get-Content $env:BIFROST_TEST_PROGRESS -Raw | ConvertFrom-Json
    $phase.RecordedFailure = $true
    Save-BifrostTestProgress $phase $env:BIFROST_TEST_PROGRESS
    $blocked = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord ([Management.Automation.ErrorRecord]::new([Exception]::new('BifrostTestListLoad: ClientSession State is InError (Wait time 0 seconds)'), 'Transport', 'NotSpecified', $null)) -Parameters @{ JUnitResultFileName = (Join-Path $temp 'list-missing.xml') } -ProgressPath $env:BIFROST_TEST_PROGRESS
    Assert ($blocked.Decision -eq 'Fail' -and $blocked.Reason -eq 'RecordedFailure') 'A journaled AL failure still defeats a test-list token.'

    # #1977 (AC3): a list drop in block 300..349. A transient drop resumes at that block in a
    # fresh session; a persistent drop uses up two retries, writes one failed testcase in both
    # formats (earlier test apps kept) and still fails the job. Event log snapshot per drop.
    & {
        $priorBuildMode = $env:_buildMode; $priorContainer = $env:BIFROST_CONTAINER_ID
        $env:_buildMode = 'Test'; $env:BIFROST_CONTAINER_ID = 'c1977'
        function Get-BifrostTestListBlocks { param($Selection) return @('100..150', '200..299', '300..349') }
        function Save-BifrostContainerEventLog { param([string] $Base, [string] $Label) $script:dropLabels += $Label; return [ordered]@{ label = $Label; captured = $false } }
        function Write-BifrostTestDiagnostics { param([Hashtable] $Parameters, $Receipt, [string] $Reason) $script:dropReceipts += [pscustomobject]@{ Reason = $Reason; Block = $Receipt['block'] } }
        function Get-Tests {
            param($testCodeunitRange, [switch] $ignoreGroups, $disabledTests, $extensionId, $clientContext, $testPage, $testSuite, $testCodeunit, $requiredTestIsolation, $testType, $testRunnerCodeunitId, $connectFromHost)
            $script:listCalls += "$($script:calls):$testCodeunitRange"
            if ($testCodeunitRange -eq '300..349' -and $script:calls -le $script:failingSessions) { throw 'ClientSession State is InError (Wait time 0 seconds)' }
            $bounds = $testCodeunitRange -split '\.\.'
            ConvertTo-Json -InputObject @($script:inventory | Where-Object { [int]$_.Id -ge [int]$bounds[0] -and [int]$_.Id -le [int]$bounds[1] }) -Depth 10
        }
        function Enable-BifrostTestProgressAdapter {
            param([Hashtable] $Parameters, [switch] $UnrangedInventory)
            $path = Join-Path $temp 'list1977-adapter.ps1'; Set-Content $path 'patched'
            $progressPath = Join-Path $temp ('list1977-' + [guid]::NewGuid().ToString('n') + '.json'); New-Progress $progressPath
            # Like the real adapter: the earlier test app's result counts are snapshotted first.
            $journal = Get-Content $progressPath -Raw | ConvertFrom-Json
            $journal.PriorTestCounts = @{ XUnitResultFileName = 1; JUnitResultFileName = 1 }
            Save-BifrostTestProgress $journal $progressPath
            [pscustomobject]@{ Path = $path; OriginalBytes = [Text.Encoding]::UTF8.GetBytes('original'); ProgressPath = $progressPath }
        }
        function Run-TestsInBcContainer {
            param($JUnitResultFileName, $XUnitResultFileName, $renewClientContextBetweenTests, $interactionTimeout,
                $testCodeunitRange, $AppendToXUnitResultFile, $AppendToJUnitResultFile)
            $script:calls++
            $script:progress = Initialize-BifrostTestProgress -Selection @{ disabledTests = @(); extensionId = 'guid-test' }
            $script:xdoc = [xml](Get-Content $XUnitResultFileName -Raw); $script:jdoc = [xml](Get-Content $JUnitResultFileName -Raw)
            $script:xpath = $XUnitResultFileName; $script:jpath = $JUnitResultFileName
            Start-BifrostTestExecution -Progress $script:progress -XUnitDoc $script:xdoc -XUnitPath $script:xpath -JUnitDoc $script:jdoc -JUnitPath $script:jpath
            foreach ($id in @('100', '200', '300')) { Add-Result (New-Result $id) }
        }
        foreach ($scenario in @('transient', 'persistent')) {
            $script:calls = 0; $script:sleeps = 0; $script:listCalls = @(); $script:dropLabels = @(); $script:dropReceipts = @()
            $script:failingSessions = $(if ($scenario -eq 'transient') { 1 } else { 99 })
            $xFile = Join-Path $temp "list1977-$scenario-x.xml"; $jFile = Join-Path $temp "list1977-$scenario-j.xml"
            # An earlier test app already wrote its results into the same files.
            Set-Content $xFile '<assemblies><assembly name="98000 Earlier App" total="1" passed="1" failed="0"><collection name="Earlier"><test name="E" method="E" result="Pass" /></collection></assembly></assemblies>'
            Set-Content $jFile '<testsuites><testsuite name="98000 Earlier App" tests="1" failures="0" skipped="0" time="0.1"><properties><property name="appName" value="Bifrost Tests" /><property name="extensionId" value="guid-test" /></properties><testcase name="E" /></testsuite></testsuites>'
            $parameters = @{ extensionId = 'guid-test'; XUnitResultFileName = $xFile; JUnitResultFileName = $jFile; AppendToXUnitResultFile = $true; AppendToJUnitResultFile = $true }
            $failure = ''
            try { Invoke-BifrostClientServicesOpenRetry -Parameters $parameters } catch { $failure = $_.Exception.Message }
            [xml]$junit = Get-Content $jFile -Raw; [xml]$xunit = Get-Content $xFile -Raw
            # Parsed the way AL-Go AnalyzeTests reads them: testsuites/testsuite and assemblies/assembly.
            $suites = @($junit.testsuites.testsuite); $assemblies = @($xunit.assemblies.assembly)
            $listSuite = @($suites | Where-Object { $_.name -eq 'Bifrost test list' })
            $listAssembly = @($assemblies | Where-Object { $_.name -eq 'Bifrost test list' })
            if ($scenario -eq 'transient') {
                Assert (-not $failure) ('A transient list drop must recover in a fresh session: ' + $failure)
                Assert ($script:calls -eq 2 -and $script:sleeps -eq 1) 'One transient drop costs exactly one fresh client session and one 30-second pause.'
                Assert (($script:listCalls -join ',') -eq '1:100..150,1:200..299,1:300..349,2:300..349') 'The fresh session resumes at the failed block; listed blocks are not read twice.'
                Assert ((@($script:progress.Inventory.Id) -join ',') -eq '100,200,300' -and @($script:progress.ListedBlocks).Count -eq 3) 'The resumed inventory has every codeunit exactly once.'
                Assert ($listSuite.Count -eq 0 -and $listAssembly.Count -eq 0 -and @($suites[0].testcase).Count -eq 1) 'A recovered list writes no failure testcase and keeps the earlier test app.'
                Assert (($script:dropLabels -join ',') -eq 'eventlog-list-drop-1' -and $script:dropReceipts[0].Block -eq '300..349') 'Each drop takes one event log snapshot tagged with its block.'
            }
            else {
                Assert ($failure -like 'BifrostTestListLoad:*ClientSession State is InError*') ('A used-up list budget still fails the job with the session error: ' + $failure)
                Assert ($script:calls -eq 3 -and $script:sleeps -eq 2) 'A persistent list drop uses exactly two fresh-session retries.'
                Assert (($script:listCalls -join ',') -eq '1:100..150,1:200..299,1:300..349,2:300..349,3:300..349') 'Every retry resumes at the failed block and never relists a listed block.'
                Assert (($script:dropLabels -join ',') -eq 'eventlog-list-drop-1,eventlog-list-drop-2,eventlog-list-drop-3,eventlog') 'An event log snapshot is taken at every drop, including the last, before the terminal event log.'
                Assert ($suites.Count -eq 1 -and $suites[0].name -eq '98000 Earlier App' -and $listSuite.Count -eq 0) 'JUnit preserves genuine earlier results without inventing unexecuted test cases.'
                Assert ($assemblies.Count -eq 1 -and $listAssembly.Count -eq 0) 'XUnit preserves genuine earlier results without inventing unexecuted test cases.'
                $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord ([Management.Automation.ErrorRecord]::new([Exception]::new('ClientSession State is InError'), 'Transport', 'NotSpecified', $null)) -Parameters @{ JUnitResultFileName = $jFile }
                Assert ($decision.Decision -eq 'Fail') 'The failure result is a recorded failure; nothing may retry past it.'
            }
        }
        $env:_buildMode = $priorBuildMode; $env:BIFROST_CONTAINER_ID = $priorContainer
    }

    Write-Host "ClientServices resume behavior passed: $script:assertions assertions; transport recovery, exact selection/counts, both XML formats, AL failures, unknown results, credentials, bounded exhaustion, source restoration and disabled policy."
}
finally {
    $env:BIFROST_TEST_PROGRESS = $priorProgress
    Remove-Item -LiteralPath $temp -Recurse -Force
}
