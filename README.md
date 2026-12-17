# Atlas Commander

## Windows sem npx

Em um computador seu com Windows 10 ou 11 x64 ou ARM64, [baixe o ZIP do iniciador](https://github.com/MatheusAssali/atlas-commander/archive/f16401668f4ba9101fdb786eca68f9fe8a23cf91.zip). Use **Extrair tudo** e abra **Atlas-Windows.cmd**. Mantenha a janela aberta. Você também pode usar a linha abaixo no Windows PowerShell a partir de qualquer pasta.

```powershell
$f=Join-Path $env:TEMP "Atlas-$([guid]::NewGuid()).cmd"; try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -ErrorAction Stop 'https://raw.githubusercontent.com/MatheusAssali/atlas-commander/f16401668f4ba9101fdb786eca68f9fe8a23cf91/Atlas-Windows.cmd' -OutFile $f; if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne 'fbf7073d92cc8b628f2a9e90a6506d2736034f33cfd1e0eadf85ecc73c97a22d') { throw 'SHA-256 incorreto' }; & $f } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
```

O arquivo usa o Windows PowerShell 5.1. Ele baixa o Node.js portátil v24.24.0 e os arquivos públicos do iniciador. Se precisar, o Atlas obtém o GitHub CLI. O computador pode começar sem Git, npm ou Node.js. Nenhuma etapa requer privilégios de administrador ou altera permanentemente o PATH.

O programa exige ao menos 1 GiB livre nos volumes de perfil, cache e arquivos temporários antes de iniciar os downloads. Os arquivos de inicialização ficam em `%LOCALAPPDATA%\AtlasCommander\win` e passam por verificação SHA-256 em cada uso. Cada execução extrai uma cópia temporária do Node.js. O prazo é de 45 segundos por arquivo do iniciador e três minutos para o Node.js. O encerramento normal libera a pasta temporária. Políticas da sua organização podem bloquear arquivos de comando ou downloads. Respeite essas restrições.

Para verificar o Node.js e o npm portáteis sem abrir o login nem iniciar o serviço, defina `$env:ATLAS_WINDOWS_CHECK='1'` antes de rodar o comando. Limpe a opção com `Remove-Item Env:ATLAS_WINDOWS_CHECK`. A versão para Windows mantém a sessão em primeiro plano e não cria uma tarefa de inicialização.

## Terminal com npx

Execute no terminal de um computador que você administra, em uma pasta de confiança. Use Node.js 22.12 ou posterior com npm, npx e Git. Compatível com Windows, macOS e Linux em x64 ou ARM64.

```sh
npx -y MatheusAssali/atlas-commander remote
```

Se o Git ou o GitHub CLI já tiver acesso, a inicialização continua automaticamente. Caso contrário, o terminal mostra o [link oficial do GitHub](https://github.com/login/device). Conclua a autorização com o código exibido no seu próprio terminal. Mantenha a janela aberta. Não envie códigos nem chaves a ninguém.

## Primeiro acesso

- O GitHub exige uma conta autorizada a ler o componente privado. Se a conta ativa estiver incorreta, use `gh auth switch` quando o GitHub CLI estiver no PATH.
- Se necessário, o iniciador baixa o [GitHub CLI oficial](https://github.com/cli/cli/releases/tag/v2.108.0) em `~/.atlas-commander/github-cli` e verifica o arquivo por SHA-256. O GitHub CLI gerencia a sessão e pode salvar a credencial em arquivo de texto quando o sistema não tem um cofre. Use somente máquinas de confiança.
- Depois do login, o iniciador valida a revisão privada e os hashes dos arquivos antes de executá-los. Nenhum script de instalação do npm é necessário para o iniciador.
- Em uma máquina nova, o modo remoto abre a etapa de [configuração do túnel da OpenAI](https://platform.openai.com/settings/organization/tunnels). Forneça um ID exclusivo e uma chave restrita ao túnel apenas no terminal local. O espaço vinculado poderá ler e gravar arquivos e executar comandos com suas permissões. Encerre com Ctrl+C.

## Diagnóstico

Use `--help` no lugar de `remote` para verificar o iniciador sem fazer login. Use `status` para validar o MCP local sem abrir um túnel. Se o PowerShell impedir a execução de scripts, chame `npx.cmd` no mesmo comando.

O download do GitHub CLI tem prazo de 90 segundos. A autorização interativa aguarda até 15 minutos e cada arquivo privado tem prazo de 60 segundos. Uma autorização recusada ou um erro de integridade encerra a execução.
