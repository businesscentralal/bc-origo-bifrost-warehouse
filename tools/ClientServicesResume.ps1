# Durable progress for the BcContainerHelper 6.1.21 fast test runner (#1198).
# Only the host/CompilerFolder path is adapted; container-side and filtered runners
# keep the existing fail-closed open retry. This file is also loaded by the copied
# PsTestFunctions.ps1, in the same host process as the AL-Go hook.

# #1882: diagnostics state shared by the host hook and the copied runner (same process).
if (-not (Test-Path -LiteralPath variable:global:BifrostTestListTrace)) { $global:BifrostTestListTrace = [Collections.Generic.List[object]]::new() }
if (-not (Test-Path -LiteralPath variable:global:BifrostEventLogSnapshots)) { $global:BifrostEventLogSnapshots = @() }

function Save-BifrostTestProgress {
    param($Progress, [string] $Path)
    $temporary = "$Path.tmp"
    $Progress | ConvertTo-Json -Depth 20 | Set-Content -LiteralPath $temporary -Encoding utf8
    Move-Item -LiteralPath $temporary -Destination $Path -Force
}

function Wait-BifrostTestListReady {
    param(
        $ClientContext,
        $Repeater,
        [int] $TimeoutSeconds = 180,
        [int] $SettleSeconds = 2
    )
    # Readiness is a live client-services fact, not the Alpaca container-log line.
    # Run 48581534317 opened the session and then died in ScrollRepeater while the
    # test repeater was still filling (CommunicationError, Wait time 0 seconds).
    # Two identical non-empty viewports after a successful Refresh mean the list
    # has stopped changing and is safe to walk. This function does not scroll.
    if ($null -eq $ClientContext -or $null -eq $Repeater) {
        throw 'Bifrost: test list readiness requires the open client session and test repeater.'
    }
    $deadline = [DateTime]::UtcNow.AddSeconds($TimeoutSeconds)
    $previous = $null
    while ($true) {
        $state = [string]$ClientContext.clientSession.State
        if ($state -in @('InError', 'TimedOut', 'Closed', 'Uninitialized')) {
            Add-BifrostTestListTrace 'SessionState' $state
            throw "Bifrost: client session is $state before the test list is ready."
        }
        if ($state -ne 'Ready') {
            if ([DateTime]::UtcNow -gt $deadline) {
                throw "Bifrost: client session stayed $state and the test list was not ready after $TimeoutSeconds seconds."
            }
            Start-Sleep -Milliseconds 200
            continue
        }
        $ClientContext.Refresh($Repeater)
        $view = $Repeater.DefaultViewport
        $count = 0
        if ($null -ne $view) { $count = @($view).Count }
        $signature = '{0}:{1}' -f [int]$Repeater.Offset, $count
        if ($count -gt 0 -and $signature -eq $previous) {
            Write-Host "Bifrost: test list ready (repeater $signature, session Ready)."
            Add-BifrostTestListTrace 'ListReady' "repeater $signature, session Ready"
            return
        }
        $previous = $signature
        if ([DateTime]::UtcNow -gt $deadline) {
            throw "Bifrost: test list was not ready after $TimeoutSeconds seconds (repeater $signature never stabilized with rows)."
        }
        Start-Sleep -Seconds $SettleSeconds
    }
}

function Get-BifrostTestListBlocks {
    param([Hashtable] $Selection, [int] $BlockSize = 100)
    # Codeunit-ID blocks inside the ID ranges of the selected test app, or nothing
    # when the selection already carries a range or the app cannot be identified
    # (then the caller reads the whole list as before). Blocks are a read strategy
    # only; they never exclude a codeunit, because every ID of every range is covered.
    if ($Selection['testCodeunitRange'] -or ($Selection['testCodeunit'] -and [string]$Selection['testCodeunit'] -ne '*')) { return @() }
    $root = Split-Path -Parent $PSScriptRoot
    $apps = @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $manifest = Join-Path $_.FullName 'app.json'
        if (Test-Path -LiteralPath $manifest -PathType Leaf) { Get-Content -LiteralPath $manifest -Raw | ConvertFrom-Json }
    } | Where-Object { $null -ne $_ -and [string]$_.id -eq [string]$Selection['extensionId'] })
    if ($apps.Count -ne 1 -or -not @($apps[0].idRanges).Count) { return @() }
    $blocks = [Collections.Generic.List[string]]::new()
    foreach ($range in @($apps[0].idRanges | Sort-Object { [int64]$_.from })) {
        for ($start = [int64]$range.from; $start -le [int64]$range.to; $start += $BlockSize) {
            $end = [Math]::Min($start + $BlockSize - 1, [int64]$range.to)
            $blocks.Add("$start..$end")
        }
    }
    return @($blocks)
}

function Initialize-BifrostTestProgress {
    param([Hashtable] $Selection)
    $path = $env:BIFROST_TEST_PROGRESS
    if (-not $path) { return $null }
    $progress = Get-Content -LiteralPath $path -Raw | ConvertFrom-Json
    if ($progress.Initialized) { return $progress }

    # Query the actual selected suite, including its existing disabledTests policy.
    # A broad numeric range guessed from app.json could pull in another extension.
    # The helper rethrows only Exception.Message, so the test-list token has to live there.
    # #1882: the session died while one call walked the whole list. Read it one
    # bounded codeunit-ID block at a time when the test app's ID ranges are known.
    # Every block is read and the blocks are merged; a failed block fails the read.
    # #1977: each listed block is kept in the journal at once. A fresh client session
    # after a drop resumes at the block that failed; listed blocks are not read twice.
    foreach ($name in @('ListedBlocks', 'ListedInventory')) {
        if ($null -eq $progress.PSObject.Properties[$name]) { $progress | Add-Member -NotePropertyName $name -NotePropertyValue @() }
    }
    if ($null -eq $progress.PSObject.Properties['ListFailedBlock']) { $progress | Add-Member -NotePropertyName ListFailedBlock -NotePropertyValue $null }
    $currentBlock = 'whole list'
    try {
        $blocks = @(Get-BifrostTestListBlocks -Selection $Selection)
        if ($blocks.Count -eq 0) {
            Add-BifrostTestListTrace 'ListRead' 'whole list in one call'
            $inventory = @(Get-Tests @Selection -ignoreGroups | ConvertFrom-Json)
        }
        else {
            foreach ($block in $blocks) {
                if ($block -in @($progress.ListedBlocks)) {
                    Add-BifrostTestListTrace 'BlockKept' $block
                    continue
                }
                $currentBlock = $block
                Add-BifrostTestListTrace 'BlockStart' $block
                $blockSelection = $Selection.Clone()
                $blockSelection.testCodeunitRange = $block
                $blockJson = Get-Tests @blockSelection -ignoreGroups
                $blockUnits = @()
                if ($blockJson) { $blockUnits = @($blockJson | ConvertFrom-Json) }
                $progress.ListedInventory = @(@($progress.ListedInventory) + $blockUnits)
                $progress.ListedBlocks = @(@($progress.ListedBlocks) + $block)
                $progress.ListFailedBlock = $null
                Save-BifrostTestProgress -Progress $progress -Path $path
                Add-BifrostTestListTrace 'BlockDone' $block
            }
            $inventory = @($progress.ListedInventory)
        }
    }
    catch {
        $listMessage = [string]$_.Exception.Message
        Add-BifrostTestListTrace 'ListFailed' ("block $currentBlock`: " + ($listMessage -replace '\s+', ' '))
        try {
            $progress.ListFailedBlock = $currentBlock
            Save-BifrostTestProgress -Progress $progress -Path $path
        }
        catch { Write-Warning 'Bifrost: the failed list block could not be saved in the journal.' }
        $listTransport = $listMessage -match 'ClientSession State is InError' -or
            $listMessage -match 'CommunicationError' -or
            $listMessage -match 'An error occurred while sending the request' -or
            $listMessage -match 'Bifrost: test list' -or
            $listMessage -match 'Bifrost: client session'
        if (-not $listTransport) { throw }
        throw "BifrostTestListLoad: $listMessage"
    }
    # Get-Tests in 6.1.21 reads the Run control's StringValue as a PowerShell
    # boolean. Apply only the caller's existing disabled-method policy explicitly;
    # this adds no exclusions and does not change the runner's disabledTests input.
    $selected = @()
    foreach ($unit in $inventory) {
        $methods = @($unit.Tests)
        $explicitlyDisabled = $false
        foreach ($disabled in @($Selection.disabledTests)) {
            if ([string]$unit.Name -eq [string]$disabled.codeunitName) {
                if ('*' -in @($disabled.method)) { $explicitlyDisabled = $true }
                $methods = @($methods | Where-Object { $_ -notin @($disabled.method) -and '*' -notin @($disabled.method) })
            }
        }
        if (-not $methods.Count -and -not $explicitlyDisabled) {
            throw 'Bifrost: cannot prove the methods of a selected codeunit; refusing incomplete inventory.'
        }
        if ($methods.Count) {
            $selected += [pscustomobject]@{ Id = [string]$unit.Id; Name = [string]$unit.Name; Tests = $methods }
        }
    }
    $inventory = $selected
    if (-not $inventory.Count) { throw 'Bifrost: cannot checkpoint an empty test inventory.' }
    $ids = @{}
    foreach ($unit in $inventory) {
        if ([string]$unit.Id -notmatch '^[1-9][0-9]*$' -or $ids.ContainsKey([string]$unit.Id)) {
            throw 'Bifrost: invalid or duplicate codeunit in the selected test inventory.'
        }
        $ids[[string]$unit.Id] = $true
        if (-not @($unit.Tests).Count -or @($unit.Tests | Select-Object -Unique).Count -ne @($unit.Tests).Count) {
            throw 'Bifrost: selected codeunit has no tests or duplicate method names.'
        }
    }
    $progress.Inventory = $inventory
    $progress.Initialized = $true
    Save-BifrostTestProgress -Progress $progress -Path $path
    return $progress
}

function Start-BifrostTestExecution {
    param($Progress, $XUnitDoc, [string] $XUnitPath, $JUnitDoc, [string] $JUnitPath)
    if ($null -eq $Progress) { return }
    # Inventory is read before the runner opens its own form. Leave the opening
    # phase only after that setup, before any RunNextTest can reach AL tests.
    # Persist the empty/current aggregate before the first request too. A valid
    # running checkpoint can recover an interrupted first codeunit, without
    # treating a missing result file as proof that no tests ran.
    if ($XUnitPath) { $XUnitDoc.Save($XUnitPath) }
    if ($JUnitPath) { $JUnitDoc.Save($JUnitPath) }
    $Progress | Add-Member -NotePropertyName Phase -NotePropertyValue 'RunningTests' -Force
    Save-BifrostTestProgress -Progress $Progress -Path $env:BIFROST_TEST_PROGRESS
}

function Save-BifrostObservedTestFailure {
    param($Progress, $Result)
    if ($null -eq $Progress) { return }
    # Latch a received AL failure before the helper formats output or queries
    # remote process statistics. A subsequent transport exception cannot erase it.
    $Progress | Add-Member -NotePropertyName InFlight -NotePropertyValue ([string]$Result.codeUnit) -Force
    Save-BifrostTestProgress -Progress $Progress -Path $env:BIFROST_TEST_PROGRESS
    $tests = @()
    if ($null -ne $Result.PSObject.Properties['testResults']) { $tests = @($Result.testResults) }
    if ([int]$Result.result -eq 1 -or @($tests | Where-Object { [int]$_.result -eq 1 }).Count -gt 0) {
        $Progress.RecordedFailure = $true
        Save-BifrostTestProgress -Progress $Progress -Path $env:BIFROST_TEST_PROGRESS
    }
}

function Get-BifrostUnsuccessfulCodeunits {
    param($Progress)
    if ($null -eq $Progress.PSObject.Properties['Unsuccessful']) { return }
    $Progress.Unsuccessful | Where-Object { $_ } | ForEach-Object { [string]$_ }
}

function Complete-BifrostTestCodeunit {
    param($Progress, $Result, $XUnitDoc, [string] $XUnitPath, $JUnitDoc, [string] $JUnitPath)
    if ($null -eq $Progress) { return }
    $id = [string]$Result.codeUnit
    $units = @($Progress.Inventory | Where-Object { [string]$_.Id -eq $id })
    $tests = @($Result.testResults)
    $methods = @($tests | ForEach-Object { [string]$_.method })
    $expected = @()
    if ($units.Count -eq 1) { $expected = @($units[0].Tests) }
    # Only an exact, complete successful codeunit is resumable. A received failure
    # or an unfamiliar/partial result can never become a successful retry.
    $failure = [int]$Result.result -eq 1 -or @($tests | Where-Object { [int]$_.result -eq 1 }).Count -gt 0
    $unsuccessful = @(Get-BifrostUnsuccessfulCodeunits -Progress $Progress)
    $exact = $units.Count -eq 1 -and $expected.Count -gt 0 -and
        $methods.Count -eq $expected.Count -and @($methods | Select-Object -Unique).Count -eq $methods.Count -and
        @(Compare-Object $expected $methods).Count -eq 0 -and $id -notin @($Progress.Completed) -and $id -notin $unsuccessful
    $complete = $exact -and [int]$Result.result -eq 2 -and @($tests | Where-Object { [int]$_.result -ne 2 }).Count -eq 0
    # #420: a codeunit that ran to its end with failed (1) or skipped (3) tests is a known,
    # unsuccessful result. It bars recovery, but it is not an incomplete run. A codeunit
    # failure without a failed method, or any other outcome, stays unknown.
    $failedTests = @($tests | Where-Object { [int]$_.result -eq 1 }).Count
    $skippedTests = @($tests | Where-Object { [int]$_.result -eq 3 }).Count
    $finished = $exact -and -not $complete -and ($failedTests + $skippedTests) -gt 0 -and
        @($tests | Where-Object { [int]$_.result -notin @(1, 2, 3) }).Count -eq 0 -and
        [int]$Result.result -in @(1, 2, 3) -and ([int]$Result.result -ne 1 -or $failedTests -gt 0)
    if ($failure -or $finished) { $Progress.RecordedFailure = $true }
    if (-not $complete -and -not $finished) { $Progress.UnknownResult = $true }

    # Save the runner's actual XML before advancing the journal. If persistence
    # fails, no new cursor is committed and the original I/O failure is terminal.
    if ($XUnitPath) { $XUnitDoc.Save($XUnitPath) }
    if ($JUnitPath) { $JUnitDoc.Save($JUnitPath) }
    if ($complete) {
        $Progress | Add-Member -NotePropertyName InFlight -NotePropertyValue $null -Force
        $Progress.Completed = @($Progress.Completed) + $id
        $Progress.Passed = [int]$Progress.Passed + $tests.Count
    }
    elseif ($finished) {
        $Progress | Add-Member -NotePropertyName InFlight -NotePropertyValue $null -Force
        $Progress | Add-Member -NotePropertyName Unsuccessful -NotePropertyValue @($unsuccessful + $id) -Force
    }
    Save-BifrostTestProgress -Progress $Progress -Path $env:BIFROST_TEST_PROGRESS
}

function Get-BifrostRemainingTestRange {
    param([string] $ProgressPath)
    $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
    if (-not $progress.Initialized -or $progress.RecordedFailure -or $progress.UnknownResult -or
        $null -eq $progress.PSObject.Properties['Phase'] -or $progress.Phase -ne 'RunningTests') { return $null }
    $remaining = @($progress.Inventory | Where-Object { [string]$_.Id -notin @($progress.Completed) })
    if (-not $remaining.Count) { return $null }
    [pscustomobject]@{
        Range = (@($remaining | ForEach-Object { [string]$_.Id }) -join '|')
        CompletedCodeunits = @($progress.Completed).Count
        PassedTests = [int]$progress.Passed
        PriorTestCounts = $progress.PriorTestCounts
        RemainingCodeunits = $remaining.Count
        RemainingTests = (@($remaining | ForEach-Object { @($_.Tests).Count }) | Measure-Object -Sum).Sum
    }
}

function Test-BifrostTestSuiteFinishedUnsuccessfully {
    param([string] $ProgressPath, [Hashtable] $Parameters)
    # #420: true only when every selected codeunit ran to its end and the saved results hold
    # each selected test, with failed or skipped tests among them. The suite did not pass, but
    # nothing is missing, so the next isolation group must still run. Everything else is false
    # and is left to Assert-BifrostTestProgressComplete, which fails closed.
    $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
    $unsuccessful = @(Get-BifrostUnsuccessfulCodeunits -Progress $progress)
    if (-not $progress.Initialized -or $progress.UnknownResult -or -not $unsuccessful.Count) { return $false }
    $executed = @(@($progress.Completed) + $unsuccessful)
    if ($executed.Count -ne @($progress.Inventory).Count -or
        @($progress.Inventory | Where-Object { [string]$_.Id -notin $executed }).Count) { return $false }
    $selectedTests = (@($progress.Inventory | ForEach-Object { @($_.Tests).Count }) | Measure-Object -Sum).Sum
    foreach ($name in @('XUnitResultFileName', 'JUnitResultFileName')) {
        if (-not $Parameters[$name]) { continue }
        [xml]$xml = Get-Content -LiteralPath $Parameters[$name] -Raw
        if (@($xml.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count -ne ($selectedTests + [int]$progress.PriorTestCounts.$name)) { return $false }
        if (-not @($xml.SelectNodes('//*[local-name()="test" and @result!="Pass"] | //*[local-name()="failure" or local-name()="error" or local-name()="skipped"]')).Count) { return $false }
    }
    Write-Host "Bifrost: all $($executed.Count) selected codeunits ran to their end; failed or skipped tests in codeunit(s) $($unsuccessful -join ', '). Not a pass; no recovery."
    return $true
}

function Assert-BifrostTestProgressComplete {
    param([string] $ProgressPath, [Hashtable] $Parameters)
    $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
    if (-not $progress.Initialized -or $progress.RecordedFailure -or $progress.UnknownResult -or
        @($progress.Completed).Count -ne @($progress.Inventory).Count) {
        throw 'Bifrost: selected suite did not complete successfully; partial results are not a full-suite pass.'
    }
    foreach ($name in @('XUnitResultFileName', 'JUnitResultFileName')) {
        if ($null -eq $Parameters -or -not $Parameters[$name]) { continue }
        [xml]$xml = Get-Content -LiteralPath $Parameters[$name] -Raw
        $expectedCount = [int]$progress.Passed + [int]$progress.PriorTestCounts.$name
        $unsuccessful = @($xml.SelectNodes('//*[local-name()="test" and @result!="Pass"] | //*[local-name()="failure" or local-name()="error" or local-name()="skipped"]')).Count -gt 0
        foreach ($attribute in @('failures', 'errors', 'failed', 'skipped')) {
            foreach ($node in @($xml.SelectNodes("//*[@$attribute]"))) {
                if ([string]$node.GetAttribute($attribute) -match '^[0-9]+$' -and [int]$node.GetAttribute($attribute) -gt 0) { $unsuccessful = $true }
            }
        }
        if (@($xml.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count -ne $expectedCount -or
            $unsuccessful) {
            throw 'Bifrost: final test results disagree with completed progress; refusing a full-suite pass.'
        }
    }
    Write-Host "Bifrost completed $(@($progress.Completed).Count) selected codeunits / $($progress.Passed) passed tests."
}

function Add-BifrostTestTransportDrop {
    param([string] $ProgressPath, [Hashtable] $Parameters, $Resume, [int] $Attempt, [bool] $WillRetry)
    $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
    $position = Get-BifrostRecoveryPosition -Progress $progress
    $drop = [pscustomobject]@{
        At = [datetime]::UtcNow.ToString('o'); Attempt = $Attempt; WillRetry = $WillRetry
        Position = $position
        CompletedCodeunits = $Resume.CompletedCodeunits; PassedTests = $Resume.PassedTests
        RemainingCodeunits = $Resume.RemainingCodeunits; RemainingTests = $Resume.RemainingTests
    }
    $progress.Drops = @($progress.Drops) + $drop
    Save-BifrostTestProgress $progress $ProgressPath
    $summary = "Bifrost ClientServices transport drop: $position; attempt=$Attempt retry=$WillRetry completedCodeunits=$($drop.CompletedCodeunits) passedTests=$($drop.PassedTests) remainingCodeunits=$($drop.RemainingCodeunits) remainingTests=$($drop.RemainingTests)"
    Write-Host $summary
    foreach ($name in @('XUnitResultFileName', 'JUnitResultFileName')) {
        if (-not $Parameters[$name]) { continue }
        [xml]$xml = Get-Content -LiteralPath $Parameters[$name] -Raw
        $xml.DocumentElement.AppendChild($xml.CreateComment($summary)) | Out-Null
        $xml.Save([string]$Parameters[$name])
    }
}

function Get-BifrostDiagnosticsBase {
    param([Parameter(Mandatory = $true)][string] $ResultPath)
    # #1882: run 49330961512 saved its marker beside the result file in the workspace
    # root, but the workflow uploads only .buildartifacts/TestResults.xml*. Every
    # diagnostics file therefore lives in .buildartifacts and keeps the TestResults.xml.
    # prefix, so the present upload step takes it without a workflow change.
    $full = [IO.Path]::GetFullPath($ResultPath)
    $directory = Join-Path (Split-Path -Parent $full) '.buildartifacts'
    [IO.Directory]::CreateDirectory($directory) | Out-Null
    return (Join-Path $directory (Split-Path -Leaf $full))
}

function Add-BifrostTestListTrace {
    param([string] $Event, [string] $Detail = '')
    # Timestamped client-side facts for the diagnostics file (no secrets, no row data).
    if ($null -eq $global:BifrostTestListTrace) { $global:BifrostTestListTrace = [Collections.Generic.List[object]]::new() }
    if ($global:BifrostTestListTrace.Count -ge 200) { return }
    $global:BifrostTestListTrace.Add([ordered]@{ at = [datetime]::UtcNow.ToString('o'); event = $Event; detail = $Detail })
}

function Save-BifrostContainerEventLog {
    param([string] $Base, [string] $Label = 'eventlog')
    # A read-only download while this job's verified shared container still exists.
    # Returns the receipt fields; never throws and never echoes the bearer token.
    $file = $Base + '.' + $Label + '.evtx'
    $receipt = [ordered]@{ label = $Label; at = [datetime]::UtcNow.ToString('o'); captured = $false; file = [IO.Path]::GetFileName($file) }
    try {
        if ($env:BIFROST_CONTAINER_ID -notmatch '^[a-zA-Z0-9-]+$' -or -not $env:_token -or
            -not $env:ALPACA_BACKEND_URL -or ([uri]$env:ALPACA_BACKEND_URL).Scheme -ne 'https') {
            $receipt.missing = @(@('BIFROST_CONTAINER_ID', '_token', 'ALPACA_BACKEND_URL') | Where-Object { -not [Environment]::GetEnvironmentVariable($_) })
            throw 'Missing verified Alpaca diagnostics context.'
        }
        # ALPACA_BACKEND_URL is the host root, as in Alpaca v2.11 API-Helper.psm1.
        $url = $env:ALPACA_BACKEND_URL.TrimEnd('/') + '/api/alpaca/release/Container/Exec/' + $env:BIFROST_CONTAINER_ID + '/eventlog'
        Invoke-WebRequest -Uri $url -Method Get -Headers @{ Authorization = "Bearer $($env:_token)" } -OutFile $file -TimeoutSec 30 -MaximumRetryCount 0 | Out-Null
        $bytes = [IO.File]::ReadAllBytes($file)
        if ($bytes.Length -lt 8 -or [Text.Encoding]::ASCII.GetString($bytes, 0, 7) -ne 'ElfFile') {
            throw 'Alpaca did not return a Windows event log.'
        }
        $receipt.captured = $true
        $receipt.bytes = $bytes.Length
        Write-Host "Bifrost: saved container event log '$Label' ($($bytes.Length) bytes)."
    }
    catch {
        $receipt.errorType = $_.Exception.GetType().FullName
        $status = $null
        try { if ($null -ne $_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode } } catch { $status = $null }
        if ($null -ne $status) { $receipt.httpStatus = $status }
        $text = [string]$_.Exception.Message
        if ($env:_token) { $text = $text.Replace([string]$env:_token, '***') }
        if ($text.Length -gt 300) { $text = $text.Substring(0, 300) }
        $receipt.errorMessage = $text
        if (Test-Path -LiteralPath $file) { Remove-Item -LiteralPath $file -Force }
        Write-Warning "Bifrost: container event-log capture '$Label' failed ($($receipt.errorType)$(if ($null -ne $status) { ", HTTP $status" }))."
    }
    return $receipt
}

function Save-BifrostTestFailureDiagnostics {
    param([Hashtable] $Parameters, [string] $Reason = 'terminal')
    # While this job's verified shared container still exists. The workflow's normal
    # Remove job remains responsible for cleanup.
    if ($env:_buildMode -ne 'Test' -or -not $env:BIFROST_CONTAINER_ID) { return }
    $resultPath = $(if ($Parameters['JUnitResultFileName']) { $Parameters['JUnitResultFileName'] } else { $Parameters['XUnitResultFileName'] })
    if (-not $resultPath) { Write-Warning 'Bifrost: no result path for failure diagnostics.'; return }
    # AnalyzeTests reads the result path. If the runner failed before writing it,
    # retain a failure-only zero-case marker. Never replace partial or malformed
    # results, invent an AL test, or convert the exception to success.
    foreach ($format in @('XUnit', 'JUnit')) {
        $path = [string]$Parameters[$format + 'ResultFileName']
        if (-not $path -or (Test-Path -LiteralPath $path)) { continue }
        $parent = Split-Path -Parent ([IO.Path]::GetFullPath($path))
        [IO.Directory]::CreateDirectory($parent) | Out-Null
        $marker = [xml]$(if ($format -eq 'XUnit') { '<assemblies />' } else { '<testsuites />' })
        $marker.DocumentElement.AppendChild($marker.CreateComment('Bifrost runner terminated before saving results. Zero test cases is NOT a suite pass. The original exception fails the job; see diagnostics and event log files beside the results.')) | Out-Null
        $marker.Save($path)
        Write-Host 'Bifrost: saved failure-only result marker (0 test cases; not a suite pass).'
    }
    $base = Get-BifrostDiagnosticsBase -ResultPath $resultPath
    $receipt = $null
    try { $receipt = Save-BifrostContainerEventLog -Base $base -Label 'eventlog' }
    catch { $receipt = [ordered]@{ label = 'eventlog'; captured = $false; errorType = $_.Exception.GetType().FullName } }
    Write-BifrostTestDiagnostics -Parameters $Parameters -Receipt $receipt -Reason $Reason
}

function Write-BifrostTestDiagnostics {
    param([Hashtable] $Parameters, [System.Collections.IDictionary] $Receipt, [string] $Reason)
    # This writer is also used before a list retry: it must never create/replace
    # test results or turn a recovered transport failure into an AL test failure.
    if ($env:_buildMode -ne 'Test' -or -not $env:BIFROST_CONTAINER_ID) { return }
    $resultPath = $(if ($Parameters['JUnitResultFileName']) { $Parameters['JUnitResultFileName'] } else { $Parameters['XUnitResultFileName'] })
    if (-not $resultPath) { return }
    $base = Get-BifrostDiagnosticsBase -ResultPath $resultPath
    try {
        $diagnostic = [ordered]@{
            containerId = $env:BIFROST_CONTAINER_ID; at = [datetime]::UtcNow.ToString('o'); reason = $Reason
            captured = [bool]$receipt['captured']; eventLogFile = [string]$receipt['file']
            eventLog = $receipt
            # Memory (#1882 ruling): the Alpaca backend client used by this pipeline exposes
            # only the read-only /Container/Exec/<id>/eventlog endpoint. No stats or process
            # endpoint exists, and running a command in the container would not be read-only.
            memoryCaptured = $false
            memoryTried = 'GET /Container/Exec/<id>/eventlog is the only read-only diagnostics endpoint of the Alpaca backend; it carries events, not memory counters.'
            memoryReason = 'No read-only memory or stats endpoint is available to the job.'
            testListTrace = @($global:BifrostTestListTrace)
            eventLogSnapshots = @($global:BifrostEventLogSnapshots)
        }
        if ($receipt['bytes']) { $diagnostic.bytes = $receipt['bytes'] }
    }
    finally {
        $diagnostic | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath ($base + '.diagnostics.json') -Encoding utf8
    }
}

function Enable-BifrostTestProgressAdapter {
    param([Hashtable] $Parameters, [switch] $UnrangedInventory)
    # This is the Alpaca CompilerFolder path: every invocation copies the helper
    # source into a new temporary host folder, so no stale container copy is used.
    if (-not $Parameters['compilerFolder'] -or $Parameters['containerName'] -or -not $Parameters['extensionId']) { return $null }
    foreach ($name in @('testCodeunit', 'testFunction', 'testGroup')) {
        if ($Parameters.ContainsKey($name) -and [string]$Parameters[$name] -ne '*') { return $null }
    }
    if ($Parameters.ContainsKey('testPage') -and [int]$Parameters['testPage'] -ne 130455) { return $null }
    if (-not ($Parameters['XUnitResultFileName'] -or $Parameters['JUnitResultFileName'])) { return $null }
    # AL-Go always appends across test apps. Snapshot their result counts before
    # this invocation; they are retained but never become its resume cursor.
    $priorCounts = [ordered]@{ XUnitResultFileName = 0; JUnitResultFileName = 0 }
    foreach ($format in @('XUnit', 'JUnit')) {
        $resultName = $format + 'ResultFileName'
        if ($Parameters['AppendTo' + $format + 'ResultFile'] -and $Parameters[$resultName] -and
            (Test-Path -LiteralPath $Parameters[$resultName] -PathType Leaf)) {
            [xml]$priorXml = Get-Content -LiteralPath $Parameters[$resultName] -Raw
            if ($null -eq $priorXml.DocumentElement) { throw 'Bifrost: unreadable aggregate test results.' }
            $priorCounts[$resultName] = @($priorXml.SelectNodes('//*[local-name()="testcase" or local-name()="test"]')).Count
        }
    }
    foreach ($name in @('ReRun', 'restartContainerAndRetry')) {
        if ($Parameters[$name]) { return $null }
    }
    $command = Get-Command Run-TestsInBcContainer -ErrorAction Stop
    if ($null -eq $command.Module -or $command.Module.Version -ne [version]'6.1.21') {
        throw 'Bifrost: mid-suite resume requires the verified BcContainerHelper 6.1.21 adapter.'
    }
    $path = Join-Path $command.Module.ModuleBase 'AppHandling/PsTestFunctions.ps1'
    $originalBytes = [IO.File]::ReadAllBytes($path)
    $original = [Text.Encoding]::UTF8.GetString($originalBytes)
    $source = $original.TrimStart([char]0xfeff).Replace("`r`n", "`n")
    $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($source))).ToLowerInvariant()
    if ($hash -ne '401e57cca1e3edfd73448e260747b450a0a1f55d585d90750ba93ac21531ae33') {
        throw 'Bifrost: PsTestFunctions.ps1 changed; refusing an unverified progress adapter.'
    }
    Write-Host "Bifrost verified progress adapter: BcContainerHelper $($command.Module.Version); PsTestFunctions.ps1 SHA256=$hash."
    $tokens = $null; $errors = $null
    $ast = [Management.Automation.Language.Parser]::ParseInput($source, [ref]$tokens, [ref]$errors)
    $run = @($ast.FindAll({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Run-Tests' }, $true))
    $loops = @($run[0].FindAll({ param($n) $n -is [Management.Automation.Language.WhileStatementAst] -and $n.Extent.Text.Contains('"RunNextTest"') }, $true))
    if ($errors.Count -or $run.Count -ne 1 -or $loops.Count -ne 1) { throw 'Bifrost: unsupported fast runner structure.' }
    $checkpoint = @'

            # Bifrost #1198: persist only a completed codeunit, before RunNextTest.
            Complete-BifrostTestCodeunit -Progress $bifrostProgress -Result $result -XUnitDoc $(if ($XUnitResultFileName) { $XUnitDoc }) -XUnitPath $XUnitResultFileName -JUnitDoc $(if ($JUnitResultFileName) { $JUnitDoc }) -JUnitPath $JUnitResultFileName

'@
    $source = $source.Insert($loops[0].Body.Extent.EndOffset - 1, $checkpoint)
    $source = $source.Insert($loops[0].Extent.StartOffset, "Start-BifrostTestExecution -Progress `$bifrostProgress -XUnitDoc `$(if (`$XUnitResultFileName) { `$XUnitDoc }) -XUnitPath `$XUnitResultFileName -JUnitDoc `$(if (`$JUnitResultFileName) { `$JUnitDoc }) -JUnitPath `$JUnitResultFileName`n        ")
    $resultAnchor = '            $result = $testResultJson | ConvertFrom-Json'
    if ([regex]::Matches($source, [regex]::Escape($resultAnchor)).Count -ne 1) {
        throw 'Bifrost: unsupported fast result read; refusing an unverified failure latch.'
    }
    $source = $source.Replace($resultAnchor, $resultAnchor + "`n            Save-BifrostObservedTestFailure -Progress `$bifrostProgress -Result `$result")
    $anchor = '    $allPassed = $true'
    $setup = @'
    $bifrostProgress = Initialize-BifrostTestProgress -Selection @{
        clientContext = $clientContext; testPage = $testPage; testSuite = $testSuite
        testCodeunit = $testCodeunit; testCodeunitRange = $testCodeunitRange
        extensionId = $extensionId; requiredTestIsolation = $requiredTestIsolation
        testType = $testType; testRunnerCodeunitId = $testRunnerCodeunitId
        disabledTests = $disabledTests; connectFromHost = $connectFromHost
    }
'@
    if ([regex]::Matches($source, [regex]::Escape($anchor)).Count -ne 1) { throw 'Bifrost: unsupported result initialization.' }
    if ($UnrangedInventory) {
        # The first block opens the client context, but inventory must include
        # every block before any selected codeunit executes. Later sessions reuse it.
        $setup = $setup.Replace('testCodeunitRange = $testCodeunitRange', 'testCodeunitRange = $null')
    }
    $source = $source.Replace($anchor, $setup + "`n" + $anchor)
    $listAnchor = "    `$Tests = @()`n    `$group = `$null`n    while (`$true)"
    if ([regex]::Matches($source, [regex]::Escape($listAnchor)).Count -ne 1) {
        throw 'Bifrost: unsupported test-list walk; refusing an unverified readiness wait.'
    }
    $source = $source.Replace($listAnchor, "    Wait-BifrostTestListReady -ClientContext `$clientContext -Repeater `$repeater`n" + $listAnchor)
    # The pinned package is signed. Its signature no longer describes the adapted
    # temporary source; do not leave an invalid signature on that source. The
    # original bytes are restored in finally, and execution policy is unchanged.
    $signature = $source.IndexOf('# SIG # Begin signature block', [StringComparison]::Ordinal)
    if ($signature -ge 0) { $source = $source.Substring(0, $signature) }
    # Functions are available before Run-Tests is invoked by BcContainerHelper.
    $adapter = $PSCommandPath.Replace("'", "''")
    $source += "`n. '$adapter'`n"
    $progressPath = Join-Path ([IO.Path]::GetTempPath()) ('bifrost-test-progress-' + [guid]::NewGuid().ToString('n') + '.json')
    $progress = [pscustomobject]@{ Phase = 'OpeningTestTool'; Initialized = $false; Inventory = @(); Completed = @(); Passed = 0; PriorTestCounts = $priorCounts; RecordedFailure = $false; UnknownResult = $false; Drops = @() }
    Save-BifrostTestProgress -Progress $progress -Path $progressPath
    [IO.File]::WriteAllText($path, $source)
    [pscustomobject]@{ Path = $path; OriginalBytes = $originalBytes; ProgressPath = $progressPath }
}

function Get-BifrostRecoveryPosition {
    param($Progress)
    $phase = [string]$Progress.Phase
    if ($null -ne $Progress.PSObject.Properties['InFlight'] -and $Progress.InFlight) { return "phase=$phase; in-flight codeunit=$($Progress.InFlight) (result observed, not committed)" }
    if ($null -ne $Progress.PSObject.Properties['ListFailedBlock'] -and $Progress.ListFailedBlock) { $phase = 'LoadingTestList; block=' + $Progress.ListFailedBlock }
    $completed = @($Progress.Completed)
    $unsuccessful = @(Get-BifrostUnsuccessfulCodeunits -Progress $Progress)
    if ($unsuccessful.Count) { $phase += '; codeunit(s) with failed or skipped tests=' + ($unsuccessful -join ',') }
    $pending = @($Progress.Inventory | Where-Object { [string]$_.Id -notin $completed -and [string]$_.Id -notin $unsuccessful })
    $last = if ($completed.Count) { $completed[-1] } else { 'none' }
    if ($Progress.Initialized -and -not $pending.Count) { return "phase=$phase; post-suite failure; last completed codeunit=$last" }
    $next = if ($pending.Count) { [string]$pending[0].Id } else { 'unknown (inventory not loaded)' }
    # RunNextTest identifies its codeunit only after returning a result. Never claim
    # that the next pending codeunit started when the transport cannot prove it.
    return "phase=$phase; last completed codeunit=$last; next pending codeunit=$next (start not confirmed)"
}

function Write-BifrostRecoveryPosition {
    param([string] $ProgressPath)
    if (-not $ProgressPath) { Write-Host 'Bifrost terminal failure: phase/checkpoint unavailable.'; return }
    try {
        $progress = Get-Content -LiteralPath $ProgressPath -Raw | ConvertFrom-Json
        Write-Host ('Bifrost terminal failure: ' + (Get-BifrostRecoveryPosition -Progress $progress))
    }
    catch { Write-Host 'Bifrost terminal failure: checkpoint unreadable; original error retained.' }
}
