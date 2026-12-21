-- 2026-12-21 新增。Gameplay、管理面板与生产面板共用的只读规则。
CCBSatellite = {
    launch = "PROJECT_CCB_MILITARY_RECON",
    reorbit = "PROJECT_CCB_SATELLITE_REORBIT",
    key = "CCB_SATELLITES_V1",
    radius = 5
};
local S = CCBSatellite;

-- 一个玩家一串，以稳定编号排序。用 -1 表示待选点，0 是合法地块。
-- revision 每次完成变轨项目递增，拒绝旧选点请求和跨回合重放。
function S.Read(player)
    local list = {};
    local raw = player and player:GetProperty(S.key) or "";
    for serial, city, origin, turn, target, revision, ready in
        string.gmatch(raw, "(%d+),(%d+),(%d+),(%d+),(%-?%d+),(%d+),(%d+);") do
        list[#list+1] = {serial=tonumber(serial), city=tonumber(city), origin=tonumber(origin),
            turn=tonumber(turn), target=tonumber(target), revision=tonumber(revision), ready=ready=="1"};
    end
    return list;
end

function S.Base(id, sat)
    local city = CityManager.GetCity(id, sat.city);
    if city and city:GetOwner()==id and Map.GetPlot(city:GetX(), city:GetY()):GetIndex()==sat.origin then
        return city;
    end
end

function S.Find(list, cityID)
    for _, sat in ipairs(list) do
        if sat.city==cityID then return sat; end
    end
end

function S.Allowed(project, sat)
    if project==S.launch then return sat==nil; end
    if project==S.reorbit then return sat~=nil and sat.target>=0 and not sat.ready; end
    return true;
end

-- 原版六边形范围查询处理地图接缝和极地。去重后按确定的顺序逐格执行。
function S.Area(index)
    local center = Map.GetPlotByIndex(index);
    local ids, seen = {}, {};
    if not center then return ids; end
    local r, x, y = S.radius, center:GetX(), center:GetY();
    for dx=-r,r do
        for dy=-r,r do
            local plot = Map.GetPlotXYWithRangeCheck(x,y,dx,dy,r);
            if plot then
                local i = plot:GetIndex();
                if not seen[i] then seen[i]=true; ids[#ids+1]=i; end
            end
        end
    end
    table.sort(ids);
    return ids;
end
