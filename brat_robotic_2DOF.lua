-- Brat robotic plan cu 2 grade de libertate (tip SCARA) pentru CoppeliaSim
-- Se lipeste la FINALUL unui Simulation script (Non threaded, Lua), apoi Play.
-- La primul Play construieste robotul (baza, 2 articulatii de rotatie, 2 bare).
-- Robotul ramane in scena si dupa Stop, deci il poti salva (File > Save scene as).

sim = require('sim')

-- ===== Dimensiuni alese [m] =====
L1 = 0.40          -- lungimea barei 1 (umar -> cot)
L2 = 0.30          -- lungimea barei 2 (cot -> varf)
LAT = 0.05         -- latimea barelor
GROS = 0.04        -- grosimea barelor
H_BAZA = 0.10      -- inaltimea bazei
LAT_BAZA = 0.12    -- latura bazei

-- ===== Miscare =====
AMPL1, FREC1 = 60, 0.25   -- articulatia 1: amplitudine [grade], frecventa [Hz]
AMPL2, FREC2 = 75, 0.40   -- articulatia 2

local function gaseste(nume)
    for _, h in ipairs(sim.getObjectsInTree(sim.handle_scene)) do
        if sim.getObjectAlias(h) == nume then return h end
    end
    return nil
end

local function forma(tip, dim, nume, cul)
    local ok, h = pcall(sim.createPrimitiveShape,
        (tip == 0) and sim.primitiveshape_cuboid or sim.primitiveshape_cylinder, dim, 0)
    if not ok or not h then h = sim.createPureShape(tip, 16, dim, 0.1, nil) end
    sim.setObjectInt32Param(h, sim.shapeintparam_static, 1)
    sim.setObjectInt32Param(h, sim.shapeintparam_respondable, 0)
    sim.setShapeColor(h, nil, sim.colorcomponent_ambient_diffuse, cul)
    sim.setObjectAlias(h, nume)
    return h
end

local function articulatie(nume)
    local mod = sim.jointmode_kinematic or sim.jointmode_passive
    local h = sim.createJoint(sim.joint_revolute_subtype, mod, 0, {0.08, 0.03})
    sim.setObjectAlias(h, nume)
    return h
end

local function pune(h, x, y, z, parinte)
    if not pcall(sim.setObjectPosition, h, {x, y, z}, sim.handle_world) then
        sim.setObjectPosition(h, -1, {x, y, z})
    end
    if parinte then sim.setObjectParent(h, parinte, true) end
end

local function construieste()
    local z1 = H_BAZA + GROS / 2           -- nivelul barei 1
    local z2 = z1 + GROS + 0.005           -- bara 2 putin mai sus (ca in poza)

    local baza = forma(0, {LAT_BAZA, LAT_BAZA, H_BAZA}, 'Baza_robot', {0.55, 0.6, 0.8})
    pune(baza, 0, 0, H_BAZA / 2)

    local j1 = articulatie('Articulatie1')
    pune(j1, 0, 0, z1, baza)

    local bara1 = forma(0, {L1, LAT, GROS}, 'Bara1', {0.7, 0.7, 0.95})
    pune(bara1, L1 / 2, 0, z1, j1)

    local j2 = articulatie('Articulatie2')
    pune(j2, L1, 0, (z1 + z2) / 2, bara1)

    local bara2 = forma(0, {L2, LAT, GROS}, 'Bara2', {0.7, 0.7, 0.95})
    pune(bara2, L1 + L2 / 2, 0, z2, j2)

    local varf = sim.createDummy(0.02)
    sim.setObjectAlias(varf, 'Varf')
    pune(varf, L1 + L2, 0, z2, bara2)
end

function sysCall_init()
    if not gaseste('Baza_robot') then construieste() end
    j1 = gaseste('Articulatie1')
    j2 = gaseste('Articulatie2')
    varf = gaseste('Varf')
    urma = sim.addDrawingObject(sim.drawing_linestrip, 3, 0, -1, 100000, {1, 0.3, 0})
end

function sysCall_actuation()
    local t = sim.getSimulationTime()
    local q1 = math.rad(AMPL1) * math.sin(2 * math.pi * FREC1 * t)
    local q2 = math.rad(AMPL2) * math.sin(2 * math.pi * FREC2 * t)
    sim.setJointPosition(j1, q1)
    sim.setJointPosition(j2, q2)
    if t < 20 then
        local p = sim.getObjectPosition(varf, sim.handle_world)
        sim.addDrawingObjectItem(urma, p)
    end
end

function sysCall_cleanup()
    -- readuce bratul in pozitia initiala; piesele raman in scena
    pcall(sim.setJointPosition, j1, 0)
    pcall(sim.setJointPosition, j2, 0)
end
