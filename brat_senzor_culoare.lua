-- Brat robotic 2R + CAMERA / SENZOR DE CULOARE (vision sensor) pentru CoppeliaSim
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

-- ===== Cuburi colorate pe podea (x, y [m], nume, culoare RGB) =====
CUBURI = {
    {0.45,  0.25, 'Cub_rosu',    {1, 0, 0}},
    {0.55, -0.10, 'Cub_verde',   {0, 0.8, 0}},
    {0.30, -0.35, 'Cub_albastru',{0, 0.2, 1}},
    {0.20,  0.45, 'Cub_galben',  {1, 0.9, 0}},
}
CUB = 0.08          -- latura cubului [m]
T_MUT, T_PAUZA = 2.0, 1.5   -- timp de deplasare / oprire deasupra cubului [s]
REZ = 32            -- rezolutia camerei [pixeli]
UNGHI_CAMERA = 25   -- unghiul de vedere al camerei [grade]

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


-- ===== Cinematica =====
local atan2 = math.atan2 or math.atan
function cinematica_inversa(x, y)
    local c2 = (x * x + y * y - L1 * L1 - L2 * L2) / (2 * L1 * L2)
    c2 = math.max(-1, math.min(1, c2))
    local phi2 = math.acos(c2)
    local phi1 = atan2(y, x) - atan2(L2 * math.sin(phi2), L1 + L2 * math.cos(phi2))
    return phi1, phi2
end

-- ===== Camera (senzor de culoare) pe varful bratului =====
local function construieste_camera()
    local varf = gaseste('Varf')
    -- optiuni: 2 = mod perspectiva ; param. int: rezolutie X, Y
    local cam = sim.createVisionSensor(2, {REZ, REZ, 0, 0},
        {0.01, 0.5, math.rad(UNGHI_CAMERA), 0.03, 0, 0, 0, 0, 0, 0, 0})
    sim.setObjectAlias(cam, 'Camera_culoare')
    local p = sim.getObjectPosition(varf, sim.handle_world)
    pune(cam, p[1], p[2], p[3] - GROS / 2 - 0.01, nil)
    -- camera priveste de-a lungul axei ei Z -> o intoarcem cu fata in jos
    if not pcall(sim.setObjectOrientation, cam, {math.pi, 0, 0}, sim.handle_world) then
        sim.setObjectOrientation(cam, -1, {math.pi, 0, 0})
    end
    sim.setObjectParent(cam, varf, true)
end

local function construieste_cuburi()
    for _, c in ipairs(CUBURI) do
        local h = forma(0, {CUB, CUB, CUB / 2}, c[3], c[4])
        pune(h, c[1], c[2], CUB / 4)
    end
end

-- Media culorii din imaginea camerei (valori 0..1)
local function culoare_medie()
    local img, rez
    local ok = pcall(function() img, rez = sim.getVisionSensorImg(camera) end)
    if not ok or not img then
        img = sim.getVisionSensorCharImage(camera)
    end
    local px = sim.unpackUInt8Table(img)
    local r, g, b, n = 0, 0, 0, #px / 3
    for i = 1, #px, 3 do
        r = r + px[i]; g = g + px[i + 1]; b = b + px[i + 2]
    end
    return r / n / 255, g / n / 255, b / n / 255
end

local function nume_culoare(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    if mx - mn < 0.15 then return 'NEUTRU (podea)' end
    if r > 0.45 and g > 0.45 and b < 0.6 * math.min(r, g) then return 'GALBEN' end
    if mx == r then return 'ROSU' end
    if mx == g then return 'VERDE' end
    return 'ALBASTRU'
end

function sysCall_init()
    if not gaseste('Baza_robot') then construieste() end
    j1 = gaseste('Articulatie1')
    j2 = gaseste('Articulatie2')
    varf = gaseste('Varf')
    sim.setJointPosition(j1, 0)
    sim.setJointPosition(j2, 0)
    if not gaseste('Camera_culoare') then construieste_camera() end
    if not gaseste(CUBURI[1][3]) then construieste_cuburi() end
    camera = gaseste('Camera_culoare')

    -- fereastra mica in scena cu imaginea camerei
    pcall(function()
        local v = sim.floatingViewAdd(0.85, 0.8, 0.25, 0.35, 0)
        sim.adjustView(v, camera, 64)
    end)

    -- traseu: pornire -> fiecare cub -> inapoi
    traseu = {{0.55, 0.0}}
    for _, c in ipairs(CUBURI) do traseu[#traseu + 1] = {c[1], c[2]} end
    traseu[#traseu + 1] = {0.55, 0.0}
    citit = {}
    print('Senzor de culoare pornit: bratul trece peste ' .. #CUBURI .. ' cuburi.')
end

function sysCall_actuation()
    local t = sim.getSimulationTime()
    local seg = T_MUT + T_PAUZA
    local k = math.floor(t / seg) + 1           -- segmentul curent
    if k >= #traseu then k = #traseu - 1; t = k * seg end
    local u = math.min(1, (t - (k - 1) * seg) / T_MUT)
    local s = (1 - math.cos(math.pi * u)) / 2   -- pornire / oprire lina
    local A, B = traseu[k], traseu[k + 1]
    local x = A[1] + s * (B[1] - A[1])
    local y = A[2] + s * (B[2] - A[2])
    local phi1, phi2 = cinematica_inversa(x, y)
    sim.setJointPosition(j1, phi1)
    sim.setJointPosition(j2, phi2)
    -- citim culoarea la jumatatea opririi deasupra cubului
    tinta = nil
    if u >= 1 and k <= #CUBURI and not citit[k]
       and (t - (k - 1) * seg) >= T_MUT + T_PAUZA / 2 then
        tinta = k
    end
end

function sysCall_sensing()
    if tinta then
        local r, g, b = culoare_medie()
        local c = CUBURI[tinta]
        print(string.format('Pozitia (x=%.2f, y=%.2f): R=%.2f G=%.2f B=%.2f  ->  culoare: %s',
            c[1], c[2], r, g, b, nume_culoare(r, g, b)))
        citit[tinta] = true
        tinta = nil
    end
end

function sysCall_cleanup()
    pcall(sim.setJointPosition, j1, 0)
    pcall(sim.setJointPosition, j2, 0)
end
