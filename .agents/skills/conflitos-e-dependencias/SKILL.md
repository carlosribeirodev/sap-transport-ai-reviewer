---
name: conflitos-e-dependencias
description: Analisa dependencias entre requests, inversoes na ordem planejada, sobreposicoes de objetos, pre-requisitos externos e ciclos em janelas de go-live.
---

# Conflitos, Sobreposições e Dependências

Use esta skill para avaliar a **Visão da Janela** e os diffs entre múltiplas requests.

## Regras de Análise

1. **Dependência Direta entre Requests**:
   - Se a Request A cria/expõe um método, função, classe, constante ou estrutura e a Request B passa a chamá-lo ou referenciá-lo, sugira **A antes de B** (a menos que o recurso já exista no destino).
   - Cite sempre a **evidência dupla**: onde o recurso é definido em A e onde é consumido em B.
   - Se o usuário informou uma sequência prevista e ela coloca B antes de A, aponte a **inversão** explicitamente.

2. **Sobreposição / Risco de Sobrescrita**:
   - Quando duas ou mais requests (ex.: A e C) alteram o mesmo objeto:
     - Compare as versões (`before`/`after`), proveniência (`VRSD` vs ativa) e os trechos alterados.
     - Se uma request inclui o objeto inteiro (`R3TR CLAS`) ou o mesmo método/include (`LIMU METH`), avalie se a importação posterior pode sobrescrever a alteração da anterior.
     - Para `TABU`/`VDAT`, consulte o **Resumo Seguro de Chaves (E071K)** e classifique como **Sobreposição confirmada**, **Sobreposição possível** (genéricas `*`, ausentes ou não interpretáveis) ou **Chaves distintas**, sem expor chaves sensíveis.
     - Se as versões ou diffs forem insuficientes para descartar conflito, marque como `[Hipótese]` ou `[Informação indisponível]` e peça conferência manual na `SE03` / `SE80` / comparação de versões no destino.

3. **Pré-requisitos Externos**:
   - Verifique a tabela de **Ocorrências em Outras Requests Fora do Lote** (incluindo tipo, request pai e status do pai no schema `2.0`) e referências a objetos não criados no lote (ex.: estrutura, elemento de dados, classe).
   - Se um objeto usado por B aparece criado/alterado em uma request D fora da seleção (especialmente se D ainda estiver modificável `D` ou recém-liberada), destaque **D como possível pré-requisito externo** e peça confirmação de sua presença no sistema de destino (`STMS` / `SE11` / `SE80`).
   - Diferencie `CORR` (`RELE`, etc.) de objetos de repositório: registros de controle não indicam sobreposição de código.

4. **Dependências Circulares ou Versões Ausentes**:
   - Se houver ciclo (ex.: A depende de B e B depende de A) ou comparação inconclusiva, **não force uma ordem**. Isole o grupo afetado e deixe a sequência em aberto até revisão técnica.

5. **Ordem Parcial de Importação**:
   - Separe claramente requests **sem dependência detectada** (deixando explícito que ausência de evidência **não** comprova independência) das **dependentes** (ordem condicionada).
   - Nunca assuma dependência apenas pela numeração sequencial das requests e nunca confunda `E070` com importação confirmada no `STMS`.
   - Reforce que a equipe **Basis** valida a fila real no `STMS` e decide a importação.
