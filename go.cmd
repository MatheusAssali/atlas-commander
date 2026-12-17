@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Atlas Commander: one visible session on a computer you administer.
rem Temporary files only. The Windows and GitHub authorizations are interactive.
pushd "%SystemRoot%\System32" || exit /b 1
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference='Stop'; $ProgressPreference='SilentlyContinue';" ^
  "$uri='https://raw.githubusercontent.com/MatheusAssali/atlas-commander/c495410f1a22d5c79402d379de46f9ee6922c250/temporary/AtlasSession.cs';" ^
  "$hash='7d7f8b64de3ef6cbf7f077017c211a009ab1fc0ccac952806f126c6f85764f8a';" ^
  "$p=Join-Path $env:TEMP ([Guid]::NewGuid().ToString('N')+'.cs');" ^
  "try {" ^
  "  try {" ^
  "    Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -MaximumRedirection 0 -Uri $uri -OutFile $p;" ^
  "    if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $hash) { throw 'SHA-256 incorreto. Sessao cancelada.' };" ^
  "    Add-Type -Path $p -ReferencedAssemblies 'System.dll','System.Core.dll','System.Net.Http.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll';" ^
  "  } finally { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force } };" ^
  "  exit ([AtlasSession]::Run($env:ATLAS_WINDOWS_CHECK -eq '1'));" ^
  "} catch { [Console]::Error.WriteLine('Atlas - ' + $_.Exception.Message); exit 1 }"
set "AtlasExit=%ERRORLEVEL%"
popd
exit /b %AtlasExit%
