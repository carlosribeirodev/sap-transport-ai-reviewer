# Exportacao de Transportes SAP para Revisao

## Cabecalho do Lote

- **Data da extracao**: 2026-12-27 15:00:00
- **Sistema de origem**: DEV (Mandante 100)
- **Sistema de destino**: PRD
- **Nivel de exportacao**: COMPLETA
- **Limite de linhas por diff**: 400
- **Requests selecionadas (3)**: DEVK900301, DEVK900302, DEVK900303
- **Sequencia prevista informada**: DEVK900302, DEVK900301, DEVK900303

## Requests e Inventario

### Request DEVK900301

- **Descricao**: SD - Criacao do helper de desconto e ajuste base do validador de pedidos
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: DEV_CARLOS
- **Destino configurado**: PRD

#### Tasks

- `DEVK900304` (R (Liberada)) - DEV_CARLOS: Implementacao ZCL_PRICING_HELPER e ZCL_ORDER_VALIDATOR

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK900304 | R3TR | CLAS | ZCL_PRICING_HELPER | ZSD_PRICING | Sim |
| DEVK900304 | LIMU | METH | ZCL_ORDER_VALIDATOR===========CM001 | ZSD_ORDER | Sim |

#### Objetos e Diffs

##### R3TR CLAS `ZCL_PRICING_HELPER` (METH: `ZCL_PRICING_HELPER============CM001`)

- **Status da comparacao**: Novo objeto / sem base anterior
- **Versao anterior (antes)**: Nenhuma versao anterior no VRSD (possivel criacao inicial)
- **Versao analisada (depois)**: VRSD versno 00001 (request DEVK900304)
- **Resumo**: +12 / -0 linhas

```diff
+ METHOD calc_discount.
+   IF is_ctx-vip_flag = abap_true.
+     rv_discount = is_ctx-base_amount * '0.10'.
+   ELSE.
+     rv_discount = 0.
+   ENDIF.
+ ENDMETHOD.
```

##### LIMU METH `ZCL_ORDER_VALIDATOR===========CM001` (METH: `ZCL_ORDER_VALIDATOR===========CM001`)

- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00004 (request DEVK900250; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00005 (request DEVK900304)
- **Resumo**: +4 / -1 linhas

```diff
-   lv_limit = 1000.
+   lv_limit = 5000.
+   IF iv_total > lv_limit.
+     ev_requires_approval = abap_true.
+   ENDIF.
```

### Request DEVK900302

- **Descricao**: SD - Aplicar novo calculo de desconto no faturamento
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: DEV_MARIA
- **Destino configurado**: PRD

#### Tasks

- `DEVK900305` (R (Liberada)) - DEV_MARIA: Chamada ao novo helper de desconto

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK900305 | R3TR | PROG | ZSD_BILLING_DISCOUNT | ZSD_PRICING | Sim |

#### Objetos e Diffs

##### R3TR PROG `ZSD_BILLING_DISCOUNT` (REPS: `ZSD_BILLING_DISCOUNT`)

- **Status da comparacao**: Inconclusiva
- **Versao anterior (antes)**: Nenhuma versao anterior encontrada no VRSD (objeto novo ou sem historico)
- **Versao analisada (depois)**: Versao ativa atual em DEV (REPOSRC; pode incluir alteracoes posteriores)
- **Resumo**: +9 / -0 linhas
- **Limites / Observacoes**: Sem versao base no VRSD. Confirmar se o objeto ja existe no destino.

```diff
+ DATA: ls_ctx TYPE zst_discount_ctx,
+       lv_disc TYPE p DECIMALS 2.
+
+ ls_ctx-vip_flag    = p_vip.
+ ls_ctx-base_amount = p_amount.
+ lv_disc = zcl_pricing_helper=>calc_discount( is_ctx = ls_ctx ).
```

### Request DEVK900303

- **Descricao**: SD - Regra adicional de bloqueio no validador de pedidos
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: DEV_JOAO
- **Destino configurado**: PRD

#### Tasks

- `DEVK900306` (R (Liberada)) - DEV_JOAO: Ajuste metodo VALIDATE_ORDER

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK900306 | LIMU | METH | ZCL_ORDER_VALIDATOR===========CM001 | ZSD_ORDER | Sim |

#### Objetos e Diffs

##### LIMU METH `ZCL_ORDER_VALIDATOR===========CM001` (METH: `ZCL_ORDER_VALIDATOR===========CM001`)

- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00005 (request DEVK900304; pode diferir de PRD)
- **Versao analisada (depois)**: VRSD versno 00006 (request DEVK900306)
- **Resumo**: +5 / -0 linhas

```diff
+   IF iv_blocked = abap_true.
+     ev_requires_approval = abap_true.
+   ENDIF.
```

## Visao da Janela

### Objetos em Comum no Lote (Possiveis Sobrescritas)

- `LIMU METH ZCL_ORDER_VALIDATOR===========CM001` -> Requests: DEVK900301, DEVK900303

### Ocorrencias em Outras Requests Fora do Lote

| Objeto | Request Externa | Pai | Status | Usuario | Data | Descricao |
|---|---|---|---|---|---|---|
| R3TR TABL ZST_DISCOUNT_CTX | DEVK900290 | | R (Liberada) | DEV_CARLOS | 20261220 | DDIC - Criacao estrutura ZST_DISCOUNT_CTX |

### Referencias de Dependencia Identificadas na Janela

| Request Origem | Objeto Origem | Objeto Referenciado | Tipo de Evidencia | Request(s) no Lote |
|---|---|---|---|---|
| DEVK900302 | R3TR PROG ZSD_BILLING_DISCOUNT | R3TR CLAS ZCL_PRICING_HELPER | Referencia textual no diff (+) | DEVK900301 |
