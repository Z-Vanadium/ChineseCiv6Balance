"""Regression fixtures for verify_ccb.py. No game install required."""
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch
import xml.etree.ElementTree as ET

import verify_ccb as v


class VerifyTests(unittest.TestCase):
    def setUp(self):
        folder = TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        root = patch.object(v, "ROOT", self.root)
        root.start()
        self.addCleanup(root.stop)
        self.report = v.Report()

    def write(self, name, text):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text, encoding="utf-8")
        return path

    def test_lua_comments_and_comparisons(self):
        self.write("case.lua", """--[=[
        PlayerConfiguration[1]
        ]=]
        if p:GetLeaderName() == "LEADER_X" then end
        if p:GetCivilizationName() ~= 'CIVILIZATION_Y' then end
        print("--", "LOC_CCB_X") -- LOC_CCB_UNUSED
        """)
        v.check_lua(self.report, ["case.lua"])
        self.assertEqual(len(self.report.errors), 2)
        self.assertEqual(set(v.collect_referenced_loc(["case.lua"])), {"LOC_CCB_X"})

    def test_trigger_and_error_after_missing_table(self):
        self.write("case.sql", """UPDATE GameTable SET a=1;
CREATE TABLE t(x);
CREATE TRIGGER tr AFTER INSERT ON t BEGIN
 SELECT 'a;--b'; SELECT "c;d"; END;
/* test
 */ BAD SQL;""")
        v.check_sql(self.report, ["case.sql"])
        self.assertEqual(len(self.report.errors), 1)
        self.assertIn("case.sql:6:", self.report.errors[0])

    def test_language_specific_conflict(self):
        self.write("Base/Assets/Text/test.xml",
                   "<GameData><BaseGameText><Row Tag='LOC_X'/></BaseGameText></GameData>")
        base = v.load_base_loc_tags(str(self.root))
        self.assertEqual(base, {("LOC_X", "en_US")})
        for file, code in (("french.xml", "fr_FR"), ("english.xml", "en_US")):
            path = self.write(file, f"<GameData><LocalizedText><Row Tag='LOC_X' Language='{code}'/>"
                              "</LocalizedText></GameData>")
            v.parse_lang(path, self.report, base)
        self.assertEqual(len(self.report.errors), 1)
        self.assertIn("english.xml", self.report.errors[0])

    def test_invalid_language_duplicate_and_space(self):
        path = self.write("french.xml", """<GameData><LocalizedText>
          <Replace Language="fr" Tag="LOC_X"/>
          <Row Language="fr_FR" Tag="LOC_X"/>
          <Row Language="fr_FR" Tag=" LOC_Y"/>
          <!-- <Row Tag="ignored"/> -->
        </LocalizedText></GameData>""")
        v.parse_lang(path, self.report, None)
        self.assertEqual(len(self.report.errors), 3)

    def test_indirect_art_and_duplicate_action_file(self):
        self.write("art.dep", '<D><ArtDefDependencyPaths><Element text="A.artdef"/></ArtDefDependencyPaths></D>')
        self.write("ArtDefs/A.artdef", "<Art/>")
        mod = ET.fromstring("""<Mod><Files><File>art.dep</File><File>ArtDefs/A.artdef</File></Files>
            <InGameActions><UpdateArt id="art"><File>art.dep</File><File>art.dep</File></UpdateArt></InGameActions></Mod>""")
        v.check_modinfo(self.report, mod)
        self.assertEqual(len(self.report.errors), 1)
        self.assertIn("Duplicate file", self.report.errors[0])
        self.assertFalse(self.report.warnings)

    def test_loader_uses_active_id_and_prefix(self):
        config = "config/CCB_QuestLoader.sql"
        self.write(config, "UPDATE GameCores SET PackageId='wrong', DllPrefix='Missing' WHERE GameCore='Expansion2';")
        mod = ET.fromstring(f"""<Mod id="active"><FrontEndActions><UpdateDatabase>
            <File>{config}</File></UpdateDatabase></FrontEndActions></Mod>""")
        v.check_quest_loader(self.report, mod, {config})
        self.assertEqual(len(self.report.errors), 2)
        self.assertIn("PackageId", self.report.errors[0])
        self.assertIn("DllPrefix", self.report.errors[1])

    def test_missing_own_key_in_expanded(self):
        v.check_loc_keys(self.report, {"LOC_CCB_X": {"lua/BBG_Expanded/test.lua"}},
                         {}, {}, {("LOC_CCB_X", "zh_Hans_CN")})
        self.assertIn("missing in english.xml", self.report.errors[0])

    def test_legacy_prefix_with_and_without_game(self):
        key = "BBG_LOC_TECH_MILITARY_SCIENCE_DESCRIPTION"
        rel = "sql/BBG_Expanded/legacy.sql"
        self.write(rel, f"UPDATE Technologies SET Description='{key}'; -- BBG_LOC_SKIPPED")
        refs = v.collect_referenced_loc([rel])
        self.assertEqual(set(refs), {key})
        for base in (None, set()):
            report = v.Report()
            v.check_loc_keys(report, refs, {key: "军事学"}, {}, base)
            self.assertEqual(len(report.errors), 1)
            self.assertIn(f"{key} missing in english.xml", report.errors[0])

    def test_named_and_formatted_placeholders(self):
        v.check_placeholders(self.report,
            {"SAT": "+{Amount}", "TILES": "{1_num}", "NEST": "{BBG_LOC_X}"},
            {"SAT": "+{Value}", "TILES": "{1 : plural 1?tile; other?tiles;}", "NEST": "Name"})
        self.assertEqual(len(self.report.errors), 1)
        self.assertIn("mismatch SAT", self.report.errors[0])

    def test_lua_strings_and_wrapped_comparisons(self):
        self.write("case.lua", """print("PlayerConfiguration[1]")
local example = [=[p:GetLeaderName() == 'LEADER_X']=]
if p:GetLeaderName() -- comment
    == "LEADER_X" then end
local player = PlayerConfiguration [1]""")
        v.check_lua(self.report, ["case.lua"])
        self.assertEqual(len(self.report.errors), 2)
        self.assertEqual({err.split(":")[1] for err in self.report.errors}, {"3", "5"})

    def test_missing_column_in_local_table(self):
        self.write("case.sql", """SELECT * FROM GameTable;
CREATE TEMP TABLE tmp (n INTEGER);
UPDATE tmp SET n = missing;""")
        v.check_sql(self.report, ["case.sql"])
        self.assertEqual(len(self.report.errors), 1)
        self.assertIn("case.sql:3:", self.report.errors[0])


if __name__ == "__main__":
    unittest.main()
