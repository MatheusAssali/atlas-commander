# Atlas Commander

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
