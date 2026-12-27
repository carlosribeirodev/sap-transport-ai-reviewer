# Report ABAP `Z_TRANSPORT_AI_REVIEWER`

Este diretório contém o report ABAP responsável por extrair os dados das requests/tasks selecionadas no SAP ECC ou SAP S/4HANA e gerar um único arquivo Markdown localmente via `GUI_DOWNLOAD`.

## Instalação no SAP (SE38 / ADT)

1. Acesse a transação `SE38` (ou o ABAP Development Tools no Eclipse) no ambiente de desenvolvimento autorizado.
2. Crie o programa executável `Z_TRANSPORT_AI_REVIEWER` em um pacote `$TMP` ou pacote `Z` conforme a política da sua equipe.
3. Copie o conteúdo de [`Z_TRANSPORT_AI_REVIEWER.abap`](Z_TRANSPORT_AI_REVIEWER.abap) para o editor.
4. Opcionalmente, configure os *Selection Texts* na `SE38` (`Ir para -> Elementos de texto -> Textos de seleção`):
   - `S_TRKORR`: `Requests ou Tasks`
   - `P_TARSY`: `Sistema de destino (opcional)`
   - `P_LEVEL`: `Nivel (BASICA/INTERMEDIARIA/COMPLETA)`
   - `P_SEQ`: `Sequencia prevista (opcional)`
   - `P_MAXLN`: `Maximo de linhas por diff`
   - `P_EXT`: `Consultar requests externas`
   - `P_FILE`: `Caminho do arquivo (opcional)`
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
5. Salve o arquivo `.md` na máquina local, revise o conteúdo antes de compartilhar e copie para `input/` no repositório local.

## Limitações do MVP no ABAP

- **Objetos com diff suportado**: `R3TR PROG`, `LIMU REPS`, `R3TR CLAS`, `LIMU METH`, `LIMU CPUB`, `LIMU CPRI`, `LIMU CPRO`, `LIMU CLSD`. Outros tipos (`TABL`, `DTEL`, `DOMA`, `FUGR`, `TABU`, `CDAT`, etc.) aparecem no inventário com indicação de que não têm diff no MVP.
- **Proveniência de versões**: a versão anterior vem do `VRSD` do sistema de origem e pode diferir da versão atualmente em Produção; a versão ativa em desenvolvimento pode conter alterações posteriores de outras requests.
- **Limitação de linhas**: diffs maiores que `P_MAXLN` são truncados com aviso explícito no Markdown.
