# Limitações do MVP e Roadmap

## Limitações conhecidas do MVP

1. **Tipos de objeto com diff**:
   - O MVP gera diff de código-fonte para `R3TR PROG`, `LIMU REPS`, `R3TR CLAS`, `LIMU METH`, `LIMU CPUB`, `LIMU CPRI`, `LIMU CPRO` e `LIMU CLSD`.
   - Objetos DDIC (`TABL`, `DTEL`, `DOMA`, `STRUC`, `TTYP`), grupos de função completos (`R3TR FUGR`), mensagens (`MSAG`), transações (`TRAN`) e tabelas de customizing (`TABU`, `CDAT`) são listados no inventário, mas **não possuem diff estrutural no MVP**.
2. **Proveniência de versões**:
   - A versão anterior vem do `VRSD` do sistema de desenvolvimento/origem e **pode diferir** da versão em Produção.
   - Se a request ainda estiver modificável (`D`), a versão "depois" lê o código ativo (`REPOSRC`), que pode incluir alterações posteriores de outras requests.
   - Quando não houver versão anterior confiável no `VRSD`, a comparação é marcada como **Inconclusiva**.
3. **Dependências indiretas e fila real**:
   - A análise de dependências é baseada nos diffs extraídos e ocorrências em `E071`; dependências indiretas profundas (ex.: BAdIs dinâmicas, customizing implícito, exits antigas) podem não aparecer automaticamente.
   - A numeração sequencial das requests não comprova dependência. A equipe **Basis** sempre valida a fila real no `STMS` e decide a importação.
4. **Execução em primeiro plano**:
   - Como usa `GUI_DOWNLOAD`, o report ABAP exige execução em primeiro plano no SAP GUI.

## Roadmap (versões futuras)

- Suporte a diff de `R3TR FUGR` / `LIMU FUNC` completo e `DDIC` (estruturas, tabelas, elementos de dados).
- Resumo estruturado de chaves de customizing (`E071K`).
- Comparação opcional com versão de referência de QA/Produção via RFC somente leitura autorizada.
- Integração com resultados do **ATC (ABAP Test Cockpit)** e pipelines CI/CD (`gCTS` / `abapGit`).
