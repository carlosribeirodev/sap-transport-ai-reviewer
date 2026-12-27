# Exportacao de Transportes SAP para Revisao

> DEMO | Dados inteiramente fictícios. Cenário de teste de faturamento em lote.

## Cabecalho do Lote

- **Versao do schema**: 2.0
- **Data da extracao**: 2026-12-18 17:30:00
- **Sistema de origem**: DEV (Mandante 100)
- **Sistema de destino**: PRD
- **Nivel de exportacao**: COMPLETA
- **Limite de linhas por diff**: 400
- **Requests selecionadas (5)**: DEVK910001, DEVK910002, DEVK910003, DEVK910004, DEVK910005
- **Sequencia prevista informada**: DEVK910002, DEVK910001, DEVK910003, DEVK910004, DEVK910005

## Requests e Inventario

### Request DEVK910001

- **Descricao**: SD - Validar limite global de faturamento
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: USR_001
- **Destino configurado**: PRD

#### Tasks

- `DEVK910011` (R (Liberada)) - USR_001: Validar limite global de faturamento

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK910011 | R3TR | CLAS | ZCL_SD_LIMITE | ZSD_DEMO | Sim |

#### Objetos e Diffs

##### R3TR CLAS `ZCL_SD_LIMITE=>VALIDAR` (METH: `ZCL_SD_LIMITE=================CM00A`)

- **Chave VRSD**: `ZCL_SD_LIMITE                 VALIDAR`
- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00002 (req DEVK909980; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00003 (req DEVK910001)
- **Resumo**: +6 / -1 linhas

```diff
- rv_liberado = abap_true.
+ SELECT SINGLE low FROM tvarvc INTO @DATA(lv_limite)
+   WHERE name = 'ZSD_LIMITE_FAT' AND type = 'P'.
+ IF sy-subrc <> 0.
+   lv_limite = '50000'.
+ ENDIF.
+ rv_liberado = xsdbool( iv_total <= CONV netwr( lv_limite ) ).
```

##### R3TR CLAS `ZCL_SD_LIMITE=>LER_CENTRO` (METH: `ZCL_SD_LIMITE=================CM00B`)

- **Chave VRSD**: `ZCL_SD_LIMITE                 LER_CENTRO`
- **Status da comparacao**: Sem diferencas
- **Versao anterior (antes)**: VRSD versno 00002 (req DEVK909980; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00003 (req DEVK910001)
- **Resumo**: +0 / -0 linhas

### Request DEVK910002

- **Descricao**: SD - Reprocessar pendências de um centro
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: USR_002
- **Destino configurado**: PRD

#### Tasks

- `DEVK910012` (R (Liberada)) - USR_002: Reprocessar pendências de um centro

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK910012 | R3TR | PROG | ZSD_FAT_LOTE | ZSD_DEMO | Sim |

#### Objetos e Diffs

##### R3TR PROG `ZSD_FAT_LOTE` (REPS: `ZSD_FAT_LOTE`)

- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00007 (req DEVK909990; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00008 (req DEVK910002)
- **Qualidade da base**: Ressalva (base VRSD originada em Transporte de Copia - T; confirmar estado no destino)
- **Resumo**: +6 / -1 linhas

```diff
- DELETE FROM zsd_fat_fila WHERE werks = p_werks AND status = 'E'.
+ DELETE FROM zsd_fat_fila WHERE status = 'E'.
+ COMMIT WORK.
+ LOOP AT lt_pedidos INTO DATA(ls_pedido).
+   CHECK zcl_sd_limite=>validar( iv_total = ls_pedido-netwr ) = abap_true.
+   PERFORM faturar USING ls_pedido.
+ ENDLOOP.
```

### Request DEVK910003

- **Descricao**: SD - Registrar tentativas no log do lote
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: USR_003
- **Destino configurado**: PRD

#### Tasks

- `DEVK910013` (R (Liberada)) - USR_003: Registrar tentativas no log do lote

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK910013 | R3TR | PROG | ZSD_FAT_LOTE | ZSD_DEMO | Sim |
| DEVK910013 | R3TR | PROG | ZSD_FAT_LOG | ZSD_DEMO | Sim |

#### Objetos e Diffs

##### R3TR PROG `ZSD_FAT_LOTE` (REPS: `ZSD_FAT_LOTE`)

- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00008 (req DEVK910002; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00009 (req DEVK910003)
- **Resumo**: +1 / -0 linhas

```diff
+ PERFORM registrar_tentativa USING ls_pedido-vbeln.
```

##### R3TR PROG `ZSD_FAT_LOG` (REPS: `ZSD_FAT_LOG`)

- **Status da comparacao**: Sem base anterior (contexto ativo)
- **Versao anterior (antes)**: Nenhuma versao anterior encontrada no VRSD
- **Versao analisada (depois)**: Versao ativa atual em DEV (REPOSRC; pode incluir alteracoes posteriores)

```abap
REPORT zsd_fat_log.
SELECT COUNT( * ) FROM zsd_fat_fila WHERE status = 'E'.
WRITE: / sy-dbcnt.
```

### Request DEVK910004

- **Descricao**: SD - Configurar venda direta
- **Tipo**: W (Customizing)
- **Status**: R (Liberada)
- **Responsavel**: USR_004
- **Destino configurado**: PRD

#### Tasks

- `DEVK910014` (R (Liberada)) - USR_004: Configurar venda direta

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK910014 | R3TR | TABU | ZSD_FAT_REGRA | ZSD_DEMO | Nao |
| DEVK910014 | R3TR | TABU | ZSD_FAT_CANAL | ZSD_DEMO | Nao |
| DEVK910014 | R3TR | TABU | ZSD_FAT_SERIE | ZSD_DEMO | Nao |

#### Resumo Seguro de Chaves (E071K)

| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |
|---|---|---|---|---|---|---|---|---|
| R3TR | TABU | ZSD_FAT_REGRA | 1 | 0 | 0 | 0 | AC0102030405 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZSD_FAT_CANAL | 1 | 1 | 0 | 0 |  | Chaves genericas/ausentes/nao interpretaveis (cautela) |
| R3TR | TABU | ZSD_FAT_SERIE | 1 | 0 | 0 | 0 | AB1010101010 | Chaves exatas (fingerprints SHA-256/12) |

### Request DEVK910005

- **Descricao**: SD - Configurar marketplace
- **Tipo**: W (Customizing)
- **Status**: R (Liberada)
- **Responsavel**: USR_005
- **Destino configurado**: PRD

#### Tasks

- `DEVK910015` (R (Liberada)) - USR_005: Configurar marketplace

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK910015 | R3TR | TABU | ZSD_FAT_REGRA | ZSD_DEMO | Nao |
| DEVK910015 | R3TR | TABU | ZSD_FAT_CANAL | ZSD_DEMO | Nao |
| DEVK910015 | R3TR | TABU | ZSD_FAT_SERIE | ZSD_DEMO | Nao |

#### Resumo Seguro de Chaves (E071K)

| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |
|---|---|---|---|---|---|---|---|---|
| R3TR | TABU | ZSD_FAT_REGRA | 1 | 0 | 0 | 0 | AC0102030405 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZSD_FAT_CANAL | 1 | 0 | 0 | 0 | BC0203040506 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZSD_FAT_SERIE | 1 | 0 | 0 | 0 | CD2020202020 | Chaves exatas (fingerprints SHA-256/12) |

## Visao da Janela

### Objetos em Comum no Lote (Possiveis Sobrescritas)

- `R3TR PROG ZSD_FAT_LOTE` -> Requests: DEVK910002, DEVK910003
- `R3TR TABU ZSD_FAT_REGRA` -> Requests: DEVK910004, DEVK910005
- `R3TR TABU ZSD_FAT_CANAL` -> Requests: DEVK910004, DEVK910005
- `R3TR TABU ZSD_FAT_SERIE` -> Requests: DEVK910004, DEVK910005

### Ocorrencias em Outras Requests Fora do Lote

| Objeto | Request Externa | Pai | Status | Usuario | Data | Descricao |
|---|---|---|---|---|---|---|
| R3TR PROG ZSD_FAT_LOTE | DEVK910020 | | D (Modificavel) | USR_006 | 20261218 | SD - Ajuste paralelo no processamento da fila |

### Referencias de Dependencia Identificadas na Janela

| Request Origem | Objeto Origem | Objeto Referenciado | Tipo de Evidencia | Request(s) no Lote |
|---|---|---|---|---|
| DEVK910002 | R3TR PROG ZSD_FAT_LOTE | R3TR CLAS ZCL_SD_LIMITE | Referencia textual no diff (+) | DEVK910001 |
