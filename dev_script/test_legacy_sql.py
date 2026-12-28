"""Replay selected BBG SQL against empty tables with the relevant primary keys."""
from pathlib import Path
import re
import sqlite3
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def source(path):
    return (ROOT / "sql" / path).read_text(encoding="utf-8-sig")


class LegacySQL(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript("""
            CREATE TABLE RequirementSets(RequirementSetId PRIMARY KEY, RequirementSetType);
            CREATE TABLE Requirements(RequirementId PRIMARY KEY, RequirementType, Inverse);
            CREATE TABLE RequirementSetRequirements(RequirementSetId, RequirementId,
                PRIMARY KEY(RequirementSetId, RequirementId));
            CREATE TABLE RequirementArguments(RequirementId, Name, Value, PRIMARY KEY(RequirementId, Name));
            CREATE TABLE Modifiers(ModifierId PRIMARY KEY, ModifierType, OwnerRequirementSetId, SubjectRequirementSetId);
            CREATE TABLE ModifierArguments(ModifierId, Name, Value TEXT, PRIMARY KEY(ModifierId, Name));
            CREATE TABLE ModifierStrings(ModifierId, Context, Text, PRIMARY KEY(ModifierId, Context));
            CREATE TABLE TraitModifiers(TraitType, ModifierId, PRIMARY KEY(TraitType, ModifierId));
        """)

    def test_alliance_requirements_are_shared(self):
        actions = ET.parse(ROOT / "CCB.modinfo").findall("InGameActions/UpdateDatabase")
        paths = [e.text.strip() for action in sorted(actions, key=lambda x: int(x.findtext("Properties/LoadOrder","0")))
                 for e in action.findall("File")]
        self.assertLess(paths.index("sql/Base/Sumer.sql"), paths.index("sql/Base/Sumer_XP1_or_XP2.sql"))
        base = source("Base/Sumer.sql")
        self.db.executescript(base[base.rindex("INSERT INTO RequirementSets"):])
        self.db.executescript(source("Base/Sumer_XP1_or_XP2.sql"))
        rows = self.db.execute("""SELECT ModifierId, Value FROM Modifiers JOIN ModifierArguments USING(ModifierId)
            JOIN RequirementSets ON OwnerRequirementSetId=RequirementSetId
            WHERE Name='Amount' ORDER BY ModifierId""").fetchall()
        self.assertEqual(rows, [(f"BBG_SUMMER_COMBAT_ALLY_{n}", str(n)) for n in (1, 2, 3)])

    def test_mali_without_poland(self):
        sql = source("Base/Beliefs.sql")
        self.db.executescript(sql[sql.index("-- Shared religion checks"):])
        for key, count in (("BBG_PLAYER_FOUNDED_RELIGION_REQSET", 1),
                           ("REQUIRES_PLAYER_COMPLETED_RELIGION_RELIC_CPLMOD", 3)):
            self.assertIn(key, source("XP2/Mali.sql"))
            rows = self.db.execute("""SELECT RequirementId FROM RequirementSets
                JOIN RequirementSetRequirements USING(RequirementSetId) WHERE RequirementSetId=?""", (key,)).fetchall()
            self.assertEqual(len(rows), count)
        self.assertEqual(self.db.execute("""SELECT COUNT(*) FROM RequirementArguments a
            JOIN RequirementSets s ON s.RequirementSetId=a.Value
            WHERE a.Name='RequirementSetId' AND s.RequirementSetType='REQUIREMENTSET_TEST_ANY'""").fetchone()[0], 3)

    def test_johannesburg_children(self):
        sql = source("NFP/Babylon.sql")
        for stmt in re.findall(r"INSERT INTO (?:Modifiers|ModifierArguments|TraitModifiers)\s*\(.*?;", sql, re.S):
            if "BBG_MINOR_CIV_JOHANNESBURG_" in stmt:
                self.db.execute(stmt)
        rows = self.db.execute("""SELECT p.ModifierId, a.Value FROM TraitModifiers p
            JOIN ModifierArguments a USING(ModifierId) JOIN Modifiers m ON m.ModifierId=a.Value
            WHERE p.TraitType='MINOR_CIV_JOHANNESBURG_TRAIT' AND a.Name='ModifierId'
              AND m.ModifierType='MODIFIER_PLAYER_CITIES_ADJUST_CITY_YIELD_CHANGE'""").fetchall()
        self.assertEqual(len(set(child for _, child in rows)), 9)
        def args(key):
            return dict(self.db.execute("SELECT Name,Value FROM ModifierArguments WHERE ModifierId=?", (key,)))
        for parent, child in rows:
            self.assertEqual(args(parent), {"ModifierId": child})
            self.assertEqual(args(child), {"YieldType": "YIELD_PRODUCTION", "Amount": "1"})

    def test_targeted_updates(self):
        for path, modifier, name, before, after in (
            ("NFP/Gaul.sql", "TRAIT_GRANT_CULTURE_UNIT_TRAINED", "UnitProductionPercent", "20", "25"),
            ("XP1/Buildings.sql", "FERRIS_WHEEL_TOURISM", "Amount", "2", "6"),
            ("XP1/Buildings.sql", "AQUATICS_CENTER_WONDER_TOURISM", "Amount", "2", "6"),
        ):
            self.db.execute("INSERT INTO ModifierArguments VALUES(?,?,?)", (modifier, name, before))
            for stmt in re.findall("UPDATE ModifierArguments [^;]+;", source(path)):
                if modifier in stmt:
                    self.db.execute(stmt)
            actual = self.db.execute("SELECT Value FROM ModifierArguments WHERE ModifierId=? AND Name=?",
                                     (modifier, name)).fetchone()
            self.assertEqual(actual, (after,), modifier)


if __name__ == "__main__":
    unittest.main()
