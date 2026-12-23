-- SORTARE DUPA CULOARE: banda transportoare + camera (senzor de culoare) + robot ABB IRB 140
-- Pregatire (o singura data):
--   1. File > New scene
--   2. Model browser > robots > non-mobile > "ABB IRB 140"  -> trage-l in scena
--   3. Model browser > equipment > conveyors > "generic conveyor (efficient)" -> trage-l oriunde
--   4. Add > Script > Simulation script > Non threaded > Lua ; lipeste codul la final ; Play
-- Scriptul aseaza banda langa robot, creeaza camera, cele 3 cosuri (verde, albastru, rosu)
-- si cuburile. Camera citeste culoarea, iar robotul duce cubul in cosul de aceeasi culoare.

sim = require('sim')
local okIK, simIK = pcall(require, 'simIK')

-- ===== Setari =====
CUB = 0.05                 -- latura cubului [m]
BANDA_DX, BANDA_DY = 0.0, -0.50   -- centrul benzii fata de robot [m]
COS_Y = 0.45               -- cosurile, in fata robotului pe partea cealalta [m]
COS_DX = 0.25              -- distanta intre cosuri [m]
H_PERETE = 0.12            -- inaltimea peretilor cosurilor [m]
H_SUS = 0.15               -- cat de sus se apropie robotul de cub [m]
T_MISCARE = 1.5            -- durata unei miscari mari [s]
CULORI = {
    ROSU     = {1, 0, 0},
    VERDE    = {0, 0.8, 0},
    ALBASTRU = {0, 0.2, 1},
}
ORDINE_COSURI = {'VERDE', 'ALBASTRU', 'ROSU'}
JOS = {math.pi, 0, 0}      -- orientarea sculei: cu fata in jos

-- ---------- utilitare ----------
local function toate() return sim.getObjectsInTree(sim.handle_scene) end

local function gaseste(fragment, radacina)
    local lista = radacina and sim.getObjectsInTree(radacina) or toate()
    for _, h in ipairs(lista) do
        local n = string.lower(sim.getObjectAlias(h) or '')
        if n == fragment then return h end
    end
    for _, h in ipairs(lista) do
        local n = string.lower(sim.getObjectAlias(h) or '')
        if string.find(n, fragment, 1, true) and (radacina or sim.getObjectParent(h) == -1) then
            return h
        end
    end
    return nil
end

local function poz(h) return sim.getObjectPosition(h, sim.handle_world) end
local function seteaza_poz(h, p)
    if not pcall(sim.setObjectPosition, h, p, sim.handle_world) then sim.setObjectPosition(h, -1, p) end
end
local function seteaza_or(h, o)
    if not pcall(sim.setObjectOrientation, h, o, sim.handle_world) then sim.setObjectOrientation(h, -1, o) end
end
local function seteaza_mat(h, m)
    if not pcall(sim.setObjectMatrix, h, m, sim.handle_world) then sim.setObjectMatrix(h, -1, m) end
end

local function forma(tip, dim, cul, static, nume)
    local ok, h = pcall(sim.createPrimitiveShape,
        tip == 0 and sim.primitiveshape_cuboid or sim.primitiveshape_cylinder, dim, 0)
    if not ok or not h then h = sim.createPureShape(tip, 8, dim, 0.05, nil) end
    sim.setShapeColor(h, nil, sim.colorcomponent_ambient_diffuse, cul)
    sim.setObjectInt32Param(h, sim.shapeintparam_static, static and 1 or 0)
    sim.setObjectInt32Param(h, sim.shapeintparam_respondable, 1)
    if not static then pcall(sim.setShapeMass, h, 0.05) end
    if nume then pcall(sim.setObjectAlias, h, nume) end
    creat[#creat + 1] = h
    return h
end

local function seteaza_static(h, static)
    sim.setObjectInt32Param(h, sim.shapeintparam_static, static and 1 or 0)
    pcall(sim.resetDynamicObject, h)
end

-- ---------- camera ----------
local function culoare_medie()
    local img
    local ok = pcall(function() img = sim.getVisionSensorImg(camera) end)
    if not ok or not img then img = sim.getVisionSensorCharImage(camera) end
    local px = sim.unpackUInt8Table(img)
    local r, g, b, n = 0, 0, 0, #px / 3
    for i = 1, #px, 3 do r = r + px[i]; g = g + px[i + 1]; b = b + px[i + 2] end
    return r / n / 255, g / n / 255, b / n / 255
end

local function nume_culoare(r, g, b)
    local mx, mn = math.max(r, g, b), math.min(r, g, b)
    if mx - mn < 0.15 then return nil end
    if mx == r then return 'ROSU' end
    if mx == g then return 'VERDE' end
    return 'ALBASTRU'
end

-- ---------- banda ----------
local function pregateste_banda()
    local f = function(k) return sim.getObjectFloatParam(banda, k) end
    local ok, bb = pcall(function()
        return {f(sim.objfloatparam_modelbbox_min_x), f(sim.objfloatparam_modelbbox_min_y),
                f(sim.objfloatparam_modelbbox_min_z), f(sim.objfloatparam_modelbbox_max_x),
                f(sim.objfloatparam_modelbbox_max_y), f(sim.objfloatparam_modelbbox_max_z)}
    end)
    if not ok or not bb[4] or bb[4] - bb[1] < 0.05 then bb = {-0.5, -0.15, -0.2, 0.5, 0.15, 0} end
    local lungX = (bb[4] - bb[1]) >= (bb[5] - bb[2])
    -- asezam banda cu lungimea pe axa X, langa robot, cu talpa pe podea
    seteaza_or(banda, {0, 0, lungX and 0 or math.pi / 2})
    local cx, cy = (bb[1] + bb[4]) / 2, (bb[2] + bb[5]) / 2
    if not lungX then cx, cy = -cy, cx end
    seteaza_poz(banda, {R[1] + BANDA_DX - cx, R[2] + BANDA_DY - cy, -bb[3]})
    jum = (lungX and (bb[4] - bb[1]) or (bb[5] - bb[2])) / 2
    xc, yc = R[1] + BANDA_DX, R[2] + BANDA_DY
    z_banda = bb[6] - bb[3]
end

local function cub_nou(x)
    local nume = ORDINE_COSURI[math.random(#ORDINE_COSURI)]
    local h = forma(0, {CUB, CUB, CUB}, CULORI[nume], false, 'Cub')
    seteaza_poz(h, {x, yc, z_banda + CUB / 2 + 0.01})
    pcall(sim.resetDynamicObject, h)
    return h
end

-- ---------- IK (cinematica inversa a robotului) ----------
local function pregateste_ik()
    if not okIK then print('simIK indisponibil'); return end
    ikEnv = simIK.createEnvironment()
    ikGroup = (simIK.createGroup or simIK.createIkGroup)(ikEnv)
    pcall(simIK.setGroupCalculation or simIK.setIkGroupCalculation, ikEnv, ikGroup,
        simIK.method_damped_least_squares, 0.02, 20)
    ;(simIK.addElementFromScene or simIK.addIkElementFromScene)(ikEnv, ikGroup, robot, varf, tinta,
        simIK.constraint_pose)
end

local function rezolva_ik()
    if not ikEnv then return end
    if simIK.handleGroup then
        simIK.handleGroup(ikEnv, ikGroup, {syncWorlds = true, allowError = true})
    else
        simIK.applyIkEnvironmentToScene(ikEnv, ikGroup)
    end
end

-- ---------- miscari ----------
local function mat(p) return sim.buildMatrix(p, JOS) end

local function porneste_plan(p)
    plan, pas, t_pas, m_pornire = p, 1, sim.getSimulationTime(), m_curent
end

local function ruleaza_plan(t)
    if not plan then return end
    local P = plan[pas]
    local u = math.min(1, (t - t_pas) / P.d)
    local s = (1 - math.cos(math.pi * u)) / 2
    m_curent = sim.interpolateMatrices(m_pornire, P.m, s)
    if u >= 1 then
        if P.f then P.f() end
        m_pornire, t_pas, pas = P.m, t, pas + 1
        if pas > #plan then plan = nil end
    end
end

local function plan_sortare(cub, culoare)
    local pc = poz(cub)
    local c = cosuri[culoare]
    local sus_cub = {pc[1], pc[2], pc[3] + H_SUS}
    local la_cub = {pc[1], pc[2], pc[3] + CUB / 2 + 0.005}
    local sus_cos = {c[1], c[2], H_SUS + 0.15}
    local in_cos = {c[1], c[2], 0.06 + CUB + 0.04}
    porneste_plan({
        {m = mat(sus_cub), d = T_MISCARE},
        {m = mat(la_cub), d = 0.7, f = function() sim.setObjectParent(cub, varf, true) end},
        {m = mat(sus_cub), d = 0.7},
        {m = mat(sus_cos), d = T_MISCARE},
        {m = mat(in_cos), d = 0.6, f = function()
            sim.setObjectParent(cub, -1, true)
            seteaza_static(cub, false)
            sortate[culoare] = (sortate[culoare] or 0) + 1
            print(string.format('  -> pus in cosul %s   (total: verde=%d albastru=%d rosu=%d)', culoare,
                sortate.VERDE or 0, sortate.ALBASTRU or 0, sortate.ROSU or 0))
        end},
        {m = mat(sus_cos), d = 0.6},
        {m = mat(acasa), d = T_MISCARE, f = function()
            cub_curent, stare, urmatorul = nil, 'astept', sim.getSimulationTime() + 0.3
        end},
    })
end

-- ---------- apeluri CoppeliaSim ----------
function sysCall_init()
    creat, sortate = {}, {}
    robot = gaseste('irb140') or gaseste('irb')
    banda = gaseste('conveyor')
    if not robot or not banda then
        print('EROARE: trage in scena "ABB IRB 140" (robots > non-mobile) si "generic conveyor" (equipment > conveyors).')
        stare = 'eroare'; return
    end
    varf = gaseste('tip', robot)
    -- tinta proprie pentru IK (fara parinte); tinta modelului, daca exista, o urmeaza
    tinta_model = gaseste('target', robot)
    tinta = sim.createDummy(0.03); pcall(sim.setObjectAlias, tinta, 'Tinta_IK'); creat[#creat + 1] = tinta
    R = poz(robot)
    m_curent = sim.getObjectMatrix(varf, sim.handle_world)
    seteaza_mat(tinta, m_curent)
    pregateste_ik()
    pregateste_banda()

    -- cosurile
    cosuri = {}
    for i, nume in ipairs(ORDINE_COSURI) do
        local p = {R[1] + (i - 2) * COS_DX, R[2] + COS_Y, 0.03}
        local h = forma(2, {0.16, 0.16, 0.06}, CULORI[nume], true, 'Cos_' .. string.lower(nume))
        seteaza_poz(h, p)
        for _, d in ipairs({{1, 0}, {-1, 0}, {0, 1}, {0, -1}}) do      -- 4 pereti, ca sa nu alunece cubul
            local perete = forma(0, {d[1] ~= 0 and 0.01 or 0.19, d[2] ~= 0 and 0.01 or 0.17, H_PERETE},
                CULORI[nume], true, 'Perete_' .. string.lower(nume))
            seteaza_poz(perete, {p[1] + d[1] * 0.09, p[2] + d[2] * 0.09, H_PERETE / 2})
        end
        cosuri[nume] = p
    end

    -- camera (senzor de culoare), cu fata in jos
    camera = sim.createVisionSensor(2, {32, 32, 0, 0},
        {0.01, 0.4, math.rad(20), 0.02, 0, 0, 0, 0, 0, 0, 0})
    pcall(sim.setObjectAlias, camera, 'Senzor_culoare')
    creat[#creat + 1] = camera
    seteaza_poz(camera, {xc, yc, z_banda + 0.15})
    seteaza_or(camera, {math.pi, 0, 0})
    pcall(function()
        local v = sim.floatingViewAdd(0.85, 0.8, 0.25, 0.35, 0)
        sim.adjustView(v, camera, 64)
    end)

    -- robotul pleaca in pozitia de asteptare
    acasa = {R[1] + 0.35, R[2], 0.45}
    porneste_plan({{m = mat(acasa), d = 2.0}})

    -- calibrare: aflam in ce sens merge banda
    math.randomseed(os.time())
    cub_curent = cub_nou(xc)
    x0, t_cal, stare = poz(cub_curent)[1], 0, 'calibrare'
    print('Calibrare: verific in ce sens merge banda...')
end

function sysCall_actuation()
    if stare == 'eroare' then return end
    local t = sim.getSimulationTime()
    ruleaza_plan(t)
    seteaza_mat(tinta, m_curent)
    if tinta_model then pcall(seteaza_mat, tinta_model, m_curent) end
    rezolva_ik()

    if stare == 'calibrare' and t >= 1.5 then
        local dx = poz(cub_curent)[1] - x0
        if math.abs(dx) < 0.005 then print('Atentie: banda pare oprita. Presupun sensul +X.') end
        sens = (dx >= 0) and 1 or -1
        pcall(sim.removeObject, cub_curent); cub_curent = nil
        x_ridicare = xc + sens * math.min(0.3, jum - 0.12)
        seteaza_poz(camera, {x_ridicare, yc, z_banda + 0.15})
        stare, urmatorul = 'astept', t + 0.5
        print('Banda merge in sensul ' .. (sens > 0 and '+X' or '-X') .. '. Pornesc sortarea.')
    elseif stare == 'astept' then
        if not cub_curent and t >= urmatorul then
            cub_curent = cub_nou(xc - sens * (jum - 0.08))
        elseif cub_curent and poz(cub_curent)[3] < z_banda - 0.05 then
            pcall(sim.removeObject, cub_curent); cub_curent = nil; urmatorul = t + 0.5
        end
    end
end

function sysCall_sensing()
    if stare ~= 'astept' or not cub_curent then return end
    local r, g, b = culoare_medie()
    local c = nume_culoare(r, g, b)
    if c then
        seteaza_static(cub_curent, true)     -- oprim cubul sub camera
        stare = 'robot'
        print(string.format('t=%6.2f s  Senzor: R=%.2f G=%.2f B=%.2f  ->  cub %s', sim.getSimulationTime(), r, g, b, c))
        plan_sortare(cub_curent, c)
    end
end

function sysCall_cleanup()
    if creat then for _, h in ipairs(creat) do pcall(sim.removeObject, h) end end
    if ikEnv then pcall(simIK.eraseEnvironment, ikEnv) end
end
