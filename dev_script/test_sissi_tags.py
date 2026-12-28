"""Verify the actual Finland.sql tag reset with and without the Expanded ability."""
from pathlib import Path
import sqlite3
import unittest


SQL = (Path(__file__).resolve().parents[1] / "sql/BBG_Expanded/Finland.sql").read_text(encoding="utf-8-sig")
START = SQL.index("DELETE FROM TypeTags WHERE Type='UNIT_MER_SISSI'")
RESET = SQL[START:SQL.index("DELETE FROM UnitAiInfos WHERE UnitType='UNIT_MER_SISSI'", START)]


class SissiTags(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(":memory:")
        self.addCleanup(self.db.close)
        self.db.executescript("""
            CREATE TABLE TypeTags (Type TEXT, Tag TEXT, PRIMARY KEY (Type, Tag));
            INSERT INTO TypeTags VALUES
                ('UNIT_INFANTRY', 'CLASS_MELEE'),
                ('UNIT_MER_SISSI', 'CLASS_RANGED'),
                ('UNIT_MER_SISSI', 'CLASS_MER_SISSI');
        """)

    def tags(self):
        return {row[0] for row in self.db.execute(
            "SELECT Tag FROM TypeTags WHERE Type='UNIT_MER_SISSI'")}

    def test_preserves_unique_ability_and_infantry_tags(self):
        self.db.executescript("""
            INSERT INTO TypeTags VALUES
                ('ABILITY_MER_SISSI', 'CLASS_MER_SISSI'),
                ('ABILITY_MER_SISSI', 'CLASS_OTHER');
        """)
        for _ in range(2):
            self.db.executescript(RESET)
            self.assertEqual(self.tags(), {"CLASS_MELEE", "CLASS_MER_SISSI"})

    def test_missing_ability_does_not_add_a_dangling_tag(self):
        self.db.executescript(RESET)
        self.assertEqual(self.tags(), {"CLASS_MELEE"})


if __name__ == "__main__":
    unittest.main()
