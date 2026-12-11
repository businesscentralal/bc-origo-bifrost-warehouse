param(
    [ValidateSet('Initialize', 'BeforeCompile', 'PostCompile', 'Finalize', 'Pipeline', 'Signed')]
    [string] $Stage,
    [string] $Root = $env:GITHUB_WORKSPACE,
    [string[]] $AppFile,
    [string] $AppType,
    [hashtable] $CompilationParams,
    [string] $AlpacaArchiveHash
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-FileReceipt {
    param([string] $Path)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        throw "Required compiler/analyzer/helper input is absent: $Path"
    }
    $file = Get-Item -LiteralPath $Path
    return @{ sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant(); version = $file.VersionInfo.FileVersion }
}

function Get-CompilerBannerVersion {
    param([string] $Root)
    $logPath = Join-Path $Root 'BuildOutput.txt'
    if (-not (Test-Path -LiteralPath $logPath -PathType Leaf)) {
        throw 'Compiler banner unavailable: BuildOutput.txt is absent.'
    }
    $bytes = [System.IO.File]::ReadAllBytes($logPath)
    if ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFF -and $bytes[1] -eq 0xFE) {
        $text = [System.Text.Encoding]::Unicode.GetString($bytes)
    }
    elseif ($bytes.Length -ge 2 -and $bytes[0] -eq 0xFE -and $bytes[1] -eq 0xFF) {
        $text = [System.Text.Encoding]::BigEndianUnicode.GetString($bytes)
    }
    else {
        $text = [System.Text.UTF8Encoding]::new($true).GetString($bytes)
    }
    $ansi = [regex]::new(([char]27) + '\[[0-?]*[ -/]*[@-~]')
    $stamp = [regex]::new('^\d{4}-\d{2}-\d{2}T\S+Z\s+')
    $bannerPattern = [regex]::new('^Microsoft \(R\) AL Compiler version (\S+)')
    $startPattern = [regex]::new("^Compilation started for project '([^']+)' containing '(\d+)' files")
    $compiler = $null
    $last = $null
    # -split treats a negative limit as "do not split". Regex.Split keeps CR and LF lines.
    foreach ($original in [regex]::Split($text, '\r\n|\n|\r')) {
        $line = $stamp.Replace($ansi.Replace($original, ''), '').Trim()
        $bannerMatch = $bannerPattern.Match($line)
        if ($bannerMatch.Success) {
            $compiler = $bannerMatch.Groups[1].Value
        }
        if ($startPattern.Match($line).Success -and $compiler) {
            $last = $compiler
            $compiler = $null
        }
    }
    if (-not $last) {
        throw 'Compiler banner unavailable.'
    }
    return $last
}

function Get-Context {
    foreach ($name in 'GITHUB_RUN_ID', 'GITHUB_RUN_ATTEMPT', 'GITHUB_JOB', 'GITHUB_SHA', 'BuildMode') {
        if (-not [Environment]::GetEnvironmentVariable($name)) {
            throw "Missing actual pipeline identity: $name"
        }
    }
    $checkoutSha = & git -C $Root rev-parse HEAD
    if ($LASTEXITCODE -ne 0 -or $checkoutSha -notmatch '^[a-f0-9]{40}$') {
        throw 'Actual checkout SHA unavailable.'
    }
    return @{
        run = $env:GITHUB_RUN_ID
        attempt = $env:GITHUB_RUN_ATTEMPT
        job = $env:GITHUB_JOB
        sourceCommit = $env:GITHUB_SHA
        checkoutSha = $checkoutSha
        mode = $env:BuildMode
        project = '.'
        buildUrl = "$env:GITHUB_SERVER_URL/$env:GITHUB_REPOSITORY/actions/runs/$env:GITHUB_RUN_ID"
    }
}

function Read-Settings {
    if (-not $env:Settings) {
        throw 'Actual merged AL-Go settings missing.'
    }
    return $env:Settings | ConvertFrom-Json
}

function Get-Setting {
    param($Settings, [string] $Name)
    $property = $Settings.PSObject.Properties[$Name]
    if ($null -eq $property) {
        throw "Required effective setting missing: $Name"
    }
    return $property.Value
}


function Get-PullRequestChangedPaths {
    param([string] $RepositoryRoot)
    # Fail closed: the AppSource gate must know whether app/ changed before it
    # may accept a baseline-reused product package.
    $paths = $null
    if ($env:GITHUB_EVENT_PATH -and (Test-Path -LiteralPath $env:GITHUB_EVENT_PATH -PathType Leaf)) {
        $event = Get-Content -LiteralPath $env:GITHUB_EVENT_PATH -Raw -Encoding UTF8 | ConvertFrom-Json
        $pull = $event.PSObject.Properties['pull_request']
        if ($null -ne $pull -and $null -ne $pull.Value) {
            $base = [string]$pull.Value.base.sha
            $head = [string]$pull.Value.head.sha
            if ($base -match '^[a-f0-9]{40}$' -and $head -match '^[a-f0-9]{40}$') {
                & git -C $RepositoryRoot cat-file -e "$base^{commit}" 2>$null
                if ($LASTEXITCODE -ne 0) {
                    & git -C $RepositoryRoot fetch --no-tags --depth 1 origin $base 2>$null | Out-Null
                }
                $paths = @(& git -C $RepositoryRoot -c core.quotepath=false diff --name-only "$base...$head")
                if ($LASTEXITCODE -ne 0) {
                    $paths = $null
                }
            }
        }
    }
    if ($null -eq $paths) {
        & git -C $RepositoryRoot rev-parse --verify origin/main 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw 'Pull request changed paths unavailable (no event payload base/head and no origin/main); AppSource gate fails closed.'
        }
        $paths = @(& git -C $RepositoryRoot -c core.quotepath=false diff --name-only 'origin/main...HEAD')
        if ($LASTEXITCODE -ne 0) {
            throw 'Pull request changed paths unavailable (git diff origin/main...HEAD failed); AppSource gate fails closed.'
        }
    }
    return @($paths | ForEach-Object { $_.Replace('\', '/') })
}

function Test-AppFolderUntouched {
    param([string[]] $ChangedPaths)
    foreach ($path in @($ChangedPaths)) {
        if ($path -ceq 'app' -or $path.StartsWith('app/')) {
            return $false
        }
    }
    return $true
}

function Get-BaselineReuseSidecarPath {
    param([string] $RepositoryRoot, [string] $Mode)
    # Mode is the AL-Go BuildMode (Default/Test), the same directory Initialize uses.
    if ($Mode -notmatch '^(Default|Test)$') { return $null }
    return Join-Path $RepositoryRoot ".buildartifacts/AppSourceGate/$Mode/baseline-product-reuse.json"
}

function Read-BaselineReuseSidecar {
    param([string] $Path)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    try {
        $saved = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    catch { return $null }
    if ($null -eq $saved) { return $null }
    if (-not $saved.PSObject.Properties['baselineWorkflowRunId'] -or -not $saved.PSObject.Properties['baselineWorkflowSHA']) {
        return $null
    }
    return $saved
}

function Save-BaselineReuseForNextStep {
    param([string] $RepositoryRoot, [string] $Mode, [string] $BaselineRun, [string] $BaselineSha)
    # RunPipeline sets _baselineWorkflowRunId/_baselineWorkflowSHA only inside the
    # AL-Go action. The next job step (Assert-AppSourceBuild.ps1 -Stage Pipeline)
    # is a new process and does not see them. Persist the ids Finalize already
    # checked, and export them when GITHUB_ENV is the job file.
    $sidecarPath = Get-BaselineReuseSidecarPath -RepositoryRoot $RepositoryRoot -Mode $Mode
    if ($sidecarPath) {
        $parent = Split-Path -Parent $sidecarPath
        if (-not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -Path $parent -ItemType Directory -Force | Out-Null
        }
        $json = @{
            baselineWorkflowRunId = $BaselineRun
            baselineWorkflowSHA = $BaselineSha
        } | ConvertTo-Json
        [System.IO.File]::WriteAllText($sidecarPath, $json, [System.Text.UTF8Encoding]::new($false))
    }
    # GITHUB_ENV is a file. A BOM on an appended line would rename the variable, so write raw UTF-8.
    if ($env:GITHUB_ENV -and (Test-Path -LiteralPath $env:GITHUB_ENV -PathType Leaf)) {
        $export = "_baselineWorkflowRunId=$BaselineRun`n_baselineWorkflowSHA=$BaselineSha`n"
        [System.IO.File]::AppendAllText($env:GITHUB_ENV, $export, [System.Text.UTF8Encoding]::new($false))
    }
}

function Get-BaselineProductReuseEvidence {
    param([string] $RepositoryRoot, [string] $Mode)
    # AL-Go prints "Get unmodified apps from baseline workflow run" to job stdout,
    # not BuildOutput.txt. Finalize evidence is the baseline env + Apps package.
    # Pipeline, a later step, reads the same ids from the sidecar Finalize wrote.
    $baselineRun = [string]$env:_baselineWorkflowRunId
    if (-not $baselineRun) { $baselineRun = [string]$env:baselineWorkflowRunId }
    $baselineSha = [string]$env:_baselineWorkflowSHA
    if (-not $baselineSha) { $baselineSha = [string]$env:baselineWorkflowSHA }
    $fromSidecar = $false
    if ($baselineRun -notmatch '^[0-9]+$' -or $baselineSha -notmatch '^[a-f0-9]{40}$') {
        $saved = Read-BaselineReuseSidecar -Path (Get-BaselineReuseSidecarPath -RepositoryRoot $RepositoryRoot -Mode $Mode)
        if ($null -ne $saved) {
            $baselineRun = [string]$saved.baselineWorkflowRunId
            $baselineSha = [string]$saved.baselineWorkflowSHA
            $fromSidecar = $true
        }
    }
    if ($baselineRun -notmatch '^[0-9]+$' -or $baselineSha -notmatch '^[a-f0-9]{40}$') {
        return $null
    }
    $baselineSha = $baselineSha.ToLowerInvariant()
    $apps = @(Get-ChildItem -LiteralPath (Join-Path $RepositoryRoot '.buildartifacts/Apps') -Filter '*.app' -File -ErrorAction SilentlyContinue)
    if ($apps.Count -ne 1) {
        return $null
    }
    if (-not $fromSidecar) {
        Save-BaselineReuseForNextStep -RepositoryRoot $RepositoryRoot -Mode $Mode -BaselineRun $baselineRun -BaselineSha $baselineSha
    }
    $relative = $apps[0].FullName.Substring((Resolve-Path -LiteralPath $RepositoryRoot).Path.Length).TrimStart('\', '/')
    return @{
        baselineWorkflowRunId = $baselineRun
        baselineWorkflowSHA = $baselineSha
        packageFile = $relative.Replace('\', '/')
        packageSha256 = (Get-FileHash -LiteralPath $apps[0].FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
}

function Get-ProductReuseRequest {
    param([string] $RepositoryRoot, $State, [string] $Mode)
    $hasAppReceipt = $false
    if ($null -ne $State -and $null -ne $State.receipts) {
        $hasAppReceipt = $null -ne $State.receipts.PSObject.Properties['app']
    }
    if ($hasAppReceipt) {
        return $null
    }
    $changed = Get-PullRequestChangedPaths -RepositoryRoot $RepositoryRoot
    $untouched = Test-AppFolderUntouched -ChangedPaths $changed
    if (-not $untouched) {
        return $null
    }
    $evidence = Get-BaselineProductReuseEvidence -RepositoryRoot $RepositoryRoot -Mode $Mode
    if ($null -eq $evidence) {
        throw 'Product compile receipt missing and baseline product reuse could not be verified from baseline env/Apps; AppSource gate fails closed.'
    }
    Write-Host ("AppSource gate: accepting baseline-reused product package (app/ untouched; baselineRun={0}; baselineSHA={1})." -f $evidence.baselineWorkflowRunId, $evidence.baselineWorkflowSHA)
    return @{
        allowed = $true
        appFolderUntouched = $true
        changedPaths = @($changed)
        baselineWorkflowRunId = $evidence.baselineWorkflowRunId
        baselineWorkflowSHA = $evidence.baselineWorkflowSHA
        packageFile = $evidence.packageFile
        packageSha256 = $evidence.packageSha256
    }
}

function Invoke-Gate {
    param([string] $Action, $Request)
    $python = Get-Command python3 -ErrorAction SilentlyContinue
    if (-not $python) {
        $python = Get-Command python -ErrorAction Stop
    }
    $path = Join-Path $Root '.buildartifacts/AppSourceGate/request.json'
    $Request | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath $path -Encoding UTF8
    try {
        # Native success diagnostics must not join the helper's package-return stream.
        $diagnostics = @(& $python.Source (Join-Path $Root 'tools/appsource_gate.py') $Action --root $Root --input $path)
        $gateExitCode = $LASTEXITCODE
        $diagnostics | ForEach-Object { Write-Host $_ }
        if ($gateExitCode -ne 0) {
            throw "AppSource $Action validation failed."
        }
        # A truncated script without main() exits zero without validating anything.
        if ($diagnostics.Count -ne 1 -or $diagnostics[0] -cne "AppSource gate: $Action passed") {
            throw "AppSource $Action validation did not return the expected completion marker."
        }
    }
    finally {
        Remove-Item -LiteralPath $path -Force
    }
}

# Dot-sourcing (tests) loads the functions and stops. A normal pipeline invocation runs the stage.
if ($MyInvocation.InvocationName -ne '.') {
$context = Get-Context
$directory = Join-Path $Root ".buildartifacts/AppSourceGate/$($context.mode)"
$settings = Read-Settings
foreach ($name in 'enableCodeCop', 'enableUICop', 'enableCodeAnalyzersOnTestApps') {
    if ((Get-Setting $settings $name) -isnot [bool] -or -not (Get-Setting $settings $name)) {
        throw "Effective analyzer setting disabled: $name"
    }
}
if ((Get-Setting $settings 'failOn') -cne 'warning') {
    throw 'Effective failOn must be warning.'
}
if ((Get-Setting $settings 'workspaceCompilation').enabled) {
    throw 'Workspace compilation bypasses these hooks; acceptance blocked pending supported integration.'
}
if ((Get-Setting $settings 'type') -cne 'AppSource App') {
    throw 'Unexpected application build type.'
}

if ($Stage -eq 'Initialize') {
    if (Test-Path -LiteralPath $directory) {
        throw 'Existing run receipts cannot be reused. Start with a clean build artifact directory.'
    }
    New-Item -Path $directory -ItemType Directory -Force | Out-Null
    $hooks = @{}
    foreach ($path in '.AL-Go/PipelineInitialize.ps1', '.AL-Go/CompileAppWithBcCompilerFolder.ps1', '.AL-Go/PostCompileApp.ps1', '.AL-Go/PipelineFinalize.ps1', '.AL-Go/settings.json', 'tools/Assert-AppSourceBuild.ps1', 'tools/appsource_gate.py') {
        $hooks[$path] = (Get-FileReceipt (Join-Path $Root $path)).sha256
    }
    if ($AlpacaArchiveHash -notmatch '^[a-f0-9]{64}$') {
        throw 'Downloaded Alpaca archive identity missing.'
    }
    # Capture only the intended settings, not secrets or the full Settings object.
    $effective = @{}
    foreach ($name in 'enableCodeCop', 'enableUICop', 'enableCodeAnalyzersOnTestApps', 'failOn', 'type', 'rulesetFile', 'doNotBuildTests', 'doNotRunTests', 'doNotSignApps', 'useCompilerFolder') {
        $effective[$name] = Get-Setting $settings $name
    }
    $state = @{
        context = $context
        startedNs = ([DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds() * 1000000)
        hookHashes = $hooks
        alpacaArchiveSha256 = $AlpacaArchiveHash
        effectiveSettings = $effective
        logBytes = 0
        logPrefixSha256 = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855'
        receipts = @{}
    }
    $state | ConvertTo-Json -Depth 30 | Set-Content -LiteralPath (Join-Path $directory 'state.json') -Encoding UTF8
    Write-Host 'AppSource gate initialized with actual run/settings/script identities.'
    return
}

if ($Stage -eq 'BeforeCompile') {
    # The only allowed non-final invocation is Alpaca's explicit translation
    # precompile: all cops disabled, CopyAppToSymbolsFolder=false, no layout.
    $translation = $CompilationParams['CopyAppToSymbolsFolder'] -eq $false -and $CompilationParams['GenerateReportLayout'] -eq 'No'
    foreach ($name in 'enableCodeCop', 'enableUICop', 'enableAppSourceCop', 'enablePerTenantExtensionCop') {
        $translation = $translation -and $CompilationParams.ContainsKey($name) -and $CompilationParams[$name] -eq $false
    }
    $kind = if ($translation) { 'translation' } else { 'final' }
    $python = Get-Command python3 -ErrorAction SilentlyContinue
    if (-not $python) {
        $python = Get-Command python -ErrorAction Stop
    }
    $restoreArgs = @((Join-Path $Root 'tools/stage_foundation_inputs.py'), 'restore', '--root', $Root)
    if ($CompilationParams.appSymbolsFolder) {
        $restoreArgs += @('--symbols', [string]$CompilationParams.appSymbolsFolder)
    }
    # This callback's success stream is the single returned .app path. Restore
    # status must stay on the host log or PostCompile sees more than one package.
    $restoreOutput = @(& $python.Source @restoreArgs)
    $restoreExitCode = $LASTEXITCODE
    $restoreOutput | ForEach-Object { Write-Host $_ }
    if ($restoreExitCode -ne 0) { throw 'Foundation candidate restore failed.' }
    # Separate the analyzer baseline only after approved Foundation restoration;
    # the genuine input gate still sees the complete cleaned compile cache.
    $pruneArgs = @((Join-Path $Root 'tools/prune_self_symbols.py'), '--root', $Root,
        '--project', [string]$CompilationParams.appProjectFolder,
        '--symbols', [string]$CompilationParams.appSymbolsFolder,
        '--compiler-symbols', (Join-Path $CompilationParams.compilerFolder 'symbols'))
    $pruneOutput = @(& $python.Source @pruneArgs)
    $pruneExitCode = $LASTEXITCODE
    $pruneOutput | ForEach-Object { Write-Host $_ }
    if ($pruneExitCode -ne 0) { throw 'Actual precompile cache/baseline preparation failed.' }
    $beforeRequest = @{
        context = $context
        kind = $kind
        manifest = (Join-Path $CompilationParams.appProjectFolder 'app.json')
        symbolsFolder = $CompilationParams.appSymbolsFolder
        compilerSymbolsFolder = (Join-Path $CompilationParams.compilerFolder 'symbols')
    }
    if ($context.mode -eq 'Test') {
        # Only the testApp BeforeCompile may need a baseline-reused product. The
        # product BeforeCompile has no app receipt yet by definition; seeking
        # reuse there false-fails when tools/** forces a full Test rebuild.
        $statePath = Join-Path $directory 'state.json'
        if (Test-Path -LiteralPath $statePath -PathType Leaf) {
            $productManifest = Get-Content -LiteralPath (Join-Path $Root 'app/app.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            $compileManifest = Get-Content -LiteralPath (Join-Path $CompilationParams.appProjectFolder 'app.json') -Raw -Encoding UTF8 | ConvertFrom-Json
            if ([string]$compileManifest.id -cne [string]$productManifest.id) {
                $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
                $reuse = Get-ProductReuseRequest -RepositoryRoot $Root -State $state -Mode $context.mode
                if ($null -ne $reuse) { $beforeRequest.productReuse = $reuse }
            }
        }
    }
    Invoke-Gate 'before' $beforeRequest
    return
}

if ($Stage -eq 'PostCompile') {
    if (@($AppFile).Count -ne 1 -or -not $CompilationParams) {
        throw 'Missing/ambiguous returned compilation package or parameters.'
    }
    $parameters = @{}
    foreach ($name in 'enableCodeCop', 'enableUICop', 'enableAppSourceCop') {
        $value = $CompilationParams[$name]
        $parameters[$name] = ($null -ne $value -and [bool]$value -and ($value -is [bool] -or $value -is [System.Management.Automation.SwitchParameter]))
    }
    $parameters.failOn = [string]$CompilationParams['failOn']
    if ($CompilationParams['nowarn']) {
        throw 'Final compiler nowarn suppression is not authorized.'
    }
    $parameters.escapeFromCops = $false
    $parameters.workspaceCompilation = $false
    # These are effective pipeline flags; fallback removes cop keys and fails above.
    $escape = $settings.PSObject.Properties['escapeFromCops']
    if ($escape -and $escape.Value) {
        $parameters.escapeFromCops = $true
    }
    if (-not $CompilationParams.ContainsKey('compilerFolder')) {
        throw 'Container-only compiler identities cannot be collected here; supported collector required.'
    }
    $extension = Join-Path $CompilationParams.compilerFolder 'compiler/extension'
    $bin = Join-Path $extension 'bin'
    # BC 28.5 stores the Windows compiler at bin\win32\alc.exe. Linux runners compile with bin\alc.
    # A Windows binary shipped in the same folder has no file version when this hook runs on Linux.
    # The gate compares compilerVersion with the banner and the package CompilerVersion.
    # The compiler package.json version is not that banner.
    $compilerNames = @('win32/alc.exe', 'alc.exe', 'linux/alc', 'alc')
    if ($IsLinux -or $IsMacOS) {
        $compilerNames = @('linux/alc', 'alc', 'alc.exe', 'win32/alc.exe')
    }
    $banner = Get-CompilerBannerVersion -Root $Root
    $compiler = $null
    $compilerFile = $null
    $versionedMismatch = $null
    foreach ($compilerName in $compilerNames) {
        $candidate = Join-Path $bin $compilerName
        if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
            continue
        }
        $candidateFile = Get-FileReceipt $candidate
        if (-not $compiler) {
            $compiler = $candidate
            $compilerFile = $candidateFile
        }
        if ($candidateFile.version -eq $banner) {
            $compiler = $candidate
            $compilerFile = $candidateFile
            $versionedMismatch = $null
            break
        }
        if ($candidateFile.version) {
            $versionedMismatch = $candidateFile.version
        }
    }
    if (-not $compiler) {
        throw 'Compiler executable unavailable.'
    }
    if ($compilerFile.version -ne $banner) {
        if ($compilerFile.version) {
            throw "Compiler file version $($compilerFile.version) does not match banner $banner."
        }
        if ($versionedMismatch) {
            throw "Compiler file version $versionedMismatch does not match banner $banner."
        }
        $compilerFile.version = $banner
    }
    $packageJson = Join-Path $extension 'package.json'
    $compilerPackage = Get-Content -LiteralPath $packageJson -Raw -Encoding UTF8 | ConvertFrom-Json
    $parameters.compilerVersion = $compilerFile.version
    $parameters.compilerExtensionVersion = $compilerPackage.version
    $tools = @{ compiler = $compilerFile; compilerPackage = (Get-FileReceipt $packageJson) }
    $analyzers = Join-Path $bin 'Analyzers'
    if (-not (Test-Path -LiteralPath $analyzers)) {
        $analyzers = $bin
    }
    foreach ($name in 'CodeCop', 'UICop', 'AppSourceCop', 'Analyzers.Common') {
        $tools[$name] = Get-FileReceipt (Join-Path $analyzers "Microsoft.Dynamics.Nav.$name.dll")
    }
    $helper = Get-Command Run-AlPipeline -ErrorAction Stop
    $compileHelper = Get-Command Compile-AppWithBcCompilerFolder -ErrorAction Stop
    $tools.helper = Get-FileReceipt $helper.ScriptBlock.File
    # The Linux stamp patch replaces the in-memory command, which then has no script path.
    $compileHelperPath = [string]$compileHelper.ScriptBlock.File
    if (-not $compileHelperPath -and $compileHelper.Module) {
        $nested = Join-Path (Split-Path $compileHelper.Module.Path -Parent) 'CompilerFolderHandling/Compile-AppWithBcCompilerFolder.ps1'
        if (Test-Path -LiteralPath $nested -PathType Leaf) {
            $compileHelperPath = $nested
        }
        else {
            $compileHelperPath = [string]$compileHelper.Module.Path
        }
    }
    $tools.compileHelper = Get-FileReceipt $compileHelperPath
    $tools.alpacaOverride = Get-FileReceipt (Join-Path $Root '.alpaca/Scripts/Overrides/RunAlPipeline/PreCompileApp.ps1')
    $parameters.tools = $tools
    $parameters.appManifestSha256 = (Get-FileReceipt (Join-Path $CompilationParams.appProjectFolder 'app.json')).sha256

    # No custom suppression ruleset is authorized by #78. Accept the unchanged
    # helper-generated AppSource ruleset only, or the empty test ruleset.
    $parameters.rulesetValidated = $false
    $configuredRuleset = [string](Get-Setting $settings 'rulesetFile')
    if ($configuredRuleset) {
        throw 'Configured custom ruleset requires scoped review; no silent replacement.'
    }
    $ruleset = [string]$CompilationParams['ruleset']
    if (-not $ruleset) {
        $parameters.rulesetValidated = $true
    }
    else {
        if ((Split-Path $ruleset -Leaf) -cne 'run-alpipeline.ruleset.json') {
            throw 'Unexpected final ruleset.'
        }
        $rules = Get-Content -LiteralPath $ruleset -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($rules.PSObject.Properties['rules'] -or @($rules.includedRuleSets).Count -ne 1 -or $rules.includedRuleSets[0].action -cne 'Default') {
            throw 'Helper ruleset was changed or extended.'
        }
        $copRuleset = Join-Path $CompilationParams.appProjectFolder 'appsource.default.ruleset.json'
        $original = Join-Path (Split-Path $helper.ScriptBlock.File -Parent) 'appsource.default.ruleset.json'
        if ((Get-FileReceipt $copRuleset).sha256 -cne (Get-FileReceipt $original).sha256 -or
            (Split-Path $rules.includedRuleSets[0].path -Leaf) -cne 'appsource.default.ruleset.json') {
            throw 'AppSource default ruleset provenance mismatch.'
        }
        $parameters.rulesetValidated = $true
        $parameters.ruleset = Get-FileReceipt $ruleset
        $parameters.appSourceRuleset = Get-FileReceipt $copRuleset
    }
    $sources = @()
    foreach ($file in Get-ChildItem -LiteralPath $CompilationParams.appProjectFolder -Recurse -File -Filter '*.al') {
        $sources += @{ file = $file.FullName.Substring($Root.Length).TrimStart('/', '\'); sha256 = (Get-FileReceipt $file.FullName).sha256 }
    }
    if ($sources.Count -eq 0) {
        throw 'No actual AL sources captured.'
    }
    Invoke-Gate 'post' @{
        context = $context
        appType = $AppType
        appFile = $AppFile[0]
        symbolsFolder = $CompilationParams.appSymbolsFolder
        compilerSymbolsFolder = (Join-Path $CompilationParams.compilerFolder 'symbols')
        parameters = $parameters
        sourceFiles = $sources
    }
    return
}

$signature = $null
if ($Stage -eq 'Signed') {
    if ($env:OS -ne 'Windows_NT' -or -not (Get-Command Get-AuthenticodeSignature -ErrorAction SilentlyContinue)) {
        throw 'Windows NAVX signature provider/trust/SIP unavailable; signature proof blocked.'
    }
    $files = @(Get-ChildItem -LiteralPath (Join-Path $Root '.buildartifacts/Apps') -Filter '*.app' -File)
    if ($files.Count -ne 1) {
        throw 'Missing/ambiguous actual signed shipping package.'
    }
    $verified = Get-AuthenticodeSignature -LiteralPath $files[0].FullName
    if ($verified.Status -ne 'Valid' -or -not $verified.SignerCertificate) {
        throw "NAVX signature/trust verification failed: $($verified.Status). Missing SIP/tool/trust is not a pass."
    }
    $signature = @{
        status = 'Valid'
        signerThumbprint = $verified.SignerCertificate.Thumbprint
        provider = 'Windows Get-AuthenticodeSignature'
        sha256 = (Get-FileReceipt $files[0].FullName).sha256
    }
}
$finalRequest = @{ context = $context; signature = $signature }
if ($Stage -in @('Finalize', 'Pipeline', 'Signed')) {
    $statePath = Join-Path $directory 'state.json'
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
        throw 'PipelineInitialize receipt missing before finalize/pipeline/signed.'
    }
    $state = Get-Content -LiteralPath $statePath -Raw -Encoding UTF8 | ConvertFrom-Json
    $reuse = Get-ProductReuseRequest -RepositoryRoot $Root -State $state -Mode $context.mode
    if ($null -ne $reuse) {
        if ($Stage -eq 'Signed') {
            throw 'Signed stage requires a current-run product compile receipt; baseline reuse is not accepted.'
        }
        $finalRequest.productReuse = $reuse
    }
}
Invoke-Gate $Stage.ToLowerInvariant() $finalRequest
}
