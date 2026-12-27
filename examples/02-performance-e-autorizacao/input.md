# Exportacao de Transportes SAP para Revisao

## Cabecalho do Lote

- **Data da extracao**: 2026-12-27 14:25:00
- **Sistema de origem**: DEV (Mandante 100)
- **Sistema de destino**: QAS
- **Nivel de exportacao**: COMPLETA
- **Limite de linhas por diff**: 400
- **Requests selecionadas (1)**: DEVK900201

## Requests e Inventario

### Request DEVK900201

- **Descricao**: FI - Relatorio de reprocessamento em massa de titulos
- **Tipo**: K (Workbench)
- **Status**: D (Modificavel)
- **Responsavel**: DEV_ANA
- **Destino configurado**: QAS

#### Tasks

- `DEVK900202` (D (Modificavel)) - DEV_ANA: Ajuste de leitura e gravacao de titulos

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Diff MVP |
|---|---|---|---|---|---|
| DEVK900202 | R3TR | PROG | ZFI_REPROCESSA_TITULOS | ZFI_BATCH | Sim |

#### Objetos e Diffs

##### R3TR PROG `ZFI_REPROCESSA_TITULOS` (REPS: `ZFI_REPROCESSA_TITULOS`)

- **Status da comparacao**: Comparado (com ressalvas)
- **Versao anterior (antes)**: VRSD versno 00003 (request DEVK900180; pode diferir de PRD)
- **Versao analisada (depois)**: Versao ativa atual em DEV (REPOSRC; pode incluir alteracoes posteriores)
- **Resumo**: +20 / -2 linhas

```diff
+ DATA: lt_bkpf TYPE TABLE OF bkpf,
+       ls_bkpf TYPE bkpf,
+       lt_bseg TYPE TABLE OF bseg.
+
+ SELECT * FROM bkpf INTO TABLE lt_bkpf
+   WHERE bukrs = p_bukrs
+     AND gjahr = p_gjahr.
+
+ LOOP AT lt_bkpf INTO ls_bkpf.
+   SELECT * FROM bseg INTO TABLE lt_bseg
+     WHERE bukrs = ls_bkpf-bukrs
+       AND belnr = ls_bkpf-belnr
+       AND gjahr = ls_bkpf-gjahr.
+
+   TRY.
+       CALL FUNCTION 'Z_FI_ATUALIZA_STATUS_TITULO'
+         EXPORTING
+           iv_belnr = ls_bkpf-belnr.
+       COMMIT WORK.
+     CATCH cx_root.
+       " Ignora erro para continuar o lote
+   ENDTRY.
+ ENDLOOP.
```

## Visao da Janela

### Objetos em Comum no Lote (Possiveis Sobrescritas)

- Nenhum objeto compartilhado entre requests do lote.

### Ocorrencias em Outras Requests Fora do Lote

- Nenhuma ocorrencia externa encontrada (ou consulta externa desabilitada).

### Referencias de Dependencia Identificadas na Janela

- Nenhuma referencia cruzada direta detectada automaticamente nos diffs.
