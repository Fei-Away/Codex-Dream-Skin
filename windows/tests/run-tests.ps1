[CmdletBinding()]
param([switch]$EngineOnly)

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $Root 'scripts\common-windows.ps1')
. (Join-Path $Root 'scripts\theme-windows.ps1')
. (Join-Path $Root 'scripts\localization-windows.ps1')
& (Join-Path $PSScriptRoot 'theme-manager-maintenance.tests.ps1')
& (Join-Path $PSScriptRoot 'codex-home.tests.ps1')
& (Join-Path $PSScriptRoot 'state-timestamp.tests.ps1')
& (Join-Path $PSScriptRoot 'tray-process.tests.ps1')
& (Join-Path $PSScriptRoot 'tray-process-native.tests.ps1')
& (Join-Path $PSScriptRoot 'apply-images.tests.ps1')

if ((Resolve-DreamSkinLanguage -Language 'zh-CN') -cne 'zh-CN' -or
  (Resolve-DreamSkinLanguage -Language 'en-US') -cne 'en-US') {
  throw 'Explicit Windows language overrides did not resolve deterministically.'
}
if ((Get-DreamSkinText -Key 'Apply' -Language 'zh-CN') -cne '应用或重新应用' -or
  (Get-DreamSkinText -Key 'Apply' -Language 'en-US') -cne 'Apply or reapply' -or
  (Get-DreamSkinText -Key 'Applied' -Language 'en-US' -FormatArguments @('Paper')) -cne 'Applied: Paper') {
  throw 'Windows tray localization returned incorrect copy.'
}
$languageState = Join-Path ([System.IO.Path]::GetTempPath()) ('dreamskin-language-' + [Guid]::NewGuid().ToString('N'))
$originalLanguageOverride = $env:DREAMSKIN_LANG
try {
  $env:DREAMSKIN_LANG = $null
  Set-DreamSkinLanguage -Language 'zh-CN' -StateRoot $languageState
  if ((Resolve-DreamSkinLanguage -Language '' -StateRoot $languageState) -cne 'zh-CN' -or
    (Get-DreamSkinLanguagePreference -StateRoot $languageState) -cne 'zh-CN') {
    throw 'Windows language preference did not persist.'
  }
  Set-DreamSkinLanguage -Language 'system' -StateRoot $languageState
  if ((Get-DreamSkinLanguagePreference -StateRoot $languageState) -cne 'system') {
    throw 'Windows system-language preference did not clear the override.'
  }
} finally {
  $env:DREAMSKIN_LANG = $originalLanguageOverride
  Remove-Item -LiteralPath $languageState -Recurse -Force -ErrorAction SilentlyContinue
}

$temporaryRoot = Join-Path ([System.IO.Path]::GetTempPath()) "codex-dream-skin-tests-$PID-$([guid]::NewGuid().ToString('N'))"
New-Item -ItemType Directory -Path $temporaryRoot | Out-Null

try {
  $runtimeSourceName = 'runtime source ' + (-join @([char]0x6D4B, [char]0x8BD5))
  $runtimeSourceRoot = Join-Path $temporaryRoot $runtimeSourceName
  $runtimeStateRoot = Join-Path $temporaryRoot 'runtime-state'
  New-Item -ItemType Directory -Path $runtimeSourceRoot | Out-Null
  Copy-Item -LiteralPath (Join-Path $Root 'VERSION') -Destination $runtimeSourceRoot -Force
  foreach ($directoryName in @('assets', 'scripts', 'presets')) {
    Copy-Item -LiteralPath (Join-Path $Root $directoryName) -Destination $runtimeSourceRoot `
      -Recurse -Force -ErrorAction Stop
  }
  $runtimeNodeDirectory = Join-Path $runtimeSourceRoot 'runtime\node'
  New-Item -ItemType Directory -Path $runtimeNodeDirectory -Force | Out-Null
  $pathNode = Get-Command node.exe -ErrorAction SilentlyContinue
  if (-not $pathNode) { $pathNode = Get-Command node -ErrorAction Stop }
  $unicodeNodePath = Join-Path $runtimeNodeDirectory 'node.exe'
  Copy-Item -LiteralPath $pathNode.Source -Destination $unicodeNodePath -Force
  $unicodeNode = Get-DreamSkinValidatedNodeRuntime -Path $unicodeNodePath
  if (-not (Test-DreamSkinPathEqual -Left $unicodeNode.Path -Right $unicodeNodePath)) {
    throw "Node executable path did not survive a Unicode PowerShell round-trip: $($unicodeNode.Path)"
  }
  try {
    $null = ConvertFrom-DreamSkinUtf8Base64 -Value '////'
    throw 'Invalid UTF-8 from the Node path probe was accepted.'
  } catch {
    if ($_.Exception.Message -notmatch 'invalid data') { throw }
  }
  $realNativeInvoker = (Get-Command Invoke-DreamSkinNative -CommandType Function).ScriptBlock
  try {
    function Invoke-DreamSkinNative {
      param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string[]]$ArgumentList = @(),
        [switch]$DiscardStderr
      )
      if ($ArgumentList -contains 'process.versions.node') {
        return [pscustomobject]@{ Output = @('22.23.1'); ExitCode = 0 }
      }
      return [pscustomobject]@{ Output = @('////'); ExitCode = 0 }
    }
    $invalidPathProbeRejected = $false
    try {
      $null = Get-DreamSkinValidatedNodeRuntime -Path $unicodeNodePath
    } catch {
      if ($_.Exception.Message -notmatch '\(invalid-output\)') { throw }
      $invalidPathProbeRejected = $true
    }
    if (-not $invalidPathProbeRejected) {
      throw 'Invalid Node path probe output fell back to the candidate executable.'
    }
  } finally {
    Set-Item -Path Function:\Invoke-DreamSkinNative -Value $realNativeInvoker
  }
  [System.IO.File]::WriteAllText(
    (Join-Path $runtimeNodeDirectory 'LICENSE'),
    'Node.js runtime license fixture',
    [System.Text.UTF8Encoding]::new($false)
  )
  $zoneMarkedSourceScript = Join-Path $runtimeSourceRoot 'scripts\start-dream-skin.ps1'
  Set-Content -LiteralPath $zoneMarkedSourceScript -Stream 'Zone.Identifier' `
    -Value "[ZoneTransfer]`r`nZoneId=3`r`n" -Encoding Ascii
  if (@(Get-Item -LiteralPath $zoneMarkedSourceScript -Stream 'Zone.Identifier').Count -ne 1) {
    throw 'Runtime test could not create an Internet-zone marker on its source fixture.'
  }

  $engine = Install-DreamSkinRuntimeEngine -SkillRoot $runtimeSourceRoot -StateRoot $runtimeStateRoot
  $sourcePrefix = $runtimeSourceRoot.TrimEnd('\') + '\'
  $runtimeSourceFiles = @((Get-Item -LiteralPath (Join-Path $runtimeSourceRoot 'VERSION'))) + @(
    Get-ChildItem -LiteralPath (Join-Path $runtimeSourceRoot 'assets'), `
      (Join-Path $runtimeSourceRoot 'scripts'), (Join-Path $runtimeSourceRoot 'presets'), `
      (Join-Path $runtimeSourceRoot 'runtime') `
      -Recurse -File -Force
  )
  $runtimeEngineFiles = @((Get-Item -LiteralPath $engine.Version)) + @(
    Get-ChildItem -LiteralPath (Join-Path $engine.Root 'assets'), `
      (Join-Path $engine.Root 'scripts'), (Join-Path $engine.Root 'presets'), `
      (Join-Path $engine.Root 'runtime') `
      -Recurse -File -Force
  )
  if ($runtimeSourceFiles.Count -ne $runtimeEngineFiles.Count -or
    -not (Test-DreamSkinPathWithin -Path $engine.CommunityApply -Root $runtimeStateRoot) -or
    -not (Test-Path -LiteralPath $engine.CommunityApply -PathType Leaf) -or
    -not (Test-DreamSkinPathWithin -Path $engine.Start -Root $runtimeStateRoot) -or
    -not (Test-DreamSkinPathWithin -Path $engine.Restore -Root $runtimeStateRoot) -or
    -not (Test-DreamSkinPathWithin -Path $engine.Tray -Root $runtimeStateRoot) -or
    -not (Test-Path -LiteralPath (Join-Path $engine.Runtime 'node\node.exe') -PathType Leaf)) {
    throw 'Installed runtime paths are incomplete or still point outside the managed state root.'
  }
  foreach ($sourceFile in $runtimeSourceFiles) {
    $relative = $sourceFile.FullName.Substring($sourcePrefix.Length)
    $installedFile = Join-Path $engine.Root $relative
    if (-not (Test-Path -LiteralPath $installedFile -PathType Leaf) -or
      (Get-FileHash -Algorithm SHA256 -LiteralPath $sourceFile.FullName).Hash -cne
      (Get-FileHash -Algorithm SHA256 -LiteralPath $installedFile).Hash) {
      throw "Installed runtime hash does not match its source: $relative"
    }
  }
  if (@(Get-Item -LiteralPath $engine.Start -Stream 'Zone.Identifier' `
    -ErrorAction SilentlyContinue).Count -ne 0) {
    throw 'Installed runtime retained an Internet-zone marker and cannot use RemoteSigned safely.'
  }

  [System.IO.File]::WriteAllText((Join-Path $engine.Root 'stale-runtime.txt'), 'stale')
  [System.IO.File]::WriteAllText((Join-Path $runtimeSourceRoot 'scripts\runtime-update.test'), 'updated')
  $realRuntimeCleanup = (Get-Command Remove-DreamSkinRuntimeTree -CommandType Function).ScriptBlock
  $previousWarningPreference = $WarningPreference
  $runtimeCleanupFailure = @{ Triggered = $false }
  try {
    $WarningPreference = 'Stop'
    function Remove-DreamSkinRuntimeTree {
      param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$StateRoot
      )
      if ([System.IO.Path]::GetFileName($Path) -like '.engine-backup-*') {
        $runtimeCleanupFailure.Triggered = $true
        throw 'forced runtime backup cleanup failure'
      }
      & $realRuntimeCleanup -Path $Path -StateRoot $StateRoot
    }

    $runtimeUpdateReportedFailure = $false
    try {
      $engine = Install-DreamSkinRuntimeEngine -SkillRoot $runtimeSourceRoot -StateRoot $runtimeStateRoot
    } catch {
      $runtimeUpdateReportedFailure = $true
    }
    if (-not $runtimeCleanupFailure.Triggered -or $runtimeUpdateReportedFailure -or
      (Test-Path -LiteralPath (Join-Path $engine.Root 'stale-runtime.txt')) -or
      (Read-DreamSkinUtf8File -Path (Join-Path $engine.Root 'scripts\runtime-update.test')) -cne 'updated') {
      throw 'Runtime reinstall did not commit cleanly when old-engine cleanup failed.'
    }
  } finally {
    $WarningPreference = $previousWarningPreference
    Set-Item -Path Function:\Remove-DreamSkinRuntimeTree -Value $realRuntimeCleanup
  }
  foreach ($runtimeBackup in Get-ChildItem -LiteralPath $runtimeStateRoot -Directory -Force |
    Where-Object { $_.Name -like '.engine-backup-*' }) {
    Remove-DreamSkinRuntimeTree -Path $runtimeBackup.FullName -StateRoot $runtimeStateRoot
  }

  $missingBundledNodeRoot = Join-Path $temporaryRoot 'missing-bundled-node-source'
  Copy-Item -LiteralPath $runtimeSourceRoot -Destination $missingBundledNodeRoot -Recurse -Force
  Remove-Item -LiteralPath (Join-Path $missingBundledNodeRoot 'runtime\node\LICENSE') -Force
  $engineSentinelHash = (Get-FileHash -Algorithm SHA256 `
    -LiteralPath (Join-Path $engine.Root 'scripts\runtime-update.test')).Hash
  $missingBundledNodeRejected = $false
  try {
    $null = Install-DreamSkinRuntimeEngine -SkillRoot $missingBundledNodeRoot `
      -StateRoot $runtimeStateRoot
  } catch {
    $missingBundledNodeRejected = $true
  }
  if (-not $missingBundledNodeRejected -or
    (Get-FileHash -Algorithm SHA256 `
      -LiteralPath (Join-Path $engine.Root 'scripts\runtime-update.test')).Hash -cne $engineSentinelHash) {
    throw 'An incomplete bundled Node runtime replaced the previously valid managed engine.'
  }

  $invalidRuntimeRoot = Join-Path $temporaryRoot 'invalid-runtime-source'
  New-Item -ItemType Directory -Path $invalidRuntimeRoot | Out-Null
  foreach ($directoryName in @('assets', 'scripts')) {
    Copy-Item -LiteralPath (Join-Path $runtimeSourceRoot $directoryName) -Destination $invalidRuntimeRoot `
      -Recurse -Force -ErrorAction Stop
  }
  Remove-Item -LiteralPath (Join-Path $invalidRuntimeRoot 'scripts\start-dream-skin.ps1') -Force
  $invalidRuntimeRejected = $false
  try {
    $null = Install-DreamSkinRuntimeEngine -SkillRoot $invalidRuntimeRoot -StateRoot $runtimeStateRoot
  } catch {
    $invalidRuntimeRejected = $true
  }
  if (-not $invalidRuntimeRejected -or
    -not (Test-Path -LiteralPath $engine.Start -PathType Leaf) -or
    -not (Test-Path -LiteralPath (Join-Path $engine.Root 'scripts\runtime-update.test') -PathType Leaf) -or
    @(Get-ChildItem -LiteralPath $runtimeStateRoot -Force | Where-Object {
      $_.Name -like '.engine-staging-*' -or $_.Name -like '.engine-backup-*'
    }).Count -ne 0) {
    throw 'An invalid runtime source changed the installed engine or left transaction artifacts.'
  }

  $nestedStateRoot = Join-Path $runtimeSourceRoot 'scripts\nested-state'
  $nestedStateRejected = $false
  try {
    $null = Install-DreamSkinRuntimeEngine -SkillRoot $runtimeSourceRoot -StateRoot $nestedStateRoot
  } catch {
    $nestedStateRejected = $true
  }
  if (-not $nestedStateRejected -or (Test-Path -LiteralPath $nestedStateRoot)) {
    throw 'Runtime install allowed its state root to recurse into the copied source tree.'
  }

  $installSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\install-dream-skin.ps1')
  $commonSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\common-windows.ps1')
  $hashVerificationIndex = $commonSource.IndexOf(
    'Staged Dream Skin runtime failed hash verification', [System.StringComparison]::Ordinal
  )
  $unblockIndex = $commonSource.IndexOf(
    'Unblock-File -LiteralPath $runtimeScript.FullName', [System.StringComparison]::Ordinal
  )
  if ($hashVerificationIndex -lt 0 -or $unblockIndex -le $hashVerificationIndex) {
    throw 'Runtime scripts are not unblocked only after staged byte-content verification.'
  }
  foreach ($requiredNodeBehavior in @(
    'runtime\node\node.exe',
    'runtime\node\LICENSE',
    '$sourceHasBundledRuntime',
    'Get-DreamSkinValidatedNodeRuntime',
    'Assert-DreamSkinTrustedNodeImage'
  )) {
    if (-not $commonSource.Contains($requiredNodeBehavior)) {
      throw "Bundled Node.js discovery is missing: $requiredNodeBehavior"
    }
  }
  # The Node runtime executes every validator we own (Safe CSS, theme package,
  # image metadata, injector), so its path must not be redirectable by anyone
  # who can write HKCU\Environment without admin rights.
  if ($commonSource.Contains('$env:CODEX_DREAM_SKIN_NODE')) {
    throw 'The Node.js runtime path must not be overridable through an environment variable.'
  }
  # A bundled runtime, when present, wins over PATH. The source tree has no
  # bundled copy, so PATH stays reachable for the suite -- but every candidate,
  # bundled or not, is funnelled through the same signature gate below.
  $bundledIndex = $commonSource.IndexOf(
    'Get-DreamSkinValidatedNodeRuntime -Path $bundledNode', [System.StringComparison]::Ordinal
  )
  $pathFallbackIndex = $commonSource.IndexOf(
    'Get-Command node.exe -ErrorAction SilentlyContinue', [System.StringComparison]::Ordinal
  )
  if ($bundledIndex -lt 0 -or $pathFallbackIndex -le $bundledIndex) {
    throw 'The bundled Node.js runtime must be preferred over whatever PATH resolves to.'
  }
  # Authenticity must be proven before the binary runs; `node -p` is execution.
  $trustIndex = $commonSource.IndexOf(
    'Assert-DreamSkinTrustedNodeImage -Path $candidate', [System.StringComparison]::Ordinal
  )
  $probeIndex = $commonSource.IndexOf(
    "Invoke-DreamSkinNative -FilePath `$candidate", [System.StringComparison]::Ordinal
  )
  if ($trustIndex -lt 0 -or $probeIndex -le $trustIndex) {
    throw 'The Node.js runtime is executed before its signature is verified.'
  }
  foreach ($requiredUnicodeProbeContract in @(
    'ConvertFrom-DreamSkinUtf8Base64',
    'Buffer.from(process.execPath, ''utf8'').toString(''base64'')',
    'invalid-output', 'path-not-found', 'empty-output', 'probe-exit'
  )) {
    if (-not $commonSource.Contains($requiredUnicodeProbeContract)) {
      throw "Unicode-safe Node path probe is missing: $requiredUnicodeProbeContract"
    }
  }
  $trayGuardIndex = $installSource.IndexOf('if (Test-DreamSkinTrayActive)', [System.StringComparison]::Ordinal)
  $engineInstallIndex = $installSource.IndexOf('$engine = Install-DreamSkinRuntimeEngine', [System.StringComparison]::Ordinal)
  if ($trayGuardIndex -lt 0 -or $engineInstallIndex -le $trayGuardIndex) {
    throw 'Installer does not reject an active source-bound tray before replacing the runtime engine.'
  }
  foreach ($requiredShortcutBinding in @(
    '$startScript = $engine.Start',
    '$restoreScript = $engine.Restore',
    '$trayScript = $engine.Tray',
    '$shortcut.WorkingDirectory = $engine.Root',
    '$restore.WorkingDirectory = $engine.Root',
    '$tray.WorkingDirectory = $engine.Root'
  )) {
    if (-not $installSource.Contains($requiredShortcutBinding)) {
      throw "Installer shortcut still depends on its source checkout: $requiredShortcutBinding"
    }
  }
  if ([regex]::Matches($installSource, '-ExecutionPolicy RemoteSigned').Count -ne 4 -or
    $installSource.Contains('-ExecutionPolicy Bypass')) {
    throw 'Installer shortcuts or tray launch still bypass the PowerShell execution policy.'
  }

  Remove-Item -LiteralPath $runtimeSourceRoot -Recurse -Force
  foreach ($installedScript in Get-ChildItem -LiteralPath $engine.Scripts -Filter '*.ps1' -File) {
    $tokens = $null
    $parseErrors = $null
    [System.Management.Automation.Language.Parser]::ParseFile(
      $installedScript.FullName, [ref]$tokens, [ref]$parseErrors
    ) | Out-Null
    if ($parseErrors.Count -gt 0) {
      throw "Installed runtime script failed to parse after its source checkout was removed: $($installedScript.Name)"
    }
  }
  if (-not (Test-Path -LiteralPath $engine.CommunityApply -PathType Leaf) -or
    -not (Test-Path -LiteralPath $engine.Start -PathType Leaf) -or
    -not (Test-Path -LiteralPath $engine.Restore -PathType Leaf) -or
    -not (Test-Path -LiteralPath $engine.Tray -PathType Leaf)) {
    throw 'Installed launch, restore, or tray entry point disappeared with the source checkout.'
  }
  Remove-Item -LiteralPath $invalidRuntimeRoot, $runtimeStateRoot -Recurse -Force

  if ($EngineOnly) {
    Write-Host 'PASS: managed runtime staging, replacement, invalid-source guard, and source-independent shortcuts.'
    return
  }

  $atomicTestRoot = Join-Path $temporaryRoot 'atomic-writer'
  New-Item -ItemType Directory -Path $atomicTestRoot | Out-Null
  $atomicReplacePath = Join-Path $atomicTestRoot 'atomic-replace.txt'
  [System.IO.File]::WriteAllText($atomicReplacePath, 'before')
  Write-DreamSkinUtf8FileAtomically -Path $atomicReplacePath -Content 'after'
  if ((Read-DreamSkinUtf8File -Path $atomicReplacePath) -cne 'after') {
    throw 'Atomic writer did not replace an existing file under Windows PowerShell.'
  }
  $atomicArtifacts = @(Get-ChildItem -LiteralPath $atomicTestRoot -Force |
    Where-Object { $_.FullName -ne $atomicReplacePath })
  if ($atomicArtifacts.Count -ne 0) {
    throw 'Atomic writer left internal replacement artifacts behind.'
  }
  Remove-Item -LiteralPath $atomicReplacePath -Force
  Remove-Item -LiteralPath $atomicTestRoot -Force

  $realAtomicCleanup = (Get-Command Remove-DreamSkinAtomicArtifact -CommandType Function).ScriptBlock
  $previousWarningPreference = $WarningPreference
  $cleanupFailure = @{ Triggered = $false }
  try {
    $WarningPreference = 'Stop'
    function Remove-DreamSkinAtomicArtifact {
      param([Parameter(Mandatory = $true)][string]$Path)
      if ($Path -like '*.replace-backup') {
        $cleanupFailure.Triggered = $true
        throw 'forced atomic replacement-backup cleanup failure'
      }
      if ([System.IO.File]::Exists($Path)) {
        [System.IO.File]::Delete($Path)
      }
    }

    $cleanupFailurePath = Join-Path $temporaryRoot 'atomic-cleanup-failure.txt'
    [System.IO.File]::WriteAllText($cleanupFailurePath, 'before')
    $cleanupFailureReported = $false
    try {
      Write-DreamSkinUtf8FileAtomically -Path $cleanupFailurePath -Content 'after'
    } catch {
      $cleanupFailureReported = $true
    }
    if (-not $cleanupFailure.Triggered -or $cleanupFailureReported -or
      (Read-DreamSkinUtf8File -Path $cleanupFailurePath) -cne 'after') {
      throw 'A committed atomic write was reported as failed when cleanup failed.'
    }

    $cleanupConfigPath = Join-Path $temporaryRoot 'cleanup-failure-config.toml'
    $cleanupBackupPath = Join-Path $temporaryRoot 'cleanup-failure-config.before.toml'
    $cleanupOriginal = "model = `"gpt-5`"`r`n`r`n[desktop]`r`nappearanceTheme = `"system`"`r`n"
    [System.IO.File]::WriteAllText(
      $cleanupConfigPath,
      $cleanupOriginal,
      [System.Text.UTF8Encoding]::new($false, $true)
    )
    $cleanupOriginalBytes = [System.IO.File]::ReadAllBytes($cleanupConfigPath)
    Install-DreamSkinBaseTheme -ConfigPath $cleanupConfigPath -BackupPath $cleanupBackupPath
    if (-not (Test-Path -LiteralPath $cleanupBackupPath) -or
      -not (Test-DreamSkinBytesEqual -Left $cleanupOriginalBytes `
        -Right ([System.IO.File]::ReadAllBytes($cleanupBackupPath)))) {
      throw 'Atomic cleanup failure removed or changed the durable pre-install config backup.'
    }
  } finally {
    $WarningPreference = $previousWarningPreference
    Set-Item -Path Function:\Remove-DreamSkinAtomicArtifact -Value $realAtomicCleanup
  }

  $realAppearanceMarkerWriter = (Get-Command Write-DreamSkinAppearanceMarker -CommandType Function).ScriptBlock
  try {
    function Write-DreamSkinAppearanceMarker {
      param([Parameter(Mandatory = $true)][string]$BackupPath)
      throw 'forced appearance-marker write failure'
    }
    $markerFailureConfig = Join-Path $temporaryRoot 'marker-failure-config.toml'
    $markerFailureBackup = Join-Path $temporaryRoot 'marker-failure-config.before.toml'
    $markerFailureOriginal = "model = `"gpt-5`"`r`n`r`n[desktop]`r`nappearanceTheme = `"system`"`r`n"
    [System.IO.File]::WriteAllText(
      $markerFailureConfig,
      $markerFailureOriginal,
      [System.Text.UTF8Encoding]::new($false, $true)
    )
    $markerFailureBytes = [System.IO.File]::ReadAllBytes($markerFailureConfig)
    $markerFailureRejected = $false
    try {
      Install-DreamSkinBaseTheme -ConfigPath $markerFailureConfig -BackupPath $markerFailureBackup
    } catch {
      $markerFailureRejected = $true
    }
    if (-not $markerFailureRejected -or
      -not (Test-DreamSkinBytesEqual -Left $markerFailureBytes `
        -Right ([System.IO.File]::ReadAllBytes($markerFailureConfig))) -or
      (Test-Path -LiteralPath $markerFailureBackup) -or
      (Test-Path -LiteralPath (Get-DreamSkinAppearanceMarkerPath -BackupPath $markerFailureBackup))) {
      throw 'Appearance-marker failure changed config or discarded transaction consistency.'
    }
  } finally {
    Set-Item -Path Function:\Write-DreamSkinAppearanceMarker -Value $realAppearanceMarkerWriter
  }

  # A legacy upgrade can already have a durable backup but no appearance
  # marker. If the marker commits and the config commit then fails, the marker
  # must return to a logical-absence state so restore continues to recognize
  # the legacy light trio and recovers the saved appearanceTheme.
  $realAtomicBytesWriter = (Get-Command Write-DreamSkinBytesAtomically -CommandType Function).ScriptBlock
  $legacyCommitFailureConfig = Join-Path $temporaryRoot 'legacy-commit-failure.toml'
  $legacyCommitFailureBackup = Join-Path $temporaryRoot 'legacy-commit-failure.before.toml'
  $legacyOriginal = "model = `"gpt-5`"`r`n`r`n[desktop]`r`n$($script:DreamSkinLegacyAppearanceTheme)`r`n$($script:DreamSkinManagedLightCodeTheme)`r`n$($script:DreamSkinManagedLightChromeTheme)`r`n"
  $legacyBackup = "model = `"gpt-5`"`r`n`r`n[desktop]`r`nappearanceTheme = `"system`"`r`n"
  [System.IO.File]::WriteAllText(
    $legacyCommitFailureConfig,
    $legacyOriginal,
    [System.Text.UTF8Encoding]::new($false, $true)
  )
  [System.IO.File]::WriteAllText(
    $legacyCommitFailureBackup,
    $legacyBackup,
    [System.Text.UTF8Encoding]::new($false, $true)
  )
  $legacyOriginalBytes = [System.IO.File]::ReadAllBytes($legacyCommitFailureConfig)
  $legacyBackupBytes = [System.IO.File]::ReadAllBytes($legacyCommitFailureBackup)
  $legacyCommitFailureRejected = $false
  try {
    function Write-DreamSkinBytesAtomically {
      param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][byte[]]$Bytes,
        [AllowNull()][byte[]]$ExpectedBytes
      )
      if ([System.IO.Path]::GetFullPath($Path) -ieq
        [System.IO.Path]::GetFullPath($legacyCommitFailureConfig)) {
        throw 'forced config commit failure after marker write'
      }
      & $realAtomicBytesWriter @PSBoundParameters
    }
    try {
      Install-DreamSkinBaseTheme -ConfigPath $legacyCommitFailureConfig `
        -BackupPath $legacyCommitFailureBackup
    } catch {
      $legacyCommitFailureRejected = $true
    }
  } finally {
    Set-Item -Path Function:\Write-DreamSkinBytesAtomically -Value $realAtomicBytesWriter
  }
  $legacyFailureMarker = Read-DreamSkinAppearanceMarker -BackupPath $legacyCommitFailureBackup
  if (-not $legacyCommitFailureRejected -or
    -not (Test-DreamSkinBytesEqual -Left $legacyOriginalBytes `
      -Right ([System.IO.File]::ReadAllBytes($legacyCommitFailureConfig))) -or
    -not (Test-DreamSkinBytesEqual -Left $legacyBackupBytes `
      -Right ([System.IO.File]::ReadAllBytes($legacyCommitFailureBackup))) -or
    -not (Test-DreamSkinAppearanceMarkerLogicalAbsent -Marker $legacyFailureMarker)) {
    throw 'Legacy config commit failure did not restore logical marker absence or changed the backup.'
  }
  Restore-DreamSkinBaseTheme -ConfigPath $legacyCommitFailureConfig `
    -BackupPath $legacyCommitFailureBackup
  if ((Read-DreamSkinUtf8File -Path $legacyCommitFailureConfig) -notmatch 'appearanceTheme = "system"') {
    throw 'Legacy restore did not recover appearanceTheme after marker cleanup.'
  }

  $configPath = Join-Path $temporaryRoot 'config.toml'
  $backupPath = Join-Path $temporaryRoot 'config.before-dream-skin.toml'
  $projectName = -join @([char]0x4EE3, [char]0x7801, [char]0x9879, [char]0x76EE, [char]0x7532)
  $laterValue = -join @([char]0x4FDD, [char]0x7559)
  $sample = "model = `"gpt-5`"`r`n`r`n[other]`r`nappearanceTheme = `"keep-other`"`r`n`r`n[projects.'C:\$projectName']`r`ntrust_level = `"trusted`"`r`n`r`n[desktop]`r`nappearanceTheme = `"system`"`r`nappearanceLightCodeThemeId = `"theme-`$special`"`r`n"
  $utf8NoBom = [System.Text.UTF8Encoding]::new($false, $true)
  [System.IO.File]::WriteAllText($configPath, $sample, $utf8NoBom)
  $originalBytes = [System.IO.File]::ReadAllBytes($configPath)

  Install-DreamSkinBaseTheme -ConfigPath $configPath -BackupPath $backupPath
  $installed = Read-DreamSkinUtf8File -Path $configPath
  if (-not $installed.Contains($projectName) -or $installed -notmatch 'appearanceTheme = "system"' -or
    $installed -notmatch 'appearanceLightCodeThemeId = "codex"') {
    throw 'Install changed a non-ASCII project name or failed to preserve the native appearance.'
  }
  if (-not (Test-Path -LiteralPath (Get-DreamSkinAppearanceMarkerPath -BackupPath $backupPath))) {
    throw 'Install did not record the appearance-preservation marker.'
  }
  $backupBytes = [System.IO.File]::ReadAllBytes($backupPath)
  if ([Convert]::ToBase64String($backupBytes) -cne [Convert]::ToBase64String($originalBytes)) {
    throw 'Install did not preserve an exact pre-change config backup.'
  }

  $written = [System.IO.File]::ReadAllBytes($configPath)
  if ($written.Length -ge 3 -and $written[0] -eq 0xEF -and $written[1] -eq 0xBB -and $written[2] -eq 0xBF) {
    throw 'Config writer added an unexpected UTF-8 BOM.'
  }

  $installed += "afterInstall = `"$laterValue`"`r`n"
  $installed = $installed -replace 'appearanceTheme = "system"', 'appearanceTheme = "dark"'
  Write-DreamSkinUtf8FileAtomically -Path $configPath -Content $installed
  Restore-DreamSkinBaseTheme -ConfigPath $configPath -BackupPath $backupPath
  $restored = Read-DreamSkinUtf8File -Path $configPath
  if (-not $restored.Contains($projectName) -or -not $restored.Contains($laterValue)) {
    throw 'Restore changed a project name or unrelated post-install setting.'
  }
  if ($restored -notmatch 'appearanceTheme = "dark"' -or -not $restored.Contains('appearanceLightCodeThemeId = "theme-$special"')) {
    throw 'Restore overwrote the user appearance or failed to restore the light code theme.'
  }
  if ($restored -notmatch '(?ms)^\[other\].*?appearanceTheme = "keep-other"') {
    throw 'Restore changed an appearance key outside the desktop section.'
  }

  $legacyConfigPath = Join-Path $temporaryRoot 'legacy-light.toml'
  $legacyBackupPath = Join-Path $temporaryRoot 'legacy-light.before.toml'
  $legacyCurrent = "[desktop]`r`n$($script:DreamSkinLegacyAppearanceTheme)`r`n$($script:DreamSkinManagedLightCodeTheme)`r`n$($script:DreamSkinManagedLightChromeTheme)`r`n"
  $legacyOriginal = "[desktop]`r`nappearanceTheme = `"system`"`r`nappearanceLightCodeThemeId = `"theme-original`"`r`nappearanceLightChromeTheme = { surface = `"original`" }`r`n"
  [System.IO.File]::WriteAllText($legacyConfigPath, $legacyCurrent, $utf8NoBom)
  [System.IO.File]::WriteAllText($legacyBackupPath, $legacyOriginal, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $legacyConfigPath -BackupPath $legacyBackupPath
  $legacyMigrated = Read-DreamSkinUtf8File -Path $legacyConfigPath
  if ($legacyMigrated -notmatch 'appearanceTheme = "system"' -or
    $legacyMigrated -notmatch 'appearanceLightCodeThemeId = "codex"') {
    throw 'Exact legacy managed light trio was not migrated to the saved native appearance.'
  }
  $legacyMigrated = $legacyMigrated -replace 'appearanceTheme = "system"', 'appearanceTheme = "dark"'
  Write-DreamSkinUtf8FileAtomically -Path $legacyConfigPath -Content $legacyMigrated
  Restore-DreamSkinBaseTheme -ConfigPath $legacyConfigPath -BackupPath $legacyBackupPath
  if ((Read-DreamSkinUtf8File -Path $legacyConfigPath) -notmatch 'appearanceTheme = "dark"') {
    throw 'A current install restore overwrote the user appearance after legacy migration.'
  }

  $lfConfigPath = Join-Path $temporaryRoot 'config-lf.toml'
  $lfBackupPath = Join-Path $temporaryRoot 'config-lf.before.toml'
  $lfOriginal = "model = `"gpt-5`"`n[projects.'C:\$projectName']`ntrust_level = `"trusted`"`n"
  [System.IO.File]::WriteAllText($lfConfigPath, $lfOriginal, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $lfConfigPath -BackupPath $lfBackupPath
  $lfInstalled = Read-DreamSkinUtf8File -Path $lfConfigPath
  if ($lfInstalled.Contains("`r") -or $lfInstalled -notmatch '(?m)^\[desktop\]$') {
    throw 'Install did not preserve LF line endings or create the desktop section.'
  }
  Restore-DreamSkinBaseTheme -ConfigPath $lfConfigPath -BackupPath $lfBackupPath
  $lfRestored = Read-DreamSkinUtf8File -Path $lfConfigPath
  if ($lfRestored.Contains("`r") -or $lfRestored -match '(?m)^\[desktop\]$' -or -not $lfRestored.Contains($projectName)) {
    throw 'Restore did not preserve LF content or remove the generated empty desktop section.'
  }

  $quotedConfigPath = Join-Path $temporaryRoot 'config-quoted.toml'
  $quotedBackupPath = Join-Path $temporaryRoot 'config-quoted.before.toml'
  $quotedOriginal = "[`"desktop`"] # retained comment`r`n`"appearanceTheme`" = `"system`"`r`n'appearanceLightCodeThemeId' = `"theme-`$special`"`r`n"
  [System.IO.File]::WriteAllText($quotedConfigPath, $quotedOriginal, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $quotedConfigPath -BackupPath $quotedBackupPath
  $quotedInstalled = Read-DreamSkinUtf8File -Path $quotedConfigPath
  if ([regex]::Matches($quotedInstalled, '(?m)^\s*\[(?:"desktop"|desktop)\]').Count -ne 1) {
    throw 'A commented or quoted desktop table was duplicated during install.'
  }
  Restore-DreamSkinBaseTheme -ConfigPath $quotedConfigPath -BackupPath $quotedBackupPath
  if ((Read-DreamSkinUtf8File -Path $quotedConfigPath) -cne $quotedOriginal) {
    throw 'Quoted desktop keys or a table-header comment were not restored exactly.'
  }

  $nestedConfigPath = Join-Path $temporaryRoot 'config-nested-themes.toml'
  $nestedBackupPath = Join-Path $temporaryRoot 'config-nested-themes.before.toml'
  $nestedTables = "[desktop.appearanceDarkChromeTheme]`r`naccent = `"#112233`"`r`n`r`n[desktop.appearanceDarkChromeTheme.fonts]`r`ncode = `"Cascadia Code`"`r`n`r`n[desktop.appearanceDarkChromeTheme.semanticColors]`r`ndiffAdded = `"#234567`"`r`n`r`n[desktop.appearanceLightChromeTheme]`r`naccent = `"#abcdef`"`r`n`r`n[desktop.appearanceLightChromeTheme.fonts]`r`nui = `"Microsoft YaHei UI`"`r`n`r`n[desktop.appearanceLightChromeTheme.semanticColors]`r`ndiffRemoved = `"#fedcba`"`r`n`r`n[`"desktop`".layout]`r`ndensity = `"compact`"`r`n"
  $nestedOriginal = "[desktop]`r`nappearanceTheme = `"system`"`r`nappearanceLightCodeThemeId = `"github-light`"`r`n`r`n$nestedTables"
  [System.IO.File]::WriteAllText($nestedConfigPath, $nestedOriginal, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $nestedConfigPath -BackupPath $nestedBackupPath
  $nestedInstalled = Read-DreamSkinUtf8File -Path $nestedConfigPath
  $nestedDesktop = Get-DreamSkinDesktopSection -Content $nestedInstalled
  if (-not $nestedDesktop.Body.Contains('appearanceTheme = "system"') -or
    -not $nestedDesktop.Body.Contains('appearanceLightCodeThemeId = "codex"')) {
    throw 'Install did not update scalar appearance settings beside nested desktop theme tables.'
  }
  if ([regex]::IsMatch($nestedDesktop.Body, '(?m)^[\t ]*appearanceLightChromeTheme[\t ]*=')) {
    throw 'Install wrote an inline light chrome theme beside the equivalent nested table.'
  }
  if (-not $nestedInstalled.Contains($nestedTables)) {
    throw 'Install changed native Codex chrome theme or unrelated nested desktop tables.'
  }
  Restore-DreamSkinBaseTheme -ConfigPath $nestedConfigPath -BackupPath $nestedBackupPath
  if ((Read-DreamSkinUtf8File -Path $nestedConfigPath) -cne $nestedOriginal) {
    throw 'Nested desktop theme tables were not preserved through install and restore.'
  }

  $singleLineArrayPath = Join-Path $temporaryRoot 'config-single-line-array.toml'
  $singleLineArrayBackup = Join-Path $temporaryRoot 'config-single-line-array.before.toml'
  $singleLineArray = "labels = [`"name[1]`", `"#tag]`"]`r`n"
  [System.IO.File]::WriteAllText($singleLineArrayPath, $singleLineArray, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $singleLineArrayPath -BackupPath $singleLineArrayBackup
  if (-not (Read-DreamSkinUtf8File -Path $singleLineArrayPath).Contains($singleLineArray.TrimEnd())) {
    throw 'A safe single-line array containing bracket text was changed or rejected.'
  }

  $multilineArrayPath = Join-Path $temporaryRoot 'config-multiline-array.toml'
  $multilineArrayBackup = Join-Path $temporaryRoot 'config-multiline-array.before.toml'
  $multilineArrayOriginal = "model = `"gpt-5`"`r`nfeatures = [`r`n  `"hash # stays inside the string`",`r`n  `"brackets [stay] inside the string`", # ignored comment brackets []`r`n  [`"nested`", `"array`"],`r`n]`r`n`r`n[desktop]`r`nlayout = [`r`n  [`"one`", `"two`"], # unrelated desktop array`r`n  [`"three`", `"[desktop]`"],`r`n]`r`nappearanceTheme = `"system`"`r`nappearanceLightCodeThemeId = `"github-light`"`r`nkeepMe = true`r`n`r`n[mcp_servers.example]`r`nargs = [`r`n  `"--flag`",`r`n  `"value#with-hash`",`r`n]`r`n"
  [System.IO.File]::WriteAllText($multilineArrayPath, $multilineArrayOriginal, $utf8NoBom)
  Install-DreamSkinBaseTheme -ConfigPath $multilineArrayPath -BackupPath $multilineArrayBackup -AppearanceTheme 'dark'
  $multilineArrayInstalled = Read-DreamSkinUtf8File -Path $multilineArrayPath
  if (-not $multilineArrayInstalled.Contains('layout = [')) {
    throw 'Install removed an unrelated multiline array from the [desktop] table.'
  }
  if (-not $multilineArrayInstalled.Contains('[mcp_servers.example]')) {
    throw 'Install lost a following TOML table after a multiline array.'
  }
  if (-not $multilineArrayInstalled.Contains('appearanceTheme = "dark"')) {
    throw 'Install did not update appearanceTheme beside multiline arrays.'
  }
  Restore-DreamSkinBaseTheme -ConfigPath $multilineArrayPath -BackupPath $multilineArrayBackup
  if ((Read-DreamSkinUtf8File -Path $multilineArrayPath) -cne $multilineArrayOriginal) {
    throw 'Multiline arrays were not preserved exactly through install and restore.'
  }

  foreach ($unsupported in @(
    'desktop.appearanceTheme = "system"',
    'desktop = { appearanceTheme = "system" }',
    '[[desktop]]',
    '[[desktop.layout]]',
    '[desktop.appearanceTheme]',
    '[desktop.appearanceLightCodeThemeId]',
    "[desktop]`r`nappearanceLightChromeTheme = { accent = `"#ffffff`" }`r`n`r`n[desktop.appearanceLightChromeTheme]`r`naccent = `"#000000`"",
    '["desk\u0074op".layout]',
    '["desk\u0074op"]',
    "note = `"`"`"fake`r`n[desktop]`r`nappearanceTheme = `"dark`"`r`n`"`"`"",
    "[desktop]`r`nappearanceTheme = [`r`n  `"light`"`r`n]",
    "features = ]`r`n`r`n[desktop]`r`nappearanceTheme = `"system`"",
    "features = [`r`n  `"one`"`r`n`r`n[desktop]`r`nappearanceTheme = `"system`""
  )) {
    $unsupportedPath = Join-Path $temporaryRoot ("unsupported-$([guid]::NewGuid().ToString('N')).toml")
    $unsupportedBackup = "$unsupportedPath.before"
    [System.IO.File]::WriteAllText($unsupportedPath, $unsupported, $utf8NoBom)
    $unsupportedRejected = $false
    try { Install-DreamSkinBaseTheme -ConfigPath $unsupportedPath -BackupPath $unsupportedBackup } catch { $unsupportedRejected = $true }
    if (-not $unsupportedRejected -or (Test-Path -LiteralPath $unsupportedBackup)) {
      throw "Unsupported TOML desktop representation was not rejected safely: $unsupported"
    }
  }

  $recoveryPath = Join-Path $temporaryRoot 'config.before-recovery.toml'
  Write-DreamSkinUtf8FileAtomically -Path $configPath -Content 'intentionally changed'
  Restore-DreamSkinConfigBackup -ConfigPath $configPath -BackupPath $backupPath -RecoveryBackupPath $recoveryPath
  $recoveredBytes = [System.IO.File]::ReadAllBytes($configPath)
  if ([Convert]::ToBase64String($recoveredBytes) -cne [Convert]::ToBase64String($originalBytes)) {
    throw 'Exact config recovery did not restore the original bytes.'
  }
  if ((Read-DreamSkinUtf8File -Path $recoveryPath) -cne 'intentionally changed') {
    throw 'Exact config recovery did not preserve the replaced current config.'
  }
  $archivePath = Join-Path $temporaryRoot 'config.restored.toml'
  Archive-DreamSkinConfigBackup -BackupPath $backupPath -ArchivePath $archivePath
  if ((Test-Path -LiteralPath $backupPath) -or -not (Test-Path -LiteralPath $archivePath)) {
    throw 'Completed config backup was not archived for a safe future reinstall.'
  }
  $secondBaseline = "[desktop]`r`nappearanceTheme = `"dark`"`r`n"
  [System.IO.File]::WriteAllText($configPath, $secondBaseline, $utf8NoBom)
  $secondBaselineBytes = [System.IO.File]::ReadAllBytes($configPath)
  Install-DreamSkinBaseTheme -ConfigPath $configPath -BackupPath $backupPath
  if (-not (Test-DreamSkinBytesEqual -Left $secondBaselineBytes -Right ([System.IO.File]::ReadAllBytes($backupPath)))) {
    throw 'Reinstall did not capture a fresh config baseline after completed restore.'
  }

  $invalidPath = Join-Path $temporaryRoot 'invalid.toml'
  $invalidBackupPath = Join-Path $temporaryRoot 'invalid.before.toml'
  [System.IO.File]::WriteAllBytes($invalidPath, [byte[]](0x66, 0x6f, 0x80))
  $rejected = $false
  try { Install-DreamSkinBaseTheme -ConfigPath $invalidPath -BackupPath $invalidBackupPath } catch { $rejected = $true }
  if (-not $rejected -or (Test-Path -LiteralPath $invalidBackupPath)) {
    throw 'Invalid UTF-8 input was not rejected before backup creation.'
  }
  $utf16Path = Join-Path $temporaryRoot 'utf16.toml'
  $utf16BackupPath = Join-Path $temporaryRoot 'utf16.before.toml'
  [System.IO.File]::WriteAllText($utf16Path, 'model = "gpt-5"', [System.Text.Encoding]::Unicode)
  $utf16Rejected = $false
  try { Install-DreamSkinBaseTheme -ConfigPath $utf16Path -BackupPath $utf16BackupPath } catch { $utf16Rejected = $true }
  if (-not $utf16Rejected -or (Test-Path -LiteralPath $utf16BackupPath)) {
    throw 'A UTF-16 config was silently transcoded instead of being rejected.'
  }
  $utf16NoBomPath = Join-Path $temporaryRoot 'utf16-no-bom.toml'
  $utf16NoBomBackupPath = Join-Path $temporaryRoot 'utf16-no-bom.before.toml'
  [System.IO.File]::WriteAllBytes($utf16NoBomPath, [System.Text.Encoding]::Unicode.GetBytes('model = "gpt-5"'))
  $utf16NoBomRejected = $false
  try { Install-DreamSkinBaseTheme -ConfigPath $utf16NoBomPath -BackupPath $utf16NoBomBackupPath } catch { $utf16NoBomRejected = $true }
  if (-not $utf16NoBomRejected -or (Test-Path -LiteralPath $utf16NoBomBackupPath)) {
    throw 'A BOM-less UTF-16 config was silently treated as UTF-8 instead of being rejected.'
  }
  $racePath = Join-Path $temporaryRoot 'race.toml'
  [System.IO.File]::WriteAllText($racePath, 'before', $utf8NoBom)
  $raceExpected = [System.IO.File]::ReadAllBytes($racePath)
  [System.IO.File]::WriteAllText($racePath, 'after', $utf8NoBom)
  $raceRejected = $false
  try { Assert-DreamSkinFileUnchanged -Path $racePath -ExpectedBytes $raceExpected } catch { $raceRejected = $true }
  if (-not $raceRejected) { throw 'Concurrent config modification was not detected.' }
  $conditionalWriteRejected = $false
  try {
    Write-DreamSkinUtf8FileAtomically -Path $racePath -Content 'replacement' -ExpectedBytes $raceExpected
  } catch {
    $conditionalWriteRejected = $true
  }
  if (-not $conditionalWriteRejected -or (Read-DreamSkinUtf8File -Path $racePath) -cne 'after') {
    throw 'Conditional atomic write replaced newer config content.'
  }

  if (-not (Test-DreamSkinWebSocketUrl -Value 'ws://127.0.0.1:9335/devtools/page/test' -Port 9335)) {
    throw 'PowerShell loopback WebSocket validation rejected a safe target.'
  }
  foreach ($unsafe in @(
    'ws://example.com:9335/devtools/page/test',
    'ws://127.0.0.1:9336/devtools/page/test',
    'wss://127.0.0.1:9335/devtools/page/test',
    'ws://user@127.0.0.1:9335/devtools/page/test',
    'ws://127.0.0.1:9335/unexpected/test',
    'ws://127.0.0.1:9335/devtools/page/test?query=1'
  )) {
    if (Test-DreamSkinWebSocketUrl -Value $unsafe -Port 9335) { throw "Accepted unsafe CDP target: $unsafe" }
  }
  $safePageTarget = [pscustomobject]@{
    id = 'page-123'
    type = 'page'
    url = 'app://codex/'
    webSocketDebuggerUrl = 'ws://127.0.0.1:9335/devtools/page/page-123'
  }
  if (-not (Test-DreamSkinCdpPageTarget -Target $safePageTarget -Port 9335)) {
    throw 'A valid same-ID CDP page target was rejected.'
  }
  foreach ($unsafePageTarget in @(
    [pscustomobject]@{ id = 'page-123'; type = 'page'; url = 'app://codex/'; webSocketDebuggerUrl = 'ws://127.0.0.1:9335/devtools/browser/page-123' },
    [pscustomobject]@{ id = 'other-page'; type = 'page'; url = 'app://codex/'; webSocketDebuggerUrl = 'ws://127.0.0.1:9335/devtools/page/page-123' },
    [pscustomobject]@{ id = 123; type = 'page'; url = 'app://codex/'; webSocketDebuggerUrl = 'ws://127.0.0.1:9335/devtools/page/123' },
    [pscustomobject]@{ id = 'page-123'; type = 'other'; url = 'app://codex/'; webSocketDebuggerUrl = 'ws://127.0.0.1:9335/devtools/page/page-123' }
  )) {
    if (Test-DreamSkinCdpPageTarget -Target $unsafePageTarget -Port 9335) {
      throw 'Accepted an inconsistent CDP page target.'
    }
  }
  $watchCommand = '"C:\Program Files\nodejs\node.exe" "C:\Dream Skin\injector.mjs" --watch --port 9335 --browser-id browser-123'
  if (-not (Test-DreamSkinCommandLineToken -CommandLine $watchCommand -Token 'C:\Dream Skin\injector.mjs') -or
    (Test-DreamSkinCommandLineToken -CommandLine $watchCommand -Token 'Dream Skin\injector.mjs')) {
    throw 'Injector command-line token validation is not boundary-safe.'
  }
  $forwardedDebugProcess = [pscustomobject]@{
    CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe" --remote-debugging-port=9335'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus -Processes @($forwardedDebugProcess) -Port 9335) -cne 'forwarded') {
    throw 'A raw Chromium debugging argument was not recognized as forwarded.'
  }
  $redirectedDebugProcess = [pscustomobject]@{
    CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe" codex://threads/new?path=--remote-debugging-port%3D9335'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus -Processes @($redirectedDebugProcess) -Port 9335) -cne 'protocol-redirected') {
    throw 'An owl codex:// debugging-argument redirect was not recognized.'
  }
  $unencodedRedirectedDebugProcess = [pscustomobject]@{
    CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe" codex://threads/new?path=--remote-debugging-port=9335'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus `
      -Processes @($unencodedRedirectedDebugProcess) -Port 9335) -cne 'protocol-redirected') {
    throw 'An unencoded debugging flag inside codex:// was confused with a raw Chromium argument.'
  }
  $separateRawDebugProcess = [pscustomobject]@{
    CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe" codex://threads/new --remote-debugging-port=9335'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus `
      -Processes @($separateRawDebugProcess) -Port 9335) -cne 'forwarded') {
    throw 'A separate raw debugging argument was hidden by an ordinary codex:// argument.'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus `
      -Processes @($redirectedDebugProcess, $forwardedDebugProcess) -Port 9335) -cne 'forwarded') {
    throw 'A raw forwarded argument did not take precedence over a protocol-looking helper process.'
  }
  $ordinaryProtocolProcess = [pscustomobject]@{
    CommandLine = '"C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe" codex://threads/new?path=C%3A%5Cwork'
  }
  if ((Get-DreamSkinCodexDebugArgumentStatus -Processes @($ordinaryProtocolProcess) -Port 9335) -cne 'not-forwarded' -or
    (Get-DreamSkinCodexDebugArgumentStatus -Processes @() -Port 9335) -cne 'uninspectable') {
    throw 'Debugging argument inspection confused an ordinary protocol launch or an empty process set.'
  }
  if ((Get-DreamSkinDirectLaunchFailureKind -Exception ([System.UnauthorizedAccessException]::new('denied'))) -cne 'access-denied' -or
    (Get-DreamSkinDirectLaunchFailureKind -Exception ([System.InvalidOperationException]::new('failed'))) -cne 'start-failed') {
    throw 'Direct Store launch failures were not classified safely.'
  }
  if (-not (Test-DreamSkinBrowserId -Value 'browser-123') -or
    (Test-DreamSkinBrowserId -Value 'browser 123')) {
    throw 'CDP browser ID validation is not boundary-safe.'
  }
  $quotedProfile = ConvertTo-DreamSkinProcessArgument -Value '--user-data-dir=C:\Dream Skin\Profile\'
  if ($quotedProfile -cne '"--user-data-dir=C:\Dream Skin\Profile\\"') {
    throw 'Process argument quoting did not protect spaces and a trailing backslash.'
  }
  $argumentLine = ConvertTo-DreamSkinArgumentLine -Arguments @(
    '--remote-debugging-address=127.0.0.1',
    '--user-data-dir=C:\Dream Skin\Profile\',
    ''
  )
  if ($argumentLine -cne '--remote-debugging-address=127.0.0.1 "--user-data-dir=C:\Dream Skin\Profile\\" ""') {
    throw 'Packaged-app argument line quoting failed.'
  }
  Initialize-DreamSkinPackageLauncher
  if (-not ('CodexDreamSkin.PackageLauncher' -as [type])) {
    throw 'Packaged-app activation helper did not compile.'
  }
  $invalidActivationRejected = $false
  try { $null = Start-DreamSkinCodex -Codex ([pscustomobject]@{ AppUserModelId = 'invalid app' }) } catch {
    $invalidActivationRejected = $true
  }
  if (-not $invalidActivationRejected) { throw 'An invalid AppUserModelId reached package activation.' }

  $statePath = Join-Path $temporaryRoot 'state.json'
  $state = [pscustomobject]@{
    schemaVersion = 3
    platform = 'windows'
    port = 9335
    injectorPid = 1234
    injectorStartedAt = '2026-01-01T00:00:00.0000000Z'
    injectorPath = 'C:\Dream Skin\injector.mjs'
    nodePath = 'C:\Program Files\nodejs\node.exe'
    codexExe = 'C:\Program Files\WindowsApps\OpenAI.Codex\app\ChatGPT.exe'
    codexPackageRoot = 'C:\Program Files\WindowsApps\OpenAI.Codex'
    codexPackageFullName = 'OpenAI.Codex_1.2.3.4_x64__test'
    codexPackageFamilyName = 'OpenAI.Codex_test'
    browserId = 'browser-123'
  }
  Write-DreamSkinState -Path $statePath -State $state
  $loadedState = Read-DreamSkinState -Path $statePath
  if ($loadedState.schemaVersion -ne 3 -or $loadedState.port -ne 9335 -or
    $loadedState.browserId -cne 'browser-123') { throw 'State round-trip failed.' }
  $missingIdentityState = [pscustomobject]@{ schemaVersion = 3; platform = 'windows'; port = 9335 }
  Write-DreamSkinState -Path $statePath -State $missingIdentityState
  $missingIdentityRejected = $false
  try { $null = Read-DreamSkinState -Path $statePath } catch { $missingIdentityRejected = $true }
  if (-not $missingIdentityRejected) { throw 'Schema 3 accepted a state missing process and package identity.' }
  $legacyState = [pscustomobject]@{ schemaVersion = 2; platform = 'windows'; port = 9335; injectorPid = 1234 }
  Write-DreamSkinState -Path $statePath -State $legacyState
  if ((Read-DreamSkinState -Path $statePath).schemaVersion -ne 2) {
    throw 'A supported schema 2 state was rejected.'
  }

  $fakePackageRoot = Join-Path $temporaryRoot 'OpenAI.Codex_1.2.3.4_x64__test'
  $fakeExecutable = Join-Path $fakePackageRoot 'app\ChatGPT.exe'
  New-Item -ItemType Directory -Path (Split-Path -Parent $fakeExecutable) -Force | Out-Null
  [System.IO.File]::WriteAllBytes($fakeExecutable, [byte[]]@())
  $fakePackage = [pscustomobject]@{
    Name = 'OpenAI.Codex'
    InstallLocation = $fakePackageRoot
    PackageFullName = 'OpenAI.Codex_1.2.3.4_x64__test'
    PackageFamilyName = 'OpenAI.Codex_test'
    SignatureKind = 'Store'
    IsDevelopmentMode = $false
    Version = [version]'1.2.3.4'
  }
  $fakeManifest = [pscustomobject]@{
    Package = [pscustomobject]@{
      Applications = [pscustomobject]@{
        Application = @(
          [pscustomobject]@{ Id = 'Other'; Executable = 'other\Other.exe' },
          [pscustomobject]@{ Id = 'App'; Executable = 'app/ChatGPT.exe' }
        )
      }
    }
  }
  $fakeInstall = ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest
  if ($null -eq $fakeInstall -or $fakeInstall.PackageFullName -cne $fakePackage.PackageFullName -or
    $fakeInstall.AppUserModelId -cne 'OpenAI.Codex_test!App' -or
    -not (Test-DreamSkinPathEqual -Left $fakeInstall.Executable -Right $fakeExecutable)) {
    throw 'Registered Appx package identity conversion failed.'
  }
  Assert-DreamSkinCodexDirectLaunchTarget -Codex $fakeInstall
  $invalidDirectTarget = [pscustomobject]@{
    PackageRoot = $fakeInstall.PackageRoot
    Executable = (Join-Path $fakeInstall.PackageRoot 'other\ChatGPT.exe')
    PackageFullName = $fakeInstall.PackageFullName
    PackageFamilyName = $fakeInstall.PackageFamilyName
    ApplicationId = $fakeInstall.ApplicationId
    AppUserModelId = $fakeInstall.AppUserModelId
    SignatureKind = $fakeInstall.SignatureKind
  }
  $invalidDirectTargetRejected = $false
  try { Assert-DreamSkinCodexDirectLaunchTarget -Codex $invalidDirectTarget } catch {
    $invalidDirectTargetRejected = $true
  }
  if (-not $invalidDirectTargetRejected) { throw 'Direct launch accepted an executable outside the validated Store manifest path.' }

  $launcherFunctionNames = @(
    'Start-DreamSkinCodex',
    'Wait-DreamSkinCodexDebugArgumentStatus',
    'Start-DreamSkinCodexDirect',
    'Stop-DreamSkinCodex',
    'Get-DreamSkinCodexProcesses'
  )
  $originalLauncherFunctions = @{}
  foreach ($functionName in $launcherFunctionNames) {
    $originalLauncherFunctions[$functionName] = (Get-Command $functionName -CommandType Function).ScriptBlock
  }
  try {
    Set-Item 'function:Start-DreamSkinCodex' -Value { param($Codex, $Arguments) return 101 }
    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value { param($Codex, $Port) return 'forwarded' }
    Set-Item 'function:Start-DreamSkinCodexDirect' -Value { throw 'Direct fallback must not run for compatible package activation.' }
    Set-Item 'function:Stop-DreamSkinCodex' -Value {
      param($Codex, [int[]]$PreserveProcessIds, [switch]$AllowForce)
    }
    Set-Item 'function:Get-DreamSkinCodexProcesses' -Value {
      return @(
        [pscustomobject]@{ ProcessId = 10 },
        [pscustomobject]@{ ProcessId = 20 },
        [pscustomobject]@{ ProcessId = 30 }
      )
    }
    $newProcesses = @(Get-DreamSkinCodexProcessesExcept -Codex $fakeInstall -PreserveProcessIds @(10, 30))
    if ($newProcesses.Count -ne 1 -or $newProcesses[0].ProcessId -ne 20) {
      throw 'Launch rollback did not preserve the exact pre-launch Codex PID set.'
    }
    $compatibleLaunch = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
      -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    if ($compatibleLaunch.ProcessId -ne 101 -or $compatibleLaunch.Strategy -cne 'package-activation') {
      throw 'Compatible package activation did not remain the preferred launch strategy.'
    }
    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value { param($Codex, $Port) return 'uninspectable' }
    $uninspectableLaunch = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
      -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    if ($uninspectableLaunch.Strategy -cne 'package-activation' -or
      $uninspectableLaunch.ArgumentStatus -cne 'uninspectable') {
      throw 'An uninspectable package process was not kept on the conservative package-activation path.'
    }
    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value { param($Codex, $Port) return 'not-forwarded' }
    $notForwardedLaunch = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
      -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    if ($notForwardedLaunch.Strategy -cne 'package-activation' -or
      $notForwardedLaunch.ArgumentStatus -cne 'not-forwarded') {
      throw 'A command-line observation without explicit protocol redirection triggered an unsafe fallback.'
    }

    $script:dreamSkinDebugStatusCall = 0
    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value {
      param($Codex, $Port)
      $script:dreamSkinDebugStatusCall += 1
      if ($script:dreamSkinDebugStatusCall -eq 1) { return 'protocol-redirected' }
      return 'forwarded'
    }
    Set-Item 'function:Start-DreamSkinCodexDirect' -Value { param($Codex, $Arguments) return 202 }
    $fallbackLaunch = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
      -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    if ($fallbackLaunch.ProcessId -ne 202 -or $fallbackLaunch.Strategy -cne 'direct-store-executable' -or
      $fallbackLaunch.PackageArgumentStatus -cne 'protocol-redirected') {
      throw 'owl protocol redirection did not use the validated direct Store executable fallback.'
    }

    $script:dreamSkinDebugStatusCall = 0
    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value {
      param($Codex, $Port)
      $script:dreamSkinDebugStatusCall += 1
      if ($script:dreamSkinDebugStatusCall -eq 1) { return 'protocol-redirected' }
      return 'not-forwarded'
    }
    $directArgumentFailureReported = $false
    $directArgumentFailureCategory = $null
    try {
      $null = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
        -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    } catch {
      $directArgumentFailureReported = $_.Exception.Message.Contains(
        'package activation or validated direct launch')
      $directArgumentFailureCategory = Get-DreamSkinStartFailureCategory `
        -Exception $_.Exception
    }
    if (-not $directArgumentFailureReported -or
      $directArgumentFailureCategory -cne 'cdp-endpoint-unavailable') {
      throw 'A direct fallback that also dropped the CDP argument did not preserve its result category.'
    }

    Set-Item 'function:Wait-DreamSkinCodexDebugArgumentStatus' -Value { param($Codex, $Port) return 'protocol-redirected' }
    Set-Item 'function:Start-DreamSkinCodexDirect' -Value {
      throw [System.UnauthorizedAccessException]::new('denied')
    }
    $accessDeniedReported = $false
    $accessDeniedCategory = $null
    try {
      $null = Start-DreamSkinCodexForDebugging -Codex $fakeInstall `
        -Arguments @('--remote-debugging-port=9335') -Port 9335 -PreserveProcessIds @()
    } catch {
      $accessDeniedReported = $_.Exception.Message.Contains('(access-denied)') -and
        $_.Exception.Message.Contains('protected app package')
      $accessDeniedCategory = Get-DreamSkinStartFailureCategory -Exception $_.Exception
    }
    if (-not $accessDeniedReported -or $accessDeniedCategory -cne 'cdp-direct-access-denied') {
      throw 'A blocked direct Store launch did not preserve its result category.'
    }
  } finally {
    foreach ($functionName in $launcherFunctionNames) {
      Set-Item ("function:$functionName") -Value $originalLauncherFunctions[$functionName]
    }
    Remove-Variable -Name dreamSkinDebugStatusCall -Scope Script -ErrorAction SilentlyContinue
  }
  $originalApplications = $fakeManifest.Package.Applications.Application
  $app = $originalApplications[1]
  $skydive = [pscustomobject]@{ Id = 'Skydive'; Executable = 'app\ChatGPT.exe' }
  foreach ($entries in @(@($app, $skydive), @($skydive, $app))) {
    $fakeManifest.Package.Applications.Application = @($originalApplications[0]) + $entries
    $desktop = ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest
    if ($null -eq $desktop -or $desktop.ApplicationId -cne 'App' -or
      $desktop.AppUserModelId -cne 'OpenAI.Codex_test!App') {
      throw 'A shared App and Skydive executable did not resolve to the desktop App.'
    }
  }
  foreach ($entries in @(@($skydive), @($app, $app), @($skydive, $skydive), @($app, $skydive, $app))) {
    $fakeManifest.Package.Applications.Application = $entries
    if ($null -ne (ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest)) {
      throw 'A Skydive-only or ambiguous packaged-app manifest was accepted.'
    }
  }
  $fakeManifest.Package.Applications.Application = $originalApplications
  $fakeManifest.Package.Applications.Application[1].Id = 'Invalid App'
  if ($null -ne (ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest)) {
    throw 'An invalid packaged-app application ID was accepted.'
  }
  $fakeManifest.Package.Applications.Application[1].Id = 'App'
  $fakeManifest.Package.Applications.Application += [pscustomobject]@{ Id = 'Duplicate'; Executable = 'app\ChatGPT.exe' }
  if ($null -ne (ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest)) {
    throw 'An ambiguous packaged-app manifest was accepted.'
  }
  $fakeManifest.Package.Applications.Application = @($fakeManifest.Package.Applications.Application[0..1])
  $fakePackage.SignatureKind = 'Developer'
  if ($null -ne (ConvertTo-DreamSkinCodexInstall -Package $fakePackage -Manifest $fakeManifest)) {
    throw 'A non-Store Appx package was accepted as official Codex.'
  }
  $fakePackage.SignatureKind = 'Store'
  $pathOnlyState = [pscustomobject]@{
    codexExe = $fakeExecutable
    codexPackageRoot = $fakePackageRoot
    codexVersion = '1.2.3.4'
  }
  if ($null -eq (Get-DreamSkinCodexStatePathCandidate -State $pathOnlyState)) {
    throw 'A structurally valid legacy Codex path was not recognized for read-only activity checks.'
  }
  if ($null -eq (Resolve-DreamSkinCodexInstallFromState -State $pathOnlyState `
    -RegisteredInstalls @($fakeInstall))) {
    throw 'A legacy state path was not revalidated against a registered Store package.'
  }
  $verifiedPackageState = [pscustomobject]@{
    codexExe = $fakeExecutable
    codexPackageRoot = $fakePackageRoot
    codexVersion = '1.2.3.4'
    codexPackageFullName = $fakePackage.PackageFullName
    codexPackageFamilyName = $fakePackage.PackageFamilyName
  }
  $resolvedInstall = Resolve-DreamSkinCodexInstallFromState -State $verifiedPackageState `
    -RegisteredInstalls @($fakeInstall)
  if ($null -eq $resolvedInstall -or -not $resolvedInstall.RegisteredPackageVerified -or
    $resolvedInstall.AppUserModelId -cne $fakeInstall.AppUserModelId) {
    throw 'State package identity did not resolve against the registered Appx package.'
  }
  $verifiedPackageState.codexPackageFamilyName = 'OpenAI.Codex_wrong'
  if ($null -ne (Resolve-DreamSkinCodexInstallFromState -State $verifiedPackageState `
    -RegisteredInstalls @($fakeInstall))) {
    throw 'A mismatched Appx package family was accepted from state.'
  }
  Write-DreamSkinUtf8FileAtomically -Path $statePath -Content '[]'
  $badStateRejected = $false
  try { $null = Read-DreamSkinState -Path $statePath } catch { $badStateRejected = $true }
  if (-not $badStateRejected) { throw 'A non-object state file was accepted.' }
  $staleStatePath = Archive-DreamSkinStateFile -Path $statePath
  if ((Test-Path -LiteralPath $statePath) -or -not (Test-Path -LiteralPath $staleStatePath)) {
    throw 'Stale state was not preserved under an archive name.'
  }

  $themeStateRoot = Join-Path $temporaryRoot 'theme-state'
  $legacyPresetDirectory = Join-Path $themeStateRoot 'themes\preset-romantic-rose'
  $customThemeDirectory = Join-Path $themeStateRoot 'themes\custom-keepme'
  New-Item -ItemType Directory -Force -Path $legacyPresetDirectory, $customThemeDirectory | Out-Null
  [System.IO.File]::WriteAllText((Join-Path $legacyPresetDirectory 'retired-marker'), 'retired', $utf8NoBom)
  [System.IO.File]::WriteAllText((Join-Path $customThemeDirectory 'keep-marker'), 'keep', $utf8NoBom)
  $themePaths = Initialize-DreamSkinThemeStore -SkillRoot $Root -StateRoot $themeStateRoot
  if ((Test-Path -LiteralPath $legacyPresetDirectory) -or
    -not (Test-Path -LiteralPath (Join-Path $customThemeDirectory 'keep-marker'))) {
    throw 'Theme-store migration did not retire the old preset ID while preserving custom themes.'
  }
  $initialTheme = Read-DreamSkinTheme -ThemeDirectory $themePaths.Active
  if ($initialTheme.Theme.id -cne 'preset-arina-hashimoto' -or
    $initialTheme.Theme.name -cne '桥本有菜' -or
    $initialTheme.Theme.appearance -cne 'auto' -or
    $initialTheme.Theme.art.safeArea -cne 'left' -or
    $initialTheme.Theme.art.taskMode -cne 'ambient' -or
    [System.IO.Path]::GetExtension($initialTheme.ImagePath) -cne '.jpg') {
    throw 'Default Windows theme did not seed the Arina Hashimoto wallpaper contract.'
  }
  $preseededThemes = @(Get-DreamSkinSavedThemes -StateRoot $themeStateRoot)
  $preseededIds = @($preseededThemes | ForEach-Object { $_.Id })
  if ($preseededThemes.Count -lt 2 -or
    $preseededIds -notcontains 'preset-arina-hashimoto' -or
    $preseededIds -notcontains 'preset-gothic-void-crusade') {
    throw 'Windows did not preseed both Arina Hashimoto and Gothic Void Crusade.'
  }
  $gothicSeed = $preseededThemes | Where-Object { $_.Id -ceq 'preset-gothic-void-crusade' } | Select-Object -First 1
  if ($null -eq $gothicSeed -or $gothicSeed.Name -cne 'Gothic Void Crusade') {
    throw 'Gothic Void Crusade was not preseeded with the expected display name.'
  }
  $updatedTheme = Set-DreamSkinActiveTheme -ImagePath (Join-Path $Root 'assets\dream-reference.jpg') `
    -Theme $null -Name '测试主题' -StateRoot $themeStateRoot
  if ($updatedTheme.Theme.name -cne '测试主题' -or
    $updatedTheme.Theme.id -cne 'custom' -or
    $updatedTheme.Theme.art.safeArea -cne 'auto' -or
    $updatedTheme.Theme.art.taskMode -cne 'auto' -or
    $updatedTheme.Theme.PSObject.Properties['palette'] -or
    -not (Test-DreamSkinThemePathWithin -Path $updatedTheme.ImagePath -Root $themePaths.Active)) {
    throw 'Imported image did not reset to the generic adaptive contract inside the managed directory.'
  }

  $safeCssFixture = Join-Path $temporaryRoot 'preserved-theme.css'
  $safeCssText = '[data-ds-part="composer"] { background-color: var(--ds-theme-color-panel); }'
  [System.IO.File]::WriteAllText($safeCssFixture, $safeCssText, $utf8NoBom)
  $preservedContract = [pscustomobject]@{
    schemaVersion = 1
    id = 'preserved-theme'
    name = '保留主题配置'
    tagline = 'Keep the active contract'
    appearance = 'dark'
    art = [pscustomobject]@{ focusX = 0.25; focusY = 0.75; safeArea = 'none'; taskMode = 'ambient' }
    colors = [pscustomobject]@{
      background = '#11171b'; panel = '#20292e'; panelAlt = '#2b363c'; accent = '#cceeff'
      accentAlt = '#8ac1da'; secondary = '#d9e3e8'; highlight = '#a9d6e8'
      text = '#ffffff'; muted = '#eaeef1'; line = '#d2e7f0'
    }
  }
  $beforeBackgroundUpdate = Set-DreamSkinActiveTheme `
    -ImagePath (Join-Path $Root 'assets\dream-reference.jpg') `
    -Theme $preservedContract -SafeCssPath $safeCssFixture -StateRoot $themeStateRoot
  $backgroundOnlyUpdate = Set-DreamSkinActiveThemeImage `
    -ImagePath (Join-Path $Root 'assets\dream-reference.jpg') -StateRoot $themeStateRoot
  $preservedCssPath = Join-Path $themePaths.Active 'theme.css'
  if ($backgroundOnlyUpdate.Theme.id -cne 'preserved-theme' -or
    $backgroundOnlyUpdate.Theme.name -cne '保留主题配置' -or
    $backgroundOnlyUpdate.Theme.tagline -cne 'Keep the active contract' -or
    $backgroundOnlyUpdate.Theme.appearance -cne 'dark' -or
    $backgroundOnlyUpdate.Theme.art.focusX -ne 0.25 -or
    $backgroundOnlyUpdate.Theme.art.focusY -ne 0.75 -or
    $backgroundOnlyUpdate.Theme.art.safeArea -cne 'none' -or
    $backgroundOnlyUpdate.Theme.art.taskMode -cne 'ambient' -or
    $backgroundOnlyUpdate.Theme.colors.panel -cne '#20292e' -or
    $backgroundOnlyUpdate.ImagePath -ieq $beforeBackgroundUpdate.ImagePath -or
    (Test-Path -LiteralPath $beforeBackgroundUpdate.ImagePath) -or
    -not (Test-Path -LiteralPath $preservedCssPath -PathType Leaf) -or
    [System.IO.File]::ReadAllText($preservedCssPath, $utf8NoBom) -cne $safeCssText) {
    throw 'Background-only replacement did not preserve the active theme JSON and Safe CSS.'
  }
  $null = Initialize-DreamSkinThemeStore -SkillRoot $Root -StateRoot $themeStateRoot
  $idempotentTheme = Read-DreamSkinTheme -ThemeDirectory $themePaths.Active
  $afterReinitCount = @(Get-DreamSkinSavedThemes -StateRoot $themeStateRoot).Count
  if ($idempotentTheme.Theme.id -cne 'preserved-theme' -or $afterReinitCount -ne 2) {
    throw 'Theme-store initialization overwrote the active custom theme or duplicated its bundled presets.'
  }

  $releaseFixtureRoot = Join-Path $temporaryRoot 'release-theme-fixture'
  $releaseFixtureAssets = Join-Path $releaseFixtureRoot 'assets'
  $releaseFixtureScripts = Join-Path $releaseFixtureRoot 'scripts'
  $releaseFixturePresets = Join-Path $releaseFixtureRoot 'presets'
  $releaseFixturePresetDirectory = Join-Path $releaseFixturePresets 'preset-gothic-void-crusade'
  $releaseFixtureState = Join-Path $temporaryRoot 'release-theme-state'
  $repositoryRoot = Split-Path -Parent $Root
  $publicPresetRoot = Join-Path $repositoryRoot 'macos\presets\preset-gothic-void-crusade'
  New-Item -ItemType Directory -Path $releaseFixtureAssets, $releaseFixtureScripts, $releaseFixturePresetDirectory -Force | Out-Null
  Copy-Item -LiteralPath (Join-Path $Root 'VERSION') -Destination $releaseFixtureRoot -Force
  foreach ($releaseAsset in @(
    'dream-skin.css', 'renderer-inject.js', 'safe-css-policy.json', 'safe-css-validator.mjs', 'selectors.json',
    'theme-package-validator.mjs', 'theme-preferences.mjs', 'appearance-presets.json'
  )) {
    Copy-Item -LiteralPath (Join-Path $Root "assets\$releaseAsset") `
      -Destination $releaseFixtureAssets -Force
  }
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\common-windows.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\apply-community-theme.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\check-update.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\config-utf8.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\image-metadata.mjs') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\injector.mjs') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\notifications.mjs') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\install-dream-skin.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\localization-windows.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\native-manager.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\restore-dream-skin.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\start-dream-skin.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\theme-windows.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'assets\theme-manager') -Destination $releaseFixtureAssets -Recurse -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\tray-dream-skin.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\validate-native-css.mjs') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\validate-safe-css-file.mjs') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $Root 'scripts\verify-dream-skin.ps1') -Destination $releaseFixtureScripts -Force
  Copy-Item -LiteralPath (Join-Path $publicPresetRoot 'background.jpg') `
    -Destination $releaseFixturePresetDirectory -Force
  Copy-Item -LiteralPath (Join-Path $publicPresetRoot 'theme.json') `
    -Destination $releaseFixturePresetDirectory -Force
  Copy-Item -LiteralPath (Join-Path $publicPresetRoot 'background.jpg') `
    -Destination (Join-Path $releaseFixtureAssets 'dream-reference.jpg') -Force
  $releaseFixtureTheme = (Read-DreamSkinUtf8File -Path (Join-Path $publicPresetRoot 'theme.json')) |
    ConvertFrom-Json
  $releaseFixtureTheme.image = 'dream-reference.jpg'
  Write-DreamSkinUtf8FileAtomically -Path (Join-Path $releaseFixtureAssets 'theme.json') `
    -Content (($releaseFixtureTheme | ConvertTo-Json -Depth 8) + "`r`n")
  $releaseThemePaths = Initialize-DreamSkinThemeStore -SkillRoot $releaseFixtureRoot `
    -StateRoot $releaseFixtureState
  $releaseActiveTheme = Read-DreamSkinTheme -ThemeDirectory $releaseThemePaths.Active
  $releaseSavedThemes = @(Get-DreamSkinSavedThemes -StateRoot $releaseFixtureState)
  if (Test-Path -LiteralPath (Join-Path $releaseThemePaths.Saved 'preset-gothic-void-crusade\dream-reference.jpg')) {
    throw 'Release preset was seeded twice under different image names.'
  }
  if ($releaseActiveTheme.Theme.id -cne 'preset-gothic-void-crusade' -or
    $releaseSavedThemes.Count -ne 1 -or
    $releaseSavedThemes[0].Id -cne 'preset-gothic-void-crusade') {
    throw 'Release-safe bundled theme did not seed dynamically by its validated preset id.'
  }
  $releaseEngine = Install-DreamSkinRuntimeEngine -SkillRoot $releaseFixtureRoot `
    -StateRoot (Join-Path $temporaryRoot 'release-engine-state')
  if (-not (Test-Path -LiteralPath (Join-Path $releaseEngine.Root 'presets\preset-gothic-void-crusade\theme.json') -PathType Leaf)) {
    throw 'Release-shaped payload could not stage its public Gothic preset into the managed engine.'
  }

  $savedTheme = Save-DreamSkinCurrentTheme -Name '已保存主题' -StateRoot $themeStateRoot
  if ($savedTheme.Theme.name -cne '已保存主题' -or @(Get-DreamSkinSavedThemes -StateRoot $themeStateRoot).Count -ne 3) {
    throw 'Saved theme creation or discovery failed.'
  }
  $null = Use-DreamSkinSavedTheme -ThemeDirectory $savedTheme.Directory -StateRoot $themeStateRoot

  $outsideTheme = Join-Path $temporaryRoot 'outside-theme'
  New-Item -ItemType Directory -Path $outsideTheme | Out-Null
  Copy-Item -LiteralPath (Join-Path $Root 'assets\dream-reference.jpg') `
    -Destination (Join-Path $outsideTheme 'dream-reference.jpg')
  Copy-Item -LiteralPath (Join-Path $Root 'assets\theme.json') `
    -Destination (Join-Path $outsideTheme 'theme.json')
  $junctionTheme = Join-Path $themePaths.Saved 'junction-escape'
  $null = New-Item -ItemType Junction -Path $junctionTheme -Target $outsideTheme
  $junctionRejected = $false
  try {
    $null = Use-DreamSkinSavedTheme -ThemeDirectory $junctionTheme -StateRoot $themeStateRoot
  } catch { $junctionRejected = $true }
  if (-not $junctionRejected) { throw 'Saved-theme junction escaped the managed theme directory.' }
  [System.IO.Directory]::Delete($junctionTheme)

  Set-DreamSkinPaused -Paused $true -StateRoot $themeStateRoot | Out-Null
  if (-not (Test-DreamSkinPaused -StateRoot $themeStateRoot)) { throw 'Pause marker was not created.' }
  Set-DreamSkinPaused -Paused $false -StateRoot $themeStateRoot | Out-Null
  if (Test-DreamSkinPaused -StateRoot $themeStateRoot) { throw 'Pause marker was not removed.' }

  $oversizedTheme = Join-Path $temporaryRoot 'oversized-theme'
  New-Item -ItemType Directory -Path $oversizedTheme | Out-Null
  $oversizedImage = Join-Path $oversizedTheme 'oversized.jpg'
  $oversizedStream = [System.IO.File]::Open($oversizedImage, [System.IO.FileMode]::CreateNew)
  try { $oversizedStream.SetLength((10 * 1024 * 1024) + 1) } finally { $oversizedStream.Dispose() }
  Write-DreamSkinUtf8FileAtomically -Path (Join-Path $oversizedTheme 'theme.json') `
    -Content "{`"image`":`"oversized.jpg`"}`r`n"
  $oversizedReadRejected = $false
  try { $null = Read-DreamSkinTheme -ThemeDirectory $oversizedTheme } catch { $oversizedReadRejected = $true }
  $oversizedSetRejected = $false
  try {
    $null = Set-DreamSkinActiveTheme -ImagePath $oversizedImage -Theme $null -StateRoot $themeStateRoot
  } catch { $oversizedSetRejected = $true }
  if (-not $oversizedReadRejected -or -not $oversizedSetRejected) {
    throw 'The 10 MB image limit was not enforced before theme copy or payload construction.'
  }

  $oversizedDimensionImage = Join-Path $temporaryRoot 'oversized-dimension.png'
  $pngHeader = New-Object byte[] 24
  [byte[]](0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a) | ForEach-Object -Begin { $i = 0 } -Process { $pngHeader[$i++] = $_ }
  $pngHeader[8] = 0; $pngHeader[9] = 0; $pngHeader[10] = 0; $pngHeader[11] = 13
  [byte[]](0x49, 0x48, 0x44, 0x52) | ForEach-Object -Begin { $i = 12 } -Process { $pngHeader[$i++] = $_ }
  $pngHeader[16] = 0; $pngHeader[17] = 0; $pngHeader[18] = 0x27; $pngHeader[19] = 0x10
  $pngHeader[20] = 0; $pngHeader[21] = 0; $pngHeader[22] = 0x17; $pngHeader[23] = 0x70
  [System.IO.File]::WriteAllBytes($oversizedDimensionImage, $pngHeader)
  $oversizedDimensionRejected = $false
  try { $null = Set-DreamSkinActiveTheme -ImagePath $oversizedDimensionImage -Theme $null -StateRoot $themeStateRoot } catch { $oversizedDimensionRejected = $true }
  if (-not $oversizedDimensionRejected) { throw 'A 16384px/50MP-invalid import was copied into the active theme.' }

  $reparseStateRoot = Join-Path $temporaryRoot 'reparse-state'
  New-Item -ItemType Directory -Path $reparseStateRoot | Out-Null
  $outsideActive = Join-Path $temporaryRoot 'outside-active'
  New-Item -ItemType Directory -Path $outsideActive | Out-Null
  $reparseActive = Join-Path $reparseStateRoot 'active-theme'
  $null = New-Item -ItemType Junction -Path $reparseActive -Target $outsideActive
  $reparseInitRejected = $false
  try { $null = Initialize-DreamSkinThemeStore -SkillRoot $Root -StateRoot $reparseStateRoot } catch { $reparseInitRejected = $true }
  if (-not $reparseInitRejected) { throw 'Theme-store initialization followed an active-theme junction.' }
  [System.IO.Directory]::Delete($reparseActive)

  $css = Read-DreamSkinUtf8File -Path (Join-Path $Root 'assets\dream-skin.css')
  foreach ($requiredCss in @(
    'background-image: var(--dream-skin-art)',
    'main:is(.main-surface, [data-app-shell-main-surface], [class*="_MainContentSurface_"]) > header:is(.app-header-tint, [data-app-shell-header-edge-scroll], [data-app-shell-titlebar], [class*="_Header_"])',
    '[class~="group/application-menu-top-bar"]',
    '.app-shell-main-content-top-fade',
    'data-app-shell-main-content-top-fade',
    '_MainContentTopFade_',
    '.thread-scroll-container .bg-gradient-to-t.from-token-main-surface-primary',
    '--ds-immersive-composer',
    'background-position: var(--ds-art-position)',
    'html[data-dream-skin="active"]',
    'main:is(.main-surface, [data-app-shell-main-surface], [class*="_MainContentSurface_"]):has([role="main"])',
    'main:is(.main-surface, [data-app-shell-main-surface], [class*="_MainContentSurface_"]):not(:has([role="main"]))'
  )) {
    if (-not $css.Contains($requiredCss)) { throw "Windows immersive CSS is missing: $requiredCss" }
  }
  if ($css.Contains('home-suggestion-list-item') -or
    $css.Contains('.dream-skin-home') -or $css.Contains('.dream-home') -or
    $css.Contains('.dream-task') -or $css.Contains('codex-dream-skin-chrome')) {
    throw 'Canonical CSS still contains retired marker classes or fossil selectors.'
  }
  $macCssPath = Join-Path (Split-Path -Parent $Root) 'macos\assets\dream-skin.css'
  if (-not (Test-Path -LiteralPath $macCssPath)) {
    throw 'macOS canonical CSS asset is missing.'
  }
  $macCss = Read-DreamSkinUtf8File -Path $macCssPath
  $legacyHomeChain = '[role="main"]:has([data-testid="home-icon"]) > div:first-child'
  $windowsHomeGuard = ':not(:where([class~="group/home-composer-layout"]))'
  $windowsShellCss = Read-DreamSkinUtf8File -Path (Join-Path (Split-Path -Parent $Root) 'tools\windows-shell.css')
  $expectedWindowsCss = $macCss.Replace($legacyHomeChain, $legacyHomeChain + $windowsHomeGuard) + $windowsShellCss
  $expectedWindowsCss = $expectedWindowsCss.Replace('transition-duration: .01ms !important;', 'transition: none !important;')
  if (-not $macCss.Contains($legacyHomeChain) -or $css -cne $expectedWindowsCss) {
    throw 'Windows CSS must equal shared CSS plus the Home guard and explicit Windows shell adaptation.'
  }
  $macSelectorsPath = Join-Path (Split-Path -Parent $Root) 'macos\assets\selectors.json'
  if (-not (Test-Path -LiteralPath $macSelectorsPath) -or
    (Get-FileHash -Algorithm SHA256 -LiteralPath $macSelectorsPath).Hash -cne
    (Get-FileHash -Algorithm SHA256 -LiteralPath (Join-Path $Root 'assets\selectors.json')).Hash) {
    throw 'macOS and Windows selector contract assets are not byte-identical.'
  }
  $traySource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\tray-dream-skin.ps1')
  foreach ($requiredTrayAction in @(
    'System.Windows.Forms.NotifyIcon',
    "Get-DreamSkinTrayText -Key 'Pause'",
    "Get-DreamSkinTrayText -Key 'Resume'",
    "Get-DreamSkinTrayText -Key 'ChangeBackground'",
    "Get-DreamSkinTrayText -Key 'SavedThemes'",
    "Get-DreamSkinTrayText -Key 'Restore'",
    'Add-DreamSkinTrayLanguageMenu'
  )) {
    if (-not $traySource.Contains($requiredTrayAction)) { throw "Tray action is missing: $requiredTrayAction" }
  }
  if (-not $traySource.Contains('Invoke-DreamSkinLiveRemove') -or
    -not $traySource.Contains("Set-DreamSkinPaused -Paused `$true") -or
    -not $traySource.Contains("Set-DreamSkinPaused -Paused `$false") -or
    -not $traySource.Contains('[System.Windows.Forms.Application]::Exit()')) {
    throw 'Tray pause/resume no longer mirrors macOS live-remove and re-apply semantics.'
  }
  $themeWindowsSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\theme-windows.ps1')
  foreach ($requiredLiveRemoveToken in @(
    'function Invoke-DreamSkinLiveRemove',
    '[string]$PauseNoSessionMessage',
    '[string]$PauseSucceededMessage',
    '[string]$PauseFailedMessage',
    'function Show-DreamSkinOperationUi',
    "'--remove'",
    "'--browser-id'",
    "'--begin-operation'",
    'Invoke-DreamSkinNative'
  )) {
    if (-not $themeWindowsSource.Contains($requiredLiveRemoveToken)) {
      throw "Live remove helper is missing required token: $requiredLiveRemoveToken"
    }
  }
  if ([regex]::IsMatch($themeWindowsSource, "-Message\s+'(?:皮肤已暂停|暂停失败，请重试)'")) {
    throw 'Live remove renderer result still embeds a Chinese-only hard-coded message.'
  }
  foreach ($requiredPauseMessageToken in @(
    "Get-DreamSkinTrayText -Key 'PauseNoSession'",
    "Get-DreamSkinTrayText -Key 'PauseSucceeded'",
    "Get-DreamSkinTrayText -Key 'PauseFailed'",
    '$removalMessage = $removal.Message'
  )) {
    if (-not $traySource.Contains($requiredPauseMessageToken)) {
      throw "Tray pause localization is missing: $requiredPauseMessageToken"
    }
  }
  $injectorSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\injector.mjs')
  foreach ($requiredOperationUi in @(
    'chatgpt-dream-skin-operation',
    'begin-operation',
    'finish-operation',
    '正在暂停皮肤…',
    'presentOperationUi',
    'operationUiExpression'
  )) {
    if (-not $injectorSource.Contains($requiredOperationUi)) {
      throw "Windows injector operation UI is missing: $requiredOperationUi"
    }
  }
  if ([regex]::Matches($traySource, '-ExecutionPolicy RemoteSigned').Count -ne 3 -or
    $traySource.Contains('-ExecutionPolicy Bypass')) {
    throw 'Tray actions still bypass the PowerShell execution policy.'
  }
  if (-not $traySource.Contains("Start-Process -FilePath `$powershell -ArgumentList `$argumentLine -WindowStyle Hidden") -or
    -not $traySource.Contains('ConvertTo-DreamSkinProcessArgument -Value $paths.Images')) {
    throw 'Tray subprocesses can show a console window or split a spaced image-directory path.'
  }
  if (-not $traySource.Contains('Read-DreamSkinTheme -ThemeDirectory $paths.Active -SkipImageMetadata') -or
    -not $traySource.Contains('Get-DreamSkinSavedThemes -StateRoot $StateRoot -SkipImageMetadata')) {
    throw 'Tray menu metadata enumeration still performs full image parsing on every open.'
  }
  foreach ($requiredReleaseAction in @(
    'check-update.ps1',
    "Get-DreamSkinTrayText -Key 'CheckUpdate'",
    "Get-DreamSkinTrayText -Key 'OpenSite'",
    "Get-DreamSkinTrayText -Key 'LaunchAtLogin'"
  )) {
    if (-not $traySource.Contains($requiredReleaseAction)) {
      throw "Tray release action is missing: $requiredReleaseAction"
    }
  }
  $trayTokens = $null
  $trayParseErrors = $null
  $trayAst = [System.Management.Automation.Language.Parser]::ParseInput(
    $traySource,
    [ref]$trayTokens,
    [ref]$trayParseErrors
  )
  if ($trayParseErrors.Count -gt 0) { throw "Tray script failed to parse: $($trayParseErrors[0].Message)" }
  $addTrayItemAst = $trayAst.Find({
    param($node)
    $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
      $node.Name -eq 'Add-DreamSkinTrayItem'
  }, $true)
  if ($null -eq $addTrayItemAst) { throw 'Tray item helper could not be loaded for an empty-menu behavior check.' }
  Invoke-Expression $addTrayItemAst.Extent.Text
  Add-Type -AssemblyName System.Windows.Forms
  $emptyMenu = [System.Windows.Forms.ContextMenuStrip]::new()
  try {
    $probeItem = Add-DreamSkinTrayItem -Items $emptyMenu.Items -Text 'first-item-probe' -Action $null -Enabled $false
    if ($emptyMenu.Items.Count -ne 1 -or $probeItem.Text -ne 'first-item-probe' -or $probeItem.Enabled) {
      throw 'Tray item helper cannot add the first disabled entry to an empty menu.'
    }
  } finally {
    $emptyMenu.Dispose()
  }
  $restoreSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\restore-dream-skin.ps1')
  if (-not $restoreSource.Contains('Stop-DreamSkinTrayProcess')) {
    throw 'Complete restore does not stop a separately launched tray process.'
  }
  if ($restoreSource.Contains('Start-Process -FilePath $relaunchCodex.Executable') -or
    -not $restoreSource.Contains('Start-DreamSkinCodex -Codex $relaunchCodex')) {
    throw 'Restore still executes the WindowsApps path instead of activating the registered package.'
  }
  $startSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\start-dream-skin.ps1')
  if ($startSource.Contains('Start-Process -FilePath $codex.Executable') -or
    -not $startSource.Contains('Start-DreamSkinCodexForDebugging -Codex $codex')) {
    throw 'Start bypasses the guarded package-activation and Store-executable launch strategy.'
  }
  $stateReadIndex = $startSource.IndexOf('$previousState = Read-DreamSkinState', [System.StringComparison]::Ordinal)
  $restartPromptIndex = $startSource.IndexOf('$restartAuthorized = Confirm-DreamSkinRestart', [System.StringComparison]::Ordinal)
  $recordedStopIndex = $startSource.IndexOf('$recordedInjectorStopped = Stop-DreamSkinRecordedInjector', [System.StringComparison]::Ordinal)
  $cancelIndex = $startSource.IndexOf("Get-DreamSkinText -Key 'LaunchCancelled'", [System.StringComparison]::Ordinal)
  $pauseClearIndex = $startSource.IndexOf('Set-DreamSkinPaused -Paused $false', [System.StringComparison]::Ordinal)
  if ($stateReadIndex -lt 0 -or $pauseClearIndex -le $stateReadIndex -or
    ($restartPromptIndex -ge 0 -and $pauseClearIndex -le $restartPromptIndex) -or
    ($recordedStopIndex -ge 0 -and $pauseClearIndex -le $recordedStopIndex) -or
    ($cancelIndex -ge 0 -and $cancelIndex -ge $pauseClearIndex)) {
    throw 'Start clears the pause marker before state validation or restart consent, or before its cancellation branch.'
  }
  if (-not $startSource.Contains('$pauseWasSet = Test-DreamSkinPaused') -or
    -not $startSource.Contains('$pauseCleared = $true') -or
    -not $startSource.Contains('Set-DreamSkinPaused -Paused $true -StateRoot $StateRoot')) {
    throw 'Start does not preserve an existing pause marker when startup rolls back.'
  }
  if (-not $startSource.Contains('$verifyDeadline') -or
    -not $startSource.Contains('Start-Sleep -Seconds 3')) {
    throw 'Start lost the verification retry window; a single early-boot miss must not tear the startup down.'
  }
  if (-not $startSource.Contains('Invoke-DreamSkinCodexWindowActivation -Codex $codex') -or
    -not $startSource.Contains("'--once'") -or
    -not $startSource.Contains("'--timeout-ms', '15000'")) {
    throw 'Start no longer mirrors macOS by activating Codex and force-injecting once after an initial visible-verification miss.'
  }
  if (-not (Get-Command Invoke-DreamSkinCodexWindowActivation -CommandType Function -ErrorAction SilentlyContinue)) {
    throw 'The Windows Codex activation helper is missing from common-windows.ps1.'
  }
  if (-not $commonSource.Contains('Stop-Process -InputObject $processHandle -Force') -or
    -not $commonSource.Contains('[void]$processHandle.WaitForExit(15000)') -or
    -not $commonSource.Contains('if (-not $processHandle.HasExited)')) {
    throw 'Recorded injector shutdown must wait on the exact validated process object before startup continues.'
  }
  if (-not $startSource.Contains('direct Store executable fallback did not expose a verified loopback CDP endpoint') -or
    -not $startSource.Contains('may disable CDP in this production runtime')) {
    throw 'A direct launch that retains CDP arguments but exposes no listener no longer reports the owl runtime failure.'
  }
  if (-not $startSource.Contains('-PreserveProcessIds $debugLaunchBaselineProcessIds -AllowForce') -or
    -not $startSource.Contains('reopening Codex without a debugging port')) {
    throw 'The no-listener launch path no longer closes only new Codex processes and restores a normal launch.'
  }
  if (-not $startSource.Contains('WaitForExit(15000)')) {
    throw 'Startup rollback no longer waits long enough for its own injector to exit; short waits leave duelling watchers.'
  }
  if (-not $startSource.Contains('Get-DreamSkinVerifiedCdpIdentityForAnyRegistered')) {
    throw 'Start lost the any-registered endpoint fallback for Store auto-updates.'
  }
  $verifyScriptSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\verify-dream-skin.ps1')
  if (-not $verifyScriptSource.Contains(". (Join-Path `$PSScriptRoot 'theme-windows.ps1')")) {
    throw 'Verify must dot-source theme-windows.ps1 before using theme store helpers such as Get-DreamSkinThemePaths.'
  }
  if (-not $verifyScriptSource.Contains('Get-DreamSkinVerifiedCdpIdentityForAnyRegistered')) {
    throw 'Verify lost the any-registered endpoint fallback for Store auto-updates.'
  }
  foreach ($verifyCaller in @(
    @{ Name = 'start-dream-skin.ps1'; Source = $startSource },
    @{ Name = 'verify-dream-skin.ps1'; Source = $verifyScriptSource }
  )) {
    $verifyIndex = $verifyCaller.Source.IndexOf("'--verify'", [System.StringComparison]::Ordinal)
    $themeDirIndex = $verifyCaller.Source.IndexOf("'--theme-dir'", [System.StringComparison]::Ordinal)
    if ($verifyIndex -lt 0 -or $themeDirIndex -lt 0) {
      throw "$($verifyCaller.Name) must pass --theme-dir to --verify; the injector's assets fallback compares against the wrong expected theme."
    }
  }
  if (-not (Get-Command Get-DreamSkinVerifiedCdpIdentityForAnyRegistered -CommandType Function -ErrorAction SilentlyContinue)) {
    throw 'The any-registered CDP identity helper is missing from common-windows.ps1.'
  }

  $rendererSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'assets\renderer-inject.js')
  foreach ($requiredRendererBehavior in @(
    'adoptedStyleSheets', 'CSSStyleSheet', 'artMetadata', 'detectShellAppearance',
    'data-dream-skin', 'data-ds-part', 'childList: true', 'subtree: true',
    'window.navigation', 'selectorsSchema', 'codex-dream-skin-selectors/1'
  )) {
    if (-not $rendererSource.Contains($requiredRendererBehavior)) {
      throw "Renderer adaptive behavior is missing: $requiredRendererBehavior"
    }
  }
  foreach ($forbiddenRendererBehavior in @(
    'getBoundingClientRect', 'ResizeObserver',
    'classList.add', 'classList.remove', 'classList.toggle',
    'syncRouteState', 'samplingNativeShell', 'dream-home-utility'
  )) {
    if ($rendererSource.Contains($forbiddenRendererBehavior)) {
      throw "Unified renderer still contains retired behavior: $forbiddenRendererBehavior"
    }
  }
  $node = Get-DreamSkinNodeRuntime
  & (Join-Path $PSScriptRoot 'community-theme-link.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'native-stderr.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'theme-zip-import.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'config-startup-rollback.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'start-result-contract.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'tray-apply-result.tests.ps1')
  & (Join-Path $PSScriptRoot 'tray-show-signal.tests.ps1')
  & (Join-Path $PSScriptRoot 'start-cdp-failure-appearance-recovery.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'start-post-launch-appearance-recovery.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'start-renderer-readiness.tests.ps1') -Root $Root
  & (Join-Path $PSScriptRoot 'start-verified-skin-preserved.tests.ps1') -Root $Root
  $projectRoot = Split-Path -Parent $Root
  $syncToolPath = Join-Path $projectRoot 'tools\sync-runtime-assets.mjs'
  $syncToolResult = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @($syncToolPath, '--check')
  if ($syncToolResult.ExitCode -ne 0) {
    # The tool names each stale file on stdout; without this the failure is
    # indistinguishable from the tool not running at all.
    $syncDetail = ($syncToolResult.Output -join "`n").Trim()
    throw "Runtime contract tool failed: $syncToolPath`n$syncDetail"
  }
  $doctorToolPath = Join-Path $projectRoot 'tools\doctor-selectors.test.mjs'
  $doctorToolResult = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @($doctorToolPath)
  if ($doctorToolResult.ExitCode -ne 0) { throw "Runtime contract tool failed: $doctorToolPath" }
  $injectorSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\injector.mjs')
  foreach ($requiredInjectorBehavior in @(
    'MAX_ART_BYTES', 'createHash', 'readImageMetadata', '50MP safety limit', 'STRONG_THEME_AUDIT_MS',
    'Page.addScriptToEvaluateOnNewDocument', 'Page.removeScriptToEvaluateOnNewDocument', 'earlyPayloadFor'
  )) {
    if (-not $injectorSource.Contains($requiredInjectorBehavior)) {
      throw "Injector theme safety is missing: $requiredInjectorBehavior"
    }
  }
  $themeSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\theme-windows.ps1')
  foreach ($requiredThemeSafety in @(
    '[System.IO.FileAttributes]::ReparsePoint',
    'Ensure-DreamSkinManagedDirectory',
    'Get-DreamSkinValidatedImageMetadata',
    '[System.IO.Compression.ZipArchive]',
    'Only ordinary .zip theme packages are supported',
    'Theme ZIP exceeds the 64 MB expanded-size limit',
    'theme-package-validator.mjs',
    '16384px / 50MP safety limit',
    'Assert-DreamSkinImageFile -Path $temporary',
    'Assert-DreamSkinImageFile -Path $imageArchive'
  )) {
    if (-not $themeSource.Contains($requiredThemeSafety)) {
      throw "PowerShell theme-store safety is missing: $requiredThemeSafety"
    }
  }
  $commonSource = Read-DreamSkinUtf8File -Path (Join-Path $Root 'scripts\common-windows.ps1')
  if (-not $commonSource.Contains('State was preserved.')) {
    throw 'Mismatched live injector identity does not fail closed with preserved state.'
  }

  $recordedInjectorFixture = Join-Path $temporaryRoot 'recorded-injector-fixture.mjs'
  [System.IO.File]::WriteAllText(
    $recordedInjectorFixture,
    "setInterval(() => {}, 600000);`n",
    [System.Text.UTF8Encoding]::new($false)
  )
  $recordedInjectorPort = 49333
  $recordedInjectorBrowserId = 'fixture-browser'
  $recordedInjectorArguments = (ConvertTo-DreamSkinProcessArgument -Value $recordedInjectorFixture) +
    " --watch --port $recordedInjectorPort --browser-id $recordedInjectorBrowserId"
  $recordedInjectorProcess = Start-Process -FilePath $node.Path `
    -ArgumentList $recordedInjectorArguments -WindowStyle Hidden -PassThru
  try {
    Start-Sleep -Milliseconds 250
    if ($recordedInjectorProcess.HasExited) {
      throw 'Recorded injector shutdown fixture exited before its identity could be tested.'
    }
    $recordedInjectorState = [pscustomobject]@{
      injectorPid = $recordedInjectorProcess.Id
      injectorStartedAt = $recordedInjectorProcess.StartTime.ToUniversalTime().ToString('o')
      injectorPath = $recordedInjectorFixture
      nodePath = $node.Path
      port = $recordedInjectorPort
      browserId = $recordedInjectorBrowserId
    }
    $recordedInjectorStatePath = Join-Path $temporaryRoot 'recorded-injector-state.json'
    Write-DreamSkinState -Path $recordedInjectorStatePath -State $recordedInjectorState
    $recordedInjectorState = Read-DreamSkinState -Path $recordedInjectorStatePath
    $recordedInjectorStartedAt = $recordedInjectorState.injectorStartedAt
    $recordedInjectorState.injectorStartedAt = $recordedInjectorProcess.StartTime.ToUniversalTime().AddTicks(1).ToString('o')
    $wrongStartTimeRejected = $false
    try {
      $null = Stop-DreamSkinRecordedInjector -State $recordedInjectorState
    } catch {
      if ($_.Exception.Message -notmatch 'visible identity does not match') { throw }
      $wrongStartTimeRejected = $true
    }
    $recordedInjectorProcess.Refresh()
    if (-not $wrongStartTimeRejected -or $recordedInjectorProcess.HasExited) {
      throw 'A different process start tick was not rejected with the process preserved.'
    }
    $recordedInjectorState.injectorStartedAt = $recordedInjectorStartedAt
    if (-not (Stop-DreamSkinRecordedInjector -State $recordedInjectorState)) {
      throw 'The identity-validated recorded injector did not report a successful stop.'
    }
    $recordedInjectorProcess.Refresh()
    if (-not $recordedInjectorProcess.HasExited) {
      throw 'The identity-validated recorded injector was still running after shutdown returned.'
    }
  } finally {
    if (-not $recordedInjectorProcess.HasExited) {
      Stop-Process -InputObject $recordedInjectorProcess -Force -ErrorAction SilentlyContinue
      [void]$recordedInjectorProcess.WaitForExit(15000)
    }
  }

  $stderrProbe = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    '-e', "process.stderr.write('dream-skin-stderr-probe\n'); process.exit(7)")
  if ($stderrProbe.ExitCode -ne 7 -or ($stderrProbe.Output -join "`n") -notmatch 'dream-skin-stderr-probe') {
    throw "Native stderr was not captured with its real exit code under Stop preference: exit=$($stderrProbe.ExitCode); output=$($stderrProbe.Output -join '<NL>')"
  }
  $discardedProbe = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    '-e', "process.stderr.write('ignored-warning\n'); process.stdout.write('kept-output')") -DiscardStderr
  if ($discardedProbe.ExitCode -ne 0 -or ($discardedProbe.Output -join '') -cne 'kept-output') {
    throw 'Native stderr discard changed stdout or the real exit code.'
  }

  $selfTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $Root 'scripts\injector.mjs'), '--self-test')
  if ($selfTest.ExitCode -ne 0) { throw 'Injector CDP self-test failed.' }
  $payloadTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $Root 'scripts\injector.mjs'), '--check-payload')
  if ($payloadTest.ExitCode -ne 0) { throw 'Injector self-test failed.' }
  $managedPayloadTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $Root 'scripts\injector.mjs'), '--check-payload', '--theme-dir', $themePaths.Active)
  if ($managedPayloadTest.ExitCode -ne 0) { throw 'Managed theme payload validation failed.' }
  $managedPayload = ($managedPayloadTest.Output -join "`n") | ConvertFrom-Json
  if (-not $managedPayload.pass -or $managedPayload.hasPalette -or -not $managedPayload.hasColors -or
    $managedPayload.colorMode -notin @('auto', 'explicit') -or
    $managedPayload.explicitColorKeys -isnot [array]) {
    throw 'Windows payload drifted from the shared community theme contract.'
  }
  $oversizedPayloadTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $Root 'scripts\injector.mjs'), '--check-payload', '--theme-dir', $oversizedTheme)
  if ($oversizedPayloadTest.ExitCode -eq 0) { throw 'Node injector accepted an image over the 10 MB limit.' }
  $safeCssTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $projectRoot 'macos\tests\safe-css-validator.test.mjs'))
  if ($safeCssTest.ExitCode -ne 0) { throw 'Safe CSS validator regression test failed.' }
  $rendererTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $PSScriptRoot 'renderer-inject.test.mjs'))
  if ($rendererTest.ExitCode -ne 0) { throw 'Renderer auxiliary-window regression test failed.' }
  $bootstrapTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $PSScriptRoot 'injector-bootstrap.test.mjs'))
  if ($bootstrapTest.ExitCode -ne 0) {
    $bootstrapDetail = ($bootstrapTest.Output -join "`n").Trim()
    throw "Injector early-bootstrap regression test failed.`n$bootstrapDetail"
  }
  $oneShotTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $PSScriptRoot 'injector-one-shot.test.mjs'))
  if ($oneShotTest.ExitCode -ne 0) { throw 'Injector one-shot Browser ID regression test failed.' }
  $windowReadinessTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $PSScriptRoot 'injector-window-readiness.test.mjs'))
  if ($windowReadinessTest.ExitCode -ne 0) { throw 'Injector native-window readiness regression test failed.' }
  $imageMetadataTest = Invoke-DreamSkinNative -FilePath $node.Path -ArgumentList @(
    (Join-Path $PSScriptRoot 'image-metadata.test.mjs'))
  if ($imageMetadataTest.ExitCode -ne 0) { throw 'Image metadata regression test failed.' }

  Write-Host 'PASS: config transactions, restore scoping, state safety, argument quoting, and loopback CDP validation.'
} finally {
  Remove-Item -LiteralPath $temporaryRoot -Recurse -Force -ErrorAction SilentlyContinue
}
