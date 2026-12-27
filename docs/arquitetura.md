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

## Níveis de Exportação no ABAP

1. **`BASICA`**: cabeçalho do lote, requests, tasks e inventário completo de objetos (`E070`, `E07T`, `E071`, `TADIR`). Ideal para triagem rápida.
2. **`INTERMEDIARIA`**: adiciona diffs dos objetos ABAP suportados (`PROG`, `REPS`, `CLAS`, `METH`, `CPUB`, `CPRI`, `CPRO`, `CLSD`) com proveniência de versão (`VRSD` / `REPOSRC`) e objetos compartilhados no lote.
3. **`COMPLETA`** (padrão): adiciona consulta a ocorrências dos mesmos objetos em requests externas fora do lote e referências cruzadas de dependência detectadas nos diffs.

## Papel dos Scripts vs. Papel da IA

- **Scripts Python (`scripts/`)**: fazem trabalho determinístico — validam se o Markdown tem as seções esperadas, procuram padrões de segredos/dados pessoais, extraem inventário, calculam objetos compartilhados, identificam ocorrências externas e detectam referências cruzadas e ciclos.
- **IA (Codex / LLM)**: interpreta o código ABAP dos diffs (performance, autorizações, exceções, controle transacional), correlaciona definições e chamadas entre requests, avalia risco de sobrescrita e redige os relatórios técnico e executivo (CAB) com rastreabilidade de evidências.
