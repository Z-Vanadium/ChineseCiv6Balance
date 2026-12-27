"""2026-12-27 离线检查。python dev_script/check_forest_fire.py <游戏目录> <GS 玩法库副本>"""
import re
import sqlite3
import sys
from pathlib import Path
from xml.etree import ElementTree as ET

WOODS = "RANDOM_EVENT_FOREST_FIRE"
JUNGLE = "RANDOM_EVENT_JUNGLE_FIRE"
PLANTED = "FEATURE_CCB_PLANTED_FOREST"
POPLAR = "FEATURE_CCB_POPLAR"
FOREST = "FEATURE_FOREST"
TREES = {FOREST, PLANTED, POPLAR}
TABLES = ("RandomEvent_Yields", "RandomEvent_Features")


def scripts(root):
    nodes = ET.parse(root / "CCB.modinfo").findall("InGameActions/UpdateDatabase")
    for node in sorted(nodes, key=lambda item: int(item.findtext("Properties/LoadOrder") or 0)):
        for file in node.findall("File"):
            if file.text.endswith(("/CCB_PlantedForest.sql", "/CCB_Poplar.sql",
                                   "/new_bbg_disasters.sql", "/CCB_PlantedForestRules.sql")):
                yield (root / file.text).read_text(encoding="utf-8-sig")


def vanilla(db, game, mode):
    files = ["GranColombia_Maya_Expansion2.xml"]
    if mode:
        files.append("GranColombia_Maya_RandomEvents_MODE.xml")
    for file in files:
        data = ET.parse(game / "DLC/GranColombia_Maya/Data" / file)
        for table in TABLES:
            for row in data.findall(table + "/Row"):
                if "_FIRE" not in row.get("RandomEventType", ""):
                    continue
                keys = ",".join(row.attrib)
                marks = ",".join("?" for _ in row.attrib)
                values = [1 if v == "true" else v for v in row.attrib.values()]
                db.execute(f"INSERT INTO {table} ({keys}) VALUES ({marks})", values)


def check(db, mode):
    suffixes = ["", "_TRIGGERED"] if mode else [""]
    for suffix in suffixes:
        end = 8 if suffix else 6
        for event, targets, feature, reward in [
            (WOODS + suffix, TREES, FOREST, "YIELD_FOOD"),
            (JUNGLE + suffix, {"FEATURE_JUNGLE"}, "FEATURE_JUNGLE", "YIELD_PRODUCTION")
        ]:
            eligible = db.execute("SELECT FeatureType FROM RandomEvent_Features WHERE RandomEventType=?", (event,))
            assert {r[0] for r in eligible} == targets, event
            rows = list(db.execute("""SELECT Turn,FeatureType,YieldType,Amount,Percentage,ReplaceFeature
                FROM RandomEvent_Yields WHERE RandomEventType=? ORDER BY Turn""", (event,)))
            assert [r[0] for r in rows] == [0, 3 if suffix else 2, end], (event, rows)
            tree = feature.split("_")[-1]
            assert [r[1] for r in rows] == [f"FEATURE_BURNING_{tree}", f"FEATURE_BURNT_{tree}", feature]
            assert [r for r in rows if r[3]] == [(end, feature, reward, 1, 100, 1)], (event, rows)
            assert all(r[4:] == (100, 1) for r in rows), rows


def run(root, game, snapshot):
    src = sqlite3.connect(snapshot.resolve().as_uri() + "?mode=ro&immutable=1", uri=True)
    # 只在内存中重放林火部分。使用游戏提供的主键与字段，不复制活动存档。
    for mode in [False, True]:
        db = sqlite3.connect(":memory:")
        for table in TABLES:
            db.execute(src.execute("SELECT sql FROM sqlite_master WHERE name=?", (table,)).fetchone()[0])
        vanilla(db, game, mode)
        files = list(scripts(root))
        assert len(files) == 4
        for repeat in range(2):
            for sql in files:
                for stmt in re.sub(r"--[^\n]*", "", sql).split(";"):
                    if re.search(r"\bRandomEvent_(Yields|Features)\b", stmt, re.I):
                        db.execute(stmt)
            check(db, mode)
        if not mode:
            assert not db.execute("SELECT 1 FROM RandomEvent_Yields WHERE RandomEventType LIKE '%TRIGGERED'").fetchone()
        db.close()
    src.close()
    print("PASS natural and triggered fires, one reward, eligibility, phase timing, repeated SQL")


if __name__ == "__main__":
    run(Path.cwd(), Path(sys.argv[1]), Path(sys.argv[2]))
