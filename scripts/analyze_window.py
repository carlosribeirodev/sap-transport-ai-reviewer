#!/usr/bin/env python3
"""Cruza inventario, dependencias, sobreposicoes, historico e ordem de janela (schema 1.0 e 2.0)."""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict, deque
from pathlib import Path

from review_helpers import (
    analyze_authorizations,
    analyze_targets,
    assess_risks,
    compute_pairwise_matrix,
    compute_per_request_coverage,
    detect_destructive_ops,
    detect_param_refs_enhanced,
    detect_possible_renames,
    enrich_e071k_summary,
)

HEADER_KEYS = {
    "Versao do schema",
    "Data da extracao",
    "Sistema de origem",
    "Sistema de destino",
    "Origem do destino",
    "Nivel de exportacao",
    "Limite de linhas por diff",
    "Pseudonimizacao aplicada",
    "Deteccao de segredos pre-download",
    "Sequencia prevista informada",
}


def parse_export(text: str) -> dict:
    """Extrai estrutura do Markdown gerado pelo Z_TRANSPORT_AI_REVIEWER (v1 legado e v2)."""
    header: dict[str, str] = {}
    coverage_raw: dict[str, str] = {}
    planned_sequence: list[str] = []

    in_coverage = False
    for line in text.splitlines():
        stripped = line.strip()
        if stripped == "### Resumo de Cobertura":
            in_coverage = True
            continue
        if in_coverage and stripped.startswith("#"):
            in_coverage = False

        m = re.match(r"^- \*\*(.+?)\*\*:\s*(.+)$", stripped)
        if m:
            key, val = m.group(1), m.group(2).strip()
            if in_coverage:
                coverage_raw[key] = val
            elif key in HEADER_KEYS:
                header[key] = val

    if "Versao do schema" not in header:
        header["Versao do schema"] = "1.0 (legado)"

    if "Sequencia prevista informada" in header:
        planned_sequence = [
            item.strip()
            for item in header["Sequencia prevista informada"].split(",")
            if item.strip()
        ]

    requests: dict[str, dict] = {}
    current_req: str | None = None
    in_inventory = False
    in_corr = False
    in_e071k = False
    in_ext_table = False
    in_ext_toc = False
    in_dep_table = False
    in_param_table = False
    in_import_table = False
    in_quality = False
    in_vrsd_hist = False
    in_ddic_table = False
    in_diff = False
    in_abap_ctx = False
    current_unit: dict | None = None

    corr_entries: list[dict] = []
    e071k_summaries: list[dict] = []
    shared_objects: list[dict] = []
    external_occurrences: list[dict] = []
    external_toc_groups: list[dict] = []
    external_scope_note: str = ""
    explicit_deps: list[dict] = []
    exported_param_refs: list[dict] = []
    source_status_e070: list[dict] = []
    quality_notes: list[str] = []

    # Chave de deduplicacao de inventario: (req, pgmid, object, obj_name)
    inv_index: dict[tuple[str, str, str, str], dict] = {}

    for line in text.splitlines():
        req_m = re.match(r"^###\s+Request\s+([A-Z0-9_]+)", line)
        if req_m:
            current_req = req_m.group(1)
            requests[current_req] = {
                "trkorr": current_req,
                "description": "",
                "type": "",
                "status": "",
                "owner": "",
                "target": "",
                "objects": [],
                "units": [],
                "added_lines": [],
            }
            in_inventory = False
            in_corr = False
            in_e071k = False
            in_ext_table = False
            in_ext_toc = False
            in_dep_table = False
            in_param_table = False
            in_import_table = False
            in_quality = False
            in_vrsd_hist = False
            in_ddic_table = False
            in_diff = False
            in_abap_ctx = False
            current_unit = None
            continue

        if line.startswith("## Visao da Janela"):
            current_req = None
            in_inventory = False
            in_corr = False
            in_e071k = False
            in_diff = False
            in_abap_ctx = False
            in_vrsd_hist = False
            in_ddic_table = False
            current_unit = None
            continue

        if current_req:
            if line.startswith("- **Descricao**:"):
                requests[current_req]["description"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Tipo**:"):
                requests[current_req]["type"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Status**:"):
                requests[current_req]["status"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Responsavel**:"):
                requests[current_req]["owner"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Destino configurado**:"):
                requests[current_req]["target"] = line.split(":", 1)[1].strip()
            elif line.startswith("#### Inventario de Objetos"):
                in_inventory = True
                in_corr = False
                in_e071k = False
                continue
            elif line.startswith("#### Registros de Controle"):
                in_corr = True
                in_inventory = False
                in_e071k = False
                continue
            elif line.startswith("#### Resumo Seguro de Chaves"):
                in_e071k = True
                in_inventory = False
                in_corr = False
                continue
            elif line.startswith("#### ") or line.startswith("### "):
                in_inventory = False
                in_corr = False
                in_e071k = False
                in_vrsd_hist = False
                in_ddic_table = False

            if in_inventory and line.startswith("|") and not line.startswith("| Task/Req") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 6:
                    tasks_list = [t.strip() for t in parts[0].split(",") if t.strip()]
                    pgmid, obj_type, obj_name, devclass, support = (
                        parts[1],
                        parts[2],
                        parts[3],
                        parts[4],
                        parts[5],
                    )
                    # Separa CORR mesmo em exports legados
                    if pgmid == "CORR":
                        corr_entries.append(
                            {
                                "parent_req": current_req,
                                "task": parts[0],
                                "pgmid": pgmid,
                                "object": obj_type,
                                "obj_name": obj_name,
                            }
                        )
                        continue
                    key = (current_req, pgmid, obj_type, obj_name)
                    if key in inv_index:
                        existing = inv_index[key]
                        for t in tasks_list:
                            if t not in existing["tasks"]:
                                existing["tasks"].append(t)
                        existing["task"] = ", ".join(existing["tasks"])
                    else:
                        entry = {
                            "task": ", ".join(tasks_list),
                            "tasks": tasks_list,
                            "pgmid": pgmid,
                            "object": obj_type,
                            "obj_name": obj_name,
                            "devclass": devclass,
                            "support": support,
                            "diff_supported": support.lower() == "sim",
                            "ddic_enriched": "ddic" in support.lower(),
                        }
                        inv_index[key] = entry
                        requests[current_req]["objects"].append(entry)

            if in_corr and line.startswith("|") and not line.startswith("| Task/Req") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 4:
                    corr_entries.append(
                        {
                            "parent_req": current_req,
                            "task": parts[0],
                            "pgmid": parts[1],
                            "object": parts[2],
                            "obj_name": parts[3],
                            "objfunc": parts[4] if len(parts) >= 5 else "",
                        }
                    )

            if in_e071k and line.startswith("|") and not line.startswith("| PGMID") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 9:
                    fp_raw = parts[7]
                    fp_truncated = "omitido" in fp_raw.lower()
                    fp_clean = re.sub(r"\(\+\d+\s+omitido\(s\)\)", "", fp_raw)
                    fps = [f.strip().upper() for f in fp_clean.split(",") if f.strip()]
                    e071k_summaries.append(
                        {
                            "parent_req": current_req,
                            "pgmid": parts[0],
                            "object": parts[1],
                            "obj_name": parts[2],
                            "total_rows": int(parts[3]) if parts[3].isdigit() else 0,
                            "generic_cnt": int(parts[4]) if parts[4].isdigit() else 0,
                            "missing_cnt": int(parts[5]) if parts[5].isdigit() else 0,
                            "uninterp_cnt": int(parts[6]) if parts[6].isdigit() else 0,
                            "fingerprints": fps,
                            "fp_truncated": fp_truncated,
                            "key_status": parts[8],
                        }
                    )

            diff_hdr = re.match(r"^#####\s+(.+)$", line)
            if diff_hdr:
                current_unit = {
                    "header": diff_hdr.group(1),
                    "status": "",
                    "vrs_key": "",
                    "before": "",
                    "after": "",
                    "base_quality": "",
                    "limit_note": "",
                    "vrsd_history": [],
                    "ddic_fields": [],
                    "ddic_truncated": False,
                    "has_context_block": False,
                    "_body": [],
                }
                requests[current_req]["units"].append(current_unit)
                in_vrsd_hist = False
                in_ddic_table = False
                in_diff = False
                in_abap_ctx = False
            elif current_unit is not None and not in_diff and not in_abap_ctx:
                if line.startswith("- **Status da comparacao**:"):
                    current_unit["status"] = line.split(":", 1)[1].strip()
                elif line.startswith("- **Chave VRSD**:"):
                    current_unit["vrs_key"] = line.split(":", 1)[1].strip().strip("`")
                elif line.startswith("- **Versao anterior (antes)**:"):
                    current_unit["before"] = line.split(":", 1)[1].strip()
                elif line.startswith("- **Versao analisada (depois)**:"):
                    current_unit["after"] = line.split(":", 1)[1].strip()
                elif line.startswith("- **Qualidade da base**:"):
                    current_unit["base_quality"] = line.split(":", 1)[1].strip()
                elif line.startswith("- **Limites / Observacoes**:"):
                    note = line.split(":", 1)[1].strip()
                    current_unit["limit_note"] = note
                    if "Lista de campos DDIC truncada" in note:
                        current_unit["ddic_truncated"] = True
                elif line.strip() == "**Historico VRSD recente:**":
                    in_vrsd_hist = True
                    in_ddic_table = False
                elif line.startswith("| Pos | Campo | Chave |"):
                    in_ddic_table = True
                    in_vrsd_hist = False
                elif in_ddic_table and line.startswith("|") and not line.startswith("|---"):
                    parts = [p.strip() for p in line.strip("|").split("|")]
                    if len(parts) >= 8:
                        current_unit["ddic_fields"].append(
                            {
                                "pos": parts[0],
                                "fieldname": parts[1],
                                "key": parts[2],
                                "rollname": parts[3],
                                "datatype": parts[4],
                                "leng": parts[5],
                                "decimals": parts[6],
                                "desc": parts[7],
                            }
                        )
                elif in_ddic_table and not line.startswith("|") and line.strip():
                    in_ddic_table = False
                elif in_vrsd_hist and line.startswith("|") and not line.startswith("| Versao") and not line.startswith("|---"):
                    parts = [p.strip() for p in line.strip("|").split("|")]
                    if len(parts) >= 5:
                        current_unit["vrsd_history"].append(
                            {
                                "versno": parts[0],
                                "request": parts[1],
                                "author": parts[2],
                                "date": parts[3],
                                "time": parts[4],
                            }
                        )
                elif in_vrsd_hist and not line.startswith("|") and line.strip():
                    in_vrsd_hist = False

            if line.strip() == "```diff":
                in_diff = True
                in_abap_ctx = False
                in_vrsd_hist = False
            elif line.strip() == "```abap":
                in_abap_ctx = True
                in_diff = False
                in_vrsd_hist = False
                if current_unit is not None:
                    current_unit["has_context_block"] = True
            elif line.strip() == "```" and (in_diff or in_abap_ctx):
                in_diff = False
                in_abap_ctx = False
            elif (in_diff or in_abap_ctx) and current_unit is not None:
                current_unit["_body"].append(line)
        else:
            if line.startswith("### Objetos em Comum"):
                in_ext_table = False
                in_ext_toc = False
                in_dep_table = False
                in_param_table = False
                in_import_table = False
                in_quality = False
                continue
            elif line.startswith("### Ocorrencias em Outras Requests"):
                in_ext_table = True
                in_ext_toc = False
                in_dep_table = False
                in_param_table = False
                in_import_table = False
                in_quality = False
                continue
            elif line.startswith("### Referencias de Dependencia"):
                in_ext_table = False
                in_ext_toc = False
                in_dep_table = True
                in_param_table = False
                in_import_table = False
                in_quality = False
                continue
            elif line.startswith("### Possiveis Parametrizacoes"):
                in_ext_table = False
                in_ext_toc = False
                in_dep_table = False
                in_param_table = True
                in_import_table = False
                in_quality = False
                continue
            elif line.startswith("### Historico de Importacoes"):
                in_ext_table = False
                in_ext_toc = False
                in_dep_table = False
                in_param_table = False
                in_import_table = True
                in_quality = False
                continue
            elif line.startswith("### Qualidade"):
                in_ext_table = False
                in_ext_toc = False
                in_dep_table = False
                in_param_table = False
                in_import_table = False
                in_quality = True
                continue

            if in_ext_table and line.startswith("- **Escopo do historico externo**:"):
                external_scope_note = line.split(":", 1)[1].strip()
                continue
            if in_ext_table and line.strip() == "**Transportes de Copia (T) agrupados:**":
                in_ext_table = False
                in_ext_toc = True
                continue

            if in_ext_toc and line.startswith("|") and not line.startswith("| Objeto") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 5:
                    external_toc_groups.append(
                        {
                            "object": parts[0],
                            "toc_count": int(parts[1]) if parts[1].isdigit() else 0,
                            "latest_req": parts[2],
                            "latest_date": parts[3],
                            "latest_user": parts[4],
                        }
                    )

            if in_param_table and line.startswith("|") and not line.startswith("| Request") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 5:
                    exported_param_refs.append(
                        {
                            "source_req": parts[0],
                            "source_obj": parts[1],
                            "param_kind": parts[2],
                            "param_name": parts[3],
                            "evidence": parts[4],
                        }
                    )

            shared_m = re.match(r"^- `(.+?)`\s*->\s*Requests:\s*(.+)$", line.strip())
            if shared_m:
                shared_objects.append(
                    {
                        "object": shared_m.group(1).strip(),
                        "requests": [r.strip() for r in shared_m.group(2).split(",") if r.strip()],
                    }
                )

            if in_ext_table and line.startswith("|") and not line.startswith("| Objeto") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 9:
                    external_occurrences.append(
                        {
                            "object": parts[0],
                            "trkorr": parts[1],
                            "type": parts[2],
                            "parent_req": parts[3],
                            "parent_status": parts[4],
                            "status": parts[5],
                            "owner": parts[6],
                            "date": parts[7],
                            "description": parts[8],
                        }
                    )
                elif len(parts) >= 7:
                    external_occurrences.append(
                        {
                            "object": parts[0],
                            "trkorr": parts[1],
                            "type": "",
                            "parent_req": parts[2],
                            "parent_status": "",
                            "status": parts[3],
                            "owner": parts[4],
                            "date": parts[5],
                            "description": parts[6],
                        }
                    )

            if in_dep_table and line.startswith("|") and not line.startswith("| Request Origem") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 5:
                    explicit_deps.append(
                        {
                            "source_req": parts[0],
                            "source_obj": parts[1],
                            "target_obj": parts[2],
                            "evidence": parts[3],
                            "target_reqs": [r.strip() for r in parts[4].split(",") if r.strip()],
                        }
                    )

            if in_import_table and line.startswith("|") and not line.startswith("| Request") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 5:
                    source_status_e070.append(
                        {
                            "request": parts[0],
                            "status_e070": parts[1],
                            "target": parts[2],
                            "date": parts[3],
                            "time": parts[4],
                        }
                    )

            if in_quality and line.strip().startswith("- "):
                quality_notes.append(line.strip()[2:])

    # Exports legados repetem compara??es por task e prefixam contexto com "+".
    for request in requests.values():
        unique = {}
        for unit in request["units"]:
            body = tuple(unit.pop("_body"))
            key = (unit["header"], unit["vrs_key"], unit["before"], unit["after"],
                   unit["status"], body)
            if key in unique:
                continue
            unique[key] = unit
            if unit["status"].startswith(("Inconclusiva", "Sem base anterior")) or "Nenhuma versao anterior" in unit["before"]:
                unit["has_context_block"] = bool(body)
                continue
            for source in body:
                if unit["has_context_block"]:
                    if unit["status"] != "Novo objeto (comprovado)":
                        continue
                elif source.startswith("+"):
                    source = source[1:]
                else:
                    continue
                request["added_lines"].append((unit["header"], source.strip()))
        request["units"] = list(unique.values())

    return {
        "header": header,
        "coverage_raw": coverage_raw,
        "planned_sequence": planned_sequence,
        "requests": requests,
        "corr_entries": corr_entries,
        "e071k_summaries": e071k_summaries,
        "shared_objects": shared_objects,
        "external_occurrences": external_occurrences,
        "external_toc_groups": external_toc_groups,
        "external_scope_note": external_scope_note,
        "explicit_deps": explicit_deps,
        "exported_param_refs": exported_param_refs,
        "source_status_e070": source_status_e070,
        "import_history": [],
        "quality_notes": quality_notes,
    }


def load_local_evidence(evidence_path: Path) -> dict:
    """Carrega evidencias locais opcionais (JSON ou Markdown) de importacao e qualidade (ATC/SCI/Unit)."""
    if not evidence_path.is_file():
        raise FileNotFoundError(f"Arquivo de evidencia nao encontrado: {evidence_path}")

    raw = evidence_path.read_text(encoding="utf-8")
    if evidence_path.suffix.lower() == ".json":
        data = json.loads(raw)
        if not isinstance(data, dict):
            raise ValueError("Evidencia JSON deve ser um objeto na raiz.")
        return {
            "source_file": str(evidence_path),
            "import_history": data.get("import_history", []),
            "quality": data.get("quality", {}),
            "notes": data.get("notes", []),
        }
    return {
        "source_file": str(evidence_path),
        "import_history": [],
        "quality": {},
        "notes": [raw.strip()] if raw.strip() else [],
    }


PARAM_TABLE_RE = re.compile(
    r"\bFROM\s+([ZY][A-Z0-9_]*(?:PARAM|PARM|CFG|CONF|CUST|RULE|MAP|CTRL|SETT|CONST)[A-Z0-9_]*|T[0-9]{3}[A-Z0-9_]*)\b"
)
PARAM_ID_RE = re.compile(r"\bGET\s+PARAMETER\s+ID\s+'([^']+)'")


def classify_tabu_overlaps(parsed: dict, shared_objects: list[dict]) -> list[dict]:
    """Classifica sobreposicoes TABU/VDAT com base em resumos seguros E071K sem revelar chaves."""
    by_obj_req: dict[tuple[str, str], dict] = {}
    for entry in parsed.get("e071k_summaries", []):
        obj_key = f"{entry['pgmid']} {entry['object']} {entry['obj_name']}"
        by_obj_req[(obj_key, entry["parent_req"])] = entry

    results: list[dict] = []
    for sh in shared_objects:
        obj_key = sh["object"]
        parts = obj_key.split()
        if len(parts) < 3 or parts[1] not in {"TABU", "VDAT"}:
            continue
        reqs = sh["requests"]
        entries = [by_obj_req.get((obj_key, r)) for r in reqs]
        if any(e is None for e in entries):
            results.append(
                {
                    "object": obj_key,
                    "requests": reqs,
                    "classification": "Sobreposicao possivel",
                    "reason": "Resumo E071K ausente para uma ou mais requests.",
                }
            )
            continue

        # Compara fingerprints exatos entre pares de requests
        overlap_found = False
        for i in range(len(entries)):
            fps_i = set(entries[i]["fingerprints"])
            for j in range(i + 1, len(entries)):
                if fps_i & set(entries[j]["fingerprints"]):
                    overlap_found = True
                    break
            if overlap_found:
                break

        has_caution = any(
            e["generic_cnt"] > 0 or e["missing_cnt"] > 0 or e["uninterp_cnt"] > 0 or e["fp_truncated"]
            for e in entries
        )

        if overlap_found:
            classification = "Sobreposicao confirmada"
            reason = "Fingerprint SHA-256/12 de chave exata em comum entre requests (sem expor TABKEY)."
        elif has_caution:
            classification = "Sobreposicao possivel"
            reason = "Chave generica (*), ausente, nao interpretavel ou fingerprints truncados."
        else:
            classification = "Chaves distintas"
            reason = "Todas as chaves sao exatas, nao genericas e sem interseccao de fingerprints."

        results.append(
            {
                "object": obj_key,
                "requests": reqs,
                "classification": classification,
                "reason": reason,
            }
        )
    return results


def detect_param_refs(parsed: dict) -> list[dict]:
    """Combina possiveis parametrizacoes exportadas pelo ABAP com deteccao multilinha nos diffs."""
    return detect_param_refs_enhanced(parsed)


def summarize_base_quality(parsed: dict) -> dict[str, int]:
    """Resume qualidade e proveniencia das bases de comparacao (incluindo ToC)."""
    counts = {
        "toc_base": 0,
        "modifiable_base": 0,
        "no_base": 0,
        "active_fallback": 0,
        "standard_local_vrsd": 0,
        "unspecified": 0,
    }
    for req_data in parsed["requests"].values():
        for unit in req_data["units"]:
            q = (unit.get("base_quality") or "").lower()
            if not q:
                counts["unspecified"] += 1
            elif "transporte de copia" in q:
                counts["toc_base"] += 1
            elif "modificavel" in q:
                counts["modifiable_base"] += 1
            elif "nenhuma versao base" in q or "unica versao no vrsd" in q:
                counts["no_base"] += 1
            elif "fallback" in q:
                counts["active_fallback"] += 1
            elif "padrao origem" in q:
                counts["standard_local_vrsd"] += 1
            else:
                counts["unspecified"] += 1
    return counts


def compare_with_target(source_parsed: dict, target_parsed: dict) -> dict:
    """Compara export local da origem com outro export local do destino (incluindo DDIC campo a campo)."""
    def index_objects_and_ddic(parsed: dict) -> tuple[set[str], dict[str, dict]]:
        obj_keys: set[str] = set()
        ddic_map: dict[str, dict] = {}
        for req_data in parsed["requests"].values():
            for obj in req_data["objects"]:
                obj_keys.add(f"{obj['pgmid']} {obj['object']} {obj['obj_name']}")
            for unit in req_data["units"]:
                if unit.get("ddic_fields"):
                    hdr = unit["header"]
                    m = re.match(r"^(R3TR|LIMU)\s+(TABL|TABD)\s+`([^`]+)`", hdr)
                    if m:
                        dkey = f"{m.group(1)} {m.group(2)} {m.group(3)}"
                        ddic_map[dkey] = {
                            "fields": {f["fieldname"]: f for f in unit["ddic_fields"]},
                            "truncated": unit.get("ddic_truncated", False),
                        }
        return obj_keys, ddic_map

    src_objs, src_ddic = index_objects_and_ddic(source_parsed)
    tgt_objs, tgt_ddic = index_objects_and_ddic(target_parsed)

    ddic_diffs: list[dict] = []
    coverage_limitations: list[str] = [
        "Comparacao baseada em dois arquivos Markdown locais; nao substitui consulta ao vivo no destino (STMS/SE11/SE80).",
        "Timestamps dos exports podem diferir; alteracoes posteriores no destino podem nao estar refletidas.",
    ]

    common_ddic = sorted(set(src_ddic.keys()) & set(tgt_ddic.keys()))
    for dkey in common_ddic:
        s_info = src_ddic[dkey]
        t_info = tgt_ddic[dkey]
        s_fields = s_info["fields"]
        t_fields = t_info["fields"]

        added = sorted(set(s_fields.keys()) - set(t_fields.keys()))
        removed = sorted(set(t_fields.keys()) - set(s_fields.keys()))
        modified: list[dict] = []
        unchanged = 0
        for fname in sorted(set(s_fields.keys()) & set(t_fields.keys())):
            sf = s_fields[fname]
            tf = t_fields[fname]
            changed_attrs = {
                attr: {"source": sf[attr], "target": tf[attr]}
                for attr in ("pos", "key", "rollname", "datatype", "leng", "decimals")
                if sf[attr] != tf[attr]
            }
            if changed_attrs:
                modified.append({"field": fname, "changes": changed_attrs})
            else:
                unchanged += 1

        if s_info["truncated"] or t_info["truncated"]:
            coverage_limitations.append(
                f"Campos DDIC truncados para `{dkey}` (origem={s_info['truncated']}, destino={t_info['truncated']}); diff pode estar incompleto."
            )

        ddic_diffs.append(
            {
                "object": dkey,
                "added_fields": added,
                "removed_fields": removed,
                "modified_fields": modified,
                "unchanged_fields_count": unchanged,
                "source_truncated": s_info["truncated"],
                "target_truncated": t_info["truncated"],
            }
        )

    ddic_only_source = sorted(set(src_ddic.keys()) - set(tgt_ddic.keys()))
    if ddic_only_source:
        coverage_limitations.append(
            f"Estruturas/tabelas DDIC presentes com campos apenas na origem (ausentes ou sem metadados no destino): {', '.join(ddic_only_source)}."
        )

    return {
        "source_system": source_parsed["header"].get("Sistema de origem", "Nao informado"),
        "target_system": target_parsed["header"].get("Sistema de origem", "Nao informado"),
        "source_date": source_parsed["header"].get("Data da extracao", "Nao informado"),
        "target_date": target_parsed["header"].get("Data da extracao", "Nao informado"),
        "objects_in_both": sorted(src_objs & tgt_objs),
        "objects_only_in_source": sorted(src_objs - tgt_objs),
        "objects_only_in_target": sorted(tgt_objs - src_objs),
        "ddic_field_diffs": ddic_diffs,
        "ddic_only_in_source": ddic_only_source,
        "coverage_limitations": coverage_limitations,
    }


def analyze_dependencies(
    parsed: dict,
    local_evidence: dict | None = None,
    target_comparison: dict | None = None,
) -> dict:
    """Analisa grafo de dependencias, inversoes, sobreposicoes, cobertura e pre-requisitos."""
    requests = parsed["requests"]
    edges: set[tuple[str, str]] = set()  # (prerequisite_req, dependent_req)
    dep_details: list[dict] = []

    # 1. Dependencias explicitas ja reportadas pelo ABAP
    for dep in parsed["explicit_deps"]:
        src = dep["source_req"]
        for tgt in dep["target_reqs"]:
            if tgt in requests and src in requests and tgt != src:
                pair = (tgt, src)
                edges.add(pair)
                dep_details.append(
                    {
                        "prerequisite": tgt,
                        "dependent": src,
                        "object": dep["target_obj"],
                        "source": dep["evidence"],
                    }
                )

    # 2. Cruzamento por nome de objeto nos trechos '+' (e blocos abap de objetos comprovadamente novos)
    obj_owners: dict[str, set[str]] = defaultdict(set)
    for req_id, req_data in requests.items():
        for obj in req_data["objects"]:
            name = obj["obj_name"].split("=")[0].strip().upper()
            if len(name) >= 4:
                obj_owners[name].add(req_id)

    for req_id, req_data in requests.items():
        for unit, code_line in req_data["added_lines"]:
            stripped = code_line.strip()
            if not stripped or stripped.startswith("*") or stripped.startswith('"'):
                continue
            upper_line = stripped.upper()
            for obj_name, owners in obj_owners.items():
                if re.search(r"(?<![A-Z0-9_/])" + re.escape(obj_name) + r"(?![A-Z0-9_/])", upper_line):
                    for owner in owners:
                        if owner != req_id:
                            pair = (owner, req_id)
                            if pair not in edges:
                                edges.add(pair)
                                dep_details.append(
                                    {
                                        "prerequisite": owner,
                                        "dependent": req_id,
                                        "object": obj_name,
                                        "source": f"Referencia em '{unit}'",
                                    }
                                )

    # 3. Ordenacao topologica (Kahn) SOMENTE quando ha evidencias de dependencia
    indegree: dict[str, int] = {req_id: 0 for req_id in requests}
    adj: dict[str, list[str]] = defaultdict(list)
    for pre, dep in sorted(edges):
        adj[pre].append(dep)
        indegree[dep] += 1

    queue = deque(sorted(req_id for req_id, deg in indegree.items() if deg == 0))
    topo_order_all: list[str] = []
    while queue:
        node = queue.popleft()
        topo_order_all.append(node)
        for nxt in sorted(adj[node]):
            indegree[nxt] -= 1
            if indegree[nxt] == 0:
                queue.append(nxt)

    cycle_nodes = sorted(req_id for req_id in requests if req_id not in topo_order_all)
    nodes_with_evidence = {pre for pre, _ in edges} | {dep for _, dep in edges}
    independent_reqs = sorted(req_id for req_id in requests if req_id not in nodes_with_evidence)

    if cycle_nodes:
        order_status = "bloqueada_por_ciclo"
        evidence_order: list[str] = [r for r in topo_order_all if r in nodes_with_evidence]
    elif not edges:
        order_status = "indeterminada_sem_evidencia"
        evidence_order = []
    else:
        order_status = "parcial_com_evidencia"
        evidence_order = [r for r in topo_order_all if r in nodes_with_evidence]

    suggested_partial_order = topo_order_all if edges else []

    # 4. Inversoes em relacao a sequencia prevista
    inversions: list[dict] = []
    planned = parsed["planned_sequence"]
    if planned:
        pos = {req_id: idx for idx, req_id in enumerate(planned)}
        for pre, dep in sorted(edges):
            if pre in pos and dep in pos and pos[pre] > pos[dep]:
                inversions.append(
                    {
                        "prerequisite": pre,
                        "dependent": dep,
                        "planned_positions": {pre: pos[pre] + 1, dep: pos[dep] + 1},
                    }
                )

    # 5. Sobreposicoes calculadas do inventario deduplicado
    inv_map: dict[str, set[str]] = defaultdict(set)
    status_counts: dict[str, int] = defaultdict(int)
    ddic_objects: list[str] = []

    for req_id, req_data in requests.items():
        for obj in req_data["objects"]:
            key = f"{obj['pgmid']} {obj['object']} {obj['obj_name']}"
            inv_map[key].add(req_id)
            if obj.get("ddic_enriched"):
                ddic_objects.append(f"{req_id}: {key}")
        for unit in req_data["units"]:
            st = unit["status"] or "Nao informado"
            status_counts[st] += 1

    computed_shared = [
        {"object": key, "requests": sorted(reqs)}
        for key, reqs in sorted(inv_map.items())
        if len(reqs) > 1
    ]

    shared_list = computed_shared or parsed["shared_objects"]
    tabu_overlaps = classify_tabu_overlaps(parsed, shared_list)
    e071k_enriched = [enrich_e071k_summary(e) for e in parsed.get("e071k_summaries", [])]
    param_refs = detect_param_refs(parsed)
    base_quality_summary = summarize_base_quality(parsed)
    target_analysis = analyze_targets(parsed)
    per_request_coverage = compute_per_request_coverage(parsed)
    destructive_ops = detect_destructive_ops(parsed)
    auth_findings = analyze_authorizations(parsed)
    possible_renames = detect_possible_renames(parsed)
    pairwise_matrix = compute_pairwise_matrix(parsed, tabu_overlaps)

    result = {
        "schema_version": parsed["header"].get("Versao do schema", "1.0 (legado)"),
        "header": parsed["header"],
        "coverage_raw": parsed["coverage_raw"],
        "request_count": len(requests),
        "total_objects": sum(len(r["objects"]) for r in requests.values()),
        "corr_entries_count": len(parsed["corr_entries"]),
        "corr_entries": parsed["corr_entries"],
        "comparison_status_counts": dict(sorted(status_counts.items())),
        "per_request_coverage": per_request_coverage,
        "base_quality_summary": base_quality_summary,
        "target_analysis": target_analysis,
        "ddic_objects": sorted(set(ddic_objects)),
        "dependencies": dep_details,
        "inversions": inversions,
        "shared_objects": shared_list,
        "pairwise_matrix": pairwise_matrix,
        "tabu_overlaps": tabu_overlaps,
        "e071k_summaries": e071k_enriched,
        "parameterization_refs": param_refs,
        "destructive_ops": destructive_ops,
        "authorization_findings": auth_findings,
        "possible_renames": possible_renames,
        "external_scope_note": parsed.get("external_scope_note", ""),
        "external_occurrences": parsed["external_occurrences"],
        "external_toc_groups": parsed.get("external_toc_groups", []),
        "source_status_e070": parsed["source_status_e070"],
        "import_history": parsed["import_history"],
        "quality_notes": parsed["quality_notes"],
        "order_status": order_status,
        "evidence_based_partial_order": evidence_order,
        "suggested_partial_order": suggested_partial_order,
        "independent_requests": independent_reqs,
        "no_evidence_of_dependency_requests": independent_reqs,
        "independence_caveat": "Ausencia de evidencia automatica NAO comprova independencia entre requests; validar dependencias implicitas, DDIC, customizing e BAdIs no SAP.",
        "circular_or_blocked_requests": cycle_nodes,
        "local_evidence": local_evidence,
        "target_comparison": target_comparison,
    }
    result["risk_assessment"] = assess_risks(parsed, result)
    return result


def format_markdown(analysis: dict) -> str:
    """Formata o resultado da analise em Markdown."""
    header = analysis["header"]
    lines = [
        "# Resumo Deterministico da Janela de Transporte",
        "",
        f"- **Versao do schema**: {analysis['schema_version']}",
        f"- **Requests no lote**: {analysis['request_count']}",
        f"- **Objetos de repositorio (deduplicados)**: {analysis['total_objects']}",
        f"- **Registros CORR (controle/liberacao)**: {analysis['corr_entries_count']}",
    ]

    if "Origem do destino" in header:
        lines.append(
            f"- **Destino**: {header.get('Sistema de destino', 'Nao informado')} ({header['Origem do destino']})"
        )

    target_info = analysis.get("target_analysis", {})
    risk_win = analysis.get("risk_assessment", {}).get("window", {})
    lines.extend(
        [
            f"- **Status da ordenacao**: `{analysis.get('order_status', 'indeterminada_sem_evidencia')}`",
            f"- **Requests sem dependencia detectada (nao comprova independencia)**: {', '.join(analysis['independent_requests']) or 'Nenhuma'}",
            f"- **Ordem parcial com evidencia (a validar no destino)**: {' -> '.join(analysis.get('evidence_based_partial_order') or analysis['suggested_partial_order']) or 'Indeterminada (sem evidencia automatica suficiente)'}",
            f"- **Risco da janela (explicavel)**: **{risk_win.get('level', 'Indisponivel')}** (score={risk_win.get('score', 0)})",
            f"- **Nota sobre independencia**: {analysis['independence_caveat']}",
            f"- **Nota sobre E070 vs STMS**: Status `E070` indica liberacao/cabecalho na origem e NAO comprova importacao no destino (`STMS`).",
            "",
        ]
    )

    if target_info.get("warnings"):
        lines.append("## Alertas de Destino")
        for w in target_info["warnings"]:
            lines.append(f"- {w}")
        lines.append("")

    if analysis.get("destructive_ops"):
        lines.append("## Operacoes Destrutivas em Linhas Adicionadas (+)")
        for op in analysis["destructive_ops"]:
            lines.append(
                f"- **[{op['severity']}]** `{op['request']}` / `{op['unit']}` — `{op['kind']}`: {op['description']}"
            )
        lines.append("")

    if analysis.get("authorization_findings"):
        lines.append("## Analise de Objetos de Autorizacao / AUTHORITY-CHECK")
        for af in analysis["authorization_findings"]:
            lines.append(
                f"- **[{af['severity']}]** ({af['classification']}) `{af['request']}` / `{af['object']}` — `{af['auth_object']}`: {af['description']}"
            )
        lines.append("")

    if analysis.get("possible_renames"):
        lines.append("## Possiveis Renomeacoes (Hipotese)")
        for rn in analysis["possible_renames"]:
            lines.append(
                f"- `{rn['old_request']}` `{rn['old_name']}` -> `{rn['new_request']}` `{rn['new_name']}` (similaridade={rn['similarity']}): {rn['reason']}"
            )
        lines.append("")

    bq = analysis.get("base_quality_summary", {})
    if any(bq.get(k, 0) > 0 for k in ("toc_base", "modifiable_base", "no_base", "active_fallback")):
        lines.append("## Qualidade / Proveniencia das Bases")
        lines.append(f"- Base originada em Transporte de Copia (T): {bq.get('toc_base', 0)}")
        lines.append(f"- Base em request/task modificavel (D/L): {bq.get('modifiable_base', 0)}")
        lines.append(f"- Sem base anterior no VRSD: {bq.get('no_base', 0)}")
        lines.append(f"- Comparacao com fallback ativo: {bq.get('active_fallback', 0)}")
        lines.append(f"- Padrao origem (VRSD local liberada): {bq.get('standard_local_vrsd', 0)}")
        lines.append("")

    if analysis["comparison_status_counts"]:
        lines.append("## Distribuicao de Status das Comparacoes")
        for st, cnt in analysis["comparison_status_counts"].items():
            lines.append(f"- `{st}`: {cnt}")
        lines.append("")

    if analysis["circular_or_blocked_requests"]:
        lines.append(
            f"- **ALERTA - Requests em ciclo ou bloqueadas por ciclo**: {', '.join(analysis['circular_or_blocked_requests'])}"
        )
        lines.append("")

    if analysis["inversions"]:
        lines.append("## Inversoes na Sequencia Prevista")
        for inv in analysis["inversions"]:
            lines.append(
                f"- `{inv['prerequisite']}` (pos {inv['planned_positions'][inv['prerequisite']]}) pode precisar entrar antes de `{inv['dependent']}` (pos {inv['planned_positions'][inv['dependent']]})"
            )
        lines.append("")

    if analysis["dependencies"]:
        lines.append("## Possiveis dependencias por referencia textual")
        for dep in analysis["dependencies"]:
            lines.append(
                f"- `{dep['prerequisite']}` -> `{dep['dependent']}` (Objeto: `{dep['object']}`; Evidencia: {dep['source']})"
            )
        lines.append("")

    if analysis["shared_objects"]:
        lines.append("## Sobreposicoes (Objetos Compartilhados)")
        for sh in analysis["shared_objects"]:
            lines.append(f"- `{sh['object']}` -> Requests: {', '.join(sh['requests'])}")
        lines.append("")

    if analysis.get("tabu_overlaps"):
        lines.append("## Classificacao de Sobreposicao TABU/VDAT (E071K Seguro)")
        for ov in analysis["tabu_overlaps"]:
            lines.append(
                f"- `{ov['object']}` ({', '.join(ov['requests'])}): **{ov['classification']}** — {ov['reason']}"
            )
        lines.append("")

    if analysis.get("external_scope_note") or analysis["external_occurrences"] or analysis.get("external_toc_groups"):
        lines.append("## Ocorrencias Externas (Possiveis Pre-requisitos)")
        if analysis.get("external_scope_note"):
            lines.append(f"- **Escopo**: {analysis['external_scope_note']}")
        for ext in analysis["external_occurrences"]:
            extra = ""
            if ext.get("type"):
                extra += f", {ext['type']}"
            if ext.get("parent_req"):
                extra += f", pai {ext['parent_req']}"
                if ext.get("parent_status"):
                    extra += f" [{ext['parent_status']}]"
            lines.append(
                f"- `{ext['object']}` em `{ext['trkorr']}` ({ext['status']}{extra}) por {ext['owner']}: {ext['description']}"
            )
        for toc in analysis.get("external_toc_groups", []):
            lines.append(
                f"- **ToC agrupados** `{toc['object']}`: {toc['toc_count']} transporte(s) de copia (mais recente: `{toc['latest_req']}` em {toc['latest_date']} por {toc['latest_user']})"
            )
        lines.append("")

    if analysis.get("parameterization_refs"):
        lines.append("## Possiveis Parametrizacoes Referenciadas (Hipotese)")
        for pref in analysis["parameterization_refs"]:
            lines.append(
                f"- `{pref['source_req']}` / `{pref['source_obj']}` -> `{pref['param_kind']}`: `{pref['param_name']}` ({pref['evidence']})"
            )
        lines.append("")

    if analysis["ddic_objects"]:
        lines.append("## Objetos DDIC Enriquecidos")
        for d in analysis["ddic_objects"]:
            lines.append(f"- `{d}`")
        lines.append("")

    if analysis.get("target_comparison"):
        tc = analysis["target_comparison"]
        lines.append("## Comparacao Opcional com Export do Destino")
        lines.append(f"- **Origem**: {tc['source_system']} ({tc['source_date']})")
        lines.append(f"- **Destino (export local)**: {tc['target_system']} ({tc['target_date']})")
        lines.append(f"- **Objetos em comum**: {len(tc['objects_in_both'])}")
        lines.append(f"- **Somente na origem**: {len(tc['objects_only_in_source'])}")
        lines.append(f"- **Somente no destino**: {len(tc['objects_only_in_target'])}")
        if tc["ddic_field_diffs"]:
            lines.append("### DDIC Campo a Campo")
            for dd in tc["ddic_field_diffs"]:
                lines.append(
                    f"- `{dd['object']}`: +{len(dd['added_fields'])} / -{len(dd['removed_fields'])} / ~{len(dd['modified_fields'])} / ={dd['unchanged_fields_count']} campo(s)"
                )
                if dd["added_fields"]:
                    lines.append(f"  - Adicionados: {', '.join(dd['added_fields'])}")
                if dd["removed_fields"]:
                    lines.append(f"  - Removidos: {', '.join(dd['removed_fields'])}")
                for mod in dd["modified_fields"]:
                    lines.append(f"  - Modificado `{mod['field']}`: {mod['changes']}")
        if tc["coverage_limitations"]:
            lines.append("### Limitacoes de Cobertura da Comparacao")
            for lim in tc["coverage_limitations"]:
                lines.append(f"- {lim}")
        lines.append("")

    if analysis["local_evidence"]:
        ev = analysis["local_evidence"]
        lines.append(f"## Evidencias Locais Opcionais (`{ev['source_file']}`)")
        if ev.get("import_history"):
            lines.append("### Historico de Importacoes (local)")
            for item in ev["import_history"]:
                lines.append(f"- {item}")
        if ev.get("quality"):
            lines.append("### Qualidade ATC / SCI / ABAP Unit (local)")
            for key, val in ev["quality"].items():
                lines.append(f"- **{key}**: {val}")
        if ev.get("notes"):
            for note in ev["notes"]:
                lines.append(f"- {note}")
        lines.append("")

    return "\n".join(lines)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Analisa dependencias, sobreposicoes e ordem de janela em exportacao Markdown."
    )
    parser.add_argument("file", type=Path, help="Caminho para o arquivo .md exportado")
    parser.add_argument(
        "--format",
        choices=("markdown", "json"),
        default="markdown",
        help="Formato de saida (padrao: markdown)",
    )
    parser.add_argument(
        "--evidence",
        type=Path,
        help="Opcional: arquivo local JSON ou Markdown com historico de importacoes e ATC/SCI/Unit",
    )
    parser.add_argument(
        "--compare-target",
        type=Path,
        help="Opcional: outro export Markdown local do destino para comparacao (inclui DDIC campo a campo)",
    )
    args = parser.parse_args(argv)

    if not args.file.is_file():
        print(f"Erro: arquivo nao encontrado: {args.file}", file=sys.stderr)
        return 1

    local_evidence = None
    if args.evidence:
        try:
            local_evidence = load_local_evidence(args.evidence)
        except Exception as exc:
            print(f"Erro ao ler evidencia local: {exc}", file=sys.stderr)
            return 1

    parsed = parse_export(args.file.read_text(encoding="utf-8"))
    target_comparison = None
    if args.compare_target:
        if not args.compare_target.is_file():
            print(f"Erro: arquivo de destino nao encontrado: {args.compare_target}", file=sys.stderr)
            return 1
        target_parsed = parse_export(args.compare_target.read_text(encoding="utf-8"))
        target_comparison = compare_with_target(parsed, target_parsed)

    analysis = analyze_dependencies(
        parsed,
        local_evidence=local_evidence,
        target_comparison=target_comparison,
    )

    if args.format == "json":
        print(json.dumps(analysis, ensure_ascii=False, indent=2))
    else:
        print(format_markdown(analysis))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
