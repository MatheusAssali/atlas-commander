@echo off
setlocal EnableExtensions DisableDelayedExpansion
rem Windows 10/11. Runs in the current console as the signed-in user.
rem The GitHub device link stays visible. Skip optional Git configuration prompts.
rem No permanent PATH or system policy changes.
pushd "%SystemRoot%\System32" || exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -Command ^
  "$ErrorActionPreference = 'Stop';" ^
  "$rc = 1; $work = $null; $http = $null;" ^
  "function DirectorySafe($path) {" ^
  "  $d = [IO.Directory]::CreateDirectory($path);" ^
  "  if ($d.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Pasta redirecionada. Verifique o cache local do Atlas.' };" ^
  "  return $d.FullName;" ^
  "};" ^
  "function Verified($path,$hash) {" ^
  "  if (!(Test-Path -LiteralPath $path -PathType Leaf)) { return $false };" ^
  "  $item = Get-Item -LiteralPath $path -Force;" ^
  "  if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $item.Length -gt 64MB) { throw 'Arquivo de cache invalido.' };" ^
  "  return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -eq $hash;" ^
  "};" ^
  "function GetVerified($name,$uri,$hash,$seconds) {" ^
  "  $file = Join-Path $work $name;" ^
  "  $cached = Join-Path $cache ($hash + '.bin');" ^
  "  if (Test-Path -LiteralPath $cached) {" ^
  "    if (!(Verified $cached $hash)) { throw ('SHA-256 incorreto no cache. Remova apenas ' + $cached + ' e tente de novo.') };" ^
  "    [IO.File]::Copy($cached,$file);" ^
  "  } else {" ^
  "    Write-Host ('Atlas - Baixando ' + $name + ' ...');" ^
  "    $cancel = New-Object Threading.CancellationTokenSource;" ^
  "    $cancel.CancelAfter($seconds * 1000);" ^
  "    try {" ^
  "      $r = $http.GetAsync($uri,$cancel.Token).GetAwaiter().GetResult();" ^
  "      try {" ^
  "        if (!$r.IsSuccessStatusCode -or $r.RequestMessage.RequestUri.Scheme -ne 'https') { throw 'Resposta HTTPS invalida' };" ^
  "        [IO.File]::WriteAllBytes($file,$r.Content.ReadAsByteArrayAsync().GetAwaiter().GetResult());" ^
  "      } finally { $r.Dispose() };" ^
  "    } catch { throw ('Falha no download de ' + $name + ' em ' + ([Uri]$uri).Host + '. Confira sua rede. Limite de ' + $seconds + ' s. ' + $_.Exception.GetBaseException().Message) }" ^
  "    finally { $cancel.Dispose() };" ^
  "  };" ^
  "  if (!(Verified $file $hash)) { throw ('SHA-256 incorreto para ' + $name + '. Execucao cancelada.') };" ^
  "  if (![IO.File]::Exists($cached)) {" ^
  "    $part = $file + '.part';" ^
  "    [IO.File]::Copy($file,$part);" ^
  "    try { [IO.File]::Move($part,$cached) } catch { if (!(Verified $cached $hash)) { throw } };" ^
  "  };" ^
  "};" ^
  "try {" ^
  "  if ($PSVersionTable.PSVersion -lt [version]'5.1' -or [Environment]::OSVersion.Version.Major -lt 10) { throw 'Use Windows 10 ou 11 com Windows PowerShell 5.1.' };" ^
  "  $cpu = $env:PROCESSOR_ARCHITEW6432;" ^
  "  if (!$cpu) { $cpu = $env:PROCESSOR_ARCHITECTURE };" ^
  "  if ($cpu -eq 'ARM64') { $arch = 'arm64'; $sha = 'e182bd1026a6811c5ef22d8380dcc0bbb78006f752ee911f830f9b418e0da22f' }" ^
  "  elseif ($cpu -eq 'AMD64') { $arch = 'x64'; $sha = '97cde0e6f2bfc44422cdb37ea507ca06f257b8bd70852ee532d44684e46561fc' }" ^
  "  else { throw 'Requer Windows x64 ou ARM64.' };" ^
  "  if ($env:LOCALAPPDATA -notmatch '^[A-Za-z]:\\') { throw 'A pasta LocalAppData precisa estar em um disco local.' };" ^
  "  foreach ($folder in @($env:LOCALAPPDATA,$env:USERPROFILE,$env:TEMP)) {" ^
  "    if ($folder -match '^[A-Za-z]:') {" ^
  "      $drive = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($folder));" ^
  "      if ($drive.AvailableFreeSpace -lt 1GB) { throw ('Espaco insuficiente em ' + $drive.Name + '. Reserve 1 GiB livre para preparar o Atlas.') };" ^
  "    };" ^
  "  };" ^
  "  $base = DirectorySafe (Join-Path $env:LOCALAPPDATA 'AtlasCommander');" ^
  "  $cache = DirectorySafe (Join-Path $base 'win');" ^
  "  $work = DirectorySafe (Join-Path $cache ([IO.Path]::GetRandomFileName()));" ^
  "  Add-Type -AssemblyName System.Net.Http;" ^
  "  Add-Type -AssemblyName System.IO.Compression.FileSystem;" ^
  "  [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12;" ^
  "  $http = New-Object Net.Http.HttpClient;" ^
  "  $http.Timeout = [TimeSpan]::FromSeconds(185);" ^
  "  $http.MaxResponseContentBufferSize = 64MB;" ^
  "  $http.DefaultRequestHeaders.UserAgent.ParseAdd('Atlas-Windows/1.0');" ^
  "  $stem = 'node-v24.24.0-win-' + $arch;" ^
  "  $zip = $stem + '.zip';" ^
  "  $url = 'https://raw.githubusercontent.com/MatheusAssali/atlas-commander/7e55905957fa1f64ef1f4d021444088915b99d3b/';" ^
  "  Write-Host ('Atlas Commander - Windows ' + $arch + ' | Preparando o ambiente local...');" ^
  "  GetVerified 'login.cjs' ($url + 'login.cjs') 'fe11d637985f3cfe011e2f7f77f608a373a1cd0708d3171e0cd1e3e0053c38b9' 45;" ^
  "  GetVerified 'gh-cli.cjs' ($url + 'gh-cli.cjs') '8440aed5400605e242d32b8b20341f88b436bc146c569ccabbffa1b1bf617e69' 45;" ^
  "  GetVerified $zip ('https://nodejs.org/dist/v24.24.0/' + $zip) $sha 180;" ^
  "  Write-Host 'Atlas - Arquivos verificados. Preparando o Node.js portatil...';" ^
  "  [IO.Compression.ZipFile]::ExtractToDirectory((Join-Path $work $zip),$work);" ^
  "  $bin = Join-Path $work $stem;" ^
  "  $node = Join-Path $bin 'node.exe';" ^
  "  if (![IO.File]::Exists($node) -or ![IO.File]::Exists((Join-Path $bin 'node_modules\npm\bin\npm-cli.js'))) { throw 'Pacote do Node.js incompleto.' };" ^
  "  $env:PATH = $bin + ';' + $env:PATH;" ^
  "  $env:NODE_OPTIONS = $null; $env:NODE_PATH = $null;" ^
  "  $env:GH_PROMPT_DISABLED = '1';" ^
  "  $entry = Join-Path $work 'login.cjs';" ^
  "  Write-Host 'Atlas - Use somente seu computador. O tunel autorizado permite ler e gravar arquivos e executar comandos.';" ^
  "  if ($env:ATLAS_WINDOWS_CHECK -eq '1') {" ^
  "    & $node --version;" ^
  "    if ($LASTEXITCODE -ne 0) { throw 'Falha no Node.js portatil.' };" ^
  "    & $node (Join-Path $bin 'node_modules\npm\bin\npm-cli.js') --version;" ^
  "    if ($LASTEXITCODE -ne 0) { throw 'Falha no npm portatil.' };" ^
  "    & $node $entry --help;" ^
  "  } else {" ^
  "    & $node $entry remote;" ^
  "  };" ^
  "  $rc = $LASTEXITCODE;" ^
  "} catch { [Console]::Error.WriteLine('Atlas - ' + $_.Exception.Message) }" ^
  "finally {" ^
  "  if ($http) { $http.Dispose() };" ^
  "  if ($work) { try { [IO.Directory]::Delete($work,$true) } catch { Write-Warning ('Limpeza pendente em ' + $work) } };" ^
  "};" ^
  "exit $rc;"
set "AtlasResult=%ERRORLEVEL%"
popd
if not "%AtlasResult%"=="0" pause
exit /b %AtlasResult%
