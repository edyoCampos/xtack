# xtack

Minha factory pessoal de engenharia para o Claude Code: skills, agents e rules que fazem o Claude trabalhar com rigor no dia a dia. Isso quer dizer escrever menos código, mas melhor, e provar que funciona antes de dizer "pronto".

Este projeto é derivado de um projeto de terceiros licenciado sob MIT e foi portado para os recursos nativos do Claude Code. O aviso de copyright original continua em `LICENSE`, como a licença exige.

## Instalação

```bash
git clone https://github.com/edyoCampos/xtack.git ~/Projects/xtack
cd ~/Projects/xtack
./link.sh
```

O `link.sh` cria links simbólicos em `~/.claude`. Pode rodar quantas vezes quiser:

| No repo | Vira | Observação |
| --- | --- | --- |
| `skills/<nome>/` | `~/.claude/skills/<nome>` | Um link por skill. Rode de novo ao criar uma skill nova. |
| `agents/` | `~/.claude/agents/xtack` | Um link só. A pasta é lida de forma recursiva. |
| `rules/` | `~/.claude/rules/xtack` | Um link só. A pasta é lida de forma recursiva. |
| `hooks/` | `~/.claude/hooks/xtack` | Um link só. O registro dos hooks fica no `settings.json` (ver Hooks). |
| `extras/<nome>/` | só com `./link.sh extras/<nome>` | Skills situacionais, desligadas por padrão. |

Editar um arquivo que já existe no repo não pede nada: a mudança vale a partir da próxima sessão. Para desinstalar: `./link.sh --remove`.

Requisitos: `git`, `gh` (para PRs) e `bun` (para o watcher de PR em `skills/xtack/scripts`).

## Como usar

O ponto de entrada é o `/xtack <tarefa>`. Ele escolhe um playbook (bug fix, feature, refactor, perf, investigação, protótipo, PR, babysit, shipping…), faz o trabalho sozinho ou delega aos agents e prova o resultado.

```mermaid
%%{init: {"theme": "base", "themeVariables": {"primaryColor": "#f8fafc", "primaryTextColor": "#0f172a", "primaryBorderColor": "#334155", "lineColor": "#64748b", "edgeLabelBackground": "#ffffff"}}}%%
flowchart TD
  user(("Você")) -->|"/xtack tarefa"| start["Lê os princípios e o AGENTS.md / CLAUDE.md do projeto"]
  start --> playbook["Escolhe o playbook"]
  playbook --> diag["Lê o código e diagnostica"]
  diag --> stop1{{"Parada 1: plano<br/>você aprova, corrige ou pede /interrogate, /arena…"}}
  stop1 -->|"segue"| work["Implementa: sozinho ou com o xtack-worker"]
  work --> prove["Prova: testes, comando, app"]
  prove --> tidy["simplify e revisão dos comentários"]
  tidy --> stop2{{"Parada 2: envio<br/>você aprova, ajusta ou pede /no-comments"}}
  stop2 -->|"pode enviar"| pr["Push e PR aberto"]
  pr --> done(("Você revisa e mescla"))
  work -.->|"banco, contêiner, arquivo fora do repo"| stop3{{"Parada 3: fora da branch<br/>pede o seu ok para aquela ação"}}
  hooks["Hooks: barram rebase, force, merge de PR e atribuição de IA"] -.-> work
  hooks -.-> pr

  classDef stop fill:#fef3c7,stroke:#d97706,color:#78350f
  classDef person fill:#e0e7ff,stroke:#4f46e5,color:#312e81
  class stop1,stop2,stop3 stop
  class user,done person
```

Ele para em três pontos para você conferir:

1. **Plano:** antes da primeira edição, mostra o objetivo, as decisões, o que ficou sem prova e quais comandos manuais refinariam a decisão mais incerta. Você responde "segue", corrige o plano ou pede um desses comandos, como `/interrogate` ou `/arena`.
2. **Envio:** antes do primeiro push, PR, comentário ou escrita em ticket, mostra exatamente o que vai sair da máquina. O texto do PR segue o modelo do projeto, quando ele tem um.
3. **Fora da branch:** antes de mudar algo que o git não desfaz (banco de dados, contêiner, volume, arquivo fora do repositório, configuração global), pede o seu ok para aquela ação. Backup não substitui o ok.

"Vou dormir" ou "não para" desligam as paradas 1 e 2. A parada 3 só cai para uma ação que você nomeou. Os playbooks Autonomous run e Autopilot rodam sem as paradas 1 e 2.

```text
/xtack o checkout cobra frete em pedido acima de R$200. repro primeiro, depois corrige e prova.
/xtack adiciona cupom percentual com teto. o comportamento atual dos cupons fixos não muda.
/xtack investiga por que o job de sync duplica registros. não muda código ainda.
/xtack abre o pr. commits pequenos, evidência na descrição.
```

Mais exemplos em `skills/xtack/references/recipes.md`, e como formular o pedido em `skills/xtack/references/prompting.md`.

### Skills que disparam sozinhas

O Claude chama estas skills quando o assunto aparece, sem você digitar nada:

| Skill | Quando |
| --- | --- |
| `how` | "como funciona X". Roda num agent isolado, só leitura, e cita `arquivo:linha`. |
| `why` | "por que X é assim". Lê commits e PRs, não só o código. |
| `tdd` | Bug com teste barato: escreve o teste que falha, corrige, mostra passando. |
| `unslop` | Texto para pessoas: README, PR, commit, relatório. |
| `technical-writing` | Docs e descrições técnicas. |
| `benchmark-checklist` | Quando um número de performance vai ser reportado. |
| `xtack-principles` | Índice dos 25 princípios de engenharia. Também é pré-carregado nos agents. |

### Skills manuais

| Comando | Para quê |
| --- | --- |
| `/architect` | Desenhar tipos e módulos antes do código |
| `/ambiguity-gate` | Antes do código, achar onde o pedido tem duas leituras, procurar a resposta no projeto e parar com uma pergunta curta quando um palpite errado sai caro. O resto vira suposição declarada |
| `/pre-mortem` | Assumir que o plano aprovado já falhou, achar as causas prováveis e transformar cada uma em sonda, emenda ou critério de kill antes do código |
| `/arena` | Várias soluções em paralelo, um juiz cego escolhe e enxerta o melhor |
| `/interrogate` | Revisão adversarial, só sobrevive o que for provado rodando |
| `/blast-radius` | O que esta mudança pode quebrar fora do diff |
| `/test-matrix` | Matriz de casos dos testes (caminho feliz, inválidos, limites, erros), camada de cada caso, sabotagem e gate da suíte. O `/xtack` mostra a matriz no plano quando vai escrever testes |
| `/swarm` | Muitos workers em paralelo, um relatório |
| `/figure-it-out` | Trabalho grande ou sem playbook |
| `/show-me-your-work` | Log de decisões para trabalho longo ou sem supervisão |
| `/no-comments` | Remove comentários inúteis (com o agent `comment-sicko`) |
| `/teach` | Explicação didática que combina `how` e `why` |
| `/recall`, `/ketchup` | Retomar contexto de sessões anteriores, resumo do que mudou |
| `/reflect` | Transformar lições da sessão em edições de skills |
| `/sharpen`, `/reframe`, `/bro`, `/in-your-own-words` | Afiar ou esclarecer o pedido e a resposta |
| `/create-verification-skill`, `/maintain-verification-skill` | Criar e manter uma skill `verify-<app>` por projeto |
| `/update-branch` | Trazer a base para dentro da branch, só com merge, e dar push só na branch |
| `/correct`, `/no-prose` | Tornar erros recorrentes impossíveis com tipos, lints e testes |
| `/automate-me` | Gerar uma skill `-mode` com o seu jeito de trabalhar |

### Agents

Cada agent define o próprio modelo e esforço no frontmatter. O `/xtack` escolhe o agent pelo tipo de trabalho.

| Agent | Modelo / esforço | Papel |
| --- | --- | --- |
| `xtack-worker` | sonnet / medium | Escreve código (o `/xtack` passa `opus` em tarefa difícil) |
| `xtack-reviewer` | opus / high | Revisão adversarial, juiz cego, verificação independente |
| `xtack-mechanic` | sonnet / medium | Edições mecânicas, faixas de verificação, swarm |
| `xtack-scout` | sonnet / medium | Exploração só de leitura (usado por `how` e `why`) |
| `xtack-skim` | haiku / low | Ler volume: transcripts, logs, traces |
| `comment-sicko` | sonnet / medium | Auditoria de comentários |

Os princípios (`xtack-principles`) são pré-carregados quando o agent roda como subagente. Rodando como agent principal (`claude --agent xtack-worker`), o pré-carregamento não acontece (comportamento observado em 2026-12-13).

### Rules

| Rule | Carrega quando |
| --- | --- |
| `git.md` | Toda sessão. Só merge, sem reescrever histórico, sem mesclar PR. |
| `xtack-core.md` | Toda sessão. São só hábitos universais: verificar antes de dizer pronto, menor mudança, causa raiz, consultar docs oficiais. |
| `typescript.md` | Ao ler ou editar `.ts`, `.tsx`, `.mts`, `.cts` |
| `node.md` | Ao ler ou editar arquivos JS/TS e `package.json` |
| `python.md` | Ao ler ou editar `.py`, `pyproject.toml`, `uv.lock` (fluxo com uv) |

Cada rule de linguagem termina com links das documentações oficiais. Assim o Claude consulta a fonte atual em vez de confiar em conhecimento de treino desatualizado.

## Hooks: atribuição e git

Dois hooks rodam antes de cada comando e bloqueiam o que suas regras proíbem, em qualquer projeto.

**Sem atribuição de IA.** Nenhum commit, PR, release, código ou arquivo dá crédito a ferramenta de IA. São três camadas:

1. `~/.claude/settings.json` desliga o texto automático do Claude Code: `"attribution": {"commit": "", "pr": "", "sessionUrl": false}`.
2. A regra `xtack-core.md` proíbe qualquer forma de crédito.
3. O hook `hooks/no-ai-attribution.py` bloqueia as formas comuns: trailer de coautor com nome de ferramenta, e-mail noreply da Anthropic, rodapé "Generated with" e frases como "gerado pelo …" com nome de ferramenta. Ele confere comandos do Bash, arquivos de mensagem passados com `-F` ou `--body-file`, e o conteúdo de Write e Edit. Texto do produto sobre IA, como "sugestão gerada pela IA", passa.

**Git só com merge.** A regra `rules/git.md` resume os princípios: só merge, nunca reescrever histórico, e nenhum agente mescla PR, porque quem mescla é a revisora. A skill `/update-branch` executa o procedimento completo. O hook `hooks/no-history-rewrite.py` bloqueia `rebase`, `reset --hard`, `commit --amend`, push com force, `branch -D`, `gh pr merge` e a API de merge. Ele olha o subcomando real e ignora heredocs e texto entre aspas, então uma mensagem de commit ou um PR que só cite esses comandos passa.

Numa máquina nova, depois do `./link.sh`, acrescente ao `~/.claude/settings.json` (o `link.sh` avisa enquanto faltar algum):

```json
"attribution": { "commit": "", "pr": "", "sessionUrl": false },
"hooks": {
  "PreToolUse": [
    {
      "matcher": "Bash|Write|Edit|MultiEdit|NotebookEdit",
      "hooks": [{ "type": "command", "command": "python3 -I \"$HOME/.claude/hooks/xtack/no-ai-attribution.py\"" }]
    },
    {
      "matcher": "Bash",
      "hooks": [{ "type": "command", "command": "python3 -I \"$HOME/.claude/hooks/xtack/no-history-rewrite.py\"" }]
    }
  ]
}
```

## Estado da execução, scratch e limpeza

**Estado que sobrevive a `/clear`.** O modelo, no `/xtack`, grava `.xtack/state.json` na raiz do projeto em cada gatilho do fluxo (`skills/xtack/references/checkpoint.md`): ao fechar o plano, **antes** de oferecer `interrogate`, `blast-radius` ou outra skill manual (com a pergunta exata em `pending_decision`), ao receber a resposta, ao fechar implementação e envio, e antes de sugerir `/clear` ou `/compact`. Os achados de cada skill manual vão para `.xtack/artifacts/<tarefa>/` e ficam listados em `skills_run`, para não rodar de novo. Quem digita `/xtack` numa sessão nova recebe a pendência de volta e a mesma pergunta, sem replanejar. O `.xtack/` fica fora do git (`.git/info/exclude`).

A garantia tem duas camadas. Os saves com significado (`stage`, `decisions`, próximos passos) são regra de prompt: dependem de o modelo cumprir. Os hooks `PostToolUse`, `PostToolUseFailure` e `UserPromptSubmit` anotam sozinhos, em `observed`, commit, push, troca de branch, escrita no PR e a resposta a uma pergunta pendente (até 200 caracteres do que você digitou, só em disco local), sem marcar o checkpoint como atual. Com o hook `hooks/xtack-state.py`, o harness faz o que o modelo não consegue pular: o `SessionStart` injeta o estado ao abrir, limpar, compactar ou retomar; o `PreCompact` bloqueia um `/compact` manual enquanto o checkpoint estiver velho; o `SessionEnd` não consegue bloquear o `/clear` (limite da plataforma), então deixa um aviso que a sessão seguinte mostra. Um `/clear` digitado nunca é barrado. A oferta já está em disco antes de ser feita, e é isso que o torna seguro.

**Scratch.** `rules/scratch.md`: arquivos descartáveis vão para um diretório `mktemp -d` fora do repositório. O que uma retomada precisa vai para `.xtack/artifacts/`. Nada de temporário na árvore do projeto.

**Limpeza.** A skill manual `/cleanup` descobre a stack do projeto (passo 0), lista o que sobrou (processos, serviços locais, worktrees em temp, branches mescladas, pastas de scratch) e só remove o que você nomeia. Não conhece nenhuma stack no código: marcadores, nomes de processo e comandos de parada ficam em `skills/cleanup/references/stacks.tsv`. Nunca mata por nome, nunca usa `branch -D` ou `--force`, nunca reseta banco.

```json
"hooks": {
  "SessionStart": [{ "hooks": [{ "type": "command", "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }],
  "SessionEnd":   [{ "hooks": [{ "type": "command", "timeout": 5, "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }],
  "PreCompact":   [{ "hooks": [{ "type": "command", "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }],
  "PostToolUse":        [{ "matcher": "Bash", "hooks": [{ "type": "command", "timeout": 10, "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }],
  "PostToolUseFailure": [{ "matcher": "Bash", "hooks": [{ "type": "command", "timeout": 10, "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }],
  "UserPromptSubmit":   [{ "hooks": [{ "type": "command", "timeout": 10, "command": "python3 -I \"$HOME/.claude/hooks/xtack/xtack-state.py\"" }] }]
}
```

(Junte essas seis chaves ao bloco `hooks` acima.)

## Extras

Ficam fora da instalação padrão. Para ligar: `./link.sh extras/<nome>`.

- `create-formal-verification-skill`, `maintain-formal-verification-skill`, `statechart`: verificação formal (TLA+, Lean 4) para concorrência e máquinas de estado.
- `ketchup-video`: resumo da sessão em vídeo com legendas (precisa de `ffmpeg`).

## Manutenção

```bash
./scripts/check.py      # frontmatter contra a doc oficial, links, nomes herdados
cd skills/xtack/scripts && bun test watch-pr
```

Os campos de frontmatter aceitos seguem https://code.claude.com/docs/en/claude-directory. Avaliações das skills ficam em `evals/`, e as execuções em `.workspace/` (ignorado pelo git).
