-- 补齐后加载的文明。只排除已注册的相邻加成，避免缺少 DLC 时产生悬空引用。
-- 每个文明选一个不与目标文明共享的特性，避免 GROUP BY 随机选中共享特性。
INSERT OR IGNORE INTO ExcludedAdjacencies (TraitType, YieldChangeId)
SELECT MIN(c.TraitType), rules.YieldChangeId
FROM (
    SELECT 'BBG_Campus_Arabia_HS' AS YieldChangeId, 'CIVILIZATION_ARABIA' AS OwnerCiv
    UNION ALL SELECT 'BBG_HS_Arabia_Campus' AS YieldChangeId, 'CIVILIZATION_ARABIA' AS OwnerCiv
    UNION ALL SELECT 'CCB_Campus_Argentina_Pasture' AS YieldChangeId, 'CIVILIZATION_LEU_ARGENTINA' AS OwnerCiv
    UNION ALL SELECT 'CCB_Theater_Argentina_Pasture' AS YieldChangeId, 'CIVILIZATION_LEU_ARGENTINA' AS OwnerCiv
    UNION ALL SELECT 'CCB_IndustrialZone_Argentina_Pasture' AS YieldChangeId, 'CIVILIZATION_LEU_ARGENTINA' AS OwnerCiv
    UNION ALL SELECT 'CCB_HolySite_Argentina_Pasture' AS YieldChangeId, 'CIVILIZATION_LEU_ARGENTINA' AS OwnerCiv
    UNION ALL SELECT 'CCB_CH_Kongo_Theater' AS YieldChangeId, 'CIVILIZATION_KONGO' AS OwnerCiv
    UNION ALL SELECT 'CCB_Theater_Kongo_CH' AS YieldChangeId, 'CIVILIZATION_KONGO' AS OwnerCiv
    UNION ALL SELECT 'BBG_AOS_ADJENCY_IZ_RND' AS YieldChangeId, 'CIVILIZATION_ENGLAND' AS OwnerCiv
    UNION ALL SELECT 'BBG_Seowon_Culture' AS YieldChangeId, 'CIVILIZATION_KOREA' AS OwnerCiv
) AS rules
JOIN Adjacency_YieldChanges AS a ON a.ID = rules.YieldChangeId
JOIN CivilizationTraits AS c ON c.CivilizationType <> rules.OwnerCiv
WHERE NOT EXISTS (
    SELECT 1 FROM CivilizationTraits AS owner
    WHERE owner.CivilizationType = rules.OwnerCiv AND owner.TraitType = c.TraitType
)
GROUP BY rules.YieldChangeId, c.CivilizationType;
