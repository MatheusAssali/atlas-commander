# Atlas Commander for Windows. Only the browser handles the private download.
# No GitHub password, token or cookie enters this launcher.
& {
    $ErrorActionPreference = 'Stop'
    $shell = [IO.Path]::Combine([Environment]::SystemDirectory, 'WindowsPowerShell\v1.0\powershell.exe')
    if (![IO.File]::Exists($shell)) { throw 'Requer Windows PowerShell 5.1 e .NET Framework 4.8.' }
    $digest = '398cf8d2343ec1af3664fdc8954cfda2cfacd366b0e537478bec90272547561f'
    $page = 'https://github.com/MatheusAssali/atlas-commander-core/blob/d88e45d8eb13a0f4ccd4809994b377fc478f394b/Atlas.ps1'
    $check = $env:ATLAS_WINDOWS_CHECK -eq '1'
    # Reject UNC paths, mapped network drives and every reparse point in a
    # path before probing its children. Never enumerate the user's files.
    function Test-AtlasFolder([string]$path) {
        if ($path -notmatch '^[a-z]:\\' -or $path.Substring(2).Contains(':')) { return $false }
        try {
            $root = [IO.Path]::GetPathRoot($path)
            $drive = [IO.DriveInfo]::new($root)
            if ($drive.DriveType -notin 'Fixed','Removable') { return $false }
            $parent = $root
            foreach ($part in [IO.Path]::GetFullPath($path).Substring(3).Split('\')) {
                if (!$part) { continue }
                $parent = [IO.Path]::Combine($parent, $part)
                $attrs = [IO.File]::GetAttributes($parent)
                if (!($attrs -band [IO.FileAttributes]::Directory) -or
                    ($attrs -band [IO.FileAttributes]::ReparsePoint)) { return $false }
            }
            return $true
        } catch { return $false }
    }
    $homeDir = $env:USERPROFILE
    $folder = [IO.Path]::Combine($homeDir, 'Downloads')
    if (!$check) {
        $temp = [IO.Path]::GetTempPath()
        if (!(Test-AtlasFolder $temp)) { throw 'A sessao temporaria requer uma pasta TEMP local e acessivel.' }
        $disk = [IO.DriveInfo]::new([IO.Path]::GetPathRoot($temp))
        if ($disk.AvailableFreeSpace -lt 1536MB) {
            $free = [math]::Floor($disk.AvailableFreeSpace / 1MB)
            throw "Sessao temporaria requer 1536 MiB livres em $($disk.Name) ($free MiB disponiveis). Se ja instalou e ativou o kit pessoal, use atlas-commander.cmd remote."
        }
        try {
            $key = 'HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
            $known = [Microsoft.Win32.Registry]::GetValue($key, '{374DE290-123F-4565-9164-39C4925E467B}', $null)
            if ($known) { $folder = [Environment]::ExpandEnvironmentVariables([string]$known) }
        } catch { Write-Warning 'Nao foi possivel consultar a pasta Downloads configurada.' }
    }
    $folders = @($folder, $homeDir | Where-Object { Test-AtlasFolder $_ } | Select-Object -Unique)
    if (!$folders.Count) { throw 'Nenhuma pasta local acessivel. Confira Downloads e a pasta do usuario.' }
    $names = @('Atlas.ps1') + @(1..20 | ForEach-Object { "Atlas ($_).ps1" })

    $timer = [Diagnostics.Stopwatch]::StartNew()
    $opened = $false
    $warned = $false
    do {
        foreach ($dir in $folders) {
            if (!(Test-AtlasFolder $dir)) { continue }
            foreach ($name in $names) {
                $file = [IO.Path]::Combine($dir, $name)
                if (![IO.File]::Exists($file)) { continue }
                $stream = $null
                try {
                    if ([IO.File]::GetAttributes($file) -band [IO.FileAttributes]::ReparsePoint) { continue }
                    $stream = [IO.File]::Open($file, 'Open', 'Read', 'Read')
                } catch { continue }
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
            Write-Host 'No GitHub, entre na conta autorizada e clique em Download raw file.'
            Write-Host ('Use Salvar como e grave Atlas.ps1 em ' + ($folders -join ' ou ') + '.')
            Write-Host "Aguardando por ate 5 minutos. Ctrl+C cancela. $page"
            $login = 'https://github.com/login?return_to=' + [Uri]::EscapeDataString(([Uri]$page).AbsolutePath)
            try { Start-Process -FilePath $login } catch { Write-Warning 'Abra o link acima no navegador.' }
        }
        Start-Sleep -Seconds 1
    } while ($timer.Elapsed.TotalSeconds -lt 300)
    throw ('Tempo esgotado. Confira se salvou Atlas.ps1 em ' + ($folders -join ' ou ') + ' e rode o comando novamente.')
}
