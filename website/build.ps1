# Builds the website into website/public, ready to deploy.
#   powershell -ExecutionPolicy Bypass -File website\build.ps1
# Run from the project root. The TV/phone app is not touched: this builds
# lib/main_web.dart only.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Push-Location $root
try {
  flutter build web -t lib/main_web.dart --release
  if ($LASTEXITCODE -ne 0) { throw 'flutter build web failed' }
  $out = Join-Path $PSScriptRoot 'public'
  # Empty and refill rather than delete: Windows will not delete a folder
  # that is open in Explorer or an editor.
  if (!(Test-Path $out)) { New-Item -ItemType Directory $out | Out-Null }
  Get-ChildItem $out -Force | Remove-Item -Recurse -Force
  Copy-Item (Join-Path $root 'build\web\*') $out -Recurse
  Write-Host "Website built into $out"
} finally {
  Pop-Location
}
