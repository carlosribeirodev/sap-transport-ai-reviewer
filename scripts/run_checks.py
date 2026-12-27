#!/usr/bin/env python3
"""Testes automatizados para os scripts e exemplos sinteticos do repositorio."""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "scripts"))

from analyze_window import analyze_dependencies, parse_export  # noqa: E402
from validate_export import validate_markdown  # noqa: E402


class TestTransportScripts(unittest.TestCase):
    def test_example_01_valid_low_risk(self) -> None:
        path = ROOT / "examples" / "01-request-simples-baixo-risco" / "input.md"
        text = path.read_text(encoding="utf-8")
        val = validate_markdown(text)
        self.assertTrue(val["valid"])
        self.assertEqual(val["requests"], ["DEVK900101"])
        self.assertEqual(val["security_alerts"], [])

        analysis = analyze_dependencies(parse_export(text))
        self.assertEqual(analysis["request_count"], 1)
        self.assertEqual(analysis["total_objects"], 2)
        self.assertEqual(analysis["shared_objects"], [])

    def test_example_02_performance_and_auth(self) -> None:
        path = ROOT / "examples" / "02-performance-e-autorizacao" / "input.md"
        text = path.read_text(encoding="utf-8")
        val = validate_markdown(text)
        self.assertTrue(val["valid"])
        self.assertEqual(val["requests"], ["DEVK900201"])

        analysis = analyze_dependencies(parse_export(text))
        self.assertEqual(analysis["request_count"], 1)
        self.assertEqual(analysis["total_objects"], 1)

    def test_example_03_golive_window_inversions_and_overlaps(self) -> None:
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


if __name__ == "__main__":
    suite = unittest.defaultTestLoader.loadTestsFromTestCase(TestTransportScripts)
    result = unittest.TextTestRunner(verbosity=2).run(suite)
    raise SystemExit(0 if result.wasSuccessful() else 1)
