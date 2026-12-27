# Relatório Técnico de Revisão de Transportes SAP

- **Lote analisado**: `<arquivo_de_entrada>`
- **Versao do schema**: `<2.0 / 1.0 (legado)>`
- **Data da análise**: `<YYYY-MM-DD>`
- **Sistema de origem / destino**: `<SYSID> -> <DESTINO> (origem: <P_TARSY / E070-TARSYSTEM>)`
- **Requests no lote**: `<lista>`
- **Sequência prevista informada**: `<se informada / Não informada>`
- **Evidências locais opcionais**: `<arquivo --evidence ou Nao fornecidas>`
- **Comparação opcional com destino**: `<arquivo --compare-target ou Nao fornecida>`

---

## 1. Resumo Executivo Técnico

- **Cobertura da análise**: `<requests, tasks, objetos de repositorio deduplicados, registros CORR, comparados, sem diferencas, novos comprovados, sem base (contexto ativo), excluidos, inativos, falhas de leitura, DDIC enriquecido, somente inventario, truncamentos>`
- **Principais riscos identificados**: `<lista curta com severidade>`
- **Qualidade e importacoes (STMS / ATC / SCI / ABAP Unit)**: `<evidencias locais fornecidas ou [Informacao indisponivel]>`
- **Limitações de visibilidade neste lote**: `<versões ausentes, comparações inconclusivas, objetos sem diff no MVP>`

---

## 2. Achados por Request e Objeto

### Request `<TRKORR>` — `<Descrição>`

| Evidência | Severidade | Confiança | Objeto | Achado | Ação recomendada no SAP |
|---|---|---|---|---|---|
| `[Fato]` / `[Hipótese]` / `[Informação indisponível]` | Alta/Média/Baixa | Alta/Média/Baixa | `PGMID OBJECT OBJ_NAME` | Descrição objetiva + trecho/proveniência | Transação / verificação |

---

## 3. Matriz de Dependências e Sobreposições

| Relação | Requests Envolvidas | Objeto | Evidência | Verificação no Sistema de Destino |
|---|---|---|---|---|
| Dependência / Sobreposição / Pré-requisito externo / Ciclo | `REQ_A -> REQ_B` | `...` | `[Fato]` / `[Hipótese]` | O que confirmar no `STMS`/`SE80`/`SE03` |

---

## 4. Ordem de Importação Sugerida

- **Inversões detectadas na sequência prevista**: `<se houver>`
- **Requests sem dependencia detectada** (ausência de evidência não comprova independência):
  - `<REQ>`
- **Sequência parcial recomendada para requests dependentes**:
  1. `<REQ_1>` — justificativa com evidência
  2. `<REQ_2>` — justificativa com evidência
- **Itens em aberto / bloqueios** (dependência circular ou versão ausente):
  - `<se houver>`

> **Nota**: A numeração das requests não comprova dependência. A decisão final e a validação da fila no `STMS` cabem à equipe Basis.

---

## 5. Impacto Funcional e Plano de Testes de Regressão

- **Processos impactados**: `<lista>`
- **Testes recomendados**:
  1. `[Positivo]` ...
  2. `[Negativo / Autorização]` ...
  3. `[Regressão / Integração]` ...

---

## 6. Checklist de Confirmações no SAP antes da Importação

- [ ] Confirmar no destino (`STMS` / `SE80`) os pré-requisitos externos listados.
- [ ] Validar eventuais sobreposições na `SE03` / comparação de versões.
- [ ] Confirmar autorizações (`SU53`) e ausência de dumps (`ST22`) em QA.
