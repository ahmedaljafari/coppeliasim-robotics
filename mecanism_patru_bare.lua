-- Mecanism cu 4 bare (manivela - balansier) pentru CoppeliaSim
-- Se lipeste intr-un child script (non-threaded) atasat unui Dummy, apoi Play.
sim = require('sim')  -- necesar in CoppeliaSim 4.6+

-- Lungimi: baza AD a=0.40, manivela AB b=0.10, biela BC c=0.35, balansier DC d=0.30 [m]

a, b, c, d = 0.40, 0.10, 0.35, 0.30
LAT, GROS, Z0 = 0.02, 0.01, 0.10
TURATIE = 30          -- rot/min
P_LUNG, P_PERP = 0.20, 0.08   -- punct trasor P pe biela

local atan2 = math.atan2 or math.atan   -- Lua 5.4 nu mai are math.atan2
local obiecte = {}

local function forma(tip, dim, nume, cul)
    -- tip: 0 = cuboid, 2 = cilindru ; 16 = static, fara coliziuni
    local ok, h = pcall(sim.createPrimitiveShape,
        (tip == 0) and sim.primitiveshape_cuboid or sim.primitiveshape_cylinder, dim, 0)
    if not ok or not h then h = sim.createPureShape(tip, 16, dim, 0.1, nil) end
    sim.setObjectInt32Param(h, sim.shapeintparam_static, 1)
    sim.setObjectInt32Param(h, sim.shapeintparam_respondable, 0)
    sim.setShapeColor(h, nil, sim.colorcomponent_ambient_diffuse, cul)
    pcall(sim.setObjectAlias, h, nume)
    obiecte[#obiecte + 1] = h
    return h
end

local function poza(h, x, y, z, unghi)
    if not pcall(sim.setObjectPosition, h, {x, y, z}, sim.handle_world) then
        sim.setObjectPosition(h, -1, {x, y, z})
    end
    if not pcall(sim.setObjectOrientation, h, {0, 0, unghi}, sim.handle_world) then
        sim.setObjectOrientation(h, -1, {0, 0, unghi})
    end
end

local function bara(h, x1, y1, x2, y2)
    poza(h, (x1 + x2) / 2, (y1 + y2) / 2, Z0, atan2(y2 - y1, x2 - x1))
end

local function pozitii(t)
    local Bx, By = b * math.cos(t), b * math.sin(t)
    local dx, dy = a - Bx, -By
    local r = math.sqrt(dx * dx + dy * dy)
    local phi = atan2(dy, dx)
    local alfa = math.acos((c * c + r * r - d * d) / (2 * c * r))
    return Bx, By, Bx + c * math.cos(phi + alfa), By + c * math.sin(phi + alfa)
end

function actualizeaza(t)
    local Bx, By, Cx, Cy = pozitii(t)
    bara(manivela, 0, 0, Bx, By)
    bara(biela, Bx, By, Cx, Cy)
    bara(balansier, a, 0, Cx, Cy)
    poza(boltB, Bx, By, Z0, 0)
    poza(boltC, Cx, Cy, Z0, 0)
    local u = atan2(Cy - By, Cx - Bx)
    local Px = Bx + P_LUNG * math.cos(u) - P_PERP * math.sin(u)
    local Py = By + P_LUNG * math.sin(u) + P_PERP * math.cos(u)
    poza(trasor, Px, Py, Z0, 0)
    return Px, Py
end

function sysCall_init()
    local baza = forma(0, {a + 0.06, 0.04, 0.02}, 'Baza_AD', {0.4, 0.4, 0.4})
    poza(baza, a / 2, -0.05, Z0 - 0.02, 0)
    poza(forma(2, {0.03, 0.03, 0.04}, 'Lagar_A', {0.2, 0.2, 0.2}), 0, 0, Z0, 0)
    poza(forma(2, {0.03, 0.03, 0.04}, 'Lagar_D', {0.2, 0.2, 0.2}), a, 0, Z0, 0)
    manivela  = forma(0, {b, LAT, GROS}, 'Manivela_AB', {0.85, 0.2, 0.2})
    biela     = forma(0, {c, LAT, GROS}, 'Biela_BC', {0.2, 0.5, 0.9})
    balansier = forma(0, {d, LAT, GROS}, 'Balansier_DC', {0.2, 0.75, 0.3})
    boltB  = forma(2, {0.016, 0.016, 0.03}, 'Cupla_B', {0.95, 0.8, 0.1})
    boltC  = forma(2, {0.016, 0.016, 0.03}, 'Cupla_C', {0.95, 0.8, 0.1})
    trasor = forma(2, {0.012, 0.012, 0.03}, 'Punct_P', {1, 0, 1})
    traiectorie = sim.addDrawingObject(sim.drawing_linestrip, 3, 0, -1, 100000, {1, 0, 1})
    actualizeaza(0)
end

function sysCall_actuation()
    local t = sim.getSimulationTime() * TURATIE * 2 * math.pi / 60
    local Px, Py = actualizeaza(t)
    if t <= 2 * math.pi + 0.1 then
        sim.addDrawingObjectItem(traiectorie, {Px, Py, Z0 + 0.02})
    end
end

function sysCall_cleanup()
    -- sterge piesele la Stop, ca sa nu se dubleze la urmatorul Play
    for i = 1, #obiecte do
        pcall(sim.removeObject, obiecte[i])
    end
end
