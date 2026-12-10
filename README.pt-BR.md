# SwiftBar AI Usage

[English](README.md)

Dois plugins independentes para acompanhar o percentual usado e o horário de renovação dos limites de 5 horas e semanal do **Codex** e do **Claude Code** na barra de menus do macOS. Você pode instalar só o plugin que usa.

![Prévia ilustrativa dos dois plugins com dados de exemplo](docs/swiftbar-usage-preview.png)

## 1. Preparar o SwiftBar

Instale o [SwiftBar](https://github.com/swiftbar/SwiftBar/releases) e o `jq`. Se você usa Homebrew:

```bash
brew install --cask swiftbar
brew install jq
```

Abra o SwiftBar e selecione uma pasta para os plugins. Os exemplos abaixo usam `~/SwiftBar`. Se você escolheu outra pasta, altere o caminho em `plugin_dir`.

Baixe este projeto por **Code → Download ZIP**, descompacte e abra o Terminal na pasta extraída. Execute:

```bash
plugin_dir="$HOME/SwiftBar"
mkdir -p "$plugin_dir"
```

## 2. Instalar o plugin do Codex

1. Instale o [Codex CLI](https://developers.openai.com/codex/cli) e rode `codex login`. Entre com sua conta ChatGPT.
2. Na pasta do projeto, copie os arquivos:

   ```bash
   mkdir -p "$HOME/.codex"
   install -m 755 scripts/codex-usage.sh "$HOME/.codex/codex-usage.sh"
   install -m 755 plugins/gpt.10s.sh "$plugin_dir/gpt.10s.sh"
   ```

3. Rode a primeira atualização. Se o comando funcionar, o menu do SwiftBar mostrará os dados na próxima atualização.

   ```bash
   /bin/bash "$HOME/.codex/codex-usage.sh" refresh
   "$plugin_dir/gpt.10s.sh"
   ```

O script consulta `account/rateLimits/read` no [Codex App Server](https://developers.openai.com/codex/app-server/) usando a sessão local do Codex. O SwiftBar redesenha o indicador a cada 10 segundos. O script reutiliza o cache por até cinco minutos antes de tentar uma nova consulta.

## 3. Instalar o plugin do Claude Code

1. Instale o [Claude Code](https://code.claude.com/docs/en/setup) e entre com uma assinatura do Claude que forneça os limites de 5 horas e de 7 dias à barra de status.
2. Na pasta do projeto, copie os arquivos:

   ```bash
   mkdir -p "$HOME/.claude"
   install -m 755 scripts/ljh-claude-usage.sh "$HOME/.claude/ljh-claude-usage.sh"
   install -m 755 scripts/statusline-usage.sh "$HOME/.claude/swiftbar-statusline-usage.sh"
   install -m 755 plugins/claude.10s.sh "$plugin_dir/claude.10s.sh"
   ```

3. Abra `~/.claude/settings.json` em um editor. Se o arquivo ainda não existir, crie-o com o JSON abaixo. Se já existir, adicione a propriedade `statusLine` ao objeto existente, preservando as outras configurações. Se você já tem uma `statusLine` personalizada, guarde a configuração anterior. O Claude Code usa um comando de status por vez.

   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "/bin/bash \"$HOME/.claude/swiftbar-statusline-usage.sh\""
     }
   }
   ```

4. Abra uma nova sessão do Claude Code e envie uma mensagem. Após a primeira resposta com os limites do plano, confira a saída:

   ```bash
   "$plugin_dir/claude.10s.sh"
   ```

O comando da [barra de status do Claude Code](https://code.claude.com/docs/en/statusline) grava os limites recebidos em um cache local. O SwiftBar lê o último valor salvo a cada 10 segundos. O menu **Refresh** relê esse cache. Uma resposta nova no Claude Code pode atualizar os valores.

## Solução de problemas

| Sintoma | O que verificar |
| --- | --- |
| Plugin não aparece | Confirme a pasta selecionada no SwiftBar e se os arquivos `*.10s.sh` estão nela e têm permissão de execução. |
| Codex mostra `GPT ?` | Confira `command -v jq`, `command -v codex` e o login. Rode `bash ~/.codex/codex-usage.sh probe` para ver o resultado da consulta ou a mensagem de erro. |
| Claude mostra `Claude ?` | Confira o JSON, reinicie o Claude Code e envie uma mensagem. Verifique se `~/.claude/usage-cache.json` foi criado. Os campos dependem da conta e da resposta da sessão. |
| Claude mostra valores antigos | Envie uma mensagem em uma sessão ativa do Claude Code para que a barra de status receba dados novos. |

Para remover um plugin, retire seu arquivo `*.10s.sh` da pasta do SwiftBar. Para desativar também a coleta do Claude, remova a propriedade `statusLine` adicionada ou restaure a configuração anterior.
