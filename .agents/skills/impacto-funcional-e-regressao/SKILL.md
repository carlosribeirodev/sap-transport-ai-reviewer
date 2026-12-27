---
name: impacto-funcional-e-regressao
description: Avalia impacto funcional nos processos de negocio, define plano de testes de regressao e gera o resumo executivo para o Comite de Mudancas (CAB).
---

# Impacto Funcional, Regressão e Resumo para o CAB

Use esta skill para traduzir os achados técnicos em risco operacional, plano de testes e recomendação executiva.

## Etapas

1. **Mapeamento de Impacto Funcional**:
   - Relacione os objetos alterados (programas, classes, funções, DDIC no inventário) aos prováveis processos ou módulos afetados (ex.: faturamento, vendas, estoque, interface, job batch).
   - Quando o nome do pacote ou objeto não permitir afirmar o processo exato, marque como `[Hipótese]`.

2. **Plano de Testes de Regressão**:
   - Liste cenários **positivos** (fluxo esperado da mudança), **negativos** (falta de autorização, dados inválidos, tabela vazia) e **testes integrados** (fluxos ponta a ponta que cruzam requests dependentes).
   - Para objetos sem diff no MVP (ex.: `TABL`, `DTEL`, `TABU`), inclua verificação funcional específica em QA após a importação.

3. **Resumo Executivo para o CAB (`templates/resumo-cab.md`)**:
   - **Escopo**: quantidade de requests, sistema de destino, tipo de janela.
   - **Risco Geral Justificado**: `Baixo`, `Médio` ou `Alto`, explicando os fatores objetivos.
   - **Pendências e Pré-requisitos**: lista objetiva do que precisa ser confirmado antes da importação (ex.: request externa D no destino, ajuste de ordem, revisão de sobrescrita).
   - **Recomendação**: `Aprovar`, `Aprovar com ressalvas` ou `Adiar / Revisar antes de importar`.
