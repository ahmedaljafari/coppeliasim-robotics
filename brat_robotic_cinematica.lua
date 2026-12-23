-- Brat robotic plan 2R + CINEMATICA DIRECTA si INVERSA, pentru CoppeliaSim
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

-- ===== Mod de lucru =====
-- "direct": unghiurile phi1, phi2 variaza; x, y se calculeaza cu formulele de pe tabla
--           si se compara cu pozitia reala a varfului din simulare
-- "invers": varful trebuie sa urmareasca un cerc; phi1, phi2 se calculeaza din x, y
MOD = "direct"
CERC_X, CERC_Y, CERC_R, CERC_T = 0.45, 0.10, 0.15, 6   -- cercul pentru modul "invers" [m], perioada [s]

-- ===== Miscare (modul "direct") =====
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


-- ===== Cinematica directa (formulele de pe tabla) =====
-- x = l1*cos(phi1) + l2*cos(phi1+phi2)
-- y = l1*sin(phi1) + l2*sin(phi1+phi2)
function cinematica_directa(phi1, phi2)
    local x = L1 * math.cos(phi1) + L2 * math.cos(phi1 + phi2)
    local y = L1 * math.sin(phi1) + L2 * math.sin(phi1 + phi2)
    return x, y
end

-- ===== Cinematica inversa =====
-- cos(phi2) = (x^2 + y^2 - l1^2 - l2^2) / (2*l1*l2)
-- phi1 = atan2(y, x) - atan2(l2*sin(phi2), l1 + l2*cos(phi2))
local atan2 = math.atan2 or math.atan
function cinematica_inversa(x, y)
    local c2 = (x * x + y * y - L1 * L1 - L2 * L2) / (2 * L1 * L2)
    if c2 > 1 or c2 < -1 then return nil end      -- punct in afara zonei de lucru
    local phi2 = math.acos(c2)                     -- solutia "cot jos"; -acos(c2) = "cot sus"
    local phi1 = atan2(y, x) - atan2(L2 * math.sin(phi2), L1 + L2 * math.cos(phi2))
    return phi1, phi2
end

function sysCall_init()
    if not gaseste('Baza_robot') then construieste() end
    j1 = gaseste('Articulatie1')
    j2 = gaseste('Articulatie2')
    varf = gaseste('Varf')
    urma = sim.addDrawingObject(sim.drawing_linestrip, 3, 0, -1, 100000, {1, 0.3, 0})
    calcul = sim.addDrawingObject(sim.drawing_spherepts, 0.02, 0, -1, 1, {0, 0.8, 0})
    ultima_afisare = -1
    print('Mod: ' .. MOD .. '   L1 = ' .. L1 .. ' m, L2 = ' .. L2 .. ' m')
end

function sysCall_actuation()
    local t = sim.getSimulationTime()
    local phi1, phi2
    if MOD == "invers" then
        local xd = CERC_X + CERC_R * math.cos(2 * math.pi * t / CERC_T)
        local yd = CERC_Y + CERC_R * math.sin(2 * math.pi * t / CERC_T)
        phi1, phi2 = cinematica_inversa(xd, yd)
        if not phi1 then return end
    else
        phi1 = math.rad(AMPL1) * math.sin(2 * math.pi * FREC1 * t)
        phi2 = math.rad(AMPL2) * math.sin(2 * math.pi * FREC2 * t)
    end
    sim.setJointPosition(j1, phi1)
    sim.setJointPosition(j2, phi2)

    -- punctul calculat cu formula (sfera verde) si urma varfului real (portocaliu)
    local x, y = cinematica_directa(phi1, phi2)
    local p = sim.getObjectPosition(varf, sim.handle_world)
    sim.addDrawingObjectItem(calcul, nil)
    sim.addDrawingObjectItem(calcul, {x, y, p[3] + 0.03})
    if t < 20 then sim.addDrawingObjectItem(urma, p) end

    -- afisare in consola la fiecare 0.5 s
    if t - ultima_afisare >= 0.5 then
        ultima_afisare = t
        print(string.format(
            't=%5.2f s  phi1=%7.2f  phi2=%7.2f grd | formula: x=%.4f y=%.4f | simulare: x=%.4f y=%.4f',
            t, math.deg(phi1), math.deg(phi2), x, y, p[1], p[2]))
    end
end

function sysCall_cleanup()
    pcall(sim.setJointPosition, j1, 0)
    pcall(sim.setJointPosition, j2, 0)
end
