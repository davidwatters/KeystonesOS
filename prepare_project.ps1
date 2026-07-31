$ErrorActionPreference = 'Stop'
$Project = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location $Project

Write-Host 'Preparing KeystonesOS v1.0...' -ForegroundColor Cyan
flutter clean
if ($LASTEXITCODE -ne 0) { throw 'flutter clean failed' }
flutter pub get
if ($LASTEXITCODE -ne 0) { throw 'flutter pub get failed' }
flutter analyze
if ($LASTEXITCODE -ne 0) { Write-Warning 'Analyzer reported issues; review them before release.' }
Write-Host 'Ready. Run: flutter build apk --release' -ForegroundColor Green
