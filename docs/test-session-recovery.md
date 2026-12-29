# Test session recovery

Warehouse's AL-Go test hook runs the existing test pass with the caller's
parameters, runner, selection and interaction timeout. It does not partition
tests into Orchestrator's isolation groups or use Orchestrator's source inventory.

The implementation is ported from Orchestrator `main` at
`bda3523f445ed6fa7adb75e1e7c5a77f8875a0f3` (the recovery introduced by
[Orchestrator #421](https://github.com/businesscentralal/bc-origo-bifrost-orchestrator/pull/421)).
[Warehouse #209](https://github.com/businesscentralal/bc-origo-bifrost-warehouse/issues/209)
and [its implementation ruling](https://github.com/businesscentralal/bc-origo-bifrost-warehouse/issues/209#issuecomment-8142195610)
authorize the six CI paths in this change.

## Recovery and results

One budget permits at most two replacement sessions in the Test job. Opening
the test tool, loading the test list and resuming execution all charge that
same budget before the replacement starts, including a failed replacement open.
The budget survives another invocation of the hook in the same host process.

The helper adapter records the actual selected codeunits and test methods.
Only complete successful codeunits advance the durable checkpoint. After a
recognized transport failure, their XML results are retained and the first
uncommitted codeunit runs again from its start, followed by the remaining ones.
The adapter checks completion and result counts before accepting a full pass.
Recorded AL failures, skips, unknown/partial results and unreadable XML cannot
authorize recovery. Available genuine results are kept on terminal failure.

Exhaustion reports the received in-flight codeunit when known, otherwise the
last completed and next pending codeunit and phase. It does not claim that a
pending codeunit started. The progress journal is retained with the artifacts;
the helper source bytes and the previous progress environment are restored.

The adapter requires BcContainerHelper **6.1.21**, normalized
`AppHandling/PsTestFunctions.ps1` SHA256
`401e57cca1e3edfd73448e260747b450a0a1f55d585d90750ba93ac21531ae33`,
and the expected fast-runner structure. The published PowerShell Gallery source
was checked locally; the PR's CI must confirm its loaded version/source too.
The change does not set a different helper version or timeout.

## Offline verification

Run `pwsh -NoProfile -File tools/Test-BifrostPipeline.ps1`. It invokes both
recovery scripts in separate processes so their mocks cannot leak into the
pipeline or each other. No Business Central or provider connection is made.

- `Test-ClientServicesOpenRetry.ps1`: opening, null error details, malformed or
  missing results, credential refusal, test-list retries, and the job budget
  across repeated hook invocations.
- `Test-ClientServicesResume.ps1`: drops inside/between codeunits, two/three
  drops, mixed opening/list/execution drops, a failed replacement open, a real
  failure before a drop, missing codeunits, unreadable XML, exact-once retained
  results, original timeout, cleanup and exhaustion diagnostics.
- Optional `-HelperSourcePath <PsTestFunctions.ps1>` on the resume script also
  exercises the genuine pinned helper's adapted fast loop with a fake transport,
  including version/source rejection and complete failed/skipped suites. Four
  cases run the whole hook around that loop: a list drop in a single block, a
  drop in a later block, a caller range that is not widened, and a helper that
  returns early without an exception. The last one must fail the job and name
  the last completed and next pending codeunit.

`tools/Test-SharedAlpacaContainer.ps1` remains the independent guard for the
existing paired-build lifecycle.

## CI acceptance

The latest green main baseline used for #209 is
[run 51875603690](https://github.com/businesscentralal/bc-origo-bifrost-warehouse/actions/runs/51875603690),
commit `2f17cc352f0c58bce97585e897e3c2eaf57f91d0`: **75 codeunits, 731 tests**.
At main `5992e20af87ee0e9b8ab61f2be60a40831574ce1`, the source contains
**77 test codeunits and 771 tests**: all baseline tests plus 40 added tests
from #193, #191, #190 and #188. This change adds no AL tests or exclusions.
Compare the PR's complete results with that baseline plus subsequent additions;
a naturally drop-free green run is sufficient when the offline recovery tests
pass. Do not trigger extra CI runs to provoke a drop.

The top-level `incrementalBuilds.onPull_Request` setting is `false`. PR builds
must compile the product app rather than report `Using prebuilt app` for it.
The PR's Current state records the full candidate SHA and the paired CI result.

No message contract, page, translation, permission, AL object or published help
changes. UI/MCP checks and screenshots are not applicable to this CI-only change.
