[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2
. (Join-Path $PSScriptRoot '..\scripts\common-windows.ps1')

# Exercise the native query without opening a socket or assuming a port is free.
function Get-NetTCPConnection { throw 'The launcher still queries the slow NetTCPIP provider.' }
$null = Get-DreamSkinPortListeners -Port 9335

# MIB_TCPTABLE_OWNER_PID with two rows. Only the second port is 0x2477 (9335).
$v4 = [byte[]]::new(4 + 2 * 24)
$v4[0] = 2
$v4[4] = 2
$v4[12] = 0x77
$v4[13] = 0x24
$v4[28] = 2
$v4[32] = 127
$v4[35] = 1
$v4[36] = 0x24
$v4[37] = 0x77
$v4[48] = 0x34
$v4[49] = 0x12
$rows = [CodexDreamSkin.PortListener]::Parse($v4, $v4.Length, 'InterNetwork', 9335)
if ($rows.Count -ne 1 -or $rows[0].LocalAddress -cne '127.0.0.1' -or $rows[0].OwningProcess -ne 0x1234) {
  throw 'Unexpected IPv4 port, address or owner.'
}
$v6 = [byte[]]::new(4 + 56)
$v6[0] = 1
$v6[19] = 1
$v6[24] = 0x24
$v6[25] = 0x77
$v6[52] = 2
$v6[56] = 42
$rows6 = [CodexDreamSkin.PortListener]::Parse($v6, $v6.Length, 'InterNetworkV6', 9335)
if ($rows6.Count -ne 1 -or $rows6[0].LocalAddress -cne '::1' -or $rows6[0].OwningProcess -ne 42) {
  throw 'Unexpected IPv6 port, address or owner.'
}
foreach ($size in @(3, ($v6.Length - 1), ($v6.Length + 1))) {
  $rejected = $false
  try { $null = [CodexDreamSkin.PortListener]::Parse($v6, $size, 'InterNetworkV6', 9335) }
  catch [System.IO.InvalidDataException] { $rejected = $true }
  if (-not $rejected) { throw 'Accepted an incomplete or oversized listener table.' }
}

# Simulate owner and CDP reads. This fixture must never connect to the desktop.
$codex = [pscustomobject]@{ Executable = 'C:\fixture\Codex.exe' }
function Get-CimInstance {
  param([string]$ClassName, [string]$Filter)
  if ($Filter -eq 'ProcessId = 4660') { return [pscustomobject]@{ ExecutablePath = $codex.Executable } }
  return [pscustomobject]@{ ExecutablePath = 'C:\fixture\Other.exe' }
}
function Get-DreamSkinPortListeners { param([int]$Port); return $script:listeners }
$script:listeners = @()
if (-not (Test-DreamSkinPortAvailable 9335) -or (Test-DreamSkinCodexPortOwner 9335 $codex)) {
  throw 'An empty table must report a free port without an owner.'
}
$script:listeners = $rows
if ((Test-DreamSkinPortAvailable 9335) -or -not (Test-DreamSkinCodexPortOwner 9335 $codex)) {
  throw 'A single listener must report an occupied port with the matching owner.'
}
$script:listeners = $rows + $rows6
if (Test-DreamSkinCodexPortOwner 9335 $codex) { throw 'A different IPv6 owner was ignored.' }
$script:listeners = [pscustomobject]@{ LocalAddress = '0.0.0.0'; OwningProcess = 4660 }
if (Test-DreamSkinCodexPortOwner 9335 $codex) { throw 'A wildcard listener was accepted.' }

$script:reads = 0
function Get-DreamSkinPortListeners {
  param([int]$Port)
  $script:reads++
  if ($script:reads -eq 1) { return $rows }
}
function Get-DreamSkinCdpBrowserIdentity {
  return [pscustomobject]@{ BrowserId = 'test'; BrowserWebSocketDebuggerUrl = 'test'; Browser = 'test' }
}
function Get-DreamSkinCdpTargets { return ,@('test') }
if ((Get-DreamSkinVerifiedCdpIdentity 9335 $codex) -or $script:reads -ne 2) {
  throw 'The owner must be checked again after CDP discovery.'
}
Write-Host 'PASS: Windows listener tables, ownership and live rechecks.'
