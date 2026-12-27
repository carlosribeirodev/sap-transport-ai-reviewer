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
| [`examples/`](examples/01-request-simples-baixo-risco/input.md) | Três cenários sintéticos completos com resultados esperados para testar sem SAP |
| [`docs/`](docs/arquitetura.md) | Arquitetura, segurança/privacidade e limitações conhecidas do MVP |
| `input/` e `output/` | Pastas locais de trabalho ignoradas pelo Git |

## Início rápido (sem SAP, usando exemplos sintéticos)

Pré-requisitos locais: **Python 3.10+** (apenas biblioteca padrão, sem `pip install`).

1. Valide um arquivo de entrada sintético:
   ```bash
   python scripts/validate_export.py examples/03-janela-golive-multirequests/input.md
   ```
2. Execute o pré-processamento e cruzamento de janela:
   ```bash
   python scripts/analyze_window.py examples/03-janela-golive-multirequests/input.md
   ```
3. Execute a suíte de verificação dos scripts:
   ```bash
   python scripts/run_checks.py
   ```
4. Para testar com seu assistente (Codex, etc.), copie um exemplo para `input/janela.md` e peça:
   > Analise todas as requests de `input/janela.md` como uma única janela de go-live. Identifique dependências, possíveis sobrescritas e pré-requisitos ausentes. Proponha uma ordem de importação com evidências e destaque o que preciso confirmar no SAP.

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
