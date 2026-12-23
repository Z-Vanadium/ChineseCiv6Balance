"""P33 offline tests. Supply a pre-P33 GS DebugGameplay.sqlite copy."""
from pathlib import Path
from collections import Counter
import re
import sqlite3
import sys
from xml.etree import ElementTree as ET
import zlib
from lupa.lua53 import LuaRuntime

root = Path(__file__).resolve().parents[1]
def read(name):
    return (root/name).read_text(encoding="utf-8-sig")

mod = ET.parse(root/"CCB.modinfo")
files = [n.text for n in mod.findall("Files/File")]
for path, action in {
    "sql/XP2/CCB_CityDefense.sql":"UpdateDatabase",
    "data/CCB_CityDefenseIcons.xml":"UpdateIcons",
    "scripts/ccb_city_defense.lua":"AddGameplayScripts",
    "ui/ccb_city_defense.lua":"AddUserInterfaces",
    "ui/ccb_city_defense.xml":"AddUserInterfaces",
    "data/icons/CCB_CityShield.dds":"ImportFiles"
}.items():
    assert (root/path).is_file() and files.count(path)==1, path
    actions = mod.findall("InGameActions/"+action)
    rows = [a for a in actions if path in [n.text for n in a.findall("File")]]
    assert len(rows)==1 and rows[0].findtext("Criteria")=="XP2"
    order=rows[0].findtext("Properties/LoadOrder")
    assert sum(a.findtext("Properties/LoadOrder")==order for a in actions)==1
icons=ET.parse(root/"data/CCB_CityDefenseIcons.xml")
icon=icons.find("./IconDefinitions/Row[@Name='ICON_PROJECT_CCB_CITY_DEFENSE']")
assert icon is not None and icon.get("Atlas")=="ICON_ATLAS_PROJECTS" and icon.get("Index")=="0"
layout = ET.parse(root/"ui/ccb_city_defense.xml")
assert layout.find(".//WorldAnchor").get("Scaling")=="1"
assert layout.find(".//Image").get("Texture")=="CCB_CityShield.dds"
dds=(root/"data/icons/CCB_CityShield.dds").read_bytes()
assert dds[:4]==b"DDS " and len(dds)==128+512**2*4
alpha=dds[131::4]
assert alpha[256*512+256]==0 and max(alpha)>200
assert not any(alpha[:512]+alpha[-512:]+alpha[::512]+alpha[511::512]), "shield hits texture boundary"
assert files.count("ArtDefs/VFX.artdef")==1
dep=ET.parse(root/"CCB_PlantedForestArt.dep")
assert dep.find(".//ConsumerName[@text='VFX']/../ArtDefDependencyPaths/Element[@text='VFX.artdef']") is not None
assert dep.find(".//ArtDefPath[@text='VFX.artdef']") is not None
effect=ET.parse(root/"ArtDefs/VFX.artdef")
assert effect.find(".//m_EntryName").get("text")=="FX_GDR_Force_Field"
assert effect.find(".//m_Name").get("text") in read("ui/ccb_city_defense.lua")
assert mod.find("ActionCriteria/Criteria[@id='XP2']") is not None
assert mod.find("InGameActions/UpdateArt/File[.='CCB_PlantedForestArt.dep']") is not None
for language,name in [("zh_Hans_CN","chinese"),("en_US","english")]:
    doc=ET.parse(root/("lang/"+name+".xml"))
    tags=Counter(n.get("Tag") for n in doc.iter("Replace") if n.get("Language")==language and "CCB_" in n.get("Tag","") and "CITY_DEFENSE" in n.get("Tag",""))
    assert len(tags)==6 and set(tags.values())=={1},tags

db=sqlite3.connect(":memory:")
db.deserialize(Path(sys.argv[1]).read_bytes())
db.create_function("Make_Hash",1,lambda s:zlib.crc32(s.encode()))
db.execute("pragma foreign_keys=ON")
def rows(sql):
    return db.execute(sql).fetchall()
old=set(rows("pragma foreign_key_check"))
prior=rows("select * from ProjectCompletionModifiers")
districts=rows("select * from Districts")
sql=read("sql/XP2/CCB_CityDefense.sql")
db.executescript(sql)
assert not set(rows("pragma foreign_key_check"))-old
assert rows("select * from Districts")==districts
assert set(rows("select * from ProjectCompletionModifiers")) == set(prior)|{("PROJECT_CCB_CITY_DEFENSE","CCB_MOD_CITY_DEFENSE_CITIES")}
assert rows("""select t.CollectionType,t.EffectType,i.CollectionType,i.EffectType,cast(v.Value as int)
 from ProjectCompletionModifiers p join Modifiers m using(ModifierId) join DynamicModifiers t using(ModifierType)
 join ModifierArguments a using(ModifierId) join Modifiers c on c.ModifierId=a.Value
 join DynamicModifiers i on i.ModifierType=c.ModifierType join ModifierArguments v on v.ModifierId=c.ModifierId
 where p.ProjectType='PROJECT_CCB_CITY_DEFENSE' and a.Name='ModifierId' and v.Name='Amount'""")==[
 ('COLLECTION_PLAYER_CITIES','EFFECT_ATTACH_MODIFIER','COLLECTION_OWNER','EFFECT_ADJUST_CITY_INNER_DEFENSE',20)]
assert set(rows("""select a.Value from Modifiers m join RequirementSetRequirements s on s.RequirementSetId=m.SubjectRequirementSetId
 join RequirementArguments a using(RequirementId) where m.ModifierId='CCB_MOD_ALLOW_PROJECT_CITY_DEFENSE'"""))=={("TECH_SMART_MATERIALS",),("CIVIC_NEAR_FUTURE_GOVERNANCE",)}
assert dict(rows("""select GameSpeedType, p.Cost*CostMultiplier/100 from Projects p, GameSpeeds
 where p.ProjectType='PROJECT_CCB_CITY_DEFENSE' and p.MaxPlayerInstances=1 and p.UnlocksFromEffect=1
 and GameSpeedType in ('GAMESPEED_ONLINE','GAMESPEED_STANDARD')"""))=={'GAMESPEED_ONLINE':500,'GAMESPEED_STANDARD':1000}
assert rows("""select Cost,MustPurchase,InternalOnly,PurchaseYield from Buildings
 where BuildingType='BUILDING_CCB_RESEARCH_CITY_DEFENSE'""")==[(1500,1,1,None)]
print("P33 GS, dependencies, display, XML, tags, costs and city modifier chain passed")
# The snapshot predates changes to the other three cards. Re-read their actual INSERTs
# into an isolated table so that the launch UI is tested against the current costs.
db.execute("create temp table CardPrices as select * from Projects where 0")
db.execute("create temp table ProbePrices as select * from Buildings where 0")
for path in ("sql/Base/CCB_ResearchProjects.sql","sql/XP2/CCB_ParticleCannon.sql","sql/XP2/CCB_CityDefense.sql"):
    data = re.sub(r"--[^\n]*","",read(path))
    for block in re.findall(r"INSERT\s+INTO\s+Projects\s*\(.*?;",data,re.I|re.S):
        db.execute(block.replace("Projects","CardPrices",1))
    for block in re.findall(r"INSERT\s+INTO\s+Buildings\s*\(.*?;",data,re.I|re.S):
        db.execute(block.replace("Buildings","ProbePrices",1))
probes = dict(rows("select BuildingType, Cost from ProbePrices where BuildingType like 'BUILDING_CCB_RESEARCH_%'"))
print("Research probe costs from current SQL",probes)
costs = dict(rows("select ProjectType, Cost from CardPrices where ProjectType like 'PROJECT_CCB_%'"))
assert len(costs)==4 and costs["PROJECT_CCB_CITY_DEFENSE"]==1000
print("Production costs at Online speed", {k:v//2 for k,v in costs.items()})
lua=LuaRuntime()
lua.globals().cardPrices=lua.table_from(costs)
lua.globals().probeCosts=lua.table_from(probes)
production=read("ui/replacements/productionpanel_ccb.lua")
lua.globals().advance=re.search(r"(?ms)^function AdvanceProject\(.*?^end$",production).group()
for key,path in {"research":"scripts/ccb_research.lua","panel":"ui/ccb_research_panel.lua",
                 "defense":"scripts/ccb_city_defense.lua","shields":"ui/ccb_city_defense.lua"}.items():
    lua.globals()[key]=read(path)
lua.execute(read("dev_script/test_city_defense.lua"))
