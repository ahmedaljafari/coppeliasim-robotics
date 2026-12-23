"""
Mecanism cu 4 bare (manivelă - balansier) construit automat în CoppeliaSim.

Lungimi (alese de Claude):
    AD = bază (fixă)     a = 0.40 m
    AB = manivelă        b = 0.10 m
    BC = bielă (cuplă)   c = 0.35 m
    DC = balansier       d = 0.30 m

Condiția Grashof: s + l = 0.10 + 0.40 = 0.50 <= p + q = 0.35 + 0.30 = 0.65
Cea mai scurtă bară este manivela, deci aceasta face rotații complete,
iar balansierul oscilează (cursa ~40°, între ~101° și ~141°).
Unghiul de transmisie rămâne între ~54° și ~100° (bun, > 40°).

Utilizare:
  1. Deschide CoppeliaSim (versiunea 4.5 sau mai nouă), cu o scenă goală.
  2. pip install coppeliasim-zmqremoteapi-client
  3. python mecanism_patru_bare.py
Scriptul creează barele și articulațiile, salvează scena ca
'mecanism_patru_bare.ttt' și animă mecanismul (manivela se rotește).
Nu trebuie să pornești simularea: animația rulează din script.
"""

import math
import os
import time

from coppeliasim_zmqremoteapi_client import RemoteAPIClient

# ---------------- Parametri ----------------
a, b, c, d = 0.40, 0.10, 0.35, 0.30   # lungimi [m]
LATIME = 0.02          # lățimea barelor [m]
GROSIME = 0.01         # grosimea barelor [m]
Z0 = 0.10              # înălțimea planului mecanismului deasupra podelei [m]
TURATIE = 30.0         # turația manivelei [rot/min]
DURATA = 20.0          # cât timp rulează animația [s]
# Punctul trasor P pe bielă (față de B: de-a lungul BC și perpendicular)
P_LUNG, P_PERP = 0.20, 0.08

client = RemoteAPIClient()
try:
    sim = client.require('sim')      # CoppeliaSim 4.6+
except Exception:
    sim = client.getObject('sim')    # CoppeliaSim 4.5


# ---------------- Funcții ajutătoare ----------------
def cuboid(dim):
    try:
        return sim.createPrimitiveShape(sim.primitiveshape_cuboid, dim, 0)
    except Exception:
        return sim.createPureShape(0, 16, dim, 0.1, None)


def cilindru(raza, inaltime):
    dim = [2 * raza, 2 * raza, inaltime]
    try:
        return sim.createPrimitiveShape(sim.primitiveshape_cylinder, dim, 0)
    except Exception:
        return sim.createPureShape(2, 16, dim, 0.1, None)


def pregateste(h, nume, culoare):
    """Formă statică, fără coliziuni, cu nume și culoare."""
    sim.setObjectInt32Param(h, sim.shapeintparam_static, 1)
    sim.setObjectInt32Param(h, sim.shapeintparam_respondable, 0)
    sim.setShapeColor(h, None, sim.colorcomponent_ambient_diffuse, culoare)
    try:
        sim.setObjectAlias(h, nume)
    except Exception:
        sim.setObjectName(h, nume)
    return h


def seteaza_poza(h, poz, unghi):
    try:   # semnătura nouă (4.6+)
        sim.setObjectPosition(h, poz, sim.handle_world)
        sim.setObjectOrientation(h, [0, 0, unghi], sim.handle_world)
    except Exception:  # semnătura veche
        sim.setObjectPosition(h, sim.handle_world, poz)
        sim.setObjectOrientation(h, sim.handle_world, [0, 0, unghi])


def pozitii(theta):
    """Analiza de poziție: întoarce punctele B și C pentru unghiul manivelei."""
    B = (b * math.cos(theta), b * math.sin(theta))
    dx, dy = a - B[0], -B[1]
    r = math.hypot(dx, dy)
    phi = math.atan2(dy, dx)
    alfa = math.acos((c * c + r * r - d * d) / (2 * c * r))
    C = (B[0] + c * math.cos(phi + alfa), B[1] + c * math.sin(phi + alfa))
    return B, C


def bara_intre(h, P1, P2):
    mij = [(P1[0] + P2[0]) / 2, (P1[1] + P2[1]) / 2, Z0]
    unghi = math.atan2(P2[1] - P1[1], P2[0] - P1[0])
    seteaza_poza(h, mij, unghi)


# ---------------- Construcția scenei ----------------
A, D = (0.0, 0.0), (a, 0.0)

baza = pregateste(cuboid([a + 0.06, 0.04, 0.02]), 'Baza_AD', [0.4, 0.4, 0.4])
seteaza_poza(baza, [a / 2, -0.05, Z0 - 0.02], 0)

suport_A = pregateste(cilindru(0.015, 0.04), 'Lagar_A', [0.2, 0.2, 0.2])
suport_D = pregateste(cilindru(0.015, 0.04), 'Lagar_D', [0.2, 0.2, 0.2])
seteaza_poza(suport_A, [A[0], A[1], Z0], 0)
seteaza_poza(suport_D, [D[0], D[1], Z0], 0)

manivela = pregateste(cuboid([b, LATIME, GROSIME]), 'Manivela_AB', [0.85, 0.2, 0.2])
biela = pregateste(cuboid([c, LATIME, GROSIME]), 'Biela_BC', [0.2, 0.5, 0.9])
balansier = pregateste(cuboid([d, LATIME, GROSIME]), 'Balansier_DC', [0.2, 0.75, 0.3])

bolt_B = pregateste(cilindru(0.008, 0.03), 'Cupla_B', [0.95, 0.8, 0.1])
bolt_C = pregateste(cilindru(0.008, 0.03), 'Cupla_C', [0.95, 0.8, 0.1])
trasor = pregateste(cilindru(0.006, 0.03), 'Punct_P', [1.0, 0.0, 1.0])


def actualizeaza(theta):
    B, C = pozitii(theta)
    bara_intre(manivela, A, B)
    bara_intre(biela, B, C)
    bara_intre(balansier, D, C)
    seteaza_poza(bolt_B, [B[0], B[1], Z0], 0)
    seteaza_poza(bolt_C, [C[0], C[1], Z0], 0)
    u = math.atan2(C[1] - B[1], C[0] - B[0])
    P = (B[0] + P_LUNG * math.cos(u) - P_PERP * math.sin(u),
         B[1] + P_LUNG * math.sin(u) + P_PERP * math.cos(u))
    seteaza_poza(trasor, [P[0], P[1], Z0], 0)
    return B, C, P


actualizeaza(math.radians(30))

# Salvează scena lângă acest script
cale = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'mecanism_patru_bare.ttt')
try:
    sim.saveScene(cale)
    print('Scena salvată:', cale)
except Exception as e:
    print('Nu am putut salva scena automat (File > Save scene as...):', e)

# ---------------- Animație ----------------
try:
    traiectorie = sim.addDrawingObject(sim.drawing_linestrip, 3, 0, -1, 100000, [1, 0, 1])
except Exception:
    traiectorie = None

omega = TURATIE * 2 * math.pi / 60.0   # rad/s
t0 = time.time()
print('Animație pornită pentru %.0f s ...' % DURATA)
while time.time() - t0 < DURATA:
    theta = omega * (time.time() - t0)
    B, C, P = actualizeaza(theta)
    if traiectorie is not None and theta < 2 * math.pi + 0.1:
        sim.addDrawingObjectItem(traiectorie, [P[0], P[1], Z0 + 0.02])
    time.sleep(0.02)
print('Gata.')
