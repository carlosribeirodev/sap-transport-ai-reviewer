#!/usr/bin/env python3
"""Funcoes compartilhadas de seguranca, deteccao e risco (Python 3.10+ stdlib)."""

from __future__ import annotations

import difflib
import re
from collections import defaultdict
from pathlib import Path

WINDOWS_RESERVED = {
    "CON",
    "PRN",
    "AUX",
    "NUL",
    "COM1",
    "COM2",
    "COM3",
    "COM4",
    "COM5",
    "COM6",
    "COM7",
    "COM8",
    "COM9",
    "LPT1",
    "LPT2",
    "LPT3",
    "LPT4",
    "LPT5",
    "LPT6",
    "LPT7",
    "LPT8",
    "LPT9",
}

INDETERMINATE_TARGETS = {"/RELEASED/"}

PARAM_TABLE_RE = re.compile(
    r"\bFROM\s+([ZY][A-Z0-9_]*(?:PARAM|PARM|CFG|CONF|CUST|RULE|MAP|CTRL|SETT|CONST)[A-Z0-9_]*|T[0-9]{3}[A-Z0-9_]*)\b"
)
PARAM_ID_RE = re.compile(r"\bGET\s+PARAMETER\s+ID\s+'([^']+)'")
PARAM_CONST_RE = re.compile(
    r"\bTYPE\s+(ARBCIG_TVARV-NAME|TVARVC?-NAME|RVARI_VNAM)\s+VALUE\s+'([^']+)'"
)
SQL_TVARV_NAME_RE = re.compile(
    r"\bFROM\s+(TVARVC?|STVARV)\b.*?\bNAME\s*=\s*'([^']+)'",
    re.DOTALL,
)
AUTH_CHECK_RE = re.compile(r"\bAUTHORITY-CHECK\s+OBJECT\s+'([^']+)'")

DESTRUCTIVE_PATTERNS: list[tuple[str, str, str, re.Pattern[str]]] = [
    (
        "DROP_TABLE",
        "Critica",
        "Instrucao DDL destrutiva (DROP TABLE) em linha adicionada.",
        re.compile(r"\bDROP\s+TABLE\b"),
    ),
    (
        "TRUNCATE_TABLE",
        "Critica",
        "Instrucao DDL destrutiva (TRUNCATE TABLE) em linha adicionada.",
        re.compile(r"\bTRUNCATE\s+TABLE\b"),
    ),
    (
        "DELETE_FROM_DB",
        "Alta",
        "Operacao DELETE FROM em tabela de banco em linha adicionada.",
        re.compile(r"\bDELETE\s+FROM\s+([A-Z0-9_/]+)\b"),
    ),
    (
        "UPDATE_DB",
        "Alta",
        "Operacao UPDATE em tabela de banco em linha adicionada.",
        re.compile(r"\bUPDATE\s+([A-Z0-9_/]+)\s+SET\b"),
    ),
    (
        "DELETE_DATASET",
        "Alta",
        "Operacao DELETE DATASET (exclusao de arquivo no servidor) em linha adicionada.",
        re.compile(r"\bDELETE\s+DATASET\b"),
    ),
    (
        "EXEC_SQL",
        "Alta",
        "Uso de EXEC SQL / SQL nativo em linha adicionada (risco de bypass/injecao).",
        re.compile(r"\b(?:EXEC\s+SQL|CL_SQL_STATEMENT|EXECUTE_UPDATE|EXECUTE_DDL)\b"),
    ),
    (
        "ALTER_TABLE",
        "Alta",
        "Instrucao DDL ALTER TABLE em linha adicionada.",
        re.compile(r"\bALTER\s+TABLE\b"),
    ),
    (
        "ROLLBACK_OR_COMMIT",
        "Media",
        "Controle explicito de transacao (COMMIT WORK / ROLLBACK WORK) em linha adicionada.",
        re.compile(r"\b(?:COMMIT\s+WORK|ROLLBACK\s+WORK)\b"),
    ),
]


def sanitize_filename(raw: str, max_len: int = 80, fallback: str = "item") -> str:
    """Sanitiza nomes vindos de dados nao confiaveis para uso seguro como arquivo/pasta."""
    clean = str(raw or "").strip()
    clean = clean.replace("\\", "_").replace("/", "_")
    clean = re.sub(r"[^A-Za-z0-9_.-]+", "_", clean)
    clean = re.sub(r"\.{2,}", "_", clean)
    clean = clean.strip("._ ")
    if not clean:
        clean = fallback
    stem = clean.split(".")[0].upper()
    if stem in WINDOWS_RESERVED:
        clean = f"_{clean}"
    if len(clean) > max_len:
        clean = clean[:max_len].rstrip("._ ") or fallback
    return clean


def safe_resolve_under(base_dir: Path, relative_name: str) -> Path:
    """Resolve caminho relativo garantindo que permaneca estritamente dentro de base_dir."""
    base_resolved = base_dir.resolve()
    target = (base_resolved / relative_name).resolve()
    try:
        target.relative_to(base_resolved)
    except ValueError as exc:
        raise ValueError(f"Caminho inseguro fora do diretorio de saida: {relative_name}") from exc
    return target


def sanitize_csv_cell(value: object) -> str:
    """Neutraliza CSV formula injection (Excel/Calc) em dados nao confiaveis."""
    text = str(value if value is not None else "")
    if text and text[0] in ("=", "+", "-", "@", "\t", "\r"):
        return "'" + text
    return text


def safe_json_for_script(json_text: str) -> str:
    """Escapa caracteres perigosos para embutir JSON com seguranca dentro de <script> HTML."""
    return (
        json_text.replace("&", "\\u0026")
        .replace("<", "\\u003c")
        .replace(">", "\\u003e")
        .replace("\u2028", "\\u2028")
        .replace("\u2029", "\\u2029")
    )


def strip_inline_abap_comment(line: str) -> str:
    """Remove comentario inline com aspas duplas apenas fora de literais entre aspas simples."""
    in_quotes = False
    for idx, ch in enumerate(line):
        if ch == "'":
            in_quotes = not in_quotes
        elif ch == '"' and not in_quotes:
            return line[:idx]
    return line


def join_abap_statements(lines: list[str]) -> list[str]:
    """Reconstroi sentencas ABAP multilinha ate '.', ignorando comentarios."""
    statements: list[str] = []
    buffer: list[str] = []
    for raw in lines:
        stripped = raw.strip()
        if not stripped or stripped.startswith("*") or stripped.startswith('"'):
            continue
        cleaned = strip_inline_abap_comment(stripped).strip()
        if not cleaned:
            continue
        buffer.append(cleaned)
        if "." in cleaned:
            statements.append(" ".join(buffer))
            buffer = []
    if buffer:
        statements.append(" ".join(buffer))
    return statements


def analyze_targets(parsed: dict) -> dict:
    """Preserva valores tecnicos de destino, trata /RELEASED/ como indeterminado e detecta divergencias."""
    header = parsed.get("header", {})
    header_target = header.get("Sistema de destino", "").strip()
    header_origin = header.get("Origem do destino", "").strip()

    per_request: dict[str, dict] = {}
    unique_values: list[str] = []
    seen_upper: set[str] = set()
    indeterminate_reqs: list[str] = []

    for req_id, req_data in sorted(parsed.get("requests", {}).items()):
        raw_target = (req_data.get("target") or "").strip()
        upper_target = raw_target.upper()
        is_indeterminate = not raw_target or upper_target in INDETERMINATE_TARGETS
        if raw_target and upper_target not in seen_upper:
            seen_upper.add(upper_target)
            unique_values.append(raw_target)
        if is_indeterminate:
            indeterminate_reqs.append(req_id)
        per_request[req_id] = {
            "technical_value": raw_target or "Nao informado",
            "indeterminate": is_indeterminate,
            "reason": (
                "Valor placeholder '/RELEASED/' nao identifica sistema de destino real."
                if upper_target == "/RELEASED/"
                else ("Destino ausente no cabecalho da request." if not raw_target else "Destino tecnico informado.")
            ),
        }

    header_indeterminate = (
        not header_target
        or header_target.upper() in INDETERMINATE_TARGETS
        or header_target.upper() == "NAO INFORMADO"
        or "/RELEASED/" in header_target.upper()
    )
    divergent = len(unique_values) > 1
    if not unique_values and header_target:
        unique_values.append(header_target)

    warnings: list[str] = []
    if any(v.upper() == "/RELEASED/" for v in unique_values) or "/RELEASED/" in header_target.upper():
        warnings.append(
            "Destino '/RELEASED/' detectado: valor tecnico preservado, porem destino e INDETERMINADO (confirmar sistema real no STMS)."
        )
    if divergent:
        warnings.append(
            f"Destinos divergentes entre requests no lote: {', '.join(unique_values)}."
        )
    elif header_target and unique_values and header_target.upper() != unique_values[0].upper():
        if "," not in header_target:
            warnings.append(
                f"Destino do cabecalho ({header_target}) diverge do destino das requests ({unique_values[0]})."
            )

    return {
        "header_target": header_target or "Nao informado",
        "header_origin": header_origin or "Nao informado",
        "unique_request_targets": unique_values,
        "divergent": divergent,
        "indeterminate": bool(indeterminate_reqs) or header_indeterminate,
        "indeterminate_requests": indeterminate_reqs,
        "per_request": per_request,
        "warnings": warnings,
    }


def detect_param_refs_enhanced(parsed: dict) -> list[dict]:
    """Combina parametrizacoes exportadas pelo ABAP com deteccao multilinha (CONSTANTS, TVARV/TVARVC, SQL)."""
    refs: list[dict] = list(parsed.get("exported_param_refs", []))
    seen = {
        (r["source_req"], r["source_obj"], r["param_kind"], r["param_name"])
        for r in refs
    }

    def add_ref(req_id: str, unit: str, kind: str, name: str, evidence: str) -> None:
        key = (req_id, unit, kind, name)
        if key not in seen:
            seen.add(key)
            refs.append(
                {
                    "source_req": req_id,
                    "source_obj": unit,
                    "param_kind": kind,
                    "param_name": name,
                    "evidence": evidence,
                }
            )

    for req_id, req_data in parsed.get("requests", {}).items():
        by_unit: dict[str, list[str]] = defaultdict(list)
        for unit, code_line in req_data.get("added_lines", []):
            by_unit[unit].append(code_line)

        for unit, unit_lines in by_unit.items():
            stmts = join_abap_statements(unit_lines)
            for stmt in stmts:
                upper = stmt.upper()
                ev = "Trecho adicionado no diff (hipotese)"

                for m in PARAM_CONST_RE.finditer(upper):
                    add_ref(req_id, unit, "TVARV_CONST", m.group(2), ev)

                for m in SQL_TVARV_NAME_RE.finditer(upper):
                    add_ref(req_id, unit, "TVARV_SQL_NAME", f"{m.group(1)}:{m.group(2)}", ev)

                if re.search(r"\bTVARVC\b", upper):
                    add_ref(req_id, unit, "TVARVC", "TVARVC", ev)
                if re.search(r"\bSTVARV\b", upper):
                    add_ref(req_id, unit, "TVARVC", "STVARV", ev)
                if re.search(r"\b(?:FROM|TYPE)\s+TVARV\b", upper):
                    add_ref(req_id, unit, "TVARVC", "TVARV", ev)

                for m in PARAM_ID_RE.finditer(upper):
                    add_ref(req_id, unit, "PARAMETER_ID", m.group(1), ev)

                for m in PARAM_TABLE_RE.finditer(upper):
                    add_ref(req_id, unit, "TABELA_PARAM", m.group(1), ev)

    return refs


def detect_destructive_ops(parsed: dict) -> list[dict]:
    """Detecta operacoes destrutivas/DDL/transacionais SOMENTE em linhas adicionadas (+) de diffs."""
    findings: list[dict] = []
    seen: set[tuple[str, str, str, str]] = set()

    for req_id, req_data in parsed.get("requests", {}).items():
        by_unit: dict[str, list[str]] = defaultdict(list)
        for unit, code_line in req_data.get("added_lines", []):
            by_unit[unit].append(code_line)

        for unit, unit_lines in by_unit.items():
            for stmt in join_abap_statements(unit_lines):
                upper = stmt.upper()
                for kind, severity, desc, pattern in DESTRUCTIVE_PATTERNS:
                    m = pattern.search(upper)
                    if not m:
                        continue
                    eff_sev = severity
                    extra = ""
                    if kind in {"DELETE_FROM_DB", "UPDATE_DB"}:
                        if " WHERE " not in upper:
                            eff_sev = "Critica"
                            extra = " ATENCAO: sem clausula WHERE detectada no comando."
                    snippet = stmt[:160]
                    key = (req_id, unit, kind, snippet)
                    if key in seen:
                        continue
                    seen.add(key)
                    findings.append(
                        {
                            "request": req_id,
                            "unit": unit,
                            "kind": kind,
                            "severity": eff_sev,
                            "classification": "Fato",
                            "description": desc + extra,
                            "evidence": snippet,
                        }
                    )
    return findings


def analyze_authorizations(parsed: dict) -> list[dict]:
    """Analisa objetos de autorizacao no inventario e AUTHORITY-CHECK em linhas adicionadas."""
    findings: list[dict] = []
    auth_inv_types = {"SUSO", "SUSK", "SUSC", "ACGR", "AUTH"}

    for req_id, req_data in parsed.get("requests", {}).items():
        for obj in req_data.get("objects", []):
            if obj["object"] in auth_inv_types:
                findings.append(
                    {
                        "request": req_id,
                        "object": f"{obj['pgmid']} {obj['object']} {obj['obj_name']}",
                        "kind": "OBJETO_AUTORIZACAO_INVENTARIO",
                        "auth_object": obj["obj_name"],
                        "severity": "Media",
                        "classification": "Fato",
                        "subrc_checked": None,
                        "description": "Alteracao em objeto/perfil de autorizacao no inventario; validar impacto de acesso com Seguranca/Basis.",
                    }
                )

        by_unit: dict[str, list[str]] = defaultdict(list)
        for unit, code_line in req_data.get("added_lines", []):
            by_unit[unit].append(code_line)

        for unit, unit_lines in by_unit.items():
            stmts = join_abap_statements(unit_lines)
            for idx, stmt in enumerate(stmts):
                upper = stmt.upper()
                m = AUTH_CHECK_RE.search(upper)
                if not m:
                    continue
                auth_obj = m.group(1)
                window_after = " ".join(stmts[idx + 1 : idx + 3]).upper()
                subrc_checked = "SY-SUBRC" in window_after
                findings.append(
                    {
                        "request": req_id,
                        "object": unit,
                        "kind": "AUTHORITY_CHECK_CODE",
                        "auth_object": auth_obj,
                        "severity": "Baixa" if subrc_checked else "Alta",
                        "classification": "Fato" if subrc_checked else "Hipotese",
                        "subrc_checked": subrc_checked,
                        "description": (
                            f"AUTHORITY-CHECK para '{auth_obj}' com checagem de SY-SUBRC visivel no diff."
                            if subrc_checked
                            else f"AUTHORITY-CHECK para '{auth_obj}' sem checagem evidente de SY-SUBRC nas linhas seguintes do diff; confirmar manualmente."
                        ),
                    }
                )
    return findings


def detect_possible_renames(parsed: dict) -> list[dict]:
    """Identifica possiveis renomeacoes (hipotese) comparando excluidos e novos/sem base do mesmo tipo."""
    deleted_items: list[dict] = []
    candidate_new: list[dict] = []

    for req_id, req_data in parsed.get("requests", {}).items():
        for unit in req_data.get("units", []):
            hdr = unit.get("header", "")
            m = re.match(r"^([A-Z0-9]+)\s+([A-Z0-9]+)\s+`([^`]+)`", hdr)
            if not m:
                continue
            pgmid, obj_type, name = m.group(1), m.group(2), m.group(3).strip()
            status = unit.get("status", "")
            item = {
                "request": req_id,
                "pgmid": pgmid,
                "object": obj_type,
                "name": name,
                "status": status,
            }
            if status == "Excluido":
                deleted_items.append(item)
            elif status in {"Novo objeto (comprovado)", "Sem base anterior (contexto ativo)"}:
                candidate_new.append(item)

    renames: list[dict] = []
    for old in deleted_items:
        best_match = None
        best_score = 0.0
        for new in candidate_new:
            if old["object"] != new["object"]:
                continue
            if old["name"].upper() == new["name"].upper():
                continue
            score = difflib.SequenceMatcher(None, old["name"].upper(), new["name"].upper()).ratio()
            if score > best_score:
                best_score = score
                best_match = new
        if best_match and best_score >= 0.55:
            renames.append(
                {
                    "classification": "Hipotese",
                    "object_type": f"{old['pgmid']} {old['object']}",
                    "old_request": old["request"],
                    "old_name": old["name"],
                    "new_request": best_match["request"],
                    "new_name": best_match["name"],
                    "similarity": round(best_score, 3),
                    "reason": "Objeto excluido e objeto novo/sem base de mesmo tipo com nome similar; confirmar no SAP se houve renomeacao.",
                }
            )
    return renames


def enrich_e071k_summary(entry: dict) -> dict:
    """Enriquece classificacao E071K preservando privacidade (sem TABKEY) e incerteza."""
    status = entry.get("key_status", "") or ""
    wild_full = 0
    wild_pref = 0
    wild_mid = 0
    m_full = re.search(r"total=(\d+)", status)
    m_pref = re.search(r"prefixo=(\d+)", status)
    m_mid = re.search(r"meio=(\d+)", status)
    if m_full:
        wild_full = int(m_full.group(1))
    if m_pref:
        wild_pref = int(m_pref.group(1))
    if m_mid:
        wild_mid = int(m_mid.group(1))

    generic_cnt = entry.get("generic_cnt", 0)
    missing_cnt = entry.get("missing_cnt", 0)
    uninterp_cnt = entry.get("uninterp_cnt", 0)
    fp_truncated = bool(entry.get("fp_truncated", False))

    if entry.get("total_rows", 0) == 0:
        precision = "ausente"
    elif wild_full > 0:
        precision = "generica_total"
    elif wild_pref > 0:
        precision = "generica_prefixo"
    elif wild_mid > 0:
        precision = "generica_meio"
    elif generic_cnt > 0:
        precision = "generica_nao_detalhada"
    elif missing_cnt > 0 or uninterp_cnt > 0:
        precision = "incompleta_ou_nao_interpretavel"
    elif fp_truncated:
        precision = "fingerprints_truncados"
    else:
        precision = "exata"

    enriched = dict(entry)
    enriched["wildcard_full_cnt"] = wild_full
    enriched["wildcard_prefix_cnt"] = wild_pref
    enriched["wildcard_mid_cnt"] = wild_mid
    enriched["key_precision"] = precision
    enriched["privacy_note"] = "TABKEY bruto nao exportado; apenas contagens e fingerprints SHA-256/12 de chaves exatas."
    return enriched


def compute_per_request_coverage(parsed: dict) -> dict[str, dict]:
    """Calcula metricas de cobertura detalhadas por request."""
    corr_by_req: dict[str, int] = defaultdict(int)
    for c in parsed.get("corr_entries", []):
        corr_by_req[c["parent_req"]] += 1

    e071k_by_req: dict[str, int] = defaultdict(int)
    for e in parsed.get("e071k_summaries", []):
        e071k_by_req[e["parent_req"]] += 1

    per_req: dict[str, dict] = {}
    for req_id, req_data in sorted(parsed.get("requests", {}).items()):
        objs = req_data.get("objects", [])
        units = req_data.get("units", [])
        counts = {
            "total_objects": len(objs),
            "diff_supported": sum(1 for o in objs if o.get("diff_supported")),
            "ddic_enriched_inv": sum(1 for o in objs if o.get("ddic_enriched")),
            "inventory_only": sum(
                1 for o in objs if not o.get("diff_supported") and not o.get("ddic_enriched")
            ),
            "units_total": len(units),
            "compared": 0,
            "no_diff": 0,
            "new_proven": 0,
            "no_base_context": 0,
            "deleted": 0,
            "inactive_missing": 0,
            "read_or_auth_err": 0,
            "ddic_enriched": 0,
            "inconclusive": 0,
            "truncated": 0,
            "corr_entries": corr_by_req.get(req_id, 0),
            "e071k_objects": e071k_by_req.get(req_id, 0),
        }
        for u in units:
            st = (u.get("status") or "").strip()
            if st in {"Comparado", "Comparado (com ressalvas)"}:
                counts["compared"] += 1
            elif st == "Sem diferencas":
                counts["no_diff"] += 1
            elif st in {"Novo objeto (comprovado)", "Novo objeto / sem base anterior"}:
                counts["new_proven"] += 1
            elif st == "Sem base anterior (contexto ativo)":
                counts["no_base_context"] += 1
            elif st == "Excluido":
                counts["deleted"] += 1
            elif st == "Inativo / Ausente":
                counts["inactive_missing"] += 1
            elif st == "Falha de leitura / Sem autorizacao":
                counts["read_or_auth_err"] += 1
            elif st == "DDIC enriquecido (metadados ativos)":
                counts["ddic_enriched"] += 1
            elif "Inconclusiva" in st:
                counts["inconclusive"] += 1
            note = u.get("limit_note") or ""
            if "truncado" in note.lower() or "truncada" in note.lower():
                counts["truncated"] += 1
        per_req[req_id] = counts
    return per_req


def compute_pairwise_matrix(parsed: dict, tabu_overlaps: list[dict]) -> list[dict]:
    """Matriz par a par de sobreposicao com contagens, percentuais direcionais e contencao total."""
    req_ids = sorted(parsed.get("requests", {}).keys())
    obj_sets: dict[str, set[str]] = {}
    for req_id in req_ids:
        obj_sets[req_id] = {
            f"{o['pgmid']} {o['object']} {o['obj_name']}"
            for o in parsed["requests"][req_id].get("objects", [])
        }

    tabu_by_pair: dict[tuple[str, str], int] = defaultdict(int)
    for ov in tabu_overlaps:
        if ov.get("classification") in {"Sobreposicao confirmada", "Sobreposicao possivel"}:
            reqs = sorted(set(ov.get("requests", [])))
            for i in range(len(reqs)):
                for j in range(i + 1, len(reqs)):
                    tabu_by_pair[(reqs[i], reqs[j])] += 1

    rows: list[dict] = []
    for i in range(len(req_ids)):
        for j in range(i + 1, len(req_ids)):
            ra, rb = req_ids[i], req_ids[j]
            sa, sb = obj_sets[ra], obj_sets[rb]
            shared = sorted(sa & sb)
            cnt = len(shared)
            na, nb = len(sa), len(sb)
            pct_a = round((cnt / na) * 100.0, 2) if na else 0.0
            pct_b = round((cnt / nb) * 100.0, 2) if nb else 0.0

            if cnt == 0:
                containment = "Sem_sobreposicao"
            elif na == nb == cnt:
                containment = "Identicas_no_inventario"
            elif cnt == na:
                containment = "A_contida_em_B"
            elif cnt == nb:
                containment = "B_contida_em_A"
            else:
                containment = "Parcial"

            tabu_cnt = tabu_by_pair.get((ra, rb), 0)
            notes = []
            if containment == "A_contida_em_B":
                notes.append(f"Todos os {na} objeto(s) de {ra} tambem constam em {rb}.")
            elif containment == "B_contida_em_A":
                notes.append(f"Todos os {nb} objeto(s) de {rb} tambem constam em {ra}.")
            elif containment == "Identicas_no_inventario":
                notes.append(f"Inventarios identicos ({cnt} objeto(s)).")
            if tabu_cnt:
                notes.append(f"{tabu_cnt} conflito(s)/possibilidade(s) TABU/VDAT.")

            rows.append(
                {
                    "request_a": ra,
                    "request_b": rb,
                    "shared_count": cnt,
                    "objects_a": na,
                    "objects_b": nb,
                    "pct_a_in_b": pct_a,
                    "pct_b_in_a": pct_b,
                    "containment": containment,
                    "tabu_conflicts": tabu_cnt,
                    "shared_objects": shared,
                    "notes": " ".join(notes),
                }
            )
    return rows


def _score_to_level(score: int) -> str:
    if score >= 8:
        return "Critico"
    if score >= 5:
        return "Alto"
    if score >= 2:
        return "Medio"
    return "Baixo"


def assess_risks(parsed: dict, analysis: dict) -> dict:
    """Calcula risco explicavel por request e por janela com evidencias e limitacoes."""
    per_req_cov = analysis.get("per_request_coverage", {})
    destructive = analysis.get("destructive_ops", [])
    auth_findings = analysis.get("authorization_findings", [])
    tabu_overlaps = analysis.get("tabu_overlaps", [])
    params = analysis.get("parameterization_refs", [])
    renames = analysis.get("possible_renames", [])
    target_info = analysis.get("target_analysis", {})
    shared_objs = analysis.get("shared_objects", [])
    cycles = analysis.get("circular_or_blocked_requests", [])
    inversions = analysis.get("inversions", [])

    per_req_risk: dict[str, dict] = {}
    for req_id in sorted(parsed.get("requests", {}).keys()):
        score = 0
        factors: list[dict] = []
        limitations: list[str] = []
        cov = per_req_cov.get(req_id, {})

        req_destr = [d for d in destructive if d["request"] == req_id]
        for d in req_destr:
            pts = 4 if d["severity"] == "Critica" else (2 if d["severity"] == "Alta" else 1)
            score += pts
            factors.append(
                {
                    "points": pts,
                    "classification": d["classification"],
                    "category": "operacao_destrutiva",
                    "reason": f"{d['kind']} em `{d['unit']}`: {d['description']}",
                }
            )

        req_auth = [a for a in auth_findings if a["request"] == req_id]
        for a in req_auth:
            if a["severity"] in {"Alta", "Media"}:
                pts = 2 if a["severity"] == "Alta" else 1
                score += pts
                factors.append(
                    {
                        "points": pts,
                        "classification": a["classification"],
                        "category": "autorizacao",
                        "reason": a["description"],
                    }
                )

        req_tabu = [
            t
            for t in tabu_overlaps
            if req_id in t.get("requests", [])
            and t.get("classification") in {"Sobreposicao confirmada", "Sobreposicao possivel"}
        ]
        if req_tabu:
            pts = 3 if any(t["classification"] == "Sobreposicao confirmada" for t in req_tabu) else 2
            score += pts
            factors.append(
                {
                    "points": pts,
                    "classification": "Fato" if pts == 3 else "Hipotese",
                    "category": "customizing_tabu_vdat",
                    "reason": f"{len(req_tabu)} objeto(s) TABU/VDAT com sobreposicao confirmada ou possivel.",
                }
            )

        req_params = [p for p in params if p["source_req"] == req_id]
        if req_params:
            score += 1
            factors.append(
                {
                    "points": 1,
                    "classification": "Hipotese",
                    "category": "parametrizacao",
                    "reason": f"{len(req_params)} referencia(s) de parametrizacao detectada(s); confirmar existencia/carga no destino.",
                }
            )

        req_renames = [r for r in renames if r["old_request"] == req_id or r["new_request"] == req_id]
        if req_renames:
            score += 1
            factors.append(
                {
                    "points": 1,
                    "classification": "Hipotese",
                    "category": "possivel_renomeacao",
                    "reason": f"{len(req_renames)} possivel(is) renomeacao(oes) detectada(s); confirmar no SAP.",
                }
            )

        if cov.get("inconclusive", 0) > 0:
            score += 2
            limitations.append(f"{cov['inconclusive']} comparacao(oes) inconclusiva(s).")
            factors.append(
                {
                    "points": 2,
                    "classification": "Informacao indisponivel",
                    "category": "cobertura",
                    "reason": f"{cov['inconclusive']} comparacao(oes) inconclusiva(s).",
                }
            )
        if cov.get("no_base_context", 0) > 0:
            limitations.append(f"{cov['no_base_context']} objeto(s) sem base anterior no VRSD (contexto ativo).")
        if cov.get("truncated", 0) > 0:
            limitations.append(f"{cov['truncated']} diff(s)/DDIC truncado(s).")
        if cov.get("inventory_only", 0) > 0:
            limitations.append(f"{cov['inventory_only']} objeto(s) somente no inventario (sem diff automatico).")

        req_tgt = target_info.get("per_request", {}).get(req_id, {})
        if req_tgt.get("indeterminate"):
            limitations.append(f"Destino indeterminado ({req_tgt.get('technical_value')}).")

        if req_id in cycles:
            score += 3
            factors.append(
                {
                    "points": 3,
                    "classification": "Fato",
                    "category": "ciclo_dependencia",
                    "reason": "Request envolvida em ou bloqueada por ciclo de dependencia.",
                }
            )

        limitations.append("Status E070 nao comprova importacao no destino (STMS).")
        per_req_risk[req_id] = {
            "score": score,
            "level": _score_to_level(score),
            "factors": factors,
            "limitations": limitations,
        }

    window_score = max((r["score"] for r in per_req_risk.values()), default=0)
    window_factors: list[dict] = []
    if window_score:
        highest = sorted(req for req, risk in per_req_risk.items() if risk["score"] == window_score)
        window_factors.append({
            "points": window_score,
            "classification": "Heuristica",
            "category": "maior_risco_individual",
            "reason": f"Maior pontuacao individual entre as requests ({', '.join(highest)}), contabilizada uma vez.",
        })
    window_limitations: list[str] = [
        "Analise consultiva baseada em export local; nao substitui validacao no STMS nem testes em QA.",
        "Ausencia de dependencia automatica NAO comprova independencia entre requests.",
    ]

    if target_info.get("divergent"):
        window_score += 2
        window_factors.append(
            {
                "points": 2,
                "classification": "Fato",
                "category": "destino_divergente",
                "reason": f"Destinos divergentes entre requests: {', '.join(target_info.get('unique_request_targets', []))}.",
            }
        )
    if target_info.get("indeterminate"):
        window_score += 1
        window_factors.append(
            {
                "points": 1,
                "classification": "Informacao indisponivel",
                "category": "destino_indeterminado",
                "reason": "Destino indeterminado (ex.: '/RELEASED/' ou ausente) exige confirmacao no STMS.",
            }
        )
    if inversions:
        window_score += 3
        window_factors.append(
            {
                "points": 3,
                "classification": "Fato",
                "category": "inversao_sequencia",
                "reason": f"{len(inversions)} inversao(oes) detectada(s) em relacao a sequencia prevista.",
            }
        )
    if cycles:
        window_score += 3
        window_factors.append(
            {
                "points": 3,
                "classification": "Fato",
                "category": "ciclo_dependencia",
                "reason": f"Ciclo de dependencia envolvendo: {', '.join(cycles)}.",
            }
        )
    if shared_objs:
        window_score += 1
        window_factors.append(
            {
                "points": 1,
                "classification": "Fato",
                "category": "sobreposicao",
                "reason": f"{len(shared_objs)} objeto(s) compartilhado(s) entre requests do lote.",
            }
        )

    return {
        "window": {
            "score": window_score,
            "level": _score_to_level(window_score),
            "factors": window_factors,
            "limitations": window_limitations,
        },
        "per_request": per_req_risk,
    }
