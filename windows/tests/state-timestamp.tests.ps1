[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\scripts\common-windows.ps1')

$fixtureRoot = Join-Path ([System.IO.Path]::GetTempPath()) ('dreamskin-state-time-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $fixtureRoot | Out-Null
$statePath = Join-Path $fixtureRoot 'state.json'
try {
  $processStartedAt = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('o')
  foreach ($timestamp in @($processStartedAt, '2026-01-01T00:00:00.1234567Z', '2026-01-01T00:00:00.1234568Z')) {
    Write-DreamSkinState -Path $statePath -State ([pscustomobject]@{ injectorStartedAt = $timestamp })
    $loaded = Read-DreamSkinState -Path $statePath
    if ($loaded.injectorStartedAt -isnot [string] -or $loaded.injectorStartedAt -cne $timestamp) {
      throw 'State file round-trip changed the UTC process start time or its tick precision.'
    }
  }

  $offsetTimestamp = '2026-01-01T08:00:00.1234567+08:00'
  Write-DreamSkinState -Path $statePath -State ([pscustomobject]@{ injectorStartedAt = $offsetTimestamp })
  $raw = (Read-DreamSkinUtf8File -Path $statePath) | ConvertFrom-Json
  $expected = if ($raw.injectorStartedAt -is [datetime]) { '2026-01-01T00:00:00.1234567Z' } else { $offsetTimestamp }
  if ((Read-DreamSkinState -Path $statePath).injectorStartedAt -cne $expected) {
    throw 'A JSON date with an explicit offset was not normalized to the same UTC instant.'
  }

  foreach ($timestamp in @('invalid-time', '2026-01-01T00:00:00.1234567')) {
    Write-DreamSkinState -Path $statePath -State ([pscustomobject]@{ injectorStartedAt = $timestamp })
    $original = Read-DreamSkinUtf8File -Path $statePath
    $raw = $original | ConvertFrom-Json
    if ($raw.injectorStartedAt -is [datetime]) {
      $rejected = $false
      try { $null = Read-DreamSkinState -Path $statePath } catch {
        if ($_.Exception.Message -notmatch 'state is unreadable') { throw }
        $rejected = $true
      }
      if (-not $rejected) { throw 'A date without a time zone was accepted as process identity.' }
    } elseif ((Read-DreamSkinState -Path $statePath).injectorStartedAt -cne $timestamp) {
      throw 'A non-date string was parsed or rewritten as process identity.'
    }
    if ((Read-DreamSkinUtf8File -Path $statePath) -cne $original) {
      throw 'Reading an invalid or ambiguous start time modified the saved state.'
    }
  }
  Write-Host "State timestamp tests passed (PowerShell $($PSVersionTable.PSVersion))."
} finally {
  Remove-Item -LiteralPath $fixtureRoot -Recurse -Force -ErrorAction SilentlyContinue
}
