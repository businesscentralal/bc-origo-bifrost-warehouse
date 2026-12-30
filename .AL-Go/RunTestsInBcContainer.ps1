param(
    [Hashtable] $Parameters,
    [switch] $ExportFunctionsOnly
)

. (Join-Path (Split-Path -Parent $PSScriptRoot) 'tools/ClientServicesResume.ps1')

# Fail closed when a prior result file cannot prove that no AL test has started
# and that no AL failure was recorded. An unreadable file is UnknownResult.
# A missing file is UnknownResult too (run 38896838821): it is not proof of zero tests.
# The test-tool open may still retry, because that failure happens before a file exists.
function Get-BifrostClientServicesOpenRetryDecision {
    param(
        [Parameter(Mandatory = $true)]
        $ErrorRecord,
        [Parameter(Mandatory = $true)]
        [Hashtable] $Parameters,
        [string] $ProgressPath
    )
    Set-StrictMode -Version Latest
    $parts = [Collections.Generic.List[string]]::new()
    if ($null -ne $ErrorRecord.Exception) {
        if ($ErrorRecord.Exception.Message) { $parts.Add([string]$ErrorRecord.Exception.Message) }
        $inner = $ErrorRecord.Exception.InnerException
        while ($null -ne $inner) {
            if ($inner.Message) { $parts.Add([string]$inner.Message) }
            $inner = $inner.InnerException
        }
        if ($ErrorRecord.Exception.StackTrace) { $parts.Add([string]$ErrorRecord.Exception.StackTrace) }
    }
    # ErrorDetails is null on the ClientSession InError record from job 116873606241.
    # Reading .Message on that null under Set-StrictMode Latest masks the transport exception.
    $detailsMessage = $null
    if ($null -ne $ErrorRecord.ErrorDetails) {
        $detailsMessage = [string]$ErrorRecord.ErrorDetails.Message
    }
    if ($detailsMessage) { $parts.Add($detailsMessage) }
    if ($ErrorRecord.FullyQualifiedErrorId) { $parts.Add([string]$ErrorRecord.FullyQualifiedErrorId) }
    if ($ErrorRecord.ScriptStackTrace) { $parts.Add([string]$ErrorRecord.ScriptStackTrace) }
    if ($null -ne $ErrorRecord.InvocationInfo -and $ErrorRecord.InvocationInfo.PositionMessage) {
        $parts.Add([string]$ErrorRecord.InvocationInfo.PositionMessage)
    }
    $message = $parts -join ' '

    $sawResultPath = $false
    $unknownResult = $false
    $missingResult = $false
    $unreadableResult = $false
    $recordedFailure = $false
    $testsStarted = $false
    $openingTestTool = $false
    foreach ($resultName in @('XUnitResultFileName', 'JUnitResultFileName')) {
        if (-not $Parameters.ContainsKey($resultName)) { continue }
        $resultPath = [string]$Parameters[$resultName]
        if ([string]::IsNullOrWhiteSpace($resultPath)) { continue }
        $sawResultPath = $true
        if (-not (Test-Path -LiteralPath $resultPath -PathType Leaf)) {
            # Absence is not a zero-test result. Retry only when the failure is still the test-tool open.
            $missingResult = $true
            $unknownResult = $true
            continue
        }
        try {
            [xml] $resultXml = Get-Content -LiteralPath $resultPath -Raw
            if ($null -eq $resultXml.DocumentElement) {
                $unreadableResult = $true
                $unknownResult = $true
                continue
            }
            if (@($resultXml.SelectNodes('//*[local-name()="failure" or local-name()="error" or local-name()="skipped"] | //*[local-name()="test" and @result="Skip"]')).Count -gt 0) {
                $recordedFailure = $true
            }
            foreach ($attribute in @('failures', 'errors', 'failed', 'skipped')) {
                foreach ($node in @($resultXml.SelectNodes("//*[@$attribute]"))) {
                    if ([string]$node.GetAttribute($attribute) -match '^[0-9]+$' -and [int]$node.GetAttribute($attribute) -gt 0) {
                        $recordedFailure = $true
                    }
                }
            }
            if (@($resultXml.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count -gt 0) {
                $testsStarted = $true
            }
            foreach ($node in @($resultXml.SelectNodes('//*[@tests]'))) {
                $rawTests = [string]$node.GetAttribute('tests')
                if ($rawTests -match '^\d+$' -and [int]$rawTests -gt 0) { $testsStarted = $true }
            }
        }
        catch {
            # An unreadable result file is not proof that no AL failure was recorded.
            $unreadableResult = $true
            $unknownResult = $true
        }
    }
    if ($ProgressPath) {
        try {
            $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
            if ($progress.RecordedFailure) { $recordedFailure = $true }
            if ($progress.UnknownResult) { $unknownResult = $true; $unreadableResult = $true }
            # #1176 attempt 5: the helper loses Set-RunFalseOnDisabledTests from
            # its rethrown exception. Only the pinned adapter's explicit phase,
            # not a missing XML file or generic InError, proves this is pre-suite.
            $openingTestTool = $null -ne $progress.PSObject.Properties['Phase'] -and
                $progress.Phase -eq 'OpeningTestTool' -and @($progress.Completed).Count -eq 0 -and
                [int]$progress.Passed -eq 0
            if ($openingTestTool) {
                foreach ($resultName in @('XUnitResultFileName', 'JUnitResultFileName')) {
                    if (-not $Parameters[$resultName]) { continue }
                    $count = 0
                    if (Test-Path -LiteralPath $Parameters[$resultName] -PathType Leaf) {
                        [xml]$saved = Get-Content -LiteralPath $Parameters[$resultName] -Raw
                        $count = @($saved.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count
                    }
                    if ($count -ne [int]$progress.PriorTestCounts.$resultName) { $openingTestTool = $false; break }
                }
            }
        }
        catch { $unknownResult = $true; $unreadableResult = $true }
    }
    $zeroTestsProved = $sawResultPath -and -not $unknownResult -and -not $testsStarted
    $toolOpen = $message -match 'Cannot open page 130455' -or $message -match 'Set-ExtensionId'
    $transport = $message -match 'CommunicationError' -or $message -match 'An error occurred while sending the request'
    $clientSession = $message -match 'ClientSession State is InError'
    # A phase receipt only authorizes transport recovery, never credential,
    # validation, licensing or assertion failures during test-tool setup.
    if ($openingTestTool -and ($transport -or $clientSession)) { $toolOpen = $true }
    $resume = $null
    if ($ProgressPath -and -not $unknownResult -and -not $recordedFailure -and ($transport -or $clientSession)) {
        $resume = Get-BifrostRemainingTestRange -ProgressPath $ProgressPath
        if ($null -ne $resume) {
            foreach ($resultName in @('XUnitResultFileName', 'JUnitResultFileName')) {
                if (-not $Parameters[$resultName]) { continue }
                [xml] $saved = Get-Content -LiteralPath $Parameters[$resultName] -Raw
                $count = @($saved.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count
                if ($count -ne ($resume.PassedTests + [int]$resume.PriorTestCounts.$resultName)) {
                    $resume = $null; $unknownResult = $true; $unreadableResult = $true
                    break
                }
            }
        }
    }

    $reason = 'NotRetryable'
    $decision = 'Fail'
    # A missing file does not prove ZeroTests. Retry that case only when the test tool is opening.
    # An unreadable file stays fail-closed even for that open.
    $retryMissingOpen = $missingResult -and $toolOpen -and -not $unreadableResult
    # #1829: Get-Tests stamps this token before the helper strips the stack. It is the
    # test-list load, not a mid-suite drop and not the generic three-attempt open.
    if ($message -match 'BifrostTestListLoad') {
        if ($recordedFailure) {
            $reason = 'RecordedFailure'
        }
        elseif ($unreadableResult) {
            $reason = 'UnknownResult'
        }
        else {
            $decision = 'Retry'
            $reason = 'TestListLoad'
        }
    }
    elseif ($unknownResult -and -not $retryMissingOpen) {
        $reason = 'UnknownResult'
    }
    elseif ($recordedFailure) {
        $reason = 'RecordedFailure'
    }
    elseif ($null -ne $resume) {
        $decision = 'Resume'
        $reason = 'CompletedCodeunits'
    }
    elseif ($clientSession) {
        # A mid-suite drop requires the validated checkpoint handled above.
        # Retry only for the test-tool open, or when the result files prove zero tests started.
        if ($toolOpen -or $zeroTestsProved) {
            $decision = 'Retry'
            $reason = $(if ($toolOpen) { 'OpenScope' } else { 'ZeroTests' })
        }
        else {
            $reason = 'TestsStarted'
        }
    }
    elseif ($transport) {
        # A CommunicationError retries only while the failure is still the test-tool open.
        if ($toolOpen) {
            $decision = 'Retry'
            $reason = 'OpenScope'
        }
    }
    elseif ($toolOpen) {
        $decision = 'Retry'
        $reason = 'OpenScope'
    }

    [pscustomobject]@{
        Decision = $decision
        Reason = $reason
        Message = $message
        ZeroTestsProved = [bool]$zeroTestsProved
        TestsStarted = [bool]$testsStarted
        Resume = $resume
    }
}

# One recovery budget for opening, list loading and execution in the Test job (#209).
function New-BifrostRecoveryBudget {
    return @{ Limit = 2; Used = 0 }
}

function Invoke-BifrostClientServicesOpenRetry {
    param(
        [Parameter(Mandatory = $true)]
        [Hashtable] $Parameters,
        [Hashtable] $RecoveryBudget = (New-BifrostRecoveryBudget)
    )
    # Preserve the caller's interaction timeout and helper defaults (#420).
    # Retry selection and append flags belong to this invocation, not the next
    # test app if AL-Go reuses its parameter table.
    $Parameters = $Parameters.Clone()

    # Open retries remain available on every runner. The verified CompilerFolder
    # adapter additionally persists complete codeunits and resumes only the exact
    # remaining selection after a transport drop. No result file alone is a cursor.
    $attempts = 3
    # Initial sessions cost nothing; every replacement session consumes this budget.
    $adapter = $null
    $terminalError = $null
    $priorProgress = $env:BIFROST_TEST_PROGRESS
    try {
        $adapter = Enable-BifrostTestProgressAdapter -Parameters $Parameters
        $env:BIFROST_TEST_PROGRESS = $(if ($null -ne $adapter) { $adapter.ProgressPath })
        for ($attempt = 1; $attempt -le $attempts; $attempt++) {
            try {
                $runnerOutput = Run-TestsInBcContainer @Parameters
                # Ordinary AL failures or skips in a suite that ran to its end are a result, not a
                # runner fault: preserve the unsuccessful result and forbid further recovery.
                if ($null -ne $adapter -and
                    (Test-BifrostTestSuiteFinishedUnsuccessfully -ProgressPath $adapter.ProgressPath -Parameters $Parameters)) {
                    $RecoveryBudget.Limit = $RecoveryBudget.Used
                    return $false
                }
                $runnerOutput
                if ($null -ne $adapter) { Assert-BifrostTestProgressComplete -ProgressPath $adapter.ProgressPath -Parameters $Parameters }
                return
            }
            catch {
                $original = $_
                $decision = $null
                try {
                    $decision = Get-BifrostClientServicesOpenRetryDecision -ErrorRecord $original -Parameters $Parameters -ProgressPath $(if ($null -ne $adapter) { $adapter.ProgressPath })
                }
                catch {
                    throw $original
                }
                if ($null -ne $decision -and $decision.Decision -eq 'Resume') {
                    try {
                        Add-BifrostTestTransportDrop -ProgressPath $adapter.ProgressPath -Parameters $Parameters -Resume $decision.Resume -Attempt $attempt -WillRetry ($RecoveryBudget.Used -lt $RecoveryBudget.Limit)
                    }
                    catch { throw $original }
                }
                if ($null -ne $decision -and $decision.Reason -eq 'TestListLoad') {
                    $failedBlock = 'whole list'
                    $listedBlocks = 0
                    if ($null -ne $adapter) {
                        try {
                            $journal = Get-Content -LiteralPath $adapter.ProgressPath -Raw | ConvertFrom-Json
                            if ($null -ne $journal.PSObject.Properties['ListFailedBlock'] -and $journal.ListFailedBlock) { $failedBlock = [string]$journal.ListFailedBlock }
                            if ($null -ne $journal.PSObject.Properties['ListedBlocks']) { $listedBlocks = @($journal.ListedBlocks).Count }
                        }
                        catch { Write-Warning 'Bifrost: the test-list journal could not be read; the failed block is not known.' }
                    }
                    # #1882: the container is still alive here. Keep its event log from the moment
                    # of the drop, before a retry changes it. Bounded, read-only, never throws.
                    try {
                        $snapshotBase = Get-BifrostDiagnosticsBase -ResultPath $(if ($Parameters['JUnitResultFileName']) { $Parameters['JUnitResultFileName'] } else { $Parameters['XUnitResultFileName'] })
                        if ($env:_buildMode -eq 'Test' -and $env:BIFROST_CONTAINER_ID) {
                            $snapshot = Save-BifrostContainerEventLog -Base $snapshotBase -Label ('eventlog-list-drop-' + ($RecoveryBudget.Used + 1))
                            $snapshot.block = $failedBlock
                            $global:BifrostEventLogSnapshots = @($global:BifrostEventLogSnapshots) + $snapshot
                            Write-BifrostTestDiagnostics -Parameters $Parameters -Receipt $snapshot -Reason 'test-list-drop'
                        }
                    }
                    catch { Write-Warning 'Bifrost: list-drop event log could not be saved; the job continues.' }
                    if ($RecoveryBudget.Used -ge $RecoveryBudget.Limit) {
                        Write-Host "Bifrost: test list load failed at block $failedBlock in client session $attempt; the test job's retry budget ($($RecoveryBudget.Used) of $($RecoveryBudget.Limit) fresh sessions) is used up."
                        throw $original
                    }
                    $RecoveryBudget.Used++
                    Write-Host "Bifrost: test list load failed at block $failedBlock ($($decision.Message)). The client session died while reading the test repeater."
                    Write-Host "Waiting 30 seconds, then retrying the test list in a fresh client session (retry $($RecoveryBudget.Used) of $($RecoveryBudget.Limit) for this test job). $listedBlocks listed block(s) are kept; listing resumes at block $failedBlock. This does not rerun a failed test; no AL failure was recorded."
                    Start-Sleep -Seconds 30
                    continue
                }
                if ($null -eq $decision -or $decision.Decision -notin @('Retry', 'Resume') -or $RecoveryBudget.Used -ge $RecoveryBudget.Limit) {
                    if ($RecoveryBudget.Used -ge $RecoveryBudget.Limit) { Write-Host "Bifrost: recovery refused; job budget $($RecoveryBudget.Used) of $($RecoveryBudget.Limit), or an earlier AL failure." }
                    throw $original
                }
                # Charge before starting a replacement session, including a failed open.
                $RecoveryBudget.Used++
                if ($decision.Decision -eq 'Resume') {
                    $Parameters.testCodeunitRange = $decision.Resume.Range
                    if ($Parameters['XUnitResultFileName']) { $Parameters.AppendToXUnitResultFile = $true }
                    if ($Parameters['JUnitResultFileName']) { $Parameters.AppendToJUnitResultFile = $true }
                    Write-Host "Bifrost ClientServices drop (attempt $attempt of $attempts): $($decision.Message)"
                    Write-Host "Reconnecting in 20 seconds; retained $($decision.Resume.CompletedCodeunits) codeunits / $($decision.Resume.PassedTests) passed tests; resuming $($decision.Resume.RemainingCodeunits) codeunits / $($decision.Resume.RemainingTests) tests from the first uncommitted codeunit."
                }
                else {
                    Write-Host "Run-TestsInBcContainer could not open the test tool (attempt $attempt of $attempts): $($decision.Message)"
                    Write-Host "Retrying in 20 seconds. This does not rerun a failed test; no AL failure was recorded and no test had started."
                }
                Start-Sleep -Seconds 20
            }
        }
    }
    catch {
        $terminalError = $_
        Write-BifrostRecoveryPosition -ProgressPath $(if ($null -ne $adapter) { $adapter.ProgressPath })
        try { Save-BifrostTestFailureDiagnostics -Parameters $Parameters }
        catch { Write-Warning 'Bifrost: failure diagnostics could not be saved; original test error retained.' }
        throw $terminalError
    }
    finally {
        $env:BIFROST_TEST_PROGRESS = $priorProgress
        if ($null -ne $adapter) {
            $cleanupError = $null
            try { [IO.File]::WriteAllBytes($adapter.Path, $adapter.OriginalBytes) }
            catch { $cleanupError = $_ }
            try {
                # Preserve progress beside the test results even on terminal failure.
                $resultPath = $(if ($Parameters['JUnitResultFileName']) { $Parameters['JUnitResultFileName'] } else { $Parameters['XUnitResultFileName'] })
                Move-Item -LiteralPath $adapter.ProgressPath -Destination ((Get-BifrostDiagnosticsBase -ResultPath $resultPath) + '.progress.json') -Force
            }
            catch { if ($null -eq $cleanupError) { $cleanupError = $_ } }
            if ($null -ne $cleanupError) {
                if ($null -eq $terminalError) { throw $cleanupError }
                Write-Warning "Bifrost test-progress cleanup failed; original runner error retained. Progress path: $($adapter.ProgressPath). $($cleanupError.Exception.Message)"
            }
        }
    }
}

# AL-Go may invoke the hook for several test apps in the same Test job. Keep one
# budget in that host process; never reset it when a fresh session or app starts.
# Each invocation runs one pass with the caller's original parameters and timeout.
if (-not $ExportFunctionsOnly) {
    if (-not (Test-Path variable:global:BifrostWarehouseRecoveryBudget)) {
        $global:BifrostWarehouseRecoveryBudget = New-BifrostRecoveryBudget
    }
    try {
        Invoke-BifrostClientServicesOpenRetry -Parameters $Parameters -RecoveryBudget $global:BifrostWarehouseRecoveryBudget
    }
    catch {
        $global:BifrostWarehouseRecoveryBudget.Limit = $global:BifrostWarehouseRecoveryBudget.Used
        throw
    }
}
