[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'scripts/common-windows.ps1')
$script:trayProcesses = @()
$script:stoppedIds = @()
$script:waitedIds = @()
$script:enumerationFails = $false
$script:stopFails = $false
$script:trayActive = $false
$passes = 0

function Get-CimInstance {
  param([string]$ClassName, [string]$Filter)
  if ($ClassName -ne 'Win32_Process' -or $Filter -ne "Name = 'powershell.exe' OR Name = 'pwsh.exe'") {
    throw 'Unexpected tray process query.'
  }
  if ($script:enumerationFails) { throw 'Fixture enumeration failure.' }
  return $script:trayProcesses
}
function Stop-Process {
  param([int]$Id, [switch]$Force)
  if (-not $Force) { throw 'Expected existing forced tray shutdown policy.' }
  if ($script:stopFails) { throw 'Fixture stop failure.' }
  $script:stoppedIds += $Id
}
function Wait-Process {
  param([int]$Id, [int]$Timeout)
  if ($Timeout -ne 5) { throw 'Unexpected tray exit timeout.' }
  $script:waitedIds += $Id
}
function Test-DreamSkinTrayActive { return $script:trayActive }
function Check([bool]$Condition, [string]$Name) {
  if (-not $Condition) { throw $Name }
  $script:passes++
  Write-Host "PASS $Name"
}
function Refuses([scriptblock]$Action, [string]$Name) {
  $refused = $false
  try { & $Action } catch { $refused = $true }
  Check $refused $Name
}

$trayPath = [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetTempPath()) 'dreamskin-tray-fixture/tray.ps1'))
$specialPath = [System.IO.Path]::GetFullPath((Join-Path ([System.IO.Path]::GetTempPath()) ("dreamskin [tray]+ '`` " + [char]0x6D4B + '/tray.ps1')))
$prefix = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File '
$cases = @(
  @{ Name = 'quoted target'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"' + $trayPath + '"'; Matches = $true },
  @{ Name = 'unquoted target'; Target = $trayPath; Command = 'pwsh.exe ' + $prefix + $trayPath + ' -Port 9335 -ShowWindow'; Matches = ($trayPath -notmatch '[ \t]') },
  @{ Name = 'quoted executable and special path'; Target = $specialPath; Command = '"C:\Program Files\PowerShell\7\pwsh.exe" ' + $prefix + '"' + $specialPath + '" -ShowWindow'; Matches = $true },
  @{ Name = 'unquoted executable path'; Target = $trayPath; Command = 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe ' + $prefix + '"' + $trayPath + '"'; Matches = $true },
  @{ Name = 'case and tabs'; Target = $trayPath; Command = "`tPWSH.EXE`t" + ($prefix.ToUpperInvariant() -replace ' ', "`t") + '"' + $trayPath.ToUpperInvariant() + '"'; Matches = $true },
  @{ Name = 'Command mention'; Target = $trayPath; Command = 'powershell.exe -NoProfile -Command "Write-Output ''' + $trayPath + '''"'; Matches = $false },
  @{ Name = 'Command embeds full prefix'; Target = $trayPath; Command = 'powershell.exe -Command "powershell.exe ' + $prefix + $trayPath + '"'; Matches = $false },
  @{ Name = 'EncodedCommand'; Target = $trayPath; Command = 'powershell.exe -EncodedCommand ' + $trayPath; Matches = $false },
  @{ Name = 'other script argument'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"other.ps1" "' + $trayPath + '"'; Matches = $false },
  @{ Name = 'second File is script argument'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + 'other.ps1 -File "' + $trayPath + '"'; Matches = $false },
  @{ Name = 'filename suffix'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"' + $trayPath + '.backup.ps1"'; Matches = $false },
  @{ Name = 'unquoted filename suffix'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + $trayPath + '.backup.ps1'; Matches = $false },
  @{ Name = 'quote concatenation'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"' + $trayPath + '".backup.ps1'; Matches = $false },
  @{ Name = 'unclosed quote'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"' + $trayPath; Matches = $false },
  @{ Name = 'trailing backslash'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + '"' + $trayPath + '\"'; Matches = $false },
  @{ Name = 'unknown prefix'; Target = $trayPath; Command = 'powershell.exe -Unknown value ' + $prefix + '"' + $trayPath + '"'; Matches = $false },
  @{ Name = 'wrong host'; Target = $trayPath; Command = 'other.exe ' + $prefix + '"' + $trayPath + '"'; Matches = $false },
  @{ Name = 'relative target'; Target = $trayPath; Command = 'powershell.exe ' + $prefix + 'tray.ps1'; Matches = $false },
  @{ Name = 'newline separator'; Target = $trayPath; Command = "powershell.exe`n" + $prefix + '"' + $trayPath + '"'; Matches = $false },
  @{ Name = 'nonbreaking separator'; Target = $trayPath; Command = 'powershell.exe' + [char]0xA0 + $prefix + '"' + $trayPath + '"'; Matches = $false }
)
foreach ($case in $cases) {
  $script:stoppedIds = @()
  $script:waitedIds = @()
  $script:trayProcesses = @([pscustomobject]@{ ProcessId = 424242; CommandLine = $case.Command })
  Stop-DreamSkinTrayProcess -ScriptPaths @($case.Target)
  $expectedCount = [int]$case.Matches
  Check ($script:stoppedIds.Count -eq $expectedCount -and $script:waitedIds.Count -eq $expectedCount) $case.Name
}

$script:stoppedIds = @()
$script:trayProcesses = @(
  [pscustomobject]@{ ProcessId = $PID; CommandLine = $cases[0].Command },
  [pscustomobject]@{ ProcessId = 424242; CommandLine = $null }
)
Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath)
Check ($script:stoppedIds.Count -eq 0) 'Own PID and unreadable command line are left alone'
$script:trayProcesses = @([pscustomobject]@{ ProcessId = 424242; CommandLine = $cases[0].Command })
Stop-DreamSkinTrayProcess -ScriptPaths @($specialPath, $trayPath)
Check ($script:stoppedIds.Count -eq 1) 'Multiple known paths retain target matching'

$script:stopFails = $true
Refuses { Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath) -RequireStopped } 'Strict stop failure prevents replacement'
$warnings = @(Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath) 3>&1)
Check ($warnings.Count -eq 1) 'Non-strict stop failure remains a warning'
$script:stopFails = $false
$script:enumerationFails = $true
Refuses { Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath) -RequireStopped } 'Strict enumeration failure prevents replacement'
$warnings = @(Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath) 3>&1)
Check ($warnings.Count -eq 1) 'Non-strict enumeration failure remains a warning'
$script:enumerationFails = $false
$script:trayProcesses = @([pscustomobject]@{ ProcessId = 424242; CommandLine = $cases[5].Command })
$script:stoppedIds = @()
$script:trayActive = $true
Refuses { Stop-DreamSkinTrayProcess -ScriptPaths @($trayPath) -RequireStopped } 'Unrecognized active tray still prevents replacement'
Check ($script:stoppedIds.Count -eq 0) 'Active mutex never authorizes stopping an unrelated process'
Write-Host "$passes tray process checks passed."
