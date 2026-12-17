# Atlas Commander for Windows. Only the browser handles the private download.
# No GitHub password, token or cookie enters this launcher.
& {
    $ErrorActionPreference = 'Stop'
    $shell = [IO.Path]::Combine([Environment]::SystemDirectory, 'WindowsPowerShell\v1.0\powershell.exe')
    if (![IO.File]::Exists($shell)) { throw 'Requer Windows PowerShell 5.1 e .NET Framework 4.8.' }
    $digest = '398cf8d2343ec1af3664fdc8954cfda2cfacd366b0e537478bec90272547561f'
    $page = 'https://github.com/MatheusAssali/atlas-commander-core/blob/d88e45d8eb13a0f4ccd4809994b377fc478f394b/Atlas.ps1'
    $folder = [IO.Path]::Combine($env:USERPROFILE, 'Downloads')
    $check = $env:ATLAS_WINDOWS_CHECK -eq '1'
    if (!$check) {
        $key = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
        $known = [Microsoft.Win32.Registry]::GetValue($key, '{374DE290-123F-4565-9164-39C4925E467B}', $null)
        if ($known) { $folder = [Environment]::ExpandEnvironmentVariables([string]$known) }
    }
    if ($folder -notmatch '^[A-Za-z]:\\') { throw 'O Atlas requer uma pasta Downloads local.' }

    $timer = [Diagnostics.Stopwatch]::StartNew()
    $opened = $false
    $warned = $false
    do {
        if ([IO.Directory]::Exists($folder)) {
            foreach ($file in [IO.Directory]::EnumerateFiles($folder, 'Atlas*.ps1')) {
                if ([IO.Path]::GetFileName($file) -notmatch '^Atlas( \([0-9]+\))?\.ps1$') { continue }
                $stream = $null
                try {
                    if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { continue }
                    $stream = [IO.File]::Open($file, 'Open', 'Read', 'Read')
                } catch [IO.IOException] { continue }
                try {
                    # Hold a read lock through execution to prevent replacement.
                    if ($stream.Length -ne 25901 -or (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash -ne $digest) {
                        if (!$warned) { Write-Warning 'Arquivo diferente ou incompleto ignorado. Confira a versao no GitHub.' }
                        $warned = $true
                        continue
                    }
                    Write-Host 'Atlas.ps1 verificado. Confira o computador antes de autorizar.'
                    & $shell -NoLogo -NoProfile -File $file
                    if ($LASTEXITCODE -ne 0) { throw 'O Atlas nao iniciou ou terminou com erro. Confira a mensagem do Windows acima.' }
                    return
                } finally { $stream.Dispose() }
            }
        }
        if ($check) { throw 'ATLAS_FILE_NOT_VERIFIED' }
        if (!$opened) {
            $opened = $true
            Write-Host "No GitHub, entre na conta autorizada e clique em Download raw file. Salve Atlas.ps1 em $folder."
            Write-Host "Aguardando por ate 5 minutos. Ctrl+C cancela. $page"
            $login = 'https://github.com/login?return_to=' + [Uri]::EscapeDataString(([Uri]$page).AbsolutePath)
            try { Start-Process -FilePath $login } catch { Write-Warning 'Abra o link acima no navegador.' }
        }
        Start-Sleep -Seconds 1
    } while ($timer.Elapsed.TotalSeconds -lt 300)
    throw 'Tempo esgotado. Confira se o arquivo Atlas.ps1 foi salvo em Downloads e rode o comando novamente.'
}
