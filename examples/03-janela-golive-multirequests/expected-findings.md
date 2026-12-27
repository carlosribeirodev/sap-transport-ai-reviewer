# Resultados Esperados — Exemplo 03 (Janela de Go-Live Multi-Requests)

## Resumo Esperado

- **Risco Geral**: `Alto`
- **Recomendação CAB**: `Aprovar com ressalvas` (somente após corrigir a ordem de importação e confirmar o pré-requisito externo em PRD)

## Achados Esperados

1. **[Fato] Inversão na sequência prevista (`DEVK900302` antes de `DEVK900301`)**:
   - A sequência prevista informa `DEVK900302, DEVK900301, DEVK900303`.
   - Porém, `DEVK900302` (`ZSD_BILLING_DISCOUNT`) chama `zcl_pricing_helper=>calc_discount`, cuja criação está em `DEVK900301` (`ZCL_PRICING_HELPER`).
   - Se importada na ordem prevista, `DEVK900302` pode falhar na geração/ativação em PRD (`ZCL_PRICING_HELPER` ausente).
   - **Sequência corrigida**: `DEVK900301` **antes** de `DEVK900302`.

2. **[Fato] Sobreposição em objeto comum (`ZCL_ORDER_VALIDATOR===========CM001`)**:
   - `DEVK900301` (versão `00005`) e `DEVK900303` (versão `00006`) alteram o mesmo método `ZCL_ORDER_VALIDATOR===========CM001`.
   - Pela proveniência no `VRSD`, `DEVK900303` foi construída sobre a versão `00005` (`DEVK900301`). Se `DEVK900303` entrar antes de `DEVK900301`, haverá sobrescrita da alteração de `DEVK900303` quando `DEVK900301` for importada depois!
   - **Sequência obrigatória**: `DEVK900301` **antes** de `DEVK900303`.

3. **[Hipótese] Pré-requisito externo (`DEVK900290` / `ZST_DISCOUNT_CTX`)**:
   - `DEVK900302` declara `DATA: ls_ctx TYPE zst_discount_ctx`.
   - A estrutura `ZST_DISCOUNT_CTX` (`R3TR TABL`) não está no lote selecionado, mas aparece na tabela de ocorrências externas na request `DEVK900290` (liberada).
   - **Ação no SAP**: confirmar via `STMS` / `SE11` em `PRD` se a `DEVK900290` já foi importada antes de liberar a `DEVK900302`.

4. **[Informação indisponível] Comparação inconclusiva (`ZSD_BILLING_DISCOUNT`)**:
   - Sem versão anterior no `VRSD` e leitura feita da versão ativa em `DEV`. Confirmar na `SE38` em `PRD` se o programa já existe.
