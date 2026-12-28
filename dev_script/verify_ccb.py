#!/usr/bin/env python3
"""Static verification for CCB (ChineseCiv6Balance).

Checks modinfo integrity, localization conventions, SQL syntax (statement by
statement) and a few high-confidence Lua invariants. Exit 0 when all required
checks pass.

Usage:
    python3 dev_script/verify_ccb.py            # run from anywhere
    python3 dev_script/verify_ccb.py --strict   # turn LoadOrder warnings into errors

Optional environment:
    CIV6_GAME_DIR   path to "Sid Meier's Civilization VI" (Steam common dir).
                    When set, LOC_ keys referenced by CCB source are compared
                    against the base-game text and every CCB-defined key must
                    exist in lang/english.xml AND lang/chinese.xml. Without it,
                    only BBG and CCB keys (including BBG_LOC_*) are checked.
"""

from __future__ import annotations

import os
import re
import sqlite3
import sys
import xml.etree.ElementTree as ET
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODINFO = ROOT / "CCB.modinfo"
STRICT = "--strict" in sys.argv

# Criteria that cannot be active together (WIP / Release Expanded mods).
EXCLUSIVE_CRITERIA_PAIRS = {
    frozenset({"BBGExpanded_WIP", "BBGExpanded_Release"}),
}

# Action types where identical LoadOrder is meaningless (VFS registration or
# different UI contexts) and must never be reported as a collision.
ORDER_INSENSITIVE_ACTIONS = {"ImportFiles", "UpdateIcons", "UpdateArt", "UpdateColors", "UpdateText"}

# Source dirs that depend on an *external* mod for their LOC keys
# (BBG Expanded mod, CCB Map / BBM). Missing keys referenced only from here are
# reported as notices rather than errors.
EXTERNAL_DEPENDENT_DIRS = ("sql/BBG_Expanded/", "lua/BBG_Expanded/", "sql/mod_associations/", "MABC/")

# Truncated prefixes produced by Lua/SQL string concatenation; never real keys.
LOC_IGNORE_EXACT = {"LOC_LOADING_", "LOC_META_", "LOC_BBG_LOC_"}
# Some inherited keys reverse the usual LOC_BBG_ prefix.
LOC_KEY = re.compile(r"\b(?:(?:BBG|CCB)_)?LOC_[A-Za-z0-9_]+")
MOD_KEY = re.compile(r"(?:^|_)(?:BBG|CCB)_")

VALID_LANGS = {
    "chinese.xml": "zh_Hans_CN", "english.xml": "en_US", "french.xml": "fr_FR",
    "german.xml": "de_DE", "italian.xml": "it_IT", "japanese.xml": "ja_JP",
    "korean.xml": "ko_KR", "polish.xml": "pl_PL", "portuguese.xml": "pt_BR",
    "russian.xml": "ru_RU", "spanish.xml": "es_ES",
}

# Paths tried for auto-detecting the game install (Windows / Linux / macOS).
GAME_DIR_CANDIDATES = (
    "C:/Program Files (x86)/Steam/steamapps/common/Sid Meier's Civilization VI",
    "C:/Program Files/Steam/steamapps/common/Sid Meier's Civilization VI",
    "D:/SteamLibrary/steamapps/common/Sid Meier's Civilization VI",
    "D:/Steam/steamapps/common/Sid Meier's Civilization VI",
    "~/.steam/steam/steamapps/common/Sid Meier's Civilization VI",
)


class Report:
    def __init__(self) -> None:
        self.errors: list[str] = []
        self.warnings: list[str] = []
        self.notices: list[str] = []

    def error(self, msg: str) -> None:
        self.errors.append(msg)

    def warn(self, msg: str) -> None:
        self.warnings.append(msg)

    def notice(self, msg: str) -> None:
        self.notices.append(msg)


# ----------------------------------------------------------------------------
# helpers
# ----------------------------------------------------------------------------

def strip_xml_comments(text: str) -> str:
    return re.sub(r"<!--.*?-->", "", text, flags=re.S)


def strip_sql_comments(text: str) -> str:
    """Keep quoted literals and line numbers intact when removing comments."""
    token = re.compile(
        r"""'(?:''|[^'])*'|"(?:""|[^"])*"|`[^`]*`|\[[^\]]*\]|--[^\n]*|/\*.*?(?:\*/|\Z)""", re.S
    )
    def replace(m: re.Match) -> str:
        part = m.group()
        return " " + "\n" * part.count("\n") if part.startswith(("--", "/*")) else part
    return token.sub(replace, text)


def read_text(path: Path) -> str:
    return path.read_text(encoding="utf-8", errors="replace")


def split_sql_statements(sql: str) -> list[tuple[int, str]]:
    """Use SQLite's tokenizer for quoted semicolons and trigger bodies."""
    out = []
    start, line = 0, 1
    for end in (m.end() for m in re.finditer(";", sql)):
        chunk = sql[start:end]
        if not sqlite3.complete_statement(chunk):
            continue
        if chunk[:-1].strip():
            out.append((line + chunk.count("\n") - chunk.lstrip().count("\n"), chunk.strip()))
        line += chunk.count("\n")
        start = end
    tail = sql[start:].strip()
    if tail:
        out.append((line + sql[start:].rstrip().count("\n") - tail.count("\n"), tail))
    return out


# ----------------------------------------------------------------------------
# modinfo
# ----------------------------------------------------------------------------

def parse_modinfo(report: Report) -> ET.Element:
    try:
        tree = ET.parse(MODINFO)
    except ET.ParseError as exc:
        report.error(f"CCB.modinfo is not well-formed XML: {exc}")
        raise SystemExit(1)
    return tree.getroot()


def defined_criteria(root: ET.Element) -> dict[str, int]:
    counts: dict[str, int] = defaultdict(int)
    for crit in root.findall("./ActionCriteria/Criteria"):
        cid = crit.get("id")
        if cid:
            counts[cid] += 1
    return counts


def iter_actions(root: ET.Element):
    for section_name in ("FrontEndActions", "InGameActions"):
        section = root.find(section_name)
        if section is None:
            continue
        for action in list(section):
            yield section_name, action


def action_files(action: ET.Element) -> list[str]:
    files: list[str] = []
    for tag in ("File", "LuaReplace"):
        for el in action.findall(tag):
            if el.text and el.text.strip():
                files.append(el.text.strip())
    props = action.find("Properties")
    if props is not None:
        lua = props.find("LuaReplace")
        if lua is not None and lua.text and lua.text.strip():
            files.append(lua.text.strip())
    return files


def action_context(action: ET.Element) -> str | None:
    props = action.find("Properties")
    if props is None:
        return None
    for tag in ("LuaContext", "Context"):
        el = props.find(tag)
        if el is not None and el.text and el.text.strip():
            return el.text.strip()
    return None


def check_quest_loader(report: Report, root: ET.Element, listed: set[str]) -> set[str]:
    config = "config/CCB_QuestLoader.sql"
    if config not in listed:
        return set()
    front = [e.text.strip() for e in root.findall("./FrontEndActions/UpdateDatabase/File") if e.text]
    if front.count(config) != 1:
        report.error(f"{config} must run once in FrontEndActions")
        return set()
    # Evaluate the actual UPDATE against a disposable configuration row.
    db = sqlite3.connect(":memory:")
    try:
        db.execute("CREATE TABLE GameCores(GameCore TEXT PRIMARY KEY, PackageId TEXT, DllPrefix TEXT)")
        db.execute("INSERT INTO GameCores(GameCore) VALUES ('Expansion2')")
        db.execute(read_text(ROOT / config))
        result = db.execute("SELECT PackageId, DllPrefix FROM GameCores WHERE GameCore='Expansion2'").fetchone()
    except (OSError, sqlite3.Error) as exc:
        report.error(f"{config}: {exc}")
        return set()
    finally:
        db.close()
    if not result or not all(result):
        report.error(f"{config}: incomplete Expansion2 configuration")
        return set()
    package, prefix = result
    if package.lower() != root.get("id", "").lower():
        report.error(f"{config}: PackageId {package} differs from active Mod ID")
    loader = f"Binaries/Win64/{prefix}_FinalRelease.dll"
    if loader not in listed:
        report.error(f"{config}: DllPrefix requires {loader} in Files")
    return {loader}


def check_modinfo(report: Report, root: ET.Element) -> tuple[list[str], set[str]]:
    criteria = defined_criteria(root)
    for cid, count in criteria.items():
        if count > 1:
            report.error(f"Duplicate Criteria id={cid!r} ({count} definitions)")

    files_el = root.find("Files")
    listed: list[str] = []
    if files_el is None:
        report.error("CCB.modinfo is missing a <Files> section")
    else:
        for el in files_el.findall("File"):
            if el.text and el.text.strip():
                listed.append(el.text.strip())
    listed_set = set(listed)
    if len(listed) != len(listed_set):
        seen: set[str] = set()
        for path in listed:
            if path in seen:
                report.error(f"Duplicate <Files> entry: {path}")
            seen.add(path)

    referenced: set[str] = set()
    action_ids: dict[str, list[str]] = defaultdict(list)
    load_orders: dict[tuple[str, str, str], list[tuple[str, tuple[str, ...], list[str], str | None]]] = defaultdict(list)

    for section_name, action in iter_actions(root):
        aid = action.get("id")
        if aid:
            action_ids[f"{section_name}:{aid}"].append(action.tag)
        for crit_el in action.findall("Criteria"):
            cid = (crit_el.text or "").strip()
            if not cid:
                continue
            if cid not in criteria:
                hint = ""
                if cid.lower() in {c.lower() for c in criteria}:
                    hint = " (case mismatch with a defined id)"
                report.error(f"Action {aid or action.tag} references undefined Criteria {cid!r}{hint}")
        files = action_files(action)
        if len(files) != len(set(files)):
            report.error(f"Duplicate file within {section_name}/{aid}: {files}")
        for path in files:
            referenced.add(path)
            if path not in listed_set:
                report.error(f"Action file {path} is not listed in <Files>")
            if not (ROOT / path).exists():
                report.error(f"Action file missing on disk: {path}")

        props = action.find("Properties")
        load_order = None
        if props is not None:
            lo = props.find("LoadOrder")
            if lo is not None and lo.text and lo.text.strip():
                try:
                    load_order = str(int(lo.text.strip()))
                except ValueError:
                    report.error(f"Invalid LoadOrder for {aid}: {lo.text!r}")
        crits = tuple((c.text or "").strip() for c in action.findall("Criteria") if (c.text or "").strip())
        if load_order is not None and action.tag not in ORDER_INSENSITIVE_ACTIONS:
            load_orders[(section_name, action.tag, load_order)].append((aid or f"(no-id:{action.tag})", crits, action_files(action), action_context(action)))

    for key, tags in action_ids.items():
        if len(tags) > 1:
            report.error(f"Duplicate action id {key} ({', '.join(tags)})")

    # Same LoadOrder: the engine applies blocks in manifest order, so this is
    # deterministic. Treat as a warning (error under --strict) unless the blocks
    # are provably independent (exclusive criteria, or different UI contexts).
    for (section_name, tag, load_order), blocks in load_orders.items():
        if len(blocks) < 2:
            continue
        # collapse by UI context for ReplaceUIScript / AddUserInterfaces
        by_ctx: dict[str | None, list] = defaultdict(list)
        for b in blocks:
            by_ctx[b[3]].append(b)
        for ctx, group in by_ctx.items():
            if len(group) < 2:
                continue
            exclusive = True
            for i, item_a in enumerate(group):
                for item_b in group[i + 1:]:
                    crits_a, crits_b = item_a[1], item_b[1]
                    if not any(frozenset({a, b}) in EXCLUSIVE_CRITERIA_PAIRS for a in crits_a for b in crits_b):
                        exclusive = False
            same_file = any(set(group[i][2]) & set(group[j][2]) for i in range(len(group)) for j in range(i + 1, len(group)))
            names = ", ".join(f"{name}{list(crits)}" for name, crits, _, _ in group)
            where = f"{section_name}/{tag} LoadOrder {load_order}" + (f" [{ctx}]" if ctx else "")
            if exclusive:
                report.notice(f"Assuming only one Expanded version enabled at {where}: {names}")
            elif same_file:
                (report.error if STRICT else report.warn)(f"LoadOrder collision, same file in two blocks (loads twice if both criteria match): {where}: {names}")
            else:
                msg = f"LoadOrder collision {where}: {names} (engine uses manifest order)"
                (report.error if STRICT else report.warn)(msg)

    referenced.update(check_quest_loader(report, root, listed_set))
    for dep in sorted(referenced):
        if not dep.endswith(".dep") or not (ROOT / dep).is_file():
            continue
        try:
            art = ET.parse(ROOT / dep)
        except ET.ParseError as exc:
            report.error(f"{dep}: {exc}")
            continue
        for node in art.findall(".//ArtDefDependencyPaths/Element"):
            target = "ArtDefs/" + node.get("text", "").replace("\\", "/")
            if target not in listed_set:
                report.error(f"{dep} references unlisted {target}")
            referenced.add(target)

    for path in listed:
        if not (ROOT / path).is_file():
            report.error(f"<Files> entry missing on disk: {path}")
        if path.endswith((".xml", ".artdef")) and (ROOT / path).is_file():
            try:
                ET.parse(ROOT / path)
            except ET.ParseError as exc:
                report.error(f"{path}: {exc}")
        if path.endswith(".lua") and path[:-4] + ".xml" in referenced:
            continue  # UI contexts load their matching script implicitly.
        if path not in referenced:
            report.warn(f"<Files> entry is not referenced by any action: {path}")

    return listed, referenced


# ----------------------------------------------------------------------------
# localization
# ----------------------------------------------------------------------------

def parse_lang(path: Path, report: Report, base_tags: set[tuple[str, str]] | None) -> dict[str, str]:
    rel = path.relative_to(ROOT).as_posix()
    expected = VALID_LANGS[path.name]
    try:
        doc = ET.parse(path)
    except (ET.ParseError, OSError) as exc:
        report.error(f"{rel}: {exc}")
        return {}
    entries = {}
    for row in doc.findall(".//LocalizedText/*"):
        if row.tag not in ("Replace", "Row"):
            continue
        tag = row.get("Tag", "")
        lang = row.get("Language")
        if lang != expected:
            report.error(f"{rel}: {tag!r} uses Language={lang!r}, expected {expected}")
        if not tag or tag.strip() != tag:
            report.error(f"{rel}: empty Tag or surrounding whitespace: {tag!r}")
            continue
        if row.tag == "Row" and base_tags is not None and (tag, lang) in base_tags:
            report.error(f"{rel}: <Row> conflicts with base {tag!r} in {lang}")
        if tag in entries:
            if row.tag == "Row":
                report.error(f"{rel}: duplicate INSERT for {tag}")
            else:
                report.warn(f"{rel}: Replace overrides earlier text for {tag}")
        entries[tag] = row.findtext("Text") or ""
    return entries


def detect_game_dir() -> str | None:
    env = os.environ.get("CIV6_GAME_DIR")
    if env:
        return env
    for cand in GAME_DIR_CANDIDATES:
        p = Path(os.path.expanduser(cand))
        if p.exists():
            return str(p)
    return None


def load_base_loc_tags(game_dir: str) -> set[tuple[str, str]]:
    tags = set()
    for pattern in ("Base/Assets/Text/**/*.xml", "DLC/**/Text/**/*.xml"):
        for f in Path(game_dir).glob(pattern):
            try:
                doc = ET.parse(f)
            except (OSError, ET.ParseError) as exc:
                raise ValueError(f"Cannot read game text {f}: {exc}") from exc
            # English views insert into LocalizedText through Firaxis triggers.
            for view in ("EnglishText", "BaseGameText", "FrontEndText"):
                for row in doc.findall(f".//{view}/*"):
                    if row.tag in ("Row", "Replace") and row.get("Tag"):
                        tags.add((row.get("Tag"), "en_US"))
            for row in doc.findall(".//LocalizedText/*"):
                if row.tag in ("Row", "Replace") and row.get("Tag") and row.get("Language"):
                    tags.add((row.get("Tag"), row.get("Language")))
    return tags


LUA_TOKEN = re.compile(
    r"""--\[(?P<comment>=*)\[.*?\](?P=comment)\]|--[^\n]*"""
    r"""|'(?:\\.|[^'\\])*'|"(?:\\.|[^"\\])*"|\[(?P<long>=*)\[.*?\](?P=long)\]""", re.S
)


def strip_lua_comments(text: str) -> str:
    def clean(match: re.Match) -> str:
        value = match.group()
        return " " + "\n" * value.count("\n") if value.startswith("--") else value
    return LUA_TOKEN.sub(clean, text)


def collect_referenced_loc(listed: list[str]) -> dict[str, set[str]]:
    """LOC_ keys referenced from registered SQL/Lua/XML (excluding lang/ and
    MABC text, which are definitions rather than consumers)."""
    refs: dict[str, set[str]] = defaultdict(set)
    for rel in listed:
        if not rel.endswith((".sql", ".lua", ".xml")) or rel.startswith("lang/"):
            continue
        if rel.endswith(".xml") and rel.startswith("MABC/"):
            continue
        path = ROOT / rel
        if not path.is_file():
            continue
        text = read_text(path)
        if rel.endswith(".lua"):
            text = strip_lua_comments(text)
        elif rel.endswith(".sql"):
            text = strip_sql_comments(text)
        else:
            text = strip_xml_comments(text)
        for key in set(LOC_KEY.findall(text)):
            if key.endswith("_") or key in LOC_IGNORE_EXACT:
                continue
            refs[key].add(rel)
    return refs


def check_loc_keys(report: Report, refs: dict[str, set[str]], cn: dict[str, str], en: dict[str, str],
                   base_tags: set[tuple[str, str]] | None) -> None:
    if base_tags is None:
        report.notice("Game install not found: checking BBG and CCB keys only")
        own = {k: v for k, v in refs.items() if MOD_KEY.search(k)}
    else:
        own = refs
    for key in sorted(own):
        where = ", ".join(sorted(refs[key])[:2])
        external_only = all(r.startswith(EXTERNAL_DEPENDENT_DIRS) for r in refs[key])
        missing_cn = key not in cn and (base_tags is None or (key, "zh_Hans_CN") not in base_tags)
        missing_en = key not in en and (base_tags is None or (key, "en_US") not in base_tags)
        if not (missing_cn or missing_en):
            continue
        msg = f"{key} missing in " + ("chinese.xml" if missing_cn else "") + ("/" if missing_cn and missing_en else "") + ("english.xml" if missing_en else "") + f"  <- {where}"
        if external_only and not MOD_KEY.search(key):
            report.notice(f"(external-mod key?) {msg}")
        else:
            report.error(msg)


def check_placeholders(report: Report, cn: dict[str, str], en: dict[str, str]) -> None:
    # Compare argument identities, not translated suffixes or plural formats.
    # Named modifier arguments such as {Amount} are also substituted by Civ.
    ph = re.compile(r"\{(\d+|[A-Za-z]\w*)(?:_\w+)?\s*(?::[^{}]*)?\}")
    def arguments(text: str) -> list[str]:
        return sorted({key for key in ph.findall(text) if not LOC_KEY.fullmatch(key)})
    for tag in sorted(set(cn) & set(en)):
        pc = arguments(cn[tag])
        pe = arguments(en[tag])
        if pc != pe:
            report.error(f"placeholder mismatch {tag}: en={pe} zh={pc}")


# ----------------------------------------------------------------------------
# SQL
# ----------------------------------------------------------------------------

SCHEMA_ABSENT = ("no such table", "unknown database", "no such index")
SYNTAX = ("syntax error", "unrecognized token", "incomplete input")


def check_sql(report: Report, listed: list[str]) -> None:
    """Execute every statement individually. The schema is absent, so
    'no such table' is expected and ignored; anything else (syntax,
    constraint violations on mod-created tables) is reported."""
    for rel in sorted(listed):
        if not rel.endswith(".sql"):
            continue
        path = ROOT / rel
        if not path.is_file():
            continue
        conn = sqlite3.connect(":memory:")
        try:
            for line, stmt in split_sql_statements(strip_sql_comments(read_text(path))):
                try:
                    conn.execute(stmt)
                except sqlite3.Error as exc:
                    msg = str(exc).lower()
                    if any(s in msg for s in SCHEMA_ABSENT):
                        continue
                    if (isinstance(exc, sqlite3.IntegrityError) or any(s in msg for s in SYNTAX)
                            or "has no column named" in msg or "no such column" in msg):
                        report.error(f"SQL error in {rel}:{line}: {exc}")
                    else:
                        report.warn(f"SQL warning in {rel}:{line}: {exc}")
        finally:
            conn.close()


# ----------------------------------------------------------------------------
# Lua
# ----------------------------------------------------------------------------

LUA_PATTERNS = (
    (re.compile(r"\bPlayerConfiguration\s*\["), "uses PlayerConfiguration[...] instead of PlayerConfigurations[...]"),
    (re.compile(r"\bGetLeaderName\s*\(\s*\)\s*(?:==|~=)\s*[\"']LEADER_"), "compares GetLeaderName() (display name) with a LEADER_* type constant; use GetLeaderTypeName()"),
    (re.compile(r"\bGetCivilizationName\s*\(\s*\)\s*(?:==|~=)\s*[\"']CIVILIZATION_"), "compares GetCivilizationName() with a CIVILIZATION_* type constant; use GetCivilizationTypeName()"),
)


def check_lua(report: Report, listed: list[str]) -> None:
    def mask(match: re.Match) -> str:
        token = match.group()
        # Only type constants are relevant to the comparisons. Avoid matching
        # example code embedded in diagnostic text or multiline strings.
        if re.fullmatch(r"""["'](?:LEADER|CIVILIZATION)_\w+["']""", token):
            return token
        return " " + "\n" * token.count("\n")

    for rel in sorted(listed):
        if not rel.endswith(".lua"):
            continue
        path = ROOT / rel
        if not path.is_file():
            continue
        text = read_text(path)
        code = LUA_TOKEN.sub(mask, text)
        lines = text.splitlines()
        for pat, why in LUA_PATTERNS:
            for match in pat.finditer(code):
                lineno = code.count("\n", 0, match.start()) + 1
                report.error(f"{rel}:{lineno}: {why}: {lines[lineno - 1].strip()[:100]}")


# ----------------------------------------------------------------------------

def main() -> int:
    report = Report()
    root = parse_modinfo(report)
    listed, _referenced = check_modinfo(report, root)

    game_dir = detect_game_dir()
    try:
        base_tags = load_base_loc_tags(game_dir) if game_dir else None
    except ValueError as exc:
        report.error(str(exc))
        base_tags = None
    if game_dir and not base_tags:
        report.error(f"No base-game language records found in {game_dir}")
        base_tags = None
    if base_tags:
        report.notice(f"base-game text scanned from {game_dir}: {len(base_tags)} language/tag pairs")
    languages = {}
    for name in VALID_LANGS:
        if "lang/" + name not in _referenced:
            report.error(f"lang/{name} has no action")
        languages[name] = parse_lang(ROOT / "lang" / name, report, base_tags)
    cn, en = languages["chinese.xml"], languages["english.xml"]

    # MABC ships its own LocalizedText files in both FrontEnd and InGame.
    for rel in sorted(_referenced):
        if not rel.startswith("MABC/") or not rel.endswith(".xml") or not (ROOT / rel).is_file():
            continue
        try:
            doc = ET.parse(ROOT / rel)
        except ET.ParseError:
            continue  # already reported by check_modinfo
        for row in doc.findall(".//LocalizedText/*"):
            key = row.get("Tag", "")
            dest = {"zh_Hans_CN": cn, "en_US": en}.get(row.get("Language"))
            if key.startswith("LOC_RUIVO_") and dest is not None:
                if key in dest and row.tag == "Row":
                    report.error(f"{rel}: duplicate INSERT for {key}")
                dest[key] = row.findtext("Text") or ""
    for key in sorted(cn.keys() ^ en.keys()):
        if key.startswith("LOC_RUIVO_"):
            report.error(f"{key} missing in MABC {'English' if key in cn else 'Chinese'}")

    refs = collect_referenced_loc(listed)
    check_loc_keys(report, refs, cn, en, base_tags)
    for lang, rows in (("zh_Hans_CN", cn), ("en_US", en)):
        for tag, value in rows.items():
            for nested in re.findall(r"\{(" + LOC_KEY.pattern + r")\}", value):
                if nested == tag:
                    report.error(f"{lang}: {tag} refers to itself")
                elif nested not in rows and MOD_KEY.search(nested):
                    if not base_tags or (nested, lang) not in base_tags:
                        report.error(f"{lang}: {tag} references missing {nested}")
    check_placeholders(report, cn, en)

    check_sql(report, listed)
    check_lua(report, listed)

    for msg in report.notices:
        print(f"NOTE: {msg}")
    for msg in report.warnings:
        print(f"WARNING: {msg}")
    for msg in report.errors:
        print(f"ERROR: {msg}")

    if report.errors:
        print(f"FAILED: {len(report.errors)} error(s), {len(report.warnings)} warning(s), {len(report.notices)} note(s)")
        return 1
    print(f"OK: all checked invariants passed ({len(report.warnings)} warning(s), {len(report.notices)} note(s))")
    return 0


if __name__ == "__main__":
    sys.exit(main())
