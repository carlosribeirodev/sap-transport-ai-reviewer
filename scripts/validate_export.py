#!/usr/bin/env python3
"""Valida um arquivo Markdown exportado pelo Z_TRANSPORT_AI_REVIEWER (schema 1.0 legado e 2.0)."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

REQUIRED_SECTIONS = [
    "Cabecalho do Lote",
    "Requests e Inventario",
    "Visao da Janela",
]

SAP_ICON_PATTERN = re.compile(r"@[0-9A-Za-z_]{2,5}(?:\\Q[^@]*)?@")

SECRET_PATTERNS = [
    (
        "possivel_credencial",
        re.compile(
            r"(?i)\b(password|passwd|pwd|secret|api_key|apikey|token|bearer)\b\s*[:=]\s*['\"][^'\"]{4,}['\"]"
        ),
    ),
    (
        "chave_privada",
        re.compile(r"-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    ),
    (
        "email",
        re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}\b"),
    ),
    (
        "cpf_formatado",
        re.compile(r"\b\d{3}\.\d{3}\.\d{3}-\d{2}\b"),
    ),
]

STATUS_BUCKET_MAP = {
    "Comparado": "compared",
    "Comparado (com ressalvas)": "compared",
    "Sem diferencas": "no_diff",
    "Novo objeto (comprovado)": "new_proven",
    "Novo objeto / sem base anterior": "new_proven",
    "Sem base anterior (contexto ativo)": "no_base_context",
    "Excluido": "deleted",
    "Inativo / Ausente": "inactive_missing",
    "Falha de leitura / Sem autorizacao": "read_or_auth_err",
    "DDIC enriquecido (metadados ativos)": "ddic_enriched",
    "Nao suportado para diff no MVP": "inventory_only_objects",
    "Inconclusiva": "inconclusive_diffs",
}


def detect_schema_version(text: str) -> str:
    """Detecta a versao do schema do export Markdown."""
    m = re.search(r"^- \*\*Versao do schema\*\*:\s*(.+)$", text, re.MULTILINE)
    if m:
        return m.group(1).strip()
    return "1.0 (legado)"


def pseudonymize_users(text: str) -> tuple[str, int]:
    """Pseudonimiza usuarios SAP de forma consistente em metadados conhecidos."""
    mapping: dict[str, str] = {}

    def map_user(raw: str) -> str:
        clean = raw.strip()
        if not clean or clean.startswith("USR_") or clean in {"-", "N/A", "Nao informado"}:
            return raw
        if clean not in mapping:
            mapping[clean] = f"USR_{len(mapping) + 1:03d}"
        return mapping[clean]

    # 1. Responsavel no cabecalho da request
    out = re.sub(
        r"^(- \*\*Responsavel\*\*:\s*)([^\s|]+)",
        lambda m: f"{m.group(1)}{map_user(m.group(2))}",
        text,
        flags=re.MULTILINE,
    )

    # 2. Tasks: - `DEVK900102` (... parenteses aninhados ...) - USER: descricao
    out = re.sub(
        r"^(- `[A-Z0-9_]+`\s*\(.*?\)\s*-\s*)([^:\s]+)(\s*:)",
        lambda m: f"{m.group(1)}{map_user(m.group(2))}{m.group(3)}",
        out,
        flags=re.MULTILINE,
    )

    # 3. Tabela de historico VRSD: | versao | request | autor | data | hora |
    def replace_vrsd_row(match: re.Match[str]) -> str:
        return f"{match.group(1)}{map_user(match.group(2))}{match.group(3)}"

    out = re.sub(
        r"^(\|\s*\d{5}\s*\|\s*[A-Z0-9_]*\s*\|\s*)([^|\s]+)(\s*\|\s*\d{4}-\d{2}-\d{2}\s*\|)",
        replace_vrsd_row,
        out,
        flags=re.MULTILINE,
    )

    # 4. Tabela de ocorrencias externas (7 ou 9 colunas)
    lines = out.splitlines()
    in_ext = False
    new_lines: list[str] = []
    for line in lines:
        if line.startswith("### Ocorrencias em Outras Requests"):
            in_ext = True
            new_lines.append(line)
            continue
        if in_ext and line.startswith("### "):
            in_ext = False
        if in_ext and line.startswith("|") and not line.startswith("| Objeto") and not line.startswith("|---"):
            parts = line.split("|")
            # 9 cols -> index 7 is Usuario; 7 cols -> index 5 is Usuario
            if len(parts) >= 10:
                user_idx = 7
                parts[user_idx] = f" {map_user(parts[user_idx].strip())} "
                line = "|".join(parts)
            elif len(parts) >= 8:
                user_idx = 5
                parts[user_idx] = f" {map_user(parts[user_idx].strip())} "
                line = "|".join(parts)
        if line.startswith("|") and re.match(r"^\|[^|]*\|\s*CORR\s*\|", line):
            parts = line.split("|")
            if len(parts) >= 6:
                parts[4] = " [omitido] "
                line = "|".join(parts)
        new_lines.append(line)

    return "\n".join(new_lines), len(mapping)


def validate_markdown(text: str) -> dict:
    """Executa validacoes estruturais, de cobertura e de seguranca no Markdown."""
    errors: list[str] = []
    warnings: list[str] = []
    security_alerts: list[dict] = []

    schema_version = detect_schema_version(text)

    for section in REQUIRED_SECTIONS:
        if not re.search(rf"^##\s+{re.escape(section)}\b", text, re.MULTILINE):
            errors.append(f"Secao obrigatoria ausente: '## {section}'")

    requests_found = re.findall(r"^###\s+Request\s+([A-Z0-9_]+)", text, re.MULTILINE)
    if not requests_found:
        errors.append("Nenhuma secao '### Request <TRKORR>' encontrada.")

    stats: dict[str, int] = {
        "request_count": len(requests_found),
        "compared": 0,
        "no_diff": 0,
        "new_proven": 0,
        "no_base_context": 0,
        "deleted": 0,
        "inactive_missing": 0,
        "read_or_auth_err": 0,
        "ddic_enriched": 0,
        "inconclusive_diffs": 0,
        "truncated_diffs": 0,
        "inventory_only_objects": 0,
        "corr_entries": 0,
        "e071k_objects": 0,
        "toc_base_warnings": 0,
    }

    for status_raw in re.findall(r"Status da comparacao\*\*:\s*(.+)$", text, re.MULTILINE):
        status_clean = status_raw.strip()
        bucket = STATUS_BUCKET_MAP.get(status_clean)
        if bucket:
            stats[bucket] += 1
        elif "Inconclusiva" in status_clean:
            stats["inconclusive_diffs"] += 1

    # Fallback para contagem no inventario quando a secao de diffs nao existe (ex.: BASICA)
    if stats["inventory_only_objects"] == 0:
        stats["inventory_only_objects"] = len(
            re.findall(r"\|\s*Nao \(somente inventario\)\s*\|", text)
        )

    stats["truncated_diffs"] = len(
        re.findall(r"(?:Diff|Conteudo inicial|Lista de campos DDIC)\s+[tT]runcado em \d+|[tT]runcado em \d+ linhas", text)
    )
    stats["corr_entries"] = len(re.findall(r"\|\s*CORR\s*\|\s*[A-Z0-9_]+\s*\|", text))
    stats["e071k_objects"] = len(
        re.findall(r"^\|\s*R3TR\s*\|\s*(?:TABU|VDAT)\s*\|", text, re.MULTILINE)
    )
    stats["toc_base_warnings"] = len(
        re.findall(r"Qualidade da base\*\*:\s*.*Transporte de Copia", text)
    )

    # Avisos de cobertura e lacunas
    if stats["inconclusive_diffs"]:
        warnings.append(f"{stats['inconclusive_diffs']} objeto(s) com comparacao inconclusiva.")
    if stats["no_base_context"]:
        warnings.append(
            f"{stats['no_base_context']} objeto(s) sem base anterior no VRSD (exportado como contexto ativo sem '+')."
        )
    if stats["read_or_auth_err"]:
        warnings.append(f"{stats['read_or_auth_err']} objeto(s) com falha de leitura ou sem autorizacao.")
    if stats["inactive_missing"]:
        warnings.append(f"{stats['inactive_missing']} objeto(s) inativo(s) ou ausente(s) no sistema de origem.")
    if stats["truncated_diffs"]:
        warnings.append(f"{stats['truncated_diffs']} item(ns) truncado(s) por limite de linhas/campos.")
    if stats["inventory_only_objects"]:
        warnings.append(
            f"{stats['inventory_only_objects']} objeto(s) sem suporte a diff no MVP (somente inventario)."
        )
    if stats["corr_entries"]:
        warnings.append(
            f"{stats['corr_entries']} registro(s) de controle/liberacao (CORR) separado(s) do inventario de codigo."
        )
    if stats["e071k_objects"]:
        warnings.append(
            f"{stats['e071k_objects']} objeto(s) TABU/VDAT com resumo seguro E071K (confirmar chaves sensiveis/genericas no SAP)."
        )
    if stats["toc_base_warnings"]:
        warnings.append(
            f"{stats['toc_base_warnings']} comparacao(oes) com base VRSD originada em Transporte de Copia (T)."
        )

    if re.search(r"^- \*\*(?:Sistema de destino|Destino configurado)\*\*:\s*/RELEASED/\s*$", text, re.MULTILINE | re.IGNORECASE):
        warnings.append(
            "Destino '/RELEASED/' detectado: valor tecnico preservado, porem destino indeterminado (confirmar sistema real no STMS)."
        )

    targets_found = sorted(
        {
            t.strip()
            for t in re.findall(r"^- \*\*Destino configurado\*\*:\s*(.+)$", text, re.MULTILINE)
            if t.strip()
        }
    )
    if len(targets_found) > 1:
        warnings.append(
            f"Destinos divergentes entre requests no lote: {', '.join(targets_found)}."
        )

    # Verifica segredos e PII (remove tokens de icones SAP antes da deteccao de email)
    lines = text.splitlines()
    for idx, line in enumerate(lines, start=1):
        for kind, pattern in SECRET_PATTERNS:
            target_line = SAP_ICON_PATTERN.sub(" ", line) if kind == "email" else line
            if pattern.search(target_line):
                security_alerts.append(
                    {
                        "line": idx,
                        "type": kind,
                        "preview": line.strip()[:100],
                    }
                )

    if security_alerts:
        warnings.append(
            f"{len(security_alerts)} alerta(s) de possivel segredo ou dado pessoal; revisar antes de enviar para LLM em nuvem."
        )

    return {
        "valid": len(errors) == 0,
        "schema_version": schema_version,
        "requests": requests_found,
        "errors": errors,
        "warnings": warnings,
        "security_alerts": security_alerts,
        "stats": stats,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Valida arquivo Markdown exportado pelo report Z_TRANSPORT_AI_REVIEWER."
    )
    parser.add_argument("file", type=Path, help="Caminho para o arquivo .md exportado")
    parser.add_argument("--json", action="store_true", help="Exibir resultado em JSON")
    parser.add_argument(
        "--strict-secrets",
        action="store_true",
        help="Retorna codigo de erro (2) se houver alertas de segredo ou dado pessoal",
    )
    parser.add_argument(
        "--pseudonymize-out",
        type=Path,
        help="Opcional: grava copia com usuarios pseudonimizados de forma consistente (USR_NNN)",
    )
    args = parser.parse_args(argv)

    if not args.file.is_file():
        print(f"Erro: arquivo nao encontrado: {args.file}", file=sys.stderr)
        return 1

    text = args.file.read_text(encoding="utf-8")

    if args.pseudonymize_out:
        pseudo_text, mapped_count = pseudonymize_users(text)
        args.pseudonymize_out.write_text(pseudo_text, encoding="utf-8")
        if not args.json:
            print(f"Pseudonimizacao gravada em {args.pseudonymize_out} ({mapped_count} usuario(s) mapeado(s)).")
        text = pseudo_text

    result = validate_markdown(text)

    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        status = "VALIDO" if result["valid"] else "INVALIDO"
        print(f"Status: {status} (schema {result['schema_version']})")
        print(f"Requests ({len(result['requests'])}): {', '.join(result['requests']) or '-'}")
        if result["errors"]:
            print("Erros:")
            for err in result["errors"]:
                print(f"  - {err}")
        if result["warnings"]:
            print("Avisos:")
            for warn in result["warnings"]:
                print(f"  - {warn}")
        if result["security_alerts"]:
            print("Alertas de seguranca/privacidade:")
            for alert in result["security_alerts"]:
                print(f"  - Linha {alert['line']} [{alert['type']}]: {alert['preview']}")

    if not result["valid"]:
        return 1
    if args.strict_secrets and result["security_alerts"]:
        return 2
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
