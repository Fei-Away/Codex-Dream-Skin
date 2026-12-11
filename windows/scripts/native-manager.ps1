[CmdletBinding()]
param(
  [Parameter(Mandatory = $true)][ValidateSet('Runtime', 'Connection', 'Import', 'CreateImage', 'Pause', 'Resume', 'LaunchAtLogin', 'Language')][string]$Action,
  [string]$Path,
  [string]$Value
)
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
. (Join-Path $PSScriptRoot 'common-windows.ps1')
. (Join-Path $PSScriptRoot 'theme-windows.ps1')
. (Join-Path $PSScriptRoot 'localization-windows.ps1')
$stateRoot = Join-Path $env:LOCALAPPDATA 'CodexDreamSkin'
try {
  switch ($Action) {
    'Runtime' {
      $node = Get-DreamSkinNodeRuntime
      @{ node = $node.Path } | ConvertTo-Json -Compress
    }
    'Connection' {
      $state = Read-DreamSkinState -Path (Join-Path $stateRoot 'state.json')
      if ($null -eq $state -or -not $state.browserId) { throw 'Open Codex with DreamSkin before starting live preview.' }
      $verified = Get-DreamSkinVerifiedCdpIdentityForAnyRegistered -Port $state.port
      if ($null -eq $verified -or $verified.Identity.BrowserId -cne $state.browserId) { throw 'The managed Codex session changed. Reopen Codex with DreamSkin.' }
      @{ port = $state.port; browserId = $state.browserId } | ConvertTo-Json -Compress
    }
    'Import' {
      $result = Import-DreamSkinThemeZip -ArchivePath $Path -StateRoot $stateRoot
      @{ name = $result.Name; status = $result.Status } | ConvertTo-Json -Compress
    }
    'CreateImage' {
      # Build a complete ordinary ZIP, then reuse the same bounded importer.
      Assert-DreamSkinImageFile -Path $Path
      $staging = Join-Path $stateRoot ('.native-image-' + [guid]::NewGuid().ToString('N'))
      Ensure-DreamSkinManagedDirectory -Path $staging -Root $stateRoot
      $zipPath = $staging + '.zip'
      try {
        $extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()
        $imageName = 'background' + $extension
        Copy-Item -LiteralPath $Path -Destination (Join-Path $staging $imageName)
        Assert-DreamSkinImageFile -Path (Join-Path $staging $imageName)
        $theme = [ordered]@{
          schemaVersion = 1; id = 'image-' + [guid]::NewGuid().ToString('N')
          name = [System.IO.Path]::GetFileNameWithoutExtension($Path)
          image = $imageName; appearance = 'auto'
        }
        Write-DreamSkinUtf8FileAtomically -Path (Join-Path $staging 'theme.json') -Content ($theme | ConvertTo-Json -Depth 8)
        Write-DreamSkinUtf8FileAtomically -Path (Join-Path $staging 'theme.css') -Content '[data-ds-part="root"] { background-color: var(--ds-theme-color-background); }'
        Add-Type -AssemblyName System.IO.Compression.FileSystem
        [System.IO.Compression.ZipFile]::CreateFromDirectory($staging, $zipPath)
        $result = Import-DreamSkinThemeZip -ArchivePath $zipPath -StateRoot $stateRoot
        @{ name = $result.Name; status = $result.Status } | ConvertTo-Json -Compress
      } finally {
        Assert-DreamSkinNoReparseComponents -Path $staging
        if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
        Assert-DreamSkinNoReparseComponents -Path $zipPath
        if (Test-Path -LiteralPath $zipPath) { Remove-Item -LiteralPath $zipPath -Force }
      }
    }
    { $_ -in @('Pause', 'Resume') } {
      $lease = Enter-DreamSkinOperationLock
      try { Set-DreamSkinPaused -Paused ($Action -eq 'Pause') -StateRoot $stateRoot | Out-Null }
      finally { Exit-DreamSkinOperationLock -Mutex $lease }
      '{}' 
    }
    'LaunchAtLogin' {
      $shortcutPath = Join-Path ([Environment]::GetFolderPath('Startup')) 'Codex Dream Skin.lnk'
      Assert-DreamSkinNoReparseComponents -Path $shortcutPath
      if ($Value -eq 'true') {
        $shell = New-Object -ComObject WScript.Shell
        try {
          $shortcut = $shell.CreateShortcut($shortcutPath)
          $shortcut.TargetPath = (Get-Command powershell.exe -ErrorAction Stop).Source
          $shortcut.Arguments = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy RemoteSigned -File "' + (Join-Path $PSScriptRoot 'tray-dream-skin.ps1') + '"'
          $shortcut.WorkingDirectory = Split-Path -Parent $PSScriptRoot
          $shortcut.Save()
        } finally { [System.Runtime.InteropServices.Marshal]::FinalReleaseComObject($shell) | Out-Null }
      } elseif ($Value -eq 'false') {
        if (Test-Path -LiteralPath $shortcutPath) { Remove-Item -LiteralPath $shortcutPath -Force }
      } else { throw 'Invalid launch preference.' }
      '{}'
    }
    'Language' {
      if ($Value -notin @('system', 'en', 'zh')) { throw 'Invalid language.' }
      $language = switch ($Value) { 'en' { 'en-US' } 'zh' { 'zh-CN' } default { 'system' } }
      Assert-DreamSkinNoReparseComponents -Path (Join-Path $stateRoot 'language.txt')
      Set-DreamSkinLanguage -Language $language -StateRoot $stateRoot | Out-Null
      '{}'
    }
  }
} catch {
  [Console]::Error.WriteLine('DreamSkin could not complete the requested operation. Check the theme files and retry.')
  exit 1
}
