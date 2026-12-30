"""Run offline tests with the Luau interpreter on PATH."""
from pathlib import Path
import subprocess
import tempfile

from stations import ROOT, render


with tempfile.TemporaryDirectory() as tmp:
    for test, client in [
        ("burner", "afterburner"),
        ("cobra", "cobra_tvc"),
        ("hud", "hud"),
        ("paint", "menyoo_liveries"),
        ("payloads", "payloads"),
    ]:
        code = render() if test == "payloads" else (
            ROOT / f"scripts/su35_{client}.luau"
        ).read_text(encoding="utf-8")
        harness = (ROOT / f"tests/test_{test}.luau").read_text(encoding="utf-8")
        marker = "--[[__CLIENT__]]"
        if harness.count(marker) != 1:
            raise ValueError(test)
        path = Path(tmp) / f"{test}.luau"
        path.write_text(harness.replace(marker, code), encoding="utf-8")
        result = subprocess.check_output(["luau", path], text=True)
        if not result.strip().splitlines()[-1].startswith("PASS"):
            raise RuntimeError(result)
        print(result.strip())
