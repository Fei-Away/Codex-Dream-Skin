$ErrorActionPreference = 'Stop'
. (Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts/theme-windows.ps1')
$folder = Join-Path ([IO.Path]::GetTempPath()) ('dreamskin-images-' + [guid]::NewGuid().ToString('N'))
$script:checks = 0
function Get-DreamSkinValidatedImageMetadata {
  param([string]$Path)
  $script:checks++
  if ([IO.File]::ReadAllText($Path) -eq 'bad') { throw 'Invalid metadata' }
}
try {
  $null = New-Item -ItemType Directory -Path $folder
  $original = Join-Path $folder 'original.jpg'
  $copy = Join-Path $folder 'stage.jpg'
  [IO.File]::WriteAllText($original, 'one')
  $script:DreamSkinApplyImages = @{}
  Assert-DreamSkinImageFile -Path $original
  Copy-Item -LiteralPath $original -Destination $copy
  Assert-DreamSkinImageFile -Path $copy
  if ($script:checks -ne 1) { throw 'Duplicate image validation during apply.' }
  $png = Join-Path $folder 'stage.png'
  Copy-Item -LiteralPath $original -Destination $png
  Assert-DreamSkinImageFile -Path $png
  if ($script:checks -ne 2) { throw 'Image extension changed without revalidation.' }
  [IO.File]::WriteAllText($copy, 'bad')
  foreach ($attempt in 1..2) {
    try {
      Assert-DreamSkinImageFile -Path $copy
      throw 'Accepted invalid replacement.'
    } catch { if ($_.Exception.Message -ne 'Invalid metadata') { throw } }
  }
  $script:DreamSkinApplyImages = $null
  Assert-DreamSkinImageFile -Path $original
  if ($script:checks -ne 5) { throw 'Image validation escaped its apply operation.' }
  Write-Host 'Apply image validation tests passed.'
} finally {
  Remove-Item -LiteralPath $folder -Recurse -Force
}
