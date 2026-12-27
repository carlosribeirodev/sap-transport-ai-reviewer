---
name: analise-codigo-abap
description: Revisa trechos de diff ABAP quanto a performance, autorizacoes, tratamento de excecoes, controle de transacoes (COMMIT/ROLLBACK) e seguranca.
---

# Análise de Código ABAP nos Diffs

Use esta skill para inspecionar os blocos `diff` (com cabeçalhos `@@ -old,+new @@` e contexto) e os blocos `abap` de contexto ativo (quando não há base no `VRSD`) de cada objeto suportado (`PROG`, `REPS`, `CLAS`, `METH`, `CPUB`, `CPRI`, `CPRO`, `CLSD`, `FUNC`, `FUGR` via módulos de função), além dos metadados DDIC enriquecidos (`TABL`/`TABD`, `DTEL`/`DTED`, `DOMA`/`DOMD`), qualidade da base (incluindo Transportes de Cópia `T`) e possíveis parametrizações referenciadas (`TVARVC`, `PARAMETER ID`, tabelas `Z*/Y*`/`Txxx`).

> **Importante:** Quando um objeto estiver marcado como `Sem base anterior (contexto ativo)`, seu bloco ` ```abap ` **não** representa um diff com linhas todas adicionadas (`+`) — revise-o como código de contexto e confirme no SAP se o objeto já existe no destino.

## Checklist de Revisão

1. **Performance e Acesso a Banco**:
   - `SELECT *` trazendo colunas desnecessárias.
   - `SELECT` (ou `SELECT SINGLE`) dentro de `LOOP AT ...` (risco de N+1).
   - `FOR ALL ENTRIES IN lt_tab` sem verificação prévia `IF lt_tab IS NOT INITIAL` (risco de full table scan).
   - `READ TABLE` sem `BINARY SEARCH` (quando aplicável em tabelas `STANDARD` grandes) ou sem checar `SY-SUBRC`.
   - `SORT` repetido dentro de loops.

2. **Autorizações e Segurança**:
   - Ausência de `AUTHORITY-CHECK OBJECT ...` antes de operações sensíveis (leitura de dados restritos, criação/alteração de documentos, chamadas de transação).
   - `AUTHORITY-CHECK` presente, mas sem tratamento adequado de `IF sy-subrc <> 0`.
   - SQL dinâmico concatenado com entrada externa sem validação (`cl_abap_dyn_prg` ou whitelist).
   - Segredos, tokens, senhas ou usuários hardcoded.

3. **Controle de Transações**:
   - `COMMIT WORK` ou `ROLLBACK WORK` explícitos dentro de loops, user-exits, BAdIs ou módulos de função que deveriam delegar o controle transacional ao chamador.
   - Chamadas a BAPIs sem tratamento de `RETURN` (tipos `E`/`A`) antes de `BAPI_TRANSACTION_COMMIT` / `BAPI_TRANSACTION_ROLLBACK`.

4. **Exceções e Robustez**:
   - Blocos `CATCH cx_root` (ou outras exceções) vazios, engolindo erros silenciosamente.
   - Falta de verificação de `SY-SUBRC` após `CALL FUNCTION`, `OPEN DATASET`, `READ DATASET`, `INSERT`/`UPDATE`/`DELETE`.

## Formato de Cada Achado

- **Classificação**: `[Fato]` (observado diretamente no diff) ou `[Hipótese]` (impacto potencial que depende de contexto externo).
- **Objeto / Request**: nome exato do objeto e request de origem.
- **Evidência**: trecho exato (`+` ou `-`) do diff e proveniência da versão.
- **Severidade e Confiança**: `Crítica/Alta/Média/Baixa` + confiança.
- **Ação no SAP**: correção sugerida ou verificação pontual (`SE38`, `SE24`, `SAT`, `ST05`, `SU53`, `ST22`).
