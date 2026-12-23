"""从现行中英文 XML 同步研究面板热重载备用文本。加 --check 只检查一致性。"""
import argparse
import json
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
PANEL = ROOT / "ui/ccb_research_panel.lua"
BEGIN = "-- BEGIN GENERATED RESEARCH TEXT"
END = "-- END GENERATED RESEARCH TEXT"

# 2026-12-20 仅收录双栏面板使用的词条。文案在 lang 中维护。
KEYS = """
PANEL_TITLE BTN_FOUND_GENERIC CHARGES_FMT LIST TOTAL TREASURY
POINTS_LABEL GOLD_LABEL PRODUCTION_LABEL REQUIREMENTS PROGRESS
TECH CIVIC MET MISSING EFFECT_LABEL EFFECT_GUIDANCE EFFECT_URANIUM_ENRICH EFFECT_PARTICLE_CANNON EFFECT_CITY_DEFENSE
ESTIMATE FOOTER_TEXT FOOTER_ESTIMATE
""".split()
STATES = "READY LOCKED NO_POINT NO_GOLD NO_CITY PENDING BUSY FUNDED COMPLETE UNAVAILABLE".split()
TAGS = ["LOC_CCB_RESEARCH_" + key for key in KEYS]
TAGS += ["LOC_CCB_RESEARCH_" + prefix + state for prefix in ("STATE_", "HELP_") for state in STATES]
TAGS += ["LOC_PROJECT_CCB_ADV_GUIDANCE_NAME", "LOC_PROJECT_CCB_URANIUM_ENRICH_NAME", "LOC_PROJECT_CCB_PARTICLE_CANNON_NAME", "LOC_PROJECT_CCB_CITY_DEFENSE_NAME"]


def strings(filename, language):
    data = {}
    for row in ET.parse(ROOT / "lang" / filename).iter("Replace"):
        tag = row.get("Tag")
        if row.get("Language") == language and tag in TAGS:
            if tag in data or not row.findtext("Text"):
                raise ValueError(f"{language}: invalid {tag}")
            data[tag] = row.findtext("Text")
    return data


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    cn = strings("chinese.xml", "zh_Hans_CN")
    en = strings("english.xml", "en_US")
    lines = ["local backup = {"]
    for key in TAGS:
        values = ", ".join(json.dumps(d[key], ensure_ascii=False) for d in (cn, en))
        lines.append(f"\t{key} = {{ {values} }},")
    lines.append("};")
    with PANEL.open(encoding="utf-8", newline="") as src:
        previous = src.read()
    if previous.count(BEGIN) != 1 or previous.count(END) != 1:
        raise ValueError("Expected one generated block")
    nl = "\r\n" if "\r\n" in previous else "\n"
    start = previous.index(BEGIN) + len(BEGIN)
    new = previous[:start] + nl + nl.join(lines) + nl + previous[previous.index(END, start):]
    if new != previous:
        if args.check:
            raise SystemExit("Re-run dev_script/sync_research_ui_text.py to refresh the fallback")
        with PANEL.open("w", encoding="utf-8", newline="") as dest:
            dest.write(new)
    print(f"Research UI: {len(TAGS)} keys in zh_Hans_CN and en_US")


if __name__ == "__main__":
    main()
