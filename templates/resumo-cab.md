# Resumo para o Comitê de Mudanças (CAB)

- **Janela / Lote**: `<identificação>`
- **Sistema de destino**: `<QAS / PRD>`
- **Quantidade de requests**: `<N>`
- **Recomendação**: `Aprovar` / `Aprovar com ressalvas` / `Adiar até correção`

---

## 1. Escopo da Mudança

- Resumo em linguagem de negócio das requests incluídas no lote.

## 2. Classificação de Risco Justificada

- **Nível de risco**: `Baixo` / `Médio` / `Alto`
- **Justificativa objetiva**: principais achados `[Fato]` e `[Hipótese]` que sustentam a nota.

## 3. Pré-requisitos e Sequência de Importação

- **Ordem sugerida**: `<resumo claro da sequência ou requests sem dependência detectada — lembrando que ausência de evidência não comprova independência>`
- **Pré-requisitos externos a confirmar**: `<requests ou objetos fora do lote que precisam estar no destino>`

## 4. Pendências Obrigatórias antes do Go-Live

- [ ] `<Pendência 1 — responsável (Dev / Funcional / Basis)>`
- [ ] `<Pendência 2 — responsável>`

## 5. Limitações Conhecidas da Revisão

- Análise consultiva baseada exclusivamente no arquivo exportado localmente (e eventuais evidências locais opcionais via `--evidence` ou comparação via `--compare-target`); não substitui a validação da fila no `STMS` pela equipe Basis nem testes em QA. Status `E070` não comprova importação no destino.
- Itens sem base anterior no `VRSD`, `DDIC` sem diff estrutural completo, registros `CORR` e resultados `ATC`/`SCI`/`ABAP Unit` ausentes devem ser confirmados manualmente quando aplicável.
