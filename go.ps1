# Atlas Commander - foreground Windows session. No install or profile change.
# Run the .NET Framework launcher in its own console process so that Windows
# PowerShell and PowerShell 7 share the same runtime and cleanup behavior.
& {
    $ErrorActionPreference = 'Stop'
    $windowsPowerShell = [IO.Path]::Combine([Environment]::SystemDirectory, 'WindowsPowerShell\v1.0\powershell.exe')
    if (![IO.File]::Exists($windowsPowerShell)) {
        throw 'Atlas requer o Windows PowerShell 5.1 e o .NET Framework 4.8.'
    }

    # Only this fixed program is passed to the child, with no user arguments.
    # Use the system modules independently of a caller's PowerShell version.
    $program = @'
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$env:PSModulePath = $PSHOME + '\Modules'
$uri = 'https://raw.githubusercontent.com/MatheusAssali/atlas-commander/c495410f1a22d5c79402d379de46f9ee6922c250/temporary/AtlasSession.cs'
$hash = '7d7f8b64de3ef6cbf7f077017c211a009ab1fc0ccac952806f126c6f85764f8a'
try {
    Set-Location -LiteralPath ([Environment]::SystemDirectory)
    $p = Join-Path ([IO.Path]::GetTempPath()) ([Guid]::NewGuid().ToString('N')+'.cs')
    try {
        [Console]::WriteLine('Atlas Commander | Verificando o iniciador no GitHub (45 s)...')
        Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -MaximumRedirection 0 -Uri $uri -OutFile $p
        if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne $hash) {
            throw 'SHA-256 incorreto. Sessao cancelada.'
        }
        Add-Type -Path $p -ReferencedAssemblies 'System.dll','System.Core.dll','System.Net.Http.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll'
    } finally {
        if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
    }
    exit ([AtlasSession]::Run($env:ATLAS_WINDOWS_CHECK -eq '1'))
} catch {
    [Console]::Error.WriteLine('Atlas - ' + $_.Exception.Message)
    exit 1
}
'@
    & $windowsPowerShell -NoLogo -NoProfile -Command $program
}
