[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'scripts/common-windows.ps1')
$fixtureRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('dreamskin-tray-native-' + [guid]::NewGuid().ToString('N'))
$specialRoot = Join-Path $fixtureRoot ("space [tray]+ '`` " + [char]0x6D4B + [char]0x8BD5)
New-Item -ItemType Directory -Path $specialRoot -Force | Out-Null
$hostPath = (Get-Process -Id $PID).Path
$prefix = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File '
$script:fixtures = @()
$shortcutLaunchers = @()
$passes = 0

function Check([bool]$Condition, [string]$Name) {
  if (-not $Condition) { throw $Name }
  $script:passes++
  Write-Host "PASS $Name"
}
function Stop-Process {
  [CmdletBinding()]
  param([int]$Id, [switch]$Force)
  if ($Id -notin @($script:fixtures | ForEach-Object { $_.Process.Id })) {
    throw 'Native tray test attempted to stop a process it did not create.'
  }
  Microsoft.PowerShell.Management\Stop-Process -Id $Id -Force:$Force -ErrorAction Stop
}
function New-FixtureScript([string]$Path) {
  [System.IO.File]::WriteAllText($Path, @'
@{ pid = $PID; script = $PSCommandPath; arguments = @($args) } | ConvertTo-Json -Depth 3 | Set-Content -LiteralPath ($PSCommandPath + '.ready.json') -Encoding UTF8
Start-Sleep -Seconds 60
'@, [System.Text.UTF8Encoding]::new($false))
}
function Start-Fixture([string]$Name, [string]$Arguments, [string]$Marker, [bool]$ShouldStop, [string]$Shortcut = '', [switch]$HiddenShortcut) {
  if ($Shortcut) {
    if ($HiddenShortcut) {
      $process = Start-Process -FilePath $Shortcut -WindowStyle Hidden -PassThru
    } else {
      $process = Start-Process -FilePath $Shortcut -PassThru
    }
  } else {
    $process = Start-Process -FilePath $hostPath -ArgumentList $Arguments -WindowStyle Hidden -PassThru
  }
  if ($null -eq $process -and -not $Shortcut) { throw "Native fixture returned no process: $Name" }
  $script:fixtures += [pscustomobject]@{
    Name = $Name; Process = $process; Marker = $Marker; ShouldStop = $ShouldStop; Shortcut = [bool]$Shortcut
  }
  if ($Shortcut) {
    if ($null -eq $process) {
      Write-Host ("Shortcut returned no process: " + $Name)
    } else {
      Write-Host ("Shortcut launcher {0}: PID {1}" -f $Name, $process.Id)
      $native = Get-CimInstance Win32_Process -Filter "ProcessId = $($process.Id)" -ErrorAction SilentlyContinue
      Write-Host ("Shortcut launcher CIM {0}: {1}" -f $Name, $native.CommandLine)
    }
  }
}

try {
  $plainPath = Join-Path $fixtureRoot 'tray.ps1'
  $quotedPath = Join-Path $specialRoot 'tray.ps1'
  $shortcutTarget = Join-Path $specialRoot 'shortcut-tray.ps1'
  $hiddenShortcutTarget = Join-Path $specialRoot 'shortcut-hidden-tray.ps1'
  $otherPath = Join-Path $fixtureRoot 'other.ps1'
  $suffixPath = $plainPath + '.backup.ps1'
  $concatenatedPath = $quotedPath + '.backup.ps1'
  foreach ($path in @($plainPath, $quotedPath, $shortcutTarget, $hiddenShortcutTarget, $otherPath, $suffixPath, $concatenatedPath)) {
    New-FixtureScript $path
  }

  Start-Fixture 'unquoted File' ($prefix + (ConvertTo-DreamSkinProcessArgument $plainPath) + ' -Port 9335 -ShowWindow') ($plainPath + '.ready.json') $true
  Start-Fixture 'quoted special File' ($prefix + '"' + $quotedPath + '" -Port 9335 -ShowWindow') ($quotedPath + '.ready.json') $true
  Start-Fixture 'other script argument' ($prefix + '"' + $otherPath + '" "' + $plainPath + '"') ($otherPath + '.ready.json') $false
  Start-Fixture 'filename suffix' ($prefix + '"' + $suffixPath + '"') ($suffixPath + '.ready.json') $false
  Start-Fixture 'concatenated suffix' ($prefix + '"' + $quotedPath + '".backup.ps1') ($concatenatedPath + '.ready.json') $false

  $commandMarker = Join-Path $fixtureRoot 'command.ready.json'
  $command = '$mentioned = ''' + $plainPath.Replace("'", "''") + '''; @{ pid = $PID; mention = $mentioned } | ConvertTo-Json | Set-Content -LiteralPath ''' + $commandMarker.Replace("'", "''") + ''' -Encoding UTF8; Start-Sleep -Seconds 60'
  Start-Fixture 'Command mention' ('-NoProfile -Command "' + $command + '"') $commandMarker $false
  $encodedMarker = Join-Path $fixtureRoot 'encoded.ready.json'
  $encodedCommand = $command.Replace($commandMarker, $encodedMarker)
  $encoded = [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($encodedCommand))
  Start-Fixture 'EncodedCommand mention' ('-NoProfile -EncodedCommand ' + $encoded) $encodedMarker $false

  $shell = New-Object -ComObject WScript.Shell
  foreach ($shortcutCase in @(
    @{ Name = 'shortcut File'; Target = $shortcutTarget; Hidden = $false },
    @{ Name = 'shortcut Hidden File'; Target = $hiddenShortcutTarget; Hidden = $true }
  )) {
    $shortcutPath = Join-Path $fixtureRoot ($shortcutCase.Name + '.lnk')
    $shortcutArguments = $prefix + '"' + $shortcutCase.Target + '" -ShowWindow'
    $shortcut = $shell.CreateShortcut($shortcutPath)
    $shortcut.TargetPath = $hostPath
    $shortcut.Arguments = $shortcutArguments
    $shortcut.WindowStyle = 7
    $shortcut.Save()
    $saved = $shell.CreateShortcut($shortcutPath)
    Write-Host (@{ name = $shortcutCase.Name; target = $saved.TargetPath; expected = $shortcutArguments; actual = $saved.Arguments; expectedLength = $shortcutArguments.Length; actualLength = $saved.Arguments.Length } | ConvertTo-Json -Compress)
    Check ([string]::Equals($saved.TargetPath, $hostPath, [System.StringComparison]::OrdinalIgnoreCase)) ("Shortcut saved target: " + $shortcutCase.Name)
    Check ([string]::Equals($saved.Arguments, $shortcutArguments, [System.StringComparison]::Ordinal)) ("Shortcut saved arguments: " + $shortcutCase.Name)
    Start-Fixture $shortcutCase.Name '' ($shortcutCase.Target + '.ready.json') $true $shortcutPath -HiddenShortcut:($shortcutCase.Hidden)
  }

  $deadline = [DateTime]::UtcNow.AddSeconds(20)
  do {
    $pending = @($script:fixtures | Where-Object { -not (Test-Path -LiteralPath $_.Marker -PathType Leaf) })
    if ($pending.Count -eq 0) { break }
    foreach ($fixture in $pending) {
      if (-not $fixture.Shortcut -and $fixture.Process.HasExited) {
        throw "Native fixture exited before readiness: $($fixture.Name), exit $($fixture.Process.ExitCode)"
      }
    }
    Start-Sleep -Milliseconds 50
  } while ([DateTime]::UtcNow -lt $deadline)
  foreach ($fixture in $pending) {
    if ($null -eq $fixture.Process) { continue }
    $fixture.Process.Refresh()
    $exitCode = if ($fixture.Process.HasExited) { $fixture.Process.ExitCode } else { 'still running' }
    Write-Host ("Pending fixture {0}: PID {1}, exited {2}, exit code {3}" -f $fixture.Name, $fixture.Process.Id, $fixture.Process.HasExited, $exitCode)
  }
  Check ($pending.Count -eq 0) ('All native fixtures reached their intended entry points; pending: ' + (($pending | ForEach-Object { $_.Name }) -join ', '))

  foreach ($fixture in $script:fixtures) {
    $ready = [System.IO.File]::ReadAllText($fixture.Marker) | ConvertFrom-Json
    if ($fixture.Shortcut) {
      if ($null -ne $fixture.Process) { $shortcutLaunchers += $fixture.Process }
      $fixture.Process = Get-Process -Id $ready.pid -ErrorAction Stop
      Check ([string]::Equals($fixture.Process.Path, $hostPath, [System.StringComparison]::OrdinalIgnoreCase)) 'Shortcut marker identifies the expected PowerShell executable'
    }
    Check ($ready.pid -eq $fixture.Process.Id) ("Marker identifies owned process: " + $fixture.Name)
    if ($fixture.ShouldStop) {
      Check ($ready.script -eq $fixture.Marker.Substring(0, $fixture.Marker.Length - '.ready.json'.Length)) ("File entry point: " + $fixture.Name)
      Check (@($ready.arguments) -contains '-ShowWindow') ("Script arguments retained: " + $fixture.Name)
    }
    $native = Get-CimInstance Win32_Process -Filter "ProcessId = $($fixture.Process.Id)" -ErrorAction Stop
    Check ([bool]$native.CommandLine) ("Real CIM command line: " + $fixture.Name)
    Write-Host ("CIM {0}: {1}" -f $fixture.Name, $native.CommandLine)
  }

  Stop-DreamSkinTrayProcess -ScriptPaths @($plainPath, $quotedPath, $shortcutTarget, $hiddenShortcutTarget)
  foreach ($fixture in $script:fixtures) {
    $fixture.Process.Refresh()
    Check ($fixture.Process.HasExited -eq $fixture.ShouldStop) ("Only actual tray File targets stop: " + $fixture.Name)
  }
  Write-Host "$passes native tray process checks passed on PowerShell $($PSVersionTable.PSVersion)."
} finally {
  foreach ($fixture in $script:fixtures) {
    try {
      if ($null -ne $fixture.Process -and -not $fixture.Process.HasExited) {
        $fixture.Process.Kill()
        [void]$fixture.Process.WaitForExit(5000)
      }
    } finally { if ($null -ne $fixture.Process) { $fixture.Process.Dispose() } }
  }
  foreach ($launcher in $shortcutLaunchers) {
    try {
      if (-not $launcher.HasExited) { $launcher.Kill(); [void]$launcher.WaitForExit(5000) }
    } finally { $launcher.Dispose() }
  }
  Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}
