"""Military satellite offline checks. Pass a GS DebugGameplay.sqlite snapshot without the new feature.
Requires lupa.lua53. Run on a read-only copy; no database changes are persisted.
"""
from pathlib import Path
from collections import Counter
import sqlite3
import re
import sys
import zlib
import xml.etree.ElementTree as ET

from lupa.lua53 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "scripts"
PANEL = ROOT / "ui/ccb_satellite_panel"
MANIFEST = ET.parse(ROOT / "CCB.modinfo")
ACTIONS = MANIFEST.find("InGameActions")
FILES = [n.text for n in MANIFEST.findall("Files/File")]
FEATURE = {
    "sql/Base/CCB_MilitarySatellite.sql": "UpdateDatabase",
    "data/CCB_SatelliteIcons.xml": "UpdateIcons",
    "scripts/CCB_SatelliteRules.lua": "ImportFiles",
    "scripts/ccb_satellite.lua": "AddGameplayScripts",
    "ui/ccb_satellite_panel.xml": "AddUserInterfaces",
    "ui/ccb_satellite_panel.lua": "AddUserInterfaces",
}
for file, action in FEATURE.items():
    assert FILES.count(file) == 1 and (ROOT/file).is_file(), file
    rows = [a for a in ACTIONS if any(n.text == file for n in a.findall("File"))]
    assert len(rows) == 1 and rows[0].tag == action
    if action != "ImportFiles":
        assert rows[0].findtext("Criteria") == "XP2"
    order = rows[0].findtext("Properties/LoadOrder")
    assert sum(a.findtext("Properties/LoadOrder") == order for a in ACTIONS.findall(action)) == 1
    if file.endswith(".xml"):
        ET.parse(ROOT/file)
project_ids = {"PROJECT_CCB_MILITARY_RECON", "PROJECT_CCB_SATELLITE_REORBIT"}
icons = ET.parse(ROOT / "data/CCB_SatelliteIcons.xml")
assert {n.get("Name") for n in icons.findall("IconDefinitions/Row")} == {"ICON_"+p for p in project_ids}

def read(path):
    return path.read_text(encoding="utf-8-sig")

ui = read(PANEL.with_suffix(".lua"))
layout = ET.parse(PANEL.with_suffix(".xml"))
assert layout.find(".//Container[@ID='MarkerLayer']").get("Hidden") == "1"
marker = layout.find("./Instance[@Name='SatelliteMarker']/WorldAnchor")
assert marker is not None and {n.get("ID") for n in marker.iter()} >= {"Anchor","Icon","Badge","Count"}
assert all(n.tag in {"WorldAnchor","Image","Label"} and n.get("ConsumeMouseOver") != "1" for n in marker.iter())
assert "MapPin" not in ui + read(PANEL.with_suffix(".xml"))
for control in ("Page", "PickMap", "Strip"):
    assert layout.find(f"./*[@ID='{control}']").get("Hidden") == "1", control
ids = {n.get("ID") for n in layout.iter() if n.get("ID")}
assert set(re.findall(r"\bC\.(\w+)", ui)) <= ids
sources = "\n".join(read(ROOT/f) for f in FEATURE)
required = set(re.findall(r"LOC_(?:CCB_SAT_\w+|PROJECT_CCB_(?:MILITARY_RECON|SATELLITE_REORBIT)_\w+)",sources))
required |= {"LOC_CCB_SAT_"+key for key in re.findall(r'"([A-Z_]+)"', ui) if key not in {"COLOR_YELLOW","ICON_TECH_SATELLITES","LOC_CCB_SAT_"}}
texts = {}
for name, language in [("chinese", "zh_Hans_CN"), ("english","en_US")]:
    xml = ET.parse(ROOT / ("lang/"+name+".xml"))
    records = [x for x in xml.iter("Replace") if x.get("Language")==language]
    counts = Counter(x.get("Tag") for x in records)
    assert all(counts[k]==1 for k in required), [(k, counts[k]) for k in required if counts[k]!=1]
    preview = next(x.findtext("Text") for x in records if x.get("Tag")=="LOC_CCB_SAT_MODIFIER_DESCRIPTION")
    assert ("军事卫星+{Amount}战斗力" if name=="chinese" else "Military Satellite") in preview
    texts[language] = {x.get("Tag"): sorted(re.findall(r"\{[^}]+\}|\[ICON_\w+\]", x.findtext("Text"))) for x in records if x.get("Tag") in required}
assert texts["zh_Hans_CN"] == texts["en_US"]
print("XML, actions, UI controls, icons and localization passed", len(required))

db = sqlite3.connect(":memory:")
db.deserialize(Path(sys.argv[1]).read_bytes())
db.create_function("Make_Hash",1,lambda s:zlib.crc32(s.encode()))
db.execute("PRAGMA foreign_keys=ON")
before = set(db.execute("pragma foreign_key_check"))
baseline = db.execute("select * from ProjectCompletionModifiers").fetchall()
db.executescript(read(ROOT/"sql/Base/CCB_MilitarySatellite.sql"))
assert not set(db.execute("pragma foreign_key_check"))-before
assert baseline == db.execute("select * from ProjectCompletionModifiers").fetchall()
costs = dict(db.execute("""select ProjectType,Cost*CostMultiplier/100 from Projects,GameSpeeds
    where GameSpeedType='GAMESPEED_ONLINE' and PrereqDistrict='DISTRICT_SPACEPORT' and MaxPlayerInstances is null
    and ProjectType in ('PROJECT_CCB_MILITARY_RECON','PROJECT_CCB_SATELLITE_REORBIT')"""))
assert costs == {"PROJECT_CCB_MILITARY_RECON":400,"PROJECT_CCB_SATELLITE_REORBIT":200}
assert db.execute("select count(*) from TraitModifiers where ModifierId like 'CCB_SATELLITE_%'").fetchone()[0] == 2
assert db.execute("select count(*) from TypeTags where Type='ABILITY_CCB_SATELLITE_SUPPORT'").fetchone()[0] > 0
assert db.execute("""select s.Text,cast(a.Value as integer) from ModifierStrings s join ModifierArguments a using(ModifierId)
    where s.ModifierId='CCB_SATELLITE_STRENGTH' and s.Context='Preview' and a.Name='Amount'""").fetchall() == [
    ("LOC_CCB_SAT_MODIFIER_DESCRIPTION", 2)]
missing = db.execute("""select UnitType from Units where (Combat>0 or RangedCombat>0 or Bombard>0)
    and UnitType not in (select Type from TypeTags where Tag in
    (select Tag from TypeTags where Type='ABILITY_CCB_SATELLITE_SUPPORT'))""").fetchall()
assert not missing, missing
print("GS schema, project costs, foreign keys and military coverage passed")

lua = LuaRuntime()
g = lua.globals()
g.rules = read(SCRIPTS/"CCB_SatelliteRules.lua")
g.gameplay = read(SCRIPTS/"ccb_satellite.lua")
g.panel = ui
g.bar = read(ROOT/"ui/replacements/launchbar_ccb.lua")
g.prod = re.sub(r":(?:number|boolean|table|string)\b", "",read(ROOT/"ui/replacements/productionpanel_ccb.lua"))
g.controls = lua.table_from(sorted(ids))
lua.execute(read(Path(__file__).with_name("test_satellite.lua")))
