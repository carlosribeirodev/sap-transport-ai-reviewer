#!/usr/bin/env python3
"""Testes automatizados para os scripts e exemplos sinteticos (schema 1.0 legado e 2.0)."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from analyze_window import (  # noqa: E402
    analyze_dependencies,
    compare_with_target,
    format_markdown,
    load_local_evidence,
    parse_export,
)
from preprocess_export import preprocess_file  # noqa: E402
from review_helpers import sanitize_csv_cell, sanitize_filename  # noqa: E402
from validate_export import pseudonymize_users, validate_markdown  # noqa: E402

SCHEMA_V2_SYNTHETIC = """# Exportacao de Transportes SAP para Revisao

## Cabecalho do Lote

- **Versao do schema**: 2.0
- **Data da extracao**: 2026-12-27 18:00:00
- **Sistema de origem**: S4D (Mandante 100)
- **Sistema de destino**: S4Q
- **Origem do destino**: E070-TARSYSTEM
- **Nivel de exportacao**: COMPLETA
- **Limite de linhas por diff**: 400
- **Pseudonimizacao aplicada**: Nao
- **Deteccao de segredos pre-download**: Habilitada (executada antes do download)
- **Requests selecionadas (2)**: S4DK900501, S4DK900502
- **Sequencia prevista informada**: S4DK900502, S4DK900501

### Resumo de Cobertura

- **Requests / Tasks**: 2 / 3
- **Linhas E071 lidas / Duplicatas agrupadas**: 8 / 2
- **Objetos de repositorio / Registros CORR**: 5 / 1
- **Comparacoes deduplicadas**: 1

## Requests e Inventario

### Request S4DK900501

- **Descricao**: SD - Helper de imposto e ajuste DDIC
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
- **Responsavel**: DEV_ALPHA
- **Destino configurado**: S4Q
- **Data/Hora E070**: 2026-12-27 17:10:00

#### Tasks

- `S4DK900503` (S (Task Development/Correction) / R (Liberada)) - DEV_ALPHA: Criacao helper
- `S4DK900504` (S (Task Development/Correction) / R (Liberada)) - DEV_BETA: Ajustes finais

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900503, S4DK900504 | R3TR | CLAS | ZCL_TAX_HELPER | ZSD_TAX | Sim |
| S4DK900503 | R3TR | TABL | ZST_TAX_CTX | ZSD_TAX | DDIC (metadados) |
| S4DK900504 | LIMU | METH | ZCL_OLD_UTIL                  DO_CLEANUP | ZSD_TAX | Sim |

#### Registros de Controle / Liberacao (CORR)

| Task/Req | PGMID | OBJECT | OBJ_NAME | OBJFUNC |
|---|---|---|---|---|
| S4DK900503 | CORR | RELE | S4DK900503 | |

#### Objetos e Diffs

##### R3TR CLAS `ZCL_TAX_HELPER=>CALC_TAX` (METH: `ZCL_TAX_HELPER================CM001`)

- **Chave VRSD**: `ZCL_TAX_HELPER                CALC_TAX`
- **Tasks origem**: `S4DK900503, S4DK900504`
- **Status da comparacao**: Novo objeto (comprovado)
- **Versao anterior (antes)**: Nenhuma versao anterior no VRSD (unica versao registrada nesta request/task)
- **Versao analisada (depois)**: VRSD versno 00001 (req S4DK900503, 2026-12-27)
- **Resumo**: 4 linhas exportadas como contexto (sem prefixo +)

**Historico VRSD recente:**

| Versao | Request/Task | Autor | Data | Hora |
|---|---|---|---|---|
| 00001 | S4DK900503 | DEV_ALPHA | 2026-12-27 | 17:05:00 |

```abap
METHOD calc_tax.
  rv_tax = iv_amount * '0.18'.
ENDMETHOD.
```

##### R3TR TABL `ZST_TAX_CTX` (R3TR TABL: `ZST_TAX_CTX`)

- **Tasks origem**: `S4DK900503`
- **Status da comparacao**: DDIC enriquecido (metadados ativos)
- **Versao anterior (antes)**: Comparacao estrutural DDIC completa nao disponivel no MVP (apenas metadados ativos e historico VRSD)
- **Versao analisada (depois)**: Metadados ativos em DD02L/DD03L (Classe: INTTAB, Contexto de imposto)

| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |
|---|---|---|---|---|---|---|---|
| 0001 | AMOUNT | | WRBTR | CURR | 000013 | 000002 | Montante |

##### LIMU METH `ZCL_OLD_UTIL=>DO_CLEANUP` (METH: `ZCL_OLD_UTIL==================CM002`)

- **Chave VRSD**: `ZCL_OLD_UTIL                  DO_CLEANUP`
- **Tasks origem**: `S4DK900504`
- **Status da comparacao**: Excluido
- **Versao anterior (antes)**: Indisponivel
- **Versao analisada (depois)**: Objeto marcado com OBJFUNC = D e ausente no codigo ativo
- **Resumo**: +0 / -0 linhas

### Request S4DK900502

- **Descricao**: SD - Consumir helper de imposto no faturamento
- **Tipo**: K (Workbench)
- **Status**: D (Modificavel)
- **Responsavel**: DEV_BETA
- **Destino configurado**: S4Q
- **Data/Hora E070**: 2026-12-27 17:45:00

#### Tasks

- `S4DK900505` (S (Task Development/Correction) / D (Modificavel)) - DEV_BETA: Ajuste programa faturamento

#### Inventario de Objetos

| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900505 | R3TR | PROG | ZSD_TAX_BILLING | ZSD_TAX | Sim |
| S4DK900505 | R3TR | PROG | ZSD_TAX_REPORT | ZSD_TAX | Sim |

#### Objetos e Diffs

##### R3TR PROG `ZSD_TAX_BILLING` (REPS: `ZSD_TAX_BILLING`)

- **Chave VRSD**: `ZSD_TAX_BILLING`
- **Tasks origem**: `S4DK900505`
- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00002 (req S4DK900400, 2026-12-20; pode diferir de PRD)
- **Versao analisada (depois)**: Versao ativa atual em S4D (REPOSRC; pode incluir alteracoes posteriores)
- **Resumo**: +1 / -1 linhas

**Historico VRSD recente:**

| Versao | Request/Task | Autor | Data | Hora |
|---|---|---|---|---|
| 00002 | S4DK900400 | DEV_ALPHA | 2026-12-20 | 10:00:00 |

```diff
@@ -10,+10 @@
   lv_base = p_amount.
-  lv_tax = 0.
+  lv_tax = zcl_tax_helper=>calc_tax( iv_amount = lv_base ).
   WRITE lv_tax.
```

##### R3TR PROG `ZSD_TAX_REPORT` (REPS: `ZSD_TAX_REPORT`)

- **Chave VRSD**: `ZSD_TAX_REPORT`
- **Tasks origem**: `S4DK900505`
- **Status da comparacao**: Sem base anterior (contexto ativo)
- **Versao anterior (antes)**: Nenhuma versao anterior encontrada no VRSD
- **Versao analisada (depois)**: Versao ativa atual em S4D (REPOSRC; pode incluir alteracoes posteriores)
- **Resumo**: 2 linhas exportadas como contexto (sem prefixo +)
- **Limites / Observacoes**: Codigo ativo exportado como contexto (sem prefixo +) por ausencia de versao base no VRSD.

```abap
REPORT zsd_tax_report.
WRITE 'Contexto ativo'.
```

## Visao da Janela

### Objetos em Comum no Lote (Possiveis Sobrescritas)

- Nenhum objeto compartilhado entre requests do lote.

### Ocorrencias em Outras Requests Fora do Lote

| Objeto | Request Externa | Tipo | Pai | Status Pai | Status | Usuario | Data | Descricao |
|---|---|---|---|---|---|---|---|---|
| R3TR TABL ZST_TAX_CTX | S4DK900399 | S (Task Development/Correction) | S4DK900398 | R (Liberada) | R (Liberada) | DEV_ALPHA | 2026-12-10 | Criacao inicial ZST_TAX_CTX |

### Referencias de Dependencia Identificadas na Janela

- Nenhuma referencia cruzada direta detectada automaticamente nos diffs.

### Historico de Importacoes

- **Fonte local**: indisponivel sem RFC/acesso ao STMS do destino. Status local de liberacao (`E070`):

| Request | Status E070 | Destino | Data E070 | Hora E070 |
|---|---|---|---|---|
| S4DK900501 | R (Liberada) | S4Q | 2026-12-27 | 17:10:00 |
| S4DK900502 | D (Modificavel) | S4Q | 2026-12-27 | 17:45:00 |

### Qualidade (ATC / SCI / ABAP Unit)

- Informacao indisponivel automaticamente no export local (sem RFC adicional).
"""


class TestTransportScripts(unittest.TestCase):
    def test_example_01_valid_low_risk_legacy(self) -> None:
        path = ROOT / "examples" / "01-request-simples-baixo-risco" / "input.md"
        text = path.read_text(encoding="utf-8")
        val = validate_markdown(text)
        self.assertTrue(val["valid"])
        self.assertEqual(val["schema_version"], "1.0 (legado)")
        self.assertEqual(val["requests"], ["DEVK900101"])
        self.assertEqual(val["security_alerts"], [])

        analysis = analyze_dependencies(parse_export(text))
        self.assertEqual(analysis["request_count"], 1)
        self.assertEqual(analysis["total_objects"], 2)
        self.assertEqual(analysis["shared_objects"], [])

    def test_example_02_performance_and_auth_legacy(self) -> None:
        path = ROOT / "examples" / "02-performance-e-autorizacao" / "input.md"
        text = path.read_text(encoding="utf-8")
        val = validate_markdown(text)
        self.assertTrue(val["valid"])
        self.assertEqual(val["requests"], ["DEVK900201"])

        analysis = analyze_dependencies(parse_export(text))
        self.assertEqual(analysis["request_count"], 1)
        self.assertEqual(analysis["total_objects"], 1)

    def test_demo_faturamento(self) -> None:
        path = ROOT / "examples" / "04-demo-faturamento" / "input.md"
        text = path.read_text(encoding="utf-8")
        self.assertTrue(validate_markdown(text)["valid"])
        result = analyze_dependencies(parse_export(text))
        self.assertEqual(result["request_count"], 5)
        self.assertEqual(len(result["shared_objects"]), 4)
        self.assertEqual(
            [(x["prerequisite"], x["dependent"]) for x in result["inversions"]],
            [("DEVK910001", "DEVK910002")],
        )
        self.assertEqual(
            {x["object"]: x["classification"] for x in result["tabu_overlaps"]},
            {
                "R3TR TABU ZSD_FAT_REGRA": "Sobreposicao confirmada",
                "R3TR TABU ZSD_FAT_CANAL": "Sobreposicao possivel",
                "R3TR TABU ZSD_FAT_SERIE": "Chaves distintas",
            },
        )

    def test_example_03_golive_window_legacy(self) -> None:
        path = ROOT / "examples" / "03-janela-golive-multirequests" / "input.md"
        text = path.read_text(encoding="utf-8")
        val = validate_markdown(text)
        self.assertTrue(val["valid"])
        self.assertEqual(val["requests"], ["DEVK900301", "DEVK900302", "DEVK900303"])
        self.assertEqual(val["stats"]["inconclusive_diffs"], 1)

        analysis = analyze_dependencies(parse_export(text))
        self.assertEqual(analysis["request_count"], 3)
        self.assertEqual(len(analysis["inversions"]), 1)
        self.assertEqual(analysis["inversions"][0]["prerequisite"], "DEVK900301")
        self.assertEqual(analysis["inversions"][0]["dependent"], "DEVK900302")
        self.assertEqual(len(analysis["shared_objects"]), 1)
        self.assertEqual(
            analysis["shared_objects"][0]["requests"], ["DEVK900301", "DEVK900303"]
        )
        self.assertEqual(len(analysis["external_occurrences"]), 1)
        self.assertEqual(analysis["external_occurrences"][0]["trkorr"], "DEVK900290")
        self.assertEqual(analysis["circular_or_blocked_requests"], [])
        self.assertLess(
            analysis["suggested_partial_order"].index("DEVK900301"),
            analysis["suggested_partial_order"].index("DEVK900302"),
        )

    def test_schema_v2_features(self) -> None:
        val = validate_markdown(SCHEMA_V2_SYNTHETIC)
        self.assertTrue(val["valid"])
        self.assertEqual(val["schema_version"], "2.0")
        self.assertEqual(val["stats"]["corr_entries"], 1)
        self.assertEqual(val["stats"]["new_proven"], 1)
        self.assertEqual(val["stats"]["no_base_context"], 1)
        self.assertEqual(val["stats"]["ddic_enriched"], 1)
        self.assertEqual(val["stats"]["deleted"], 1)
        self.assertEqual(val["stats"]["compared"], 1)

        parsed = parse_export(SCHEMA_V2_SYNTHETIC)
        self.assertEqual(parsed["header"]["Origem do destino"], "E070-TARSYSTEM")
        self.assertEqual(len(parsed["corr_entries"]), 1)
        self.assertEqual(parsed["corr_entries"][0]["object"], "RELE")
        self.assertEqual(parsed["external_occurrences"][0]["parent_req"], "S4DK900398")
        self.assertEqual(
            parsed["external_occurrences"][0]["type"],
            "S (Task Development/Correction)",
        )
        # Tasks preservadas no inventario deduplicado
        s4d501_objs = parsed["requests"]["S4DK900501"]["objects"]
        helper_obj = next(o for o in s4d501_objs if o["obj_name"] == "ZCL_TAX_HELPER")
        self.assertEqual(helper_obj["tasks"], ["S4DK900503", "S4DK900504"])
        # VRSD history parseado
        billing_unit = parsed["requests"]["S4DK900502"]["units"][0]
        self.assertEqual(billing_unit["vrsd_history"][0]["author"], "DEV_ALPHA")

        analysis = analyze_dependencies(parsed)
        self.assertEqual(analysis["corr_entries_count"], 1)
        self.assertEqual(len(analysis["ddic_objects"]), 1)
        self.assertEqual(len(analysis["inversions"]), 1)
        self.assertEqual(analysis["inversions"][0]["prerequisite"], "S4DK900501")
        self.assertEqual(analysis["inversions"][0]["dependent"], "S4DK900502")
        self.assertEqual(len(analysis["source_status_e070"]), 2)
        self.assertEqual(analysis["import_history"], [])

        md_out = format_markdown(analysis)
        self.assertIn("E070-TARSYSTEM", md_out)
        self.assertIn("S4DK900398", md_out)

    def test_legacy_context_and_duplicates(self) -> None:
        block = "##### R3TR PROG ZTEST\n- **Status da comparacao**: Inconclusiva\n```diff\n+ WRITE 1.\n```\n"
        parsed = parse_export("### Request DEVK900111\n#### Objetos e Diffs\n" + block * 2)
        req = parsed["requests"]["DEVK900111"]
        self.assertEqual(len(req["units"]), 1)
        self.assertEqual(req["added_lines"], [])
        masked, _ = pseudonymize_users("| DEVK900111 | CORR | RELE | DEVK900112 20251201 102030 DEV_ALPHA | |")
        self.assertNotIn("DEV_ALPHA", masked)

    def test_pseudonymization_is_consistent(self) -> None:
        pseudo_text, mapped_count = pseudonymize_users(SCHEMA_V2_SYNTHETIC)
        self.assertEqual(mapped_count, 2)
        self.assertNotIn("DEV_ALPHA", pseudo_text)
        self.assertNotIn("DEV_BETA", pseudo_text)
        self.assertIn("USR_001", pseudo_text)
        self.assertIn("USR_002", pseudo_text)
        # Verifica consistencia no historico VRSD e ocorrencia externa
        parsed = parse_export(pseudo_text)
        self.assertEqual(parsed["requests"]["S4DK900501"]["owner"], "USR_001")
        self.assertEqual(parsed["external_occurrences"][0]["owner"], "USR_001")

    def test_secret_detection(self) -> None:
        leaky = SCHEMA_V2_SYNTHETIC + "\napi_key = 'sk_fake_123456'\ncontato: alice@example.com\n"
        val = validate_markdown(leaky)
        types = {a["type"] for a in val["security_alerts"]}
        self.assertIn("possivel_credencial", types)
        self.assertIn("email", types)

    def test_optional_local_evidence_json(self) -> None:
        payload = {
            "import_history": ["S4DK900501 -> S4Q em 2026-12-27 RC=0 (cofile local)"],
            "quality": {"ATC": "0 prioridade 1, 2 prioridade 2", "ABAP Unit": "5/5 OK"},
            "notes": ["Evidencia anexada manualmente pelo desenvolvedor."],
        }
        with tempfile.TemporaryDirectory() as tmp:
            ev_path = Path(tmp) / "evidence.json"
            ev_path.write_text(json.dumps(payload), encoding="utf-8")
            ev = load_local_evidence(ev_path)
            analysis = analyze_dependencies(parse_export(SCHEMA_V2_SYNTHETIC), local_evidence=ev)
            md_out = format_markdown(analysis)
            self.assertIn("Evidencias Locais Opcionais", md_out)
            self.assertIn("ABAP Unit", md_out)
            self.assertIn("RC=0", md_out)

    def test_p0_abap_comp_key_and_multiple_ddic(self) -> None:
        abap_src = (ROOT / "abap" / "Z_TRANSPORT_AI_REVIEWER.abap").read_text(encoding="utf-8")
        # Verifica que lv_comp_key inclui OBJ_NAME e identidade de componente mesmo sem VRSD
        self.assertIn("ls_obj-obj_name", abap_src)
        self.assertIn("ls_diff-unit_name", abap_src)
        self.assertIn("ls_diff-semantic_name", abap_src)
        self.assertIn("resolve_func_module", abap_src)
        self.assertIn("load_e071k_summaries", abap_src)
        self.assertIn("p_extday", abap_src)
        self.assertIn("p_extmax", abap_src)
        self.assertIn("p_extall", abap_src)

        multi_ddic = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK900601
- **Descricao**: Multiplos DDIC
- **Tipo**: K (Workbench)
- **Status**: R (Liberada)
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900601 | R3TR | TABL | ZTAB_ALPHA | ZTEST | DDIC (metadados) |
| S4DK900601 | R3TR | TABL | ZTAB_BETA | ZTEST | DDIC (metadados) |
#### Objetos e Diffs
##### R3TR TABL `ZTAB_ALPHA` (R3TR TABL: `ZTAB_ALPHA`)
- **Chave VRSD**: `ZTAB_ALPHA`
- **Status da comparacao**: DDIC enriquecido (metadados ativos)
| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |
|---|---|---|---|---|---|---|---|
| 0001 | MANDT | X | MANDT | CLNT | 000003 | 000000 | Mandante |
| 0002 | CODE | X | CHAR10 | CHAR | 000010 | 000000 | Codigo |
##### R3TR TABL `ZTAB_BETA` (R3TR TABL: `ZTAB_BETA`)
- **Chave VRSD**: `ZTAB_BETA`
- **Status da comparacao**: DDIC enriquecido (metadados ativos)
| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |
|---|---|---|---|---|---|---|---|
| 0001 | MANDT | X | MANDT | CLNT | 000003 | 000000 | Mandante |
| 0002 | AMOUNT | | WRBTR | CURR | 000013 | 000002 | Valor |
## Visao da Janela
### Historico de Importacoes
"""
        val = validate_markdown(multi_ddic)
        self.assertTrue(val["valid"])
        self.assertEqual(val["stats"]["ddic_enriched"], 2)
        parsed = parse_export(multi_ddic)
        units = parsed["requests"]["S4DK900601"]["units"]
        self.assertEqual(len(units), 2)
        self.assertEqual(len(units[0]["ddic_fields"]), 2)
        self.assertEqual(len(units[1]["ddic_fields"]), 2)

    def test_p0_tabu_e071k_classification(self) -> None:
        tabu_md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK900701
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900701 | R3TR | TABU | ZTB_CONFIRMED | ZCFG | Nao (somente inventario) |
| S4DK900701 | R3TR | TABU | ZTB_POSSIBLE | ZCFG | Nao (somente inventario) |
| S4DK900701 | R3TR | TABU | ZTB_DISTINCT | ZCFG | Nao (somente inventario) |
#### Resumo Seguro de Chaves (E071K)
| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |
|---|---|---|---|---|---|---|---|---|
| R3TR | TABU | ZTB_CONFIRMED | 1 | 0 | 0 | 0 | A1B2C3D4E5F6 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZTB_POSSIBLE | 1 | 1 | 0 | 0 | | Chaves genericas/ausentes/nao interpretaveis (cautela) |
| R3TR | TABU | ZTB_DISTINCT | 1 | 0 | 0 | 0 | 111111111111 | Chaves exatas (fingerprints SHA-256/12) |
### Request S4DK900702
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900702 | R3TR | TABU | ZTB_CONFIRMED | ZCFG | Nao (somente inventario) |
| S4DK900702 | R3TR | TABU | ZTB_POSSIBLE | ZCFG | Nao (somente inventario) |
| S4DK900702 | R3TR | TABU | ZTB_DISTINCT | ZCFG | Nao (somente inventario) |
#### Resumo Seguro de Chaves (E071K)
| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |
|---|---|---|---|---|---|---|---|---|
| R3TR | TABU | ZTB_CONFIRMED | 1 | 0 | 0 | 0 | A1B2C3D4E5F6 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZTB_POSSIBLE | 1 | 0 | 0 | 0 | 999999999999 | Chaves exatas (fingerprints SHA-256/12) |
| R3TR | TABU | ZTB_DISTINCT | 1 | 0 | 0 | 0 | 222222222222 | Chaves exatas (fingerprints SHA-256/12) |
## Visao da Janela
### Historico de Importacoes
"""
        analysis = analyze_dependencies(parse_export(tabu_md))
        by_obj = {ov["object"]: ov["classification"] for ov in analysis["tabu_overlaps"]}
        self.assertEqual(by_obj["R3TR TABU ZTB_CONFIRMED"], "Sobreposicao confirmada")
        self.assertEqual(by_obj["R3TR TABU ZTB_POSSIBLE"], "Sobreposicao possivel")
        self.assertEqual(by_obj["R3TR TABU ZTB_DISTINCT"], "Chaves distintas")
        md_out = format_markdown(analysis)
        self.assertIn("Sobreposicao confirmada", md_out)
        self.assertIn("Sobreposicao possivel", md_out)
        self.assertIn("Chaves distintas", md_out)

    def test_p0_external_history_scope_and_toc_grouping(self) -> None:
        ext_md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK900801
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900801 | R3TR | PROG | ZPROG_EXT | ZTEST | Sim |
## Visao da Janela
### Ocorrencias em Outras Requests Fora do Lote
- **Escopo do historico externo**: Ultimos 90 dia(s), ate 10 detalhe(s)/objeto (modificaveis sempre preservados). Total bruto: 15, filtrados por data: 8, omitidos por limite/objeto: 2, Transportes de Copia agrupados: 4, exibidos: 1.

| Objeto | Request Externa | Tipo | Pai | Status Pai | Status | Usuario | Data | Descricao |
|---|---|---|---|---|---|---|---|---|
| R3TR PROG ZPROG_EXT | S4DK900799 | K (Workbench) | | | D (Modificavel) | DEV_A | 2026-12-20 | Ajuste aberto |

**Transportes de Copia (T) agrupados:**

| Objeto | Qtde ToC | Request Mais Recente | Data Mais Recente | Usuario |
|---|---|---|---|---|
| R3TR PROG ZPROG_EXT | 4 | S4DK900795 | 2026-12-18 | DEV_A |
### Historico de Importacoes
"""
        analysis = analyze_dependencies(parse_export(ext_md))
        self.assertIn("Ultimos 90 dia(s)", analysis["external_scope_note"])
        self.assertEqual(len(analysis["external_toc_groups"]), 1)
        self.assertEqual(analysis["external_toc_groups"][0]["toc_count"], 4)
        md_out = format_markdown(analysis)
        self.assertIn("ToC agrupados", md_out)

    def test_p1_params_base_quality_and_independence_caveat(self) -> None:
        p1_md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK900901
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900901 | LIMU | FUNC | Z_FM_CALC_TAX | ZSD | Sim |
#### Objetos e Diffs
##### LIMU FUNC `FUNC Z_FM_CALC_TAX` (FUNC: `LZSDU01`)
- **Chave VRSD**: `Z_FM_CALC_TAX`
- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00001 (req S4DK900850, 2026-12-01)
- **Versao analisada (depois)**: VRSD versno 00002 (req S4DK900901, 2026-12-27)
- **Qualidade da base**: Ressalva (base VRSD originada em Transporte de Copia - T; confirmar estado no destino)
```diff
@@ -1,+1 @@
+ SELECT SINGLE low FROM tvarvc INTO lv_val WHERE name = 'ZTAX_RATE'.
+ GET PARAMETER ID 'BUK' FIELD lv_bukrs.
+ SELECT SINGLE rate FROM zsd_tax_param INTO lv_rate.
```
## Visao da Janela
### Historico de Importacoes
"""
        val = validate_markdown(p1_md)
        self.assertTrue(val["valid"])
        self.assertEqual(val["stats"]["toc_base_warnings"], 1)

        analysis = analyze_dependencies(parse_export(p1_md))
        self.assertEqual(analysis["base_quality_summary"]["toc_base"], 1)
        param_kinds = {p["param_kind"] for p in analysis["parameterization_refs"]}
        self.assertTrue({"TVARVC", "TVARV_SQL_NAME", "PARAMETER_ID", "TABELA_PARAM"}.issubset(param_kinds))
        self.assertIn("NAO comprova independencia", analysis["independence_caveat"])

        md_out = format_markdown(analysis)
        self.assertIn("nao comprova independencia", md_out)
        self.assertIn("NAO comprova importacao no destino", md_out)
        self.assertIn("Transporte de Copia (T)", md_out)

    def test_p1_sap_icon_email_false_positive_reduction(self) -> None:
        icon_only = (
            SCHEMA_V2_SYNTHETIC
            + "\n* @08@ status@0A@ok.de @S_OK@ icon@01\\QTooltip@foo.bar\n"
        )
        val_icons = validate_markdown(icon_only)
        icon_emails = [a for a in val_icons["security_alerts"] if a["type"] == "email"]
        self.assertEqual(icon_emails, [])

        mixed = SCHEMA_V2_SYNTHETIC + "\n* @08@ contato valido: real.user@example.com\n"
        val_mixed = validate_markdown(mixed)
        mixed_emails = [a for a in val_mixed["security_alerts"] if a["type"] == "email"]
        self.assertEqual(len(mixed_emails), 1)

    def test_p2_compare_target_ddic_field_by_field(self) -> None:
        src_md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
- **Sistema de origem**: S4D (Mandante 100)
- **Data da extracao**: 2026-12-27 18:00:00
## Requests e Inventario
### Request S4DK900950
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK900950 | R3TR | TABL | ZST_DOC_CTX | ZSD | DDIC (metadados) |
| S4DK900950 | R3TR | PROG | ZSD_NEW_ONLY | ZSD | Sim |
#### Objetos e Diffs
##### R3TR TABL `ZST_DOC_CTX` (R3TR TABL: `ZST_DOC_CTX`)
- **Status da comparacao**: DDIC enriquecido (metadados ativos)
- **Limites / Observacoes**: Lista de campos DDIC truncada em 80 campos.
| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |
|---|---|---|---|---|---|---|---|
| 0001 | MANDT | X | MANDT | CLNT | 000003 | 000000 | Mandante |
| 0002 | DOC_ID | X | CHAR20 | CHAR | 000020 | 000000 | ID |
| 0003 | NEW_FLAG | | FLAG | CHAR | 000001 | 000000 | Novo |
## Visao da Janela
"""
        tgt_md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
- **Sistema de origem**: S4Q (Mandante 200)
- **Data da extracao**: 2026-12-26 10:00:00
## Requests e Inventario
### Request S4QK900100
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4QK900100 | R3TR | TABL | ZST_DOC_CTX | ZSD | DDIC (metadados) |
#### Objetos e Diffs
##### R3TR TABL `ZST_DOC_CTX` (R3TR TABL: `ZST_DOC_CTX`)
- **Status da comparacao**: DDIC enriquecido (metadados ativos)
| Pos | Campo | Chave | Elemento de Dados | Tipo | Tam | Dec | Descricao |
|---|---|---|---|---|---|---|---|
| 0001 | MANDT | X | MANDT | CLNT | 000003 | 000000 | Mandante |
| 0002 | DOC_ID | X | CHAR10 | CHAR | 000010 | 000000 | ID |
| 0003 | OLD_FLAG | | FLAG | CHAR | 000001 | 000000 | Antigo |
## Visao da Janela
"""
        src_p = parse_export(src_md)
        tgt_p = parse_export(tgt_md)
        cmp_res = compare_with_target(src_p, tgt_p)
        self.assertEqual(cmp_res["objects_in_both"], ["R3TR TABL ZST_DOC_CTX"])
        self.assertEqual(cmp_res["objects_only_in_source"], ["R3TR PROG ZSD_NEW_ONLY"])
        dd = cmp_res["ddic_field_diffs"][0]
        self.assertEqual(dd["added_fields"], ["NEW_FLAG"])
        self.assertEqual(dd["removed_fields"], ["OLD_FLAG"])
        self.assertEqual(dd["unchanged_fields_count"], 1)
        self.assertEqual(dd["modified_fields"][0]["field"], "DOC_ID")
        self.assertTrue(dd["source_truncated"])
        self.assertTrue(any("truncados" in lim for lim in cmp_res["coverage_limitations"]))

        md_out = format_markdown(analyze_dependencies(src_p, target_comparison=cmp_res))
        self.assertIn("Comparacao Opcional com Export do Destino", md_out)
        self.assertIn("DDIC Campo a Campo", md_out)
        self.assertIn("Limitacoes de Cobertura da Comparacao", md_out)

    def test_p0_released_target_and_divergence(self) -> None:
        md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
- **Sistema de destino**: /RELEASED/
- **Origem do destino**: E070-TARSYSTEM
## Requests e Inventario
### Request S4DK901001
- **Destino configurado**: /RELEASED/
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK901001 | R3TR | PROG | ZPROG_A | ZTEST | Sim |
### Request S4DK901002
- **Destino configurado**: S4Q
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK901002 | R3TR | PROG | ZPROG_B | ZTEST | Sim |
## Visao da Janela
"""
        val = validate_markdown(md)
        self.assertTrue(any("/RELEASED/" in w for w in val["warnings"]))
        self.assertTrue(any("divergentes" in w.lower() for w in val["warnings"]))

        analysis = analyze_dependencies(parse_export(md))
        ti = analysis["target_analysis"]
        self.assertTrue(ti["indeterminate"])
        self.assertTrue(ti["divergent"])
        self.assertEqual(ti["per_request"]["S4DK901001"]["technical_value"], "/RELEASED/")
        self.assertTrue(ti["per_request"]["S4DK901001"]["indeterminate"])
        self.assertEqual(analysis["order_status"], "indeterminada_sem_evidencia")
        self.assertEqual(analysis["suggested_partial_order"], [])

    def test_p0_param_multiline_constants_and_abap_fixes(self) -> None:
        md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK901101
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK901101 | R3TR | PROG | ZPROG_PARAM | ZTEST | Sim |
#### Objetos e Diffs
##### R3TR PROG `ZPROG_PARAM` (REPS: `ZPROG_PARAM`)
- **Status da comparacao**: Comparado
```diff
@@ -1,+1 @@
+ CONSTANTS lc_flag TYPE arbcig_tvarv-name
+   VALUE 'Z_ARIBA_FLAG'.
+ SELECT SINGLE low FROM tvarv
+   INTO lv_low
+   WHERE name = 'Z_LEGACY_VAR'.
```
## Visao da Janela
"""
        analysis = analyze_dependencies(parse_export(md))
        prefs = {(p["param_kind"], p["param_name"]) for p in analysis["parameterization_refs"]}
        self.assertIn(("TVARV_CONST", "Z_ARIBA_FLAG"), prefs)
        self.assertIn(("TVARV_SQL_NAME", "TVARV:Z_LEGACY_VAR"), prefs)
        self.assertIn(("TVARVC", "TVARV"), prefs)

        abap_src = (ROOT / "abap" / "Z_TRANSPORT_AI_REVIEWER.abap").read_text(encoding="utf-8")
        self.assertIn("cl_oo_classname_service=>get_method_include", abap_src)
        self.assertIn("cl_oo_classname_service=>get_method_by_include", abap_src)
        self.assertIn("format_method_index_3", abap_src)
        self.assertIn("decode_method_index_3", abap_src)
        self.assertIn("ARBCIG_TVARV-NAME", abap_src)
        self.assertIn("/RELEASED/", abap_src)
        self.assertIn("nao presumir inatividade ou falha", abap_src)

    def test_p1_destructive_auth_rename_and_e071k_precision(self) -> None:
        md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
## Requests e Inventario
### Request S4DK901201
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK901201 | R3TR | PROG | ZSD_CALC_OLD | ZSD | Sim |
| S4DK901201 | R3TR | PROG | ZSD_CALC_NEW | ZSD | Sim |
| S4DK901201 | R3TR | SUSO | Z_AUTH_DOC | ZSD | Nao (somente inventario) |
| S4DK901201 | R3TR | TABU | ZTB_CFG_WILDCARD | ZSD | Nao (somente inventario) |
#### Resumo Seguro de Chaves (E071K)
| PGMID | OBJECT | OBJ_NAME | Registros E071K | Genericas (*) | Ausentes | Nao interpretaveis | Fingerprints (SHA-256/12) | Status chaves |
|---|---|---|---|---|---|---|---|---|
| R3TR | TABU | ZTB_CFG_WILDCARD | 2 | 2 | 0 | 0 | | Chaves genericas/ausentes/nao interpretaveis (total=1, prefixo=1, meio=0; cautela) |
#### Objetos e Diffs
##### R3TR PROG `ZSD_CALC_OLD` (REPS: `ZSD_CALC_OLD`)
- **Status da comparacao**: Excluido
##### R3TR PROG `ZSD_CALC_NEW` (REPS: `ZSD_CALC_NEW`)
- **Status da comparacao**: Comparado
```diff
@@ -1,+1 @@
- DELETE FROM zsd_removed_only.
* DELETE FROM zsd_comment_only.
+ DELETE FROM zsd_billing_log.
+ AUTHORITY-CHECK OBJECT 'Z_AUTH_DOC' ID 'ACTVT' FIELD '02'.
+ WRITE 'ok'.
```
##### R3TR PROG `ZSD_CALC_NEW_V2` (REPS: `ZSD_CALC_NEW_V2`)
- **Status da comparacao**: Novo objeto (comprovado)
```abap
REPORT zsd_calc_new_v2.
```
## Visao da Janela
"""
        analysis = analyze_dependencies(parse_export(md))
        destr = analysis["destructive_ops"]
        self.assertEqual(len(destr), 1)
        self.assertEqual(destr[0]["kind"], "DELETE_FROM_DB")
        self.assertEqual(destr[0]["severity"], "Critica")

        auths = analysis["authorization_findings"]
        self.assertTrue(any(a["kind"] == "OBJETO_AUTORIZACAO_INVENTARIO" for a in auths))
        code_auth = next(a for a in auths if a["kind"] == "AUTHORITY_CHECK_CODE")
        self.assertFalse(code_auth["subrc_checked"])

        renames = analysis["possible_renames"]
        self.assertTrue(any(r["old_name"] == "ZSD_CALC_OLD" for r in renames))

        e071k = analysis["e071k_summaries"][0]
        self.assertEqual(e071k["wildcard_full_cnt"], 1)
        self.assertEqual(e071k["wildcard_prefix_cnt"], 1)
        self.assertEqual(e071k["key_precision"], "generica_total")
        self.assertIn("per_request_coverage", analysis)
        self.assertIn("S4DK901201", analysis["risk_assessment"]["per_request"])

    def test_p0_p2_preprocess_cli_matrix_containment_and_safe_html(self) -> None:
        md = """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
- **Sistema de origem**: S4D (Mandante 100)
- **Sistema de destino**: /RELEASED/
- **Origem do destino**: E070-TARSYSTEM
## Requests e Inventario
### Request S4DK902001
- **Descricao**: <script>alert(1)</script>
- **Destino configurado**: /RELEASED/
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK902001 | R3TR | PROG | ZOBJ_SHARED | ZTEST | Sim |
### Request S4DK902002
- **Descricao**: =CMD|' /C calc'!A0
- **Destino configurado**: S4Q
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK902002 | R3TR | PROG | ZOBJ_SHARED | ZTEST | Sim |
| S4DK902002 | R3TR | PROG | ZOBJ_EXTRA | ZTEST | Sim |
## Visao da Janela
### Ocorrencias em Outras Requests Fora do Lote
| Objeto | Request Externa | Tipo | Pai | Status Pai | Status | Usuario | Data | Descricao |
|---|---|---|---|---|---|---|---|---|
| R3TR PROG ZOBJ_SHARED | S4DK901999 | K (Workbench) | | | R (Liberada) | DEV_X | 2026-12-01 | Historico externo grande |
"""
        self.assertEqual(sanitize_filename("CON.md"), "_CON.md")
        self.assertNotIn("..", sanitize_filename("../../CON<script>.md"))
        self.assertNotIn("<", sanitize_filename("../../CON<script>.md"))
        self.assertTrue(sanitize_csv_cell("=SUM(A1)").startswith("'="))

        with tempfile.TemporaryDirectory() as tmp:
            tmp_path = Path(tmp)
            in_file = tmp_path / "export.md"
            in_file.write_text(md, encoding="utf-8")
            out_root = tmp_path / "output"

            res = preprocess_file(in_file, out_root, window_name="../janela<xss>")
            win_dir = Path(res["output_dir"])
            self.assertTrue(win_dir.resolve().is_relative_to(out_root.resolve()))

            for name in (
                "resumo.md",
                "cobertura.json",
                "dependencias.json",
                "conflitos-e-riscos.json",
                "matriz-sobreposicao.csv",
                "historico-externo.json",
                "relatorio.html",
            ):
                self.assertTrue((win_dir / name).is_file(), f"Ausente: {name}")

            self.assertTrue((win_dir / "requests" / "S4DK902001.md").is_file())
            self.assertTrue((win_dir / "requests" / "S4DK902002.md").is_file())

            resumo_txt = (win_dir / "resumo.md").read_text(encoding="utf-8")
            self.assertIn("historico-externo.json", resumo_txt)
            self.assertIn("A_contida_em_B", resumo_txt)

            csv_txt = (win_dir / "matriz-sobreposicao.csv").read_text(encoding="utf-8")
            self.assertIn("A_contida_em_B", csv_txt)
            self.assertIn("100.0", csv_txt)
            self.assertIn("50.0", csv_txt)

            html_txt = (win_dir / "relatorio.html").read_text(encoding="utf-8")
            self.assertIn("Content-Security-Policy", html_txt)
            self.assertNotIn("<script>alert(1)</script>", html_txt)
            self.assertIn("dep-graph", html_txt)

            ext_json = json.loads((win_dir / "historico-externo.json").read_text(encoding="utf-8"))
            self.assertEqual(ext_json["external_occurrences_count"], 1)

    def test_r3tr_clas_cm00a_to_cm00k_regression(self) -> None:
        abap_src = (ROOT / "abap" / "Z_TRANSPORT_AI_REVIEWER.abap").read_text(encoding="utf-8")

        # Contratos e preservacao de resolucao em LIMU METH e R3TR CLAS
        self.assertIn("cl_oo_classname_service=>get_method_include", abap_src)
        self.assertIn("cl_oo_classname_service=>get_method_by_include", abap_src)
        self.assertIn("ev_resolved = ev_resolved", abap_src)
        self.assertIn("ev_note     = ev_note", abap_src)
        self.assertIn("ev_resolved = lv_cls_inc_r", abap_src)
        self.assertIn("ev_note     = lv_cls_inc_n", abap_src)
        self.assertIn("iv_inc_resolved = lv_cls_inc_r", abap_src)
        self.assertIn("iv_res_note     = lv_cls_inc_n", abap_src)
        # Garante que includes CMxxx existentes nao sejam descartados por filtro de "Sem diferencas"
        self.assertIn("IF lv_suffix = 'CM'", abap_src)
        self.assertIn("OR lv_cls_inc_r = abap_false", abap_src)
        # Garante limpeza de estado por iteracao no loop R3TR CLAS
        self.assertIn("lv_cls_inc_r = abap_true.", abap_src)
        self.assertIn("CLEAR: lv_vrs_name, lv_alt_name, lv_semantic, lv_mtdname, lv_cls_inc_n.", abap_src)
        # Garante deduplicacao mantendo identidade do include (unit_name)
        self.assertIn("ls_diff-unit_name", abap_src)

        # Export sintetico com CM001, CM009 e CM00A..CM00K (resolvidos, sem diferenca e sem resolucao)
        cls_pad = "ZCL_SYNTH_ALPHA".ljust(30, "=")
        cls_sp = "ZCL_SYNTH_ALPHA".ljust(30, " ")
        unit_blocks: list[str] = []

        unit_blocks.append(
            f"""##### R3TR CLAS `ZCL_SYNTH_ALPHA=>METH_001` (METH: `{cls_pad}CM001`)
- **Chave VRSD**: `{cls_sp}METH_001`
- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00001 (req S4DK900100, 2026-12-01)
- **Versao analisada (depois)**: VRSD versno 00002 (req S4DK903001, 2026-12-27)
```diff
@@ -1,+1 @@
+ lv_ok = abap_true.
```"""
        )
        unit_blocks.append(
            f"""##### R3TR CLAS `ZCL_SYNTH_ALPHA=>METH_009` (METH: `{cls_pad}CM009`)
- **Chave VRSD**: `{cls_sp}METH_009`
- **Status da comparacao**: Sem diferencas
- **Versao anterior (antes)**: VRSD versno 00001 (req S4DK900100, 2026-12-01)
- **Versao analisada (depois)**: Versao ativa atual em S4D (REPOSRC; pode incluir alteracoes posteriores)"""
        )

        alpha_suffixes = [f"CM00{ch}" for ch in "ABCDEFGHIJK"]
        for idx, suf in enumerate(alpha_suffixes):
            inc = f"{cls_pad}{suf}"
            if idx < 6:
                # 6 alfanumericos resolvidos (mistura de Comparado e Sem diferencas)
                mtd = f"METH_{suf}"
                status = "Comparado" if idx % 2 == 0 else "Sem diferencas"
                extra = "\n```diff\n@@ -1,+1 @@\n+ rv_val = 1.\n```" if idx % 2 == 0 else ""
                unit_blocks.append(
                    f"""##### R3TR CLAS `ZCL_SYNTH_ALPHA=>{mtd}` (METH: `{inc}`)
- **Chave VRSD**: `{cls_sp}{mtd}`
- **Status da comparacao**: {status}
- **Versao anterior (antes)**: VRSD versno 00001 (req S4DK900100, 2026-12-01)
- **Versao analisada (depois)**: VRSD versno 00002 (req S4DK903001, 2026-12-27){extra}"""
                )
            elif idx < 10:
                # Sem resolucao semantica, mas include ativo em REPOSRC -> contexto sem versao inventada
                unit_blocks.append(
                    f"""##### R3TR CLAS `{inc}` (METH: `{inc}`)
- **Chave VRSD**: `{inc}`
- **Status da comparacao**: Sem base anterior (contexto ativo)
- **Versao anterior (antes)**: Nenhuma versao anterior encontrada no VRSD
- **Versao analisada (depois)**: Versao ativa atual em S4D (REPOSRC; pode incluir alteracoes posteriores)
- **Limites / Observacoes**: Codigo ativo exportado como contexto (sem prefixo +) por ausencia de versao base no VRSD. Include CMxxx nao resolvido via CL_OO_CLASSNAME_SERVICE/TMDIR (nao presumir inatividade ou falha; confirmar na SE24/ADT).
```abap
METHOD unknown_{suf.lower()}.
ENDMETHOD.
```"""
                )
            else:
                # CM00K sem resolucao e sem leitura ativa -> Inconclusiva (nao Inativo / Ausente)
                unit_blocks.append(
                    f"""##### R3TR CLAS `{inc}` (METH: `{inc}`)
- **Chave VRSD**: `{inc}`
- **Status da comparacao**: Inconclusiva
- **Versao anterior (antes)**: Indisponivel
- **Versao analisada (depois)**: Resolucao do include CMxxx indisponivel (nao presumir inatividade ou falha)
- **Limites / Observacoes**: Include CMxxx nao resolvido via CL_OO_CLASSNAME_SERVICE/TMDIR (nao presumir inatividade ou falha; confirmar na SE24/ADT)."""
                )

        # Inclui tambem 6 LIMU METH alfanumericos resolvidos para garantir nao regressao
        limu_blocks = [
            f"""##### LIMU METH `ZCL_OTHER=>ALPHA_{ch}` (METH: `{"ZCL_OTHER".ljust(30, "=")}CM00{ch}`)
- **Chave VRSD**: `{"ZCL_OTHER".ljust(30, " ")}ALPHA_{ch}`
- **Status da comparacao**: Comparado
- **Versao anterior (antes)**: VRSD versno 00001 (req S4DK900100, 2026-12-01)
- **Versao analisada (depois)**: VRSD versno 00002 (req S4DK903001, 2026-12-27)"""
            for ch in "ABCDEF"
        ]

        synthetic_md = (
            """# Exportacao de Transportes SAP para Revisao
## Cabecalho do Lote
- **Versao do schema**: 2.0
- **Sistema de origem**: S4D (Mandante 100)
## Requests e Inventario
### Request S4DK903001
#### Inventario de Objetos
| Task/Req | PGMID | OBJECT | OBJ_NAME | Pacote | Suporte |
|---|---|---|---|---|---|
| S4DK903001 | R3TR | CLAS | ZCL_SYNTH_ALPHA | ZTEST | Sim |
#### Objetos e Diffs
"""
            + "\n\n".join(unit_blocks + limu_blocks)
            + "\n## Visao da Janela\n"
        )

        val = validate_markdown(synthetic_md)
        self.assertTrue(val["valid"])
        self.assertEqual(val["stats"]["no_base_context"], 4)
        self.assertEqual(val["stats"]["inconclusive_diffs"], 1)

        parsed = parse_export(synthetic_md)
        units = parsed["requests"]["S4DK903001"]["units"]
        # 2 numericos + 11 alfanumericos (CM00A..CM00K) + 6 LIMU METH alfanumericos = 19
        self.assertEqual(len(units), 19)
        unit_headers = " ".join(u["header"] for u in units)
        for suf in ["CM001", "CM009", *alpha_suffixes]:
            self.assertIn(f"{cls_pad}{suf}", unit_headers, f"Include ausente: {suf}")


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(TestTransportScripts)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(0 if result.wasSuccessful() else 1)
