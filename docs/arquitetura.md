# Arquitetura do SAP Transport AI Reviewer

## Visão Geral

O projeto foi desenhado para manter **isolamento total entre o ambiente SAP e o modelo de IA**, eliminando a necessidade de RFCs externas, usuários técnicos ou conectividade direta do SAP com a internet.

```
[SAP ECC / S/4HANA]
   │  (Execucao em 1o plano no SAP GUI)
   ▼
[Report Z_TRANSPORT_AI_REVIEWER]
   │  (GUI_DOWNLOAD local em UTF-8)
   ▼
[Arquivo .md na maquina do usuario]
   │  (Revisao humana de segredos/PII + copia para input/)
   ▼
[Scripts locais (validate_export.py + analyze_window.py)]
   │  (Validacao, metricas e cruzamento deterministico)
   ▼
[Codex / Assistente IA + Skills + System Prompt]
   │
   ▼
[output/relatorio-tecnico.md + output/resumo-cab.md]
```

## Níveis de Exportação no ABAP (Schema `2.0`)

1. **`BASICA`**: cabeçalho do lote (com versão do schema, origem do destino e resumo de cobertura), requests, tasks, inventário deduplicado de objetos (`E070`, `E07T`, `E071`, `TADIR`) e seção separada para registros `CORR`.
2. **`INTERMEDIARIA`**: adiciona diffs com contexto (`@@ -old,+new @@`), histórico `VRSD`, blocos de contexto ativo (sem `+`) quando não há base anterior, nomes semânticos de métodos (`TMDIR`), enriquecimento DDIC opcional (`P_DDIC`) e objetos compartilhados no lote.
3. **`COMPLETA`** (padrão): adiciona ocorrências em requests externas fora do lote (filtradas/agrupadas por padrão em 90 dias, até 10 detalhes/objeto, preservando modificáveis `D`/`L` e agrupando Transportes de Cópia `T`, com opção `P_EXTALL`), resumo seguro de chaves `E071K` (`TABU`/`VDAT`), possíveis parametrizações referenciadas e referências cruzadas de dependência.

> Os scripts Python mantêm compatibilidade retroativa com exports **schema `1.0` (legado)**, aceitam evidências locais opcionais (`--evidence`) para histórico de importações (`STMS`) e qualidade (`ATC`/`SCI`/`ABAP Unit`), e comparação local opcional com outro export do destino (`--compare-target`) incluindo DDIC campo a campo, sem exigir RFC adicional.

## Papel dos Scripts vs. Papel da IA

- **Scripts Python (`scripts/`)**: fazem trabalho determinístico — validam se o Markdown tem as seções esperadas (`validate_export.py`), pré-processam exports grandes em `output/<janela>/` com resumo compacto, cobertura por request, histórico externo separado, matriz CSV par a par (com contenção total e neutralização de fórmulas), conflitos/riscos e HTML local seguro (`preprocess_export.py`), além do cruzamento direto em stdout (`analyze_window.py`).
- **IA (Codex / LLM)**: começa sempre por `output/<janela>/resumo.md` (sem carregar `historico-externo.json` por padrão), interpreta o código ABAP dos recortes `requests/<TRKORR>.md` necessários, correlaciona definições e chamadas com evidência, avalia risco de sobrescrita e redige os relatórios técnico e executivo (CAB) com rastreabilidade.
