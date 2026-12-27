# Limitações do MVP e Roadmap

## Limitações conhecidas do MVP

1. **Tipos de objeto com diff**:
   - O report gera diff de código-fonte (com números de linha e 3 linhas de contexto) para `R3TR PROG`, `LIMU REPS`, `R3TR CLAS`, `LIMU METH`, `LIMU CPUB`, `LIMU CPRI`, `LIMU CPRO`, `LIMU CLSD`, `LIMU FUNC` (via `TFDIR`/`VRSD`) e `R3TR FUGR` (módulos de função do grupo; includes auxiliares `TOP`/`Fxx`/`Oxx`/`Ixx` não são comparados automaticamente).
   - Objetos DDIC (`TABL`/`TABD`, `DTEL`/`DTED`, `DOMA`/`DOMD`) possuem enriquecimento de **metadados ativos e histórico `VRSD`** quando `P_DDIC` está ativo; comparação campo a campo opcional está disponível localmente em Python via `analyze_window.py --compare-target <export_destino.md>` (com limitações de cobertura/truncamento explícitas).
   - Tabelas/views de customizing (`TABU`, `VDAT`) exibem **resumo seguro de chaves `E071K`** (sem expor `TABKEY` bruto sensível), diferenciando sobreposição confirmada, possível e chaves distintas.
   - Mensagens (`MSAG`) e transações (`TRAN`) são listadas no inventário sem diff.
   - Entradas `CORR` (`RELE`, `MERG`, etc.) são separadas em seção própria de controle/liberação.
2. **Proveniência de versões**:
   - A versão anterior vem do `VRSD` do sistema de desenvolvimento/origem e **pode diferir** da versão em Produção.
   - Se a request ainda estiver modificável (`D`), a versão "depois" lê o código ativo (`REPOSRC`), que pode incluir alterações posteriores de outras requests.
   - Quando não houver versão anterior confiável no `VRSD`, o código ativo é exportado como **contexto sem prefixo `+`** (`Sem base anterior (contexto ativo)`), sem fingir que todas as linhas são novas.
3. **Histórico de importações e qualidade (`ATC`/`SCI`/`ABAP Unit`)**:
   - Sem RFC adicional, o report não acessa o `STMS` do destino nem dispara `ATC`/`SCI`/`ABAP Unit`. Status `E070` refere-se apenas ao cabeçalho/liberação na origem e **não comprova importação no destino**.
   - Os scripts Python aceitam um arquivo local opcional (`--evidence <arquivo.json|.md>`) para anexar essas evidências quando coletadas manualmente.
3. **Dependências indiretas e fila real**:
   - A análise de dependências é baseada nos diffs extraídos e ocorrências em `E071`; dependências indiretas profundas (ex.: BAdIs dinâmicas, customizing implícito, exits antigas) podem não aparecer automaticamente.
   - Ausência de evidência automática não comprova independência; quando não há arestas de dependência, nenhuma ordem arbitrária é proposta.
   - A numeração sequencial das requests não comprova dependência. O destino `/RELEASED/` é tratado como indeterminado (mantendo o valor técnico). A equipe **Basis** sempre valida a fila real no `STMS` e decide a importação.
4. **Resolução de métodos `LIMU METH`**:
   - O report tenta resolver o include `CMxxx` via `CL_OO_CLASSNAME_SERVICE` e *fallback* via `TMDIR` (incluindo índices alfanuméricos/base-36). Caso o include não seja resolvido, a comparação é marcada como `Inconclusiva` (sem presumir inatividade ou falha), exigindo confirmação na `SE24`/`ADT`.
5. **Execução em primeiro plano**:
   - Como usa `GUI_DOWNLOAD`, o report ABAP exige execução em primeiro plano no SAP GUI.

## Roadmap (versões futuras)

- Suporte a diff de `R3TR FUGR` / `LIMU FUNC` completo e `DDIC` (estruturas, tabelas, elementos de dados).
- Resumo estruturado de chaves de customizing (`E071K`).
- Comparação opcional com versão de referência de QA/Produção via RFC somente leitura autorizada.
- Integração com resultados do **ATC (ABAP Test Cockpit)** e pipelines CI/CD (`gCTS` / `abapGit`).
