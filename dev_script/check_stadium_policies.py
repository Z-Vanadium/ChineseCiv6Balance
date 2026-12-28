"""Replay stadium and strategic policy changes against a GS DebugGameplay.sqlite copy."""
from pathlib import Path
import re
import sqlite3
import sys
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
MATCH = re.compile(r"STADIUM_(10|20)_POPULATION_TOURISM|BBG_POLICY_GIVE_FREE_|"
                   r"(DRILL_MANUALS|RESOURCE_MANAGEMENT)_ADDITIONAL_", re.I)


def statements():
    actions = ET.parse(ROOT / "CCB.modinfo").findall("InGameActions/UpdateDatabase")
    for action in sorted(actions, key=lambda a: int(a.findtext("Properties/LoadOrder", "0"))):
        for node in action.findall("File"):
            path = node.text.strip()
            if path not in ("sql/Base/Buildings.sql", "sql/Base/Policies.sql", "sql/XP2/Policies.sql"):
                continue
            sql = (ROOT / path).read_text(encoding="utf-8-sig")
            for stmt in re.sub(r"--[^\n]*", "", sql).split(";"):
                if MATCH.search(stmt):
                    yield stmt


db = sqlite3.connect(":memory:")
db.deserialize(Path(sys.argv[1]).read_bytes())
# Reset just these rows in memory so an already modded snapshot cannot mask a no-op.
db.execute("PRAGMA foreign_keys=OFF")
for table in ("PolicyModifiers", "ModifierArguments", "Modifiers"):
    db.execute(f"DELETE FROM {table} WHERE ModifierId GLOB 'BBG_POLICY_GIVE_FREE_*'")
db.execute("""UPDATE ModifierArguments SET Value=1 WHERE Name='Amount' AND
    (ModifierId GLOB 'DRILL_MANUALS_ADDITIONAL_*' OR ModifierId GLOB 'RESOURCE_MANAGEMENT_ADDITIONAL_*')""")
for threshold, vanilla in ((10, 2), (20, 5)):
    db.execute("UPDATE ModifierArguments SET Value=? WHERE ModifierId=? AND Name='Amount'",
               (vanilla, f"STADIUM_{threshold}_POPULATION_TOURISM"))
for statement in statements():
    db.execute(statement)

tiers = db.execute("""
    SELECT CAST(r.Value AS INTEGER), CAST(a.Value AS INTEGER)
    FROM BuildingModifiers b JOIN Modifiers m USING(ModifierId)
    JOIN ModifierArguments a USING(ModifierId)
    JOIN RequirementSetRequirements s ON s.RequirementSetId=m.SubjectRequirementSetId
    JOIN Requirements q USING(RequirementId) JOIN RequirementArguments r USING(RequirementId)
    WHERE b.BuildingType='BUILDING_STADIUM' AND m.ModifierType='MODIFIER_PLAYER_DISTRICT_ADJUST_TOURISM_CHANGE'
      AND q.RequirementType='REQUIREMENT_CITY_HAS_X_POPULATION' AND a.Name='Amount' AND r.Name='Amount'
    ORDER BY 1""").fetchall()
assert tiers == [(10, 6), (20, 15)], tiers
for policy, resources in (("DRILL_MANUALS", ("COAL", "NITER")),
                          ("RESOURCE_MANAGEMENT", ("OIL", "ALUMINUM")),
                          ("EQUESTRIAN_ORDERS", ("HORSE", "IRON"))):
    for key in resources:
        resource = "RESOURCE_" + ("HORSES" if key == "HORSE" else key)
        amounts = dict(db.execute("""
            SELECT p.ModifierId, CAST(a.Value AS INTEGER)
            FROM PolicyModifiers p JOIN ModifierArguments a USING(ModifierId)
            JOIN ModifierArguments r USING(ModifierId)
            WHERE p.PolicyType=? AND a.Name='Amount' AND r.Name='ResourceType' AND r.Value=?""",
            ("POLICY_" + policy, resource)))
        early = policy == "EQUESTRIAN_ORDERS"
        assert amounts.get("BBG_POLICY_GIVE_FREE_" + key) == (2 if early else 4), amounts
        if not early:
            assert amounts.get(f"{policy}_ADDITIONAL_{key}_EXTRACTION") == 2, amounts
print("GS stadium tourism tiers and strategic resource policy bonuses passed")
