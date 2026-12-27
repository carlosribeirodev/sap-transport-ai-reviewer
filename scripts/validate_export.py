#!/usr/bin/env python3
"""Valida um arquivo Markdown exportado pelo Z_TRANSPORT_AI_REVIEWER."""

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


def validate_markdown(text: str) -> dict:
    """Executa validacoes estruturais, de cobertura e de seguranca no Markdown."""
    errors: list[str] = []
    warnings: list[str] = []
    security_alerts: list[dict] = []

    for section in REQUIRED_SECTIONS:
        if not re.search(rf"^##\s+{re.escape(section)}\b", text, re.MULTILINE):
            errors.append(f"Secao obrigatoria ausente: '## {section}'")

    requests_found = re.findall(r"^###\s+Request\s+([A-Z0-9_]+)", text, re.MULTILINE)
    if not requests_found:
        errors.append("Nenhuma secao '### Request <TRKORR>' encontrada.")

    inconclusive_count = len(re.findall(r"Status da comparacao\*\*:\s*Inconclusiva", text))
    if inconclusive_count:
        warnings.append(f"{inconclusive_count} objeto(s) com comparacao inconclusiva.")

    truncated_count = len(re.findall(r"Diff truncado em \d+ linhas", text))
    if truncated_count:
        warnings.append(f"{truncated_count} objeto(s) com diff truncado por limite de linhas.")

    unsupported_count = len(re.findall(r"\|\s*Nao \(somente inventario\)\s*\|", text))
    if unsupported_count:
        warnings.append(
            f"{unsupported_count} objeto(s) sem suporte a diff no MVP (somente inventario)."
        )

    lines = text.splitlines()
    for idx, line in enumerate(lines, start=1):
        for kind, pattern in SECRET_PATTERNS:
            if pattern.search(line):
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
        "requests": requests_found,
        "errors": errors,
        "warnings": warnings,
        "security_alerts": security_alerts,
        "stats": {
            "request_count": len(requests_found),
            "inconclusive_diffs": inconclusive_count,
            "truncated_diffs": truncated_count,
            "inventory_only_objects": unsupported_count,
        },
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Valida arquivo Markdown exportado pelo report Z_TRANSPORT_AI_REVIEWER."
    )
    parser.add_argument("file", type=Path, help="Caminho para o arquivo .md exportado")
    parser.add_argument("--json", action="store_true", help="Exibir resultado em JSON")
    args = parser.parse_args(argv)

    if not args.file.is_file():
        print(f"Erro: arquivo nao encontrado: {args.file}", file=sys.stderr)
        return 1

    text = args.file.read_text(encoding="utf-8")
    result = validate_markdown(text)

    if args.json:
        print(json.dumps(result, ensure_ascii=False, indent=2))
    else:
        status = "VALIDO" if result["valid"] else "INVALIDO"
        print(f"Status: {status}")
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

    return 0 if result["valid"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
