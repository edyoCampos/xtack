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
| `extras/<nome>/` | só com `./link.sh extras/<nome>` | Skills situacionais, desligadas por padrão. |

Editar um arquivo que já existe no repo não pede nada: a mudança vale a partir da próxima sessão. Para desinstalar: `./link.sh --remove`.

Requisitos: `git`, `gh` (para PRs) e `bun` (para o watcher de PR em `skills/xtack/scripts`).

## Como usar

O ponto de entrada é o `/xtack <tarefa>`. Ele escolhe um playbook (bug fix, feature, refactor, perf, investigação, protótipo, PR, babysit, shipping…), delega aos agents e prova o resultado.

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
| `xtack-principles` | Índice dos 24 princípios de engenharia. Também é pré-carregado nos agents. |

### Skills manuais

| Comando | Para quê |
| --- | --- |
| `/architect` | Desenhar tipos e módulos antes do código |
| `/arena` | Várias soluções em paralelo, um juiz cego escolhe e enxerta o melhor |
| `/interrogate` | Revisão adversarial, só sobrevive o que for provado rodando |
| `/blast-radius` | O que esta mudança pode quebrar fora do diff |
| `/swarm` | Muitos workers em paralelo, um relatório |
| `/figure-it-out` | Trabalho grande ou sem playbook |
| `/show-me-your-work` | Log de decisões para trabalho longo ou sem supervisão |
| `/no-comments` | Remove comentários inúteis (com o agent `comment-sicko`) |
| `/teach` | Explicação didática que combina `how` e `why` |
| `/recall`, `/ketchup` | Retomar contexto de sessões anteriores, resumo do que mudou |
| `/reflect` | Transformar lições da sessão em edições de skills |
| `/sharpen`, `/reframe`, `/bro`, `/in-your-own-words` | Afiar ou esclarecer o pedido e a resposta |
| `/create-verification-skill`, `/maintain-verification-skill` | Criar e manter uma skill `verify-<app>` por projeto |
| `/correct`, `/no-prose` | Tornar erros recorrentes impossíveis com tipos, lints e testes |
| `/automate-me` | Gerar uma skill `-mode` com o seu jeito de trabalhar |

### Agents

Cada agent define o próprio modelo e esforço no frontmatter. O `/xtack` escolhe o agent pelo tipo de trabalho.

| Agent | Modelo / esforço | Papel |
| --- | --- | --- |
| `xtack-worker` | opus / high | Escreve código |
| `xtack-reviewer` | opus / high | Revisão adversarial, juiz cego, verificação independente |
| `xtack-mechanic` | sonnet / medium | Edições mecânicas, faixas de verificação, swarm |
| `xtack-scout` | sonnet / medium | Exploração só de leitura (usado por `how` e `why`) |
| `xtack-skim` | haiku / low | Ler volume: transcripts, logs, traces |
| `comment-sicko` | sonnet / medium | Auditoria de comentários |

Os princípios (`xtack-principles`) são pré-carregados quando o agent roda como subagente. Rodando como agent principal (`claude --agent xtack-worker`), o pré-carregamento não acontece (comportamento observado em 2026-12-13).

### Rules

| Rule | Carrega quando |
| --- | --- |
| `xtack-core.md` | Toda sessão. São só hábitos universais: verificar antes de dizer pronto, menor mudança, causa raiz, consultar docs oficiais. |
| `typescript.md` | Ao ler ou editar `.ts`, `.tsx`, `.mts`, `.cts` |
| `node.md` | Ao ler ou editar arquivos JS/TS e `package.json` |
| `python.md` | Ao ler ou editar `.py`, `pyproject.toml`, `uv.lock` (fluxo com uv) |

Cada rule de linguagem termina com links das documentações oficiais. Assim o Claude consulta a fonte atual em vez de confiar em conhecimento de treino desatualizado.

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
