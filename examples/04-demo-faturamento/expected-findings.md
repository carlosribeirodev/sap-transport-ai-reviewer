# Gabarito da demo de faturamento

**Decisão sugerida ao CAB — adiar a liberação.** Corrigir a sequência resolve apenas uma parte do problema. A mudança na limpeza da fila pode atingir pedidos de outros centros.

## Roteiro para reproduzir a análise

1. Abra o relatório HTML e mostre a ordem prevista. **[Fato]** O lote tem cinco requests e risco heurístico alto (7 pontos). A segunda da fila, DEVK910001, fornece a classe chamada pela primeira, DEVK910002. A ordem parcial indicada é **001 → 002**. Confirme a versão da classe no destino antes de fechar a fila. O grafo não estabelece uma ordem completa.
2. Abra o diff de DEVK910002 e pergunte o que mudou no WHERE. **[Fato]** Saiu o filtro por centro e entrou um COMMIT antes do processamento. **[Hipótese]** Uma execução para o centro A pode apagar também pendências em erro do centro B e uma falha posterior pode impedir sua recuperação por rollback. Em QA, use uma pendência em erro por centro e uma já processada. Execute para A, simule falha após a limpeza e verifique preservação de B e reexecução sem duplicidade.
3. Mostre a matriz. **[Fato]** O único programa de 002 também aparece em 003. A versão 9 parte da 8. Há ainda uma ocorrência externa em DEVK910020. Compare a versão final e confira se a correção do filtro continua nela. A contenção de inventário não prova equivalência de código.
4. Compare 004 e 005. **[Fato]** Ambas transportam as mesmas três tabelas. Em ZSD_FAT_REGRA os identificadores de chave coincidem, em ZSD_FAT_CANAL há uma chave genérica e em ZSD_FAT_SERIE as chaves são distintas. **[Informação indisponível]** Os valores transportados não constam no resumo. Conferir chaves e valores com o responsável funcional antes de decidir qual configuração deve prevalecer.
5. Volte à classe de 001. **[Fato]** Sem o parâmetro ZSD_LIMITE_FAT, a regra usa 50.000. Teste abaixo, no limite e acima dele, com e sem parâmetro. CM00B está sem diferenças. ZSD_FAT_LOG em 003 é contexto ativo sem base, portanto não conte suas linhas como adições.

**[Informação indisponível]** A base de 002 vem de transporte de cópia. Faltam confirmação da versão em PRD, histórico STMS e resultados de QA. O relatório automático sinaliza operações e relações. A avaliação do filtro removido exige ler o diff.
