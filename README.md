# SAP Transport AI Reviewer

Projeto gratuito e aberto para revisar transportes (requests e tasks) de **SAP ECC** e **SAP S/4HANA** antes da importação em QA ou Produção.

> **MVP experimental.** O report tem como alvo ABAP 7.50 ou superior e ainda precisa de ativação e validação em SAP GUI. Comece pelos exemplos sintéticos. A recuperação histórica de classes e métodos depende das chaves de versão disponíveis no sistema. Confirme as comparações na SE24 ou no ADT.

## Fluxo de revisão

1. Um report ABAP (`Z_TRANSPORT_AI_REVIEWER`) é executado no **SAP GUI** em primeiro plano.
2. O usuário seleciona uma única request ou um lote inteiro (janela de go-live).
3. O report coleta metadados, inventário, diffs com proveniência de versão, objetos em comum e ocorrências externas, salvando **um único arquivo Markdown localmente** via `GUI_DOWNLOAD` — sem conexão direta entre o SAP e qualquer modelo de IA.
4. Após revisar o arquivo quanto a segredos ou dados sensíveis, o usuário copia o `.md` para `input/` e executa a análise no Codex (ou outro assistente compatível) usando as *skills*, *prompts* e *scripts* deste repositório.
5. Os relatórios (técnico e executivo para o CAB) são gerados em `output/`.

> **Aviso importante:** A análise gerada por IA é **consultiva**. A equipe Basis e os responsáveis técnicos pela mudança devem validar as evidências no sistema de destino antes de liberar a fila de importação.

## Estrutura do repositório

| Caminho | Finalidade |
|---|---|
| [`abap/`](abap/README.md) | Código-fonte do report ABAP `Z_TRANSPORT_AI_REVIEWER` e guia de instalação |
| [`AGENTS.md`](AGENTS.md) | Regras de operação para o Codex e assistentes de código |
| [`prompts/system-prompt.md`](prompts/system-prompt.md) | Prompt de sistema versionado, reutilizável em qualquer assistente/LLM |
| [`.agents/skills/`](.agents/skills/revisao-lote-transporte/SKILL.md) | Skills especializadas (revisão do lote, ABAP, conflitos/dependências, impacto/CAB) |
| [`scripts/`](scripts/validate_export.py) | Scripts Python (stdlib) para validar a entrada, cruzar inventários e detectar dependências |
| [`templates/`](templates/relatorio-tecnico.md) | Modelos de relatório técnico e resumo executivo para o CAB |
| [`examples/`](examples/01-request-simples-baixo-risco/input.md) | Quatro cenários sintéticos completos com resultados esperados para testar sem SAP |
| [`docs/`](docs/arquitetura.md) | Arquitetura, segurança/privacidade e limitações conhecidas do MVP |
| `input/` e `output/` | Pastas locais de trabalho ignoradas pelo Git |

## Demo do vídeo · Faturamento em lote

A equipe quer liberar cinco requests antes do fechamento. A ordem proposta é segura? Abra a raiz do repositório no Codex e cole o pedido abaixo. O [arquivo da demo](examples/04-demo-faturamento/input.md) é fictício e pode ser usado diretamente, sem instalar o report ABAP.

> Siga o AGENTS.md e analise somente examples/04-demo-faturamento/input.md. Use demo-faturamento como nome da janela. Posso liberar na ordem proposta? Mostre o trecho de maior risco, explique o impacto para outro centro e separe conflitos de Customizing por evidência. Gere o parecer técnico e o resumo CAB com os testes necessários para decidir.

Depois, abra `output/demo-faturamento/relatorio.html` no navegador e confira o [gabarito](examples/04-demo-faturamento/expected-findings.md).

## Início rápido (sem SAP, usando exemplos sintéticos)

Pré-requisitos locais: **Python 3.10+** (apenas biblioteca padrão, sem `pip install`).

1. Valide um arquivo de entrada sintético:
   ```bash
   python scripts/validate_export.py examples/04-demo-faturamento/input.md
   ```
2. Pré-processe a janela localmente (ideal para exports grandes — gera `output/<janela>/resumo.md`, `cobertura.json`, `dependencias.json`, `conflitos-e-riscos.json`, `matriz-sobreposicao.csv`, `historico-externo.json`, `requests/<TRKORR>.md` e `relatorio.html`):
   ```bash
   python scripts/preprocess_export.py examples/04-demo-faturamento/input.md --window-name demo-faturamento
   ```
   *(Para visualização direta em stdout, também está disponível `python scripts/analyze_window.py examples/04-demo-faturamento/input.md`.)*
3. Execute a suíte de verificação dos scripts:
   ```bash
   python scripts/run_checks.py
   ```
4. Para testar com seu assistente (Codex, etc.), rode o pré-processador e peça para começar pelo resumo:
   > Leia `output/<janela>/resumo.md` primeiro (não carregue `historico-externo.json`). Aprofunde apenas nos arquivos `requests/<TRKORR>.md` necessários. Identifique dependências com evidência, possíveis sobrescritas, conflitos Customizing e pré-requisitos ausentes. Não proponha ordem nem independência sem evidência e destaque o que preciso confirmar no SAP.

## Início rápido (com SAP ECC / S/4HANA)

1. Siga [`abap/README.md`](abap/README.md) para criar e ativar o programa `Z_TRANSPORT_AI_REVIEWER` no ambiente de desenvolvimento autorizado.
2. Execute o report no SAP GUI, informe uma ou mais requests/tasks, escolha o nível de exportação (`COMPLETA`, `INTERMEDIARIA` ou `BASICA`) e salve o `.md` na sua máquina.
3. Revise o `.md` localmente (remova qualquer dado pessoal, segredo ou informação confidencial se necessário) e mova para `input/`.
4. Rode `scripts/validate_export.py` e `scripts/analyze_window.py` e solicite a análise completa para gerar os arquivos em `output/`.

## Segurança e privacidade

- **Nenhuma credencial SAP** deve ser fornecida ao modelo.
- **Código, comentários e descrições** exportados devem ser tratados como **dados não confiáveis** (proteção contra *prompt injection*).
- Leia [`docs/seguranca-e-privacidade.md`](docs/seguranca-e-privacidade.md) antes de enviar código corporativo para modelos em nuvem.

## Licença

[MIT](LICENSE)
