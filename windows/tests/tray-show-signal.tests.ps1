$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
Add-Type -AssemblyName System.Windows.Forms

$trayPath = Join-Path $root 'scripts/tray-dream-skin.ps1'
$traySource = [System.IO.File]::ReadAllText($trayPath)
if ($traySource.Contains('$showTimer')) {
  throw 'tray-dream-skin.ps1 must not reintroduce the 400ms $showTimer polling loop.'
}
if (-not $traySource.Contains('RegisterWaitForSingleObject')) {
  throw 'tray-dream-skin.ps1 must use kernel event wait registration instead of polling.'
}

$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($trayPath, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$definition = $ast.Find({
  param($node)
  $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Initialize-DreamSkinTrayShowSignalHost'
}, $true)
if (-not $definition) { throw 'Missing tray function: Initialize-DreamSkinTrayShowSignalHost' }
. ([scriptblock]::Create($definition.Extent.Text))

Initialize-DreamSkinTrayShowSignalHost
$uiThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
$waitHandle = [System.Threading.EventWaitHandle]::new($false, [System.Threading.EventResetMode]::AutoReset)
$hostControl = [CodexDreamSkin.TrayShowSignalHost]::new()
$script:signalCount = 0
$script:callbackThreadId = 0

function Wait-ForSignalCount([int]$Expected) {
  $deadline = [DateTime]::UtcNow.AddSeconds(5)
  while ($script:signalCount -lt $Expected -and [DateTime]::UtcNow -lt $deadline) {
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 15
  }
  if ($script:signalCount -ne $Expected) {
    throw "Expected ShowRequested count $Expected, observed $($script:signalCount)."
  }
}

try {
  $hostControl.add_ShowRequested({
    $script:signalCount++
    $script:callbackThreadId = [System.Threading.Thread]::CurrentThread.ManagedThreadId
  })
  $hostControl.Attach($waitHandle)

  # Signal directly from this thread; ThreadPool.RegisterWaitForSingleObject still
  # completes on a ThreadPool worker and marshals BeginInvoke back onto the UI thread.
  [void]$waitHandle.Set()
  Wait-ForSignalCount 1
  if ($script:callbackThreadId -ne $uiThreadId) {
    throw "ShowRequested must marshal onto UI thread $uiThreadId, observed $($script:callbackThreadId)."
  }

  # Consecutive signals must keep firing without re-attaching (executeOnlyOnce: false).
  [void]$waitHandle.Set()
  Wait-ForSignalCount 2
  if ($script:callbackThreadId -ne $uiThreadId) {
    throw "Second ShowRequested must marshal onto UI thread $uiThreadId, observed $($script:callbackThreadId)."
  }

  # Signaling immediately before Dispose() while BeginInvoke may be queued must not throw or fire.
  [void]$waitHandle.Set()
  $hostControl.Dispose()
  Start-Sleep -Milliseconds 60
  [System.Windows.Forms.Application]::DoEvents()
  if ($script:signalCount -ne 2) {
    throw "Disposed TrayShowSignalHost must not fire queued ShowRequested (observed $($script:signalCount))."
  }

  # Signals after Dispose() must remain completely ignored.
  [void]$waitHandle.Set()
  Start-Sleep -Milliseconds 60
  [System.Windows.Forms.Application]::DoEvents()
  if ($script:signalCount -ne 2) {
    throw 'Disposed TrayShowSignalHost must not fire ShowRequested after unregistering.'
  }
} finally {
  $hostControl.Dispose()
  $waitHandle.Dispose()
}

Write-Host 'PASS tray show signal host marshals kernel wakeups onto UI thread with zero polling.'
