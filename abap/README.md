# Report ABAP `Z_TRANSPORT_AI_REVIEWER`

Este diretório contém o report ABAP responsável por extrair os dados das requests/tasks selecionadas no SAP ECC ou SAP S/4HANA e gerar um único arquivo Markdown localmente via `GUI_DOWNLOAD`.

## Instalação no SAP (SE38 / ADT)

1. Acesse a transação `SE38` (ou o ABAP Development Tools no Eclipse) no ambiente de desenvolvimento autorizado.
2. Crie o programa executável `Z_TRANSPORT_AI_REVIEWER` em um pacote `$TMP` ou pacote `Z` conforme a política da sua equipe.
3. Copie o conteúdo de [`Z_TRANSPORT_AI_REVIEWER.abap`](Z_TRANSPORT_AI_REVIEWER.abap) para o editor.
4. Configure e **ative** os **Elementos de texto** na `SE38` (`Ir para -> Elementos de texto` — ou via `SE32` / menu do programa no ADT). Sem essa etapa, a tela de seleção exibirá apenas os nomes técnicos (`S_TRKORR`, `P_TARSY`, `P_LEVEL`, etc.).
   - **Aba `Símbolos de texto` (Text Symbols):**
     - `001`: `Seleção de Transportes e Exportação`
   - **Aba `Textos de seleção` (Selection Texts)** *(limite de 30 caracteres por rótulo no SAP)*:

     | Nome | Texto (PT) | Texto (EN) |
     | --- | --- | --- |
     | `S_TRKORR` | `Requests ou Tasks` | `Requests or Tasks` |
     | `P_TARSY` | `Sistema de destino (opcional)` | `Target system (optional)` |
     | `P_LEVEL` | `Nivel de exportacao` | `Export level` |
     | `P_SEQ` | `Sequencia prevista (opcional)` | `Planned sequence (optional)` |
     | `P_MAXLN` | `Maximo de linhas por diff` | `Max diff lines` |
     | `P_EXT` | `Consultar requests externas` | `Check external requests` |
     | `P_EXTDAY` | `Dias historico externo (90)` | `External history days (90)` |
     | `P_EXTMAX` | `Max detalhes externos/objeto` | `Max external details/object` |
     | `P_EXTALL` | `Historico externo completo` | `Full external history` |
     | `P_DDIC` | `Enriquecer metadados DDIC` | `Enrich DDIC metadata` |
     | `P_PSEUDO` | `Pseudonimizar usuarios` | `Pseudonymize users` |
     | `P_SECCHK` | `Detectar segredos ao salvar` | `Scan secrets before save` |
     | `P_FILE` | `Caminho do arquivo (opcional)` | `Output file path (optional)` |

   - **Ative os elementos de texto** (`Ctrl+F3` dentro da tela de Elementos de texto — salvar apenas não aplica na tela de seleção).
   - **Outros idiomas (tradução):** se os usuários acessarem o SAP em outro idioma de logon (ex.: `EN` ou `ES`), mantenha os textos no idioma original do programa e traduza pela `SE38` (`Ir para -> Tradução` — ou pela transação `SE63` -> `Tradução -> Objetos ABAP -> Textos curtos -> R5 -> REPT`).
   - *Observação:* os valores esperados pelo campo `P_LEVEL` continuam sendo `BASICA`, `INTERMEDIARIA` e `COMPLETA`, independentemente do idioma dos rótulos da tela.
5. Ative o programa (`Ctrl+F3`).

## Autorizações necessárias

O report exige consulta de transportes (`S_TRANSPRT`, atividade 03 para todos os tipos) e verifica `S_DEVELOP` para exibir o código de cada objeto. Confira com Basis as autorizações de download no SAP GUI. Restrinja a execução a revisores autorizados a consultar o inventário completo. Subobjetos sem pacote identificado podem exigir revisão manual.

> **Importante:** O report não altera objetos, não libera requests e não executa transportes.

## Como executar

1. Execute `Z_TRANSPORT_AI_REVIEWER` em **primeiro plano** no SAP GUI (execução em background não é suportada por causa do `GUI_DOWNLOAD`).
2. Em `S_TRKORR`, informe uma única request (ex.: `DEVK900101`), várias requests ou até uma task (o report resolve automaticamente a request pai e todas as tasks vinculadas).
3. Escolha o nível de exportação:
   - `BASICA`: cabeçalho, requests, tasks e inventário de objetos.
   - `INTERMEDIARIA`: inclui diffs de objetos suportados e objetos em comum no lote.
   - `COMPLETA` (padrão): inclui ocorrências em requests externas fora do lote e referências cruzadas de dependência.
4. Se estiver avaliando uma janela de go-live com ordem já planejada, preencha `P_SEQ` (ex.: `DEVK900102, DEVK900101`) para que a IA sinalize eventuais inversões.
5. Opções de enriquecimento e privacidade (schema `2.0`):
   - `P_DDIC` (padrão marcado): extrai metadados ativos e histórico `VRSD` de `TABL`/`TABD`, `DTEL`/`DTED` e `DOMA`/`DOMD`.
   - `P_PSEUDO` (opcional): substitui usuários (`AS4USER` / `AUTHOR`) de forma consistente por `USR_001`, `USR_002`, etc.
   - `P_SECCHK` (padrão marcado): varre o Markdown gerado em busca de possíveis segredos/dados pessoais **antes** do `GUI_DOWNLOAD` e pede confirmação (`POPUP_TO_CONFIRM`) caso encontre alertas.
6. Use o matchcode (**F4**) no campo `P_FILE` para escolher a pasta e o nome do arquivo `.md` (ou deixe em branco para que a janela de salvar abra na execução). Salve o arquivo na máquina local, revise o conteúdo antes de compartilhar e copie para `input/` no repositório local.

## O que o schema `2.0` inclui e limitações conhecidas

- **Deduplicação preservando tasks**: inventário deduplicado por request/objeto preservando todas as tasks na coluna `Task/Req`, e comparações deduplicadas por request/objeto/`OBJ_NAME`/componente/par de versões (evitando colisões em objetos DDIC ou sem `VRSD`).
- **Registros `CORR` separados**: entradas `CORR RELE` e similares aparecem em seção própria (`Registros de Controle / Liberacao (CORR)`), fora do inventário de código.
- **Resumo seguro de chaves `E071K` (`TABU`/`VDAT`)**: nunca exporta `TABKEY` bruto sensível; exibe contagens (total, genéricas `*` com detalhe `total`/`prefixo`/`meio`, ausentes, não interpretáveis) e fingerprints SHA-256/12 de chaves exatas não genéricas (até 20 por objeto) para distinguir **sobreposição confirmada**, **sobreposição possível** e **chaves distintas**.
- **Destino `/RELEASED/` e divergências**: mantém o valor técnico `/RELEASED/`, mas o sinaliza explicitamente como **destino indeterminado** e destaca destinos divergentes entre requests do lote.
- **Histórico externo filtrado/agrupado na origem**: por padrão filtra pelos últimos `P_EXTDAY` dias (90) e até `P_EXTMAX` detalhes por objeto (10), preservando sempre requests/tasks modificáveis (`D`/`L`), agrupando **Transportes de Cópia (`T`)** e registrando contagens e limites explícitos. Marque `P_EXTALL` para histórico completo.
- **Objetos com diff suportado**: `R3TR PROG`, `LIMU REPS`, `R3TR CLAS`, `LIMU METH`, `LIMU CPUB`, `LIMU CPRI`, `LIMU CPRO`, `LIMU CLSD`, `LIMU FUNC` (via `TFDIR` + `VRSD` `FUNC`) e `R3TR FUGR` (módulos de função do grupo; includes auxiliares `TOP`/`Fxx` fora do escopo automático).
  - Métodos (`LIMU METH` e `CMxxx` de `R3TR CLAS`) são resolvidos prioritariamente via `CL_OO_CLASSNAME_SERVICE` com *fallback* via `TMDIR` (incluindo índices alfanuméricos/base-36). Quando o include `CMxxx` não pode ser resolvido, o status é marcado como **`Inconclusiva`** — sem presumir inatividade ou falha.
  - Diffs incluem cabeçalhos `@@ -old,+new @@`, 3 linhas de contexto e indicador de **Qualidade da base** (sinalizando Transportes de Cópia `T`, bases modificáveis `D`/`L`, fallback ativo ou ausência de base).
- **Possíveis parametrizações referenciadas**: detecta sentenças **single e multilinha**, incluindo `CONSTANTS` tipadas (`TYPE arbcig_tvarv-name VALUE 'Z...'`, `tvarvc-name`, `rvari_vnam`), `TVARV`/`TVARVC`/`STVARV`, `GET PARAMETER ID` e tabelas `Z*/Y*` de parametrização ou `Txxx` (sempre como `[Hipótese]`).
- **Status claros de comparação**: `Comparado`, `Sem diferencas`, `Novo objeto (comprovado)`, `Sem base anterior (contexto ativo)` (exporta código ativo em bloco ` ```abap ` **sem** prefixo `+`), `Excluido`, `Inativo / Ausente`, `Falha de leitura / Sem autorizacao`, `DDIC enriquecido (metadados ativos)` e `Inconclusiva`.
- **Histórico `VRSD` e requests externas**: até 5 versões recentes (`versno`, request, autor, data, hora). Requests externas incluem tipo (`trfunction`), request pai (`strkorr`) e status do pai.
- **DDIC enriquecido**: tabelas/estruturas (`DD02L`/`DD02T`/`DD03L`/`DD04T`), elementos de dados (`DD04L`/`DD04T`) e domínios (`DD01L`/`DD01T`) em estado ativo + histórico `VRSD` (comparação opcional campo a campo disponível localmente via `scripts/analyze_window.py --compare-target <export_destino.md>`).
- **Histórico de importações e qualidade (`ATC`/`SCI`/`ABAP Unit`)**: sem RFC adicional, o report exporta apenas o status de liberação/cabeçalho na origem (`E070`), que **não comprova importação no destino (`STMS`)**. Evidências locais opcionais podem ser anexadas nos scripts Python via `--evidence`.
- **Proveniência de versões**: a versão anterior vem do `VRSD` do sistema de origem e pode diferir da versão atualmente em Produção; a versão ativa em desenvolvimento pode conter alterações posteriores de outras requests.
- **Limitação de linhas/campos**: diffs/contextos maiores que `P_MAXLN` e tabelas DDIC acima de 80 campos são truncados com aviso explícito no Markdown.
- **Detecção de segredos em ABAP**: usa regex POSIX compatível com ABAP 7.50 (`IGNORING CASE`, sem `\b`) e remove tokens de ícones SAP (`@08@`, `@S_OK@`, `@01\QTooltip@`) antes da checagem de e-mail para reduzir falsos positivos sem perder e-mails válidos; revise sempre o arquivo localmente antes de compartilhar.
