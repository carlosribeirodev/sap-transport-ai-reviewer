#!/usr/bin/env python3
"""Cruza inventario, dependencias, sobreposicoes e sequencia de janela de transportes."""

from __future__ import annotations

import argparse
import json
import re
import sys
from collections import defaultdict, deque
from pathlib import Path


def parse_export(text: str) -> dict:
    """Extrai estrutura do Markdown gerado pelo Z_TRANSPORT_AI_REVIEWER."""
    header: dict[str, str] = {}
    planned_sequence: list[str] = []

    for line in text.splitlines():
        m = re.match(r"^- \*\*(.+?)\*\*:\s*(.+)$", line.strip())
        if m and m.group(1) in {
            "Data da extracao",
            "Sistema de origem",
            "Sistema de destino",
            "Nivel de exportacao",
            "Limite de linhas por diff",
            "Sequencia prevista informada",
        }:
            header[m.group(1)] = m.group(2).strip()

    if "Sequencia prevista informada" in header:
        planned_sequence = [
            item.strip()
            for item in header["Sequencia prevista informada"].split(",")
            if item.strip()
        ]

    requests: dict[str, dict] = {}
    current_req: str | None = None
    in_inventory = False
    in_ext_table = False
    in_dep_table = False
    in_diff = False
    current_diff_unit = ""

    shared_objects: list[dict] = []
    external_occurrences: list[dict] = []
    explicit_deps: list[dict] = []

    lines = text.splitlines()
    for line in lines:
        req_m = re.match(r"^###\s+Request\s+([A-Z0-9_]+)", line)
        if req_m:
            current_req = req_m.group(1)
            requests[current_req] = {
                "trkorr": current_req,
                "description": "",
                "status": "",
                "owner": "",
                "objects": [],
                "added_lines": [],
            }
            in_inventory = False
            in_ext_table = False
            in_dep_table = False
            continue

        if line.startswith("## Visao da Janela"):
            current_req = None
            in_inventory = False
            continue

        if current_req:
            if line.startswith("- **Descricao**:"):
                requests[current_req]["description"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Status**:"):
                requests[current_req]["status"] = line.split(":", 1)[1].strip()
            elif line.startswith("- **Responsavel**:"):
                requests[current_req]["owner"] = line.split(":", 1)[1].strip()
            elif line.startswith("#### Inventario de Objetos"):
                in_inventory = True
                continue
            elif line.startswith("#### ") or line.startswith("### "):
                in_inventory = False

            if in_inventory and line.startswith("|") and not line.startswith("| Task/Req") and not line.startswith("|---"):
                parts = [p.strip() for p in line.strip("|").split("|")]
                if len(parts) >= 6:
                    requests[current_req]["objects"].append(
                        {
                            "task": parts[0],
                            "pgmid": parts[1],
                            "object": parts[2],
                            "obj_name": parts[3],
                            "devclass": parts[4],
                            "diff_supported": parts[5].lower() == "sim",
                        }
                    )

            diff_hdr = re.match(r"^#####\s+(.+)$", line)
            if diff_hdr:
                current_diff_unit = diff_hdr.group(1)
            elif line.strip() == "```diff":
                in_diff = True
            elif line.strip() == "```" and in_diff:
                in_diff = False
            elif in_diff and line.startswith("+"):
                requests[current_req]["added_lines"].append((current_diff_unit, line[1:].strip()))

        else:
            if line.startswith("### Objetos em Comum"):
                in_ext_table = False
                in_dep_table = False
                continue
            elif line.startswith("### Ocorrencias em Outras Requests"):
                in_ext_table = True
                in_dep_table = False
                continue
            elif line.startswith("### Referencias de Dependencia"):
                in_ext_table = False
                in_dep_table = True
                continue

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
                if len(parts) >= 7:
                    external_occurrences.append(
                        {
                            "object": parts[0],
                            "trkorr": parts[1],
                            "parent_req": parts[2],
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

    return {
        "header": header,
        "planned_sequence": planned_sequence,
        "requests": requests,
        "shared_objects": shared_objects,
        "external_occurrences": external_occurrences,
        "explicit_deps": explicit_deps,
    }


def analyze_dependencies(parsed: dict) -> dict:
    """Analisa grafo de dependencias, inversoes, sobreposicoes e pre-requisitos externos."""
    requests = parsed["requests"]
    edges: set[tuple[str, str]] = set()  # (prerequisite_req, dependent_req)
    dep_details: list[dict] = []

    # 1. Dependencias explicitas ja reportadas pelo ABAP
    for dep in parsed["explicit_deps"]:
        src = dep["source_req"]
        for tgt in dep["target_reqs"]:
            if tgt in requests and src in requests and tgt != src:
                edges.add((tgt, src))
                dep_details.append(
                    {
                        "prerequisite": tgt,
                        "dependent": src,
                        "object": dep["target_obj"],
                        "source": dep["evidence"],
                    }
                )

    # 2. Cruzamento por nome de objeto nos trechos '+'
    obj_owners: dict[str, set[str]] = defaultdict(set)
    for req_id, req_data in requests.items():
        for obj in req_data["objects"]:
            name = obj["obj_name"].split("=")[0].strip().upper()
            if len(name) >= 4:
                obj_owners[name].add(req_id)

    for req_id, req_data in requests.items():
        for unit, code_line in req_data["added_lines"]:
            upper_line = code_line.upper()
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

    # 3. Ordenacao topologica (Kahn) para detectar ordem parcial e ciclos
    indegree: dict[str, int] = {req_id: 0 for req_id in requests}
    adj: dict[str, list[str]] = defaultdict(list)
    for pre, dep in sorted(edges):
        adj[pre].append(dep)
        indegree[dep] += 1

    queue = deque(sorted(req_id for req_id, deg in indegree.items() if deg == 0))
    topo_order: list[str] = []
    while queue:
        node = queue.popleft()
        topo_order.append(node)
        for nxt in sorted(adj[node]):
            indegree[nxt] -= 1
            if indegree[nxt] == 0:
                queue.append(nxt)

    cycle_nodes = sorted(req_id for req_id in requests if req_id not in topo_order)
    independent_reqs = sorted(
        req_id
        for req_id in requests
        if not any(pre == req_id or dep == req_id for pre, dep in edges)
    )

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

    # 5. Sobreposicoes calculadas do inventario (caso nao venham resumidas)
    inv_map: dict[str, set[str]] = defaultdict(set)
    for req_id, req_data in requests.items():
        for obj in req_data["objects"]:
            key = f"{obj['pgmid']} {obj['object']} {obj['obj_name']}"
            inv_map[key].add(req_id)
    computed_shared = [
        {"object": key, "requests": sorted(reqs)}
        for key, reqs in sorted(inv_map.items())
        if len(reqs) > 1
    ]

    return {
        "header": parsed["header"],
        "request_count": len(requests),
        "total_objects": sum(len(r["objects"]) for r in requests.values()),
        "dependencies": dep_details,
        "inversions": inversions,
        "shared_objects": computed_shared or parsed["shared_objects"],
        "external_occurrences": parsed["external_occurrences"],
        "suggested_partial_order": topo_order,
        "independent_requests": independent_reqs,
        "circular_or_blocked_requests": cycle_nodes,
    }


def format_markdown(analysis: dict) -> str:
    """Formata o resultado da analise em Markdown."""
    lines = [
        "# Resumo Deterministico da Janela de Transporte",
        "",
        f"- **Requests no lote**: {analysis['request_count']}",
        f"- **Objetos inventariados**: {analysis['total_objects']}",
        f"- **Requests sem dependência identificada**: {', '.join(analysis['independent_requests']) or 'Nenhuma'}",
        f"- **Ordem hipotética a validar no destino**: {' -> '.join(analysis['suggested_partial_order']) or 'Indisponivel'}",
        "",
    ]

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
        lines.append("## Possíveis dependências por referência textual")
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

    if analysis["external_occurrences"]:
        lines.append("## Ocorrencias Externas (Possiveis Pre-requisitos)")
        for ext in analysis["external_occurrences"]:
            lines.append(
                f"- `{ext['object']}` em `{ext['trkorr']}` ({ext['status']}) por {ext['owner']}: {ext['description']}"
            )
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
    args = parser.parse_args(argv)

    if not args.file.is_file():
        print(f"Erro: arquivo nao encontrado: {args.file}", file=sys.stderr)
        return 1

    parsed = parse_export(args.file.read_text(encoding="utf-8"))
    analysis = analyze_dependencies(parsed)

    if args.format == "json":
        print(json.dumps(analysis, ensure_ascii=False, indent=2))
    else:
        print(format_markdown(analysis))

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
