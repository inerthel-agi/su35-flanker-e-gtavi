"""Expand the public rack configuration into the runtime Luau script."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def render():
    config = json.loads((ROOT / "config/stations.json").read_bytes())
    profiles = config["profiles"]
    if config["default"] != 2 or [p["name"] for p in profiles] != [
        "Clean", "Air Superiority", "Interceptor", "Full Loadout"
    ]:
        raise ValueError("Profile order must match the Menyoo menu")
    rows = []
    for name, (tag, x, y, z) in config["racks"].items():
        uses = ",".join(f"[{i}]=true" for i, p in enumerate(profiles, 1) if name in p["racks"])
        for side in (-1, 1) if x else (0,):
            slot = name + {-1: "L", 0: "", 1: "R"}[side]
            rows.append(
                f'    {{name="{slot}", model=vise.mm3_64("it_su35_{tag}"), '
                f'x={side*x:g}, y={y:g}, z={z:g}, side={side}, '
                f'pod={str(tag=="pod").lower()}, use={{{uses}}}}},'
            )
    template = (ROOT / "scripts/payloads.luau").read_text(encoding="utf-8")
    marker = "--[[__STATIONS__]]"
    if len(rows) != 12 or template.count(marker) != 1:
        raise ValueError("Expected 12 stations and one insertion marker")
    return template.replace(marker, "\n".join(rows))


if __name__ == "__main__":
    path = ROOT / "out/su35_payloads.luau"
    path.parent.mkdir(exist_ok=True)
    path.write_text(render(), encoding="utf-8")
    print(path)
