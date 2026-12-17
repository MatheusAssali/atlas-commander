# Atlas Commander

## Reconectar um Windows já ativado

Se você instalou o kit pessoal, vinculou o atalho no npm e já autorizou este computador, abra o PowerShell como usuário comum e execute em qualquer pasta de confiança.

```powershell
atlas-commander.cmd remote
```

O comando usa o perfil local, sem nova instalação. Mantenha a janela aberta. **Ctrl+C** desconecta a sessão atual e preserva a autorização. Use `atlas-commander.cmd status` para testar o servidor MCP local. Para confirmar o acesso remoto, peça `list_devices` na conexão certa e confira o nome do computador. Cada túnel MCP por stdio admite um único cliente ativo.

## Primeiro acesso com npx

```sh
npx -y MatheusAssali/atlas-commander remote
```

O GitHub controla o acesso ao código privado. Depois da verificação, o Atlas pode reutilizar o kit vinculado do Windows. Um kit detectado com arquivos alterados requer revisão. Se estiver em uma máquina nova, leia [Terminal com npx](#terminal-com-npx) antes de autorizar o computador.

## Sessão temporária no Windows sem npx

Use o PowerShell em uma máquina confiável com autorização para acesso remoto. O [iniciador público](https://github.com/MatheusAssali/atlas-commander/blob/d780777f0e12445d92df0cb5b6f4ee84e3395439/a.ps1) verifica o espaço livre e confere o arquivo privado sem listar o conteúdo de Downloads. A sessão usa as dependências preparadas para x64 ou ARM64 e mostra o progresso da extração.

```powershell
Invoke-RestMethod https://raw.githubusercontent.com/MatheusAssali/atlas-commander/d780777f0e12445d/a.ps1 -TimeoutSec 45 | Invoke-Expression
```

1. Na primeira execução, entre no GitHub pelo navegador e clique em **Download raw file** para salvar `Atlas.ps1` na pasta indicada. Se Downloads for um link ou estiver indisponível, use **Salvar como** e selecione a pasta de usuário indicada no terminal. O comando aguarda até cinco minutos. Se já houver uma cópia idêntica, ele a reutiliza. Não é preciso extrair ZIP nem instalar npx.
2. O iniciador confere o SHA-256 antes de executar o arquivo com a política de scripts do computador. Se o Windows bloquear a execução, respeite a restrição. Confira o nome do PC antes de digitar **SIM**. A sessão permite leitura, escrita e execução de comandos com os privilégios do usuário.
3. Autorize a sessão do GitHub com o código mostrado no terminal. Use o ID do túnel desta máquina e a chave de execução restrita apenas nos campos locais. O login no navegador e a autorização do túnel são etapas distintas.
4. Para encerrar, use **Ctrl+C** e aguarde a limpeza. O arquivo `Atlas.ps1` fica na pasta escolhida. O navegador pode continuar conectado ao GitHub. Saia da conta pelo navegador se necessário.

Requer Windows 10 ou 11 x64 ou Windows 11 ARM64, Windows PowerShell 5.1, .NET Framework 4.8, internet e 1,5 GiB livres na unidade dos temporários. O comando também pode ser iniciado no PowerShell 7.

<details>
<summary>Outros iniciadores do Windows e versões anteriores</summary>

## Versão anterior da sessão temporária

Use um computador de confiança com autorização para acesso remoto. Abra o **PowerShell 7** ou o **Windows PowerShell 5.1** como usuário comum, em qualquer pasta. O Atlas requer Windows 10 ou 11 x64 ou Windows 11 ARM64, Windows PowerShell 5.1, .NET Framework 4.8, internet e 1,5 GiB livres no disco dos temporários. Respeite as políticas da organização.

### Atalho anterior com instalação pelo npm

A linha executa o [iniciador público do Atlas](https://github.com/MatheusAssali/atlas-commander/blob/950c7c21e6588f3d5b226b1eea88ca5fa7ea84d3/go.ps1) diretamente do GitHub. Confira a origem e a revisão antes de colar. Mantenha a URL fixa. O iniciador usa a API do .NET para gerar nomes temporários, verifica o SHA-256 do código da sessão e pede confirmação local. Dispensa npx e extração manual de ZIP.

```powershell
Invoke-RestMethod https://raw.githubusercontent.com/MatheusAssali/atlas-commander/950c7c21e6588f3d/go.ps1 -TimeoutSec 45 | Invoke-Expression
```

Confira o nome do computador. **Enter** cancela antes do login. **SIM** inicia a autorização para leitura, escrita e execução de comandos. O GitHub e o túnel da máquina exigem autorização separada. Cada download inicial tem prazo de 45 segundos. Para encerrar pressione **Ctrl+C** e aguarde a limpeza.

### Verificação explícita do código-fonte no Windows PowerShell 5.1

Copie a linha inteira. Ela baixa uma revisão fixa do [iniciador temporário](https://github.com/MatheusAssali/atlas-commander/blob/c495410f1a22d5c79402d379de46f9ee6922c250/temporary/AtlasSession.cs), confere o SHA-256, carrega o iniciador e remove a cópia do código-fonte antes de começar a sessão.

```powershell
& { $ErrorActionPreference='Stop'; $p=Join-Path $env:TEMP ([guid]::NewGuid().ToString()+'.cs'); try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 'https://raw.githubusercontent.com/MatheusAssali/atlas-commander/c495410f1a22d5c79402d379de46f9ee6922c250/temporary/AtlasSession.cs' -OutFile $p; if ((Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash -ne '7d7f8b64de3ef6cbf7f077017c211a009ab1fc0ccac952806f126c6f85764f8a') { throw 'SHA-256 incorreto' }; Add-Type -Path $p -ReferencedAssemblies 'System.dll','System.Core.dll','System.Net.Http.dll','System.IO.Compression.dll','System.IO.Compression.FileSystem.dll' } finally { Remove-Item -LiteralPath $p -Force -ErrorAction SilentlyContinue }; [AtlasSession]::Run($false) }
```

1. Confira o nome do computador e digite **SIM** para iniciar. O espaço que você autorizar no túnel poderá ler e escrever arquivos e executar comandos com as permissões da sua conta do Windows.
2. Abra [github.com/login/device](https://github.com/login/device) no celular e autorize somente o código que aparecer no seu terminal. Não informe sua senha ou token do GitHub no PC. Confira os escopos solicitados pelo Git Credential Manager, que podem incluir repositórios, Gists e workflows.
3. Terminada a leitura do pacote, o Git sai. Para conectar a máquina ao ChatGPT use o [túnel exclusivo da máquina](https://platform.openai.com/settings/organization/tunnels) com uma chave restrita de execução nos campos ocultos do terminal. Não reutilize chaves de outro computador. Prefira uma chave dedicada e revogue-a ao terminar.
4. Pressione **Ctrl+C** e aguarde a mensagem de limpeza antes de fechar a janela. Fechar a janela aciona o encerramento do grupo de processos do Atlas. O Windows concede pouco tempo para limpar os arquivos nessa situação. Processos iniciados por ferramentas do Atlas que continuem no grupo também podem ser encerrados. Salve seu trabalho antes de sair.

### O que permanece

O modo temporário usa uma pasta exclusiva em `%TEMP%` para o Git, o Node.js, os arquivos de instalação, o perfil do Atlas e o cache do npm. O [Git Credential Manager](https://github.com/git-ecosystem/git-credential-manager/blob/main/docs/credstores.md#passthroughno-op-no-credential-store) roda com armazenamento desativado. O modo não substitui a instalação normal nem encerra sessões que já existiam no Windows. Uma nova sessão pede autorização outra vez. Fechar a janela não revoga a [autorização do aplicativo no GitHub](https://github.com/settings/applications), a sessão do navegador ou a chave do túnel na OpenAI.

O Windows pode manter registros e o histórico do PowerShell. Arquivos alterados pelo usuário, configurações de programas externos e dados que eles criem podem permanecer. Em queda de energia, falha de disco ou encerramento forçado, a limpeza pode ficar incompleta. O iniciador informa o caminho específico da sessão para conferência. O modo temporário não isola o computador das ações executadas durante a conexão.

O código inicial tem prazo de 45 segundos. Cada download de ferramenta tem limite de 3 minutos e a autorização com leitura no GitHub tem limite de 15 minutos. A sessão fica em primeiro plano. Para verificar apenas os componentes públicos e o encerramento, troque o último `$false` por `$true` em uma nova janela. O diagnóstico não autoriza contas nem abre um túnel.

## Windows sem npx

Em um computador seu com Windows 10 ou 11 x64 ou ARM64, [baixe o ZIP do iniciador](https://github.com/MatheusAssali/atlas-commander/archive/671039fc595754b5fba83033c3ea92625ba006fe.zip). Use **Extrair tudo** e abra **Atlas-Windows.cmd**. Mantenha a janela aberta. Você também pode usar a linha abaixo no Windows PowerShell a partir de qualquer pasta.

```powershell
$f=Join-Path $env:TEMP "Atlas-$([guid]::NewGuid()).cmd"; try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 45 -ErrorAction Stop 'https://raw.githubusercontent.com/MatheusAssali/atlas-commander/671039fc595754b5fba83033c3ea92625ba006fe/Atlas-Windows.cmd' -OutFile $f; if ((Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne 'de871c1187a0570c67899929e7569129d14eecfeb592b19b35b1e36dd19cc4f2') { throw 'SHA-256 incorreto' }; & $f } finally { Remove-Item -LiteralPath $f -Force -ErrorAction SilentlyContinue }
```

O arquivo usa o Windows PowerShell 5.1. Ele baixa o Node.js portátil v24.24.0 e os arquivos públicos do iniciador. Se precisar, o Atlas obtém o GitHub CLI. O computador pode começar sem Git, npm ou Node.js. Nenhuma etapa requer privilégios de administrador ou altera permanentemente o PATH.

O programa exige ao menos 1 GiB livre nos volumes de perfil, cache e arquivos temporários antes de iniciar os downloads. Os arquivos de inicialização ficam em `%LOCALAPPDATA%\AtlasCommander\win` e passam por verificação SHA-256 em cada uso. Cada execução extrai uma cópia temporária do Node.js. O prazo é de 45 segundos por arquivo do iniciador e três minutos para o Node.js. O encerramento normal libera a pasta temporária. Políticas da sua organização podem bloquear arquivos de comando ou downloads. Respeite essas restrições.

Para verificar o Node.js e o npm portáteis sem abrir o login nem iniciar o serviço, defina `$env:ATLAS_WINDOWS_CHECK='1'` antes de rodar o comando. Limpe a opção com `Remove-Item Env:ATLAS_WINDOWS_CHECK`. A versão para Windows mantém a sessão em primeiro plano e não cria uma tarefa de inicialização.

</details>

## Como o comando escolhe a conexão

1. **Serviço privado de dispositivos.** Quando o administrador configura as duas origens HTTPS confiáveis em `ATLAS_COMMANDER_SERVER_URL` e `ATLAS_COMMANDER_AUTH_URL`, o cliente usa o pareamento por navegador, restaura a sessão deste computador e aguarda a confirmação do canal. Esse modo depende de um servidor compatível com o protocolo do Atlas. O pacote inclui apenas o cliente. Use `remote --no-persist-session` para uma sessão avulsa ou `remote --logout` para revogar o dispositivo no serviço. Se a revogação falhar, a sessão fica disponível para tentar novamente.
2. **Kit pessoal do Windows.** Sem configuração explícita, o iniciador procura o perfil pessoal e o atalho vinculado no diretório npm do usuário. Ele confere os hashes do kit antes de utilizá-lo. O atalho direto dispensa o acesso ao GitHub.
3. **Túnel individual.** Para uma máquina nova sem serviço configurado, o computador precisa de autorização própria. O usuário pode selecionar o túnel explicitamente. Configurar o serviço e o túnel ao mesmo tempo interrompe a inicialização para evitar o envio ao destino errado.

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
