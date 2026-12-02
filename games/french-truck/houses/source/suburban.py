"""Casas suburbanas originales (estilos 11-14): rancho de ladrillo, colonial de dos plantas,
bungaló artesano y moderna. Coordenadas Blender, frente -Y, metros, 5 niveles por estilo.
Usan detail.py (ventanas con marco/alféizar/contraventanas, puertas enmarcadas, techos con hileras
de tejas, canaletas, chimeneas, garajes con paneles)."""
import math
import runpy
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import detail as D

h = runpy.run_path(str(Path(__file__).with_name('house_01.py')))
setup_root_collection = h['setup_root_collection']
_mat = h['get_or_create_mat']
plot = h['add_plot_and_fence']
bush = h['add_bush']
tree = h['add_tree']
bx = D.bx


def create_materials():
    m = dict(h['create_materials']())
    m.update({
        'Ladrillo': _mat('Ladrillo', (0.50, 0.21, 0.15, 1), 0.9),
        'SidingSalvia': _mat('SidingSalvia', (0.47, 0.58, 0.45, 1), 0.85),
        'SidingAmarillo': _mat('SidingAmarillo', (0.93, 0.80, 0.50, 1), 0.85),
        'SidingBlanco': _mat('SidingBlanco', (0.94, 0.94, 0.91, 1), 0.82),
        'TechoMarron': _mat('TechoMarron', (0.27, 0.18, 0.13, 1), 0.8),
        'TechoGris': _mat('TechoGris', (0.24, 0.26, 0.29, 1), 0.8),
        'TechoNegro': _mat('TechoNegro', (0.10, 0.10, 0.11, 1), 0.7),
        'PiedraRio': _mat('PiedraRio', (0.50, 0.45, 0.38, 1), 0.93),
        'PuertaVerde': _mat('PuertaVerde', (0.10, 0.27, 0.22, 1), 0.7),
        'PuertaRoja': _mat('PuertaRoja', (0.55, 0.11, 0.09, 1), 0.7),
        'Negro': _mat('NegroMarco', (0.07, 0.08, 0.09, 1), 0.5, 0.4),
        'CedroClaro': _mat('CedroClaro', (0.66, 0.44, 0.26, 1), 0.78),
        'CedroOscuro': _mat('CedroOscuro', (0.25, 0.15, 0.09, 1), 0.78),
        'Garaje': _mat('GarajeBlanco', (0.88, 0.88, 0.86, 1), 0.7),
        'Buzon': _mat('Buzon', (0.15, 0.17, 0.2, 1), 0.5, 0.5),
    })
    return m


FZ = 0.40  # altura del zócalo


def _foundation(col, ox, w, d, m, mat=None):
    bx(col, 'Cimiento', ox, 0, 0, w + 0.24, d + 0.24, FZ, mat or m['Piedra'])


def _mailbox(col, x, y, m):
    bx(col, 'BuzonPoste', x, y, 0, 0.1, 0.1, 1.0, m['MaderaOscura'])
    bx(col, 'Buzon', x, y, 1.0, 0.24, 0.5, 0.24, m['Buzon'])


def _garden(col, level, m, ox, front, spread):
    bush(col, 'Arbusto', ox - spread, front - 0.9, 1.0 + level * 0.04, m)
    bush(col, 'Arbusto', ox + spread * 0.35, front - 0.9, 0.9, m)
    if level >= 3:
        tree(col, 'Arbol', -8.0 - level * 0.4, front - 2.0, 0.85 + level * 0.05, m)
    if level >= 4:
        _mailbox(col, 7.0 + level * 0.5, front - 3.3, m)


def ranch(col, m, level):
    w, d = 10.6 + 0.8 * level, 7.2
    gw = 5.6
    ox = -gw / 2
    front = -d / 2
    wall_h = 2.75
    top = FZ + wall_h
    _foundation(col, ox, w, d, m, m['PiedraRio'])
    bx(col, 'Cuerpo', ox, 0, FZ, w, d, wall_h, m['Ladrillo'])
    bx(col, 'FranjaZocalo', ox, front - 0.02, FZ, w + 0.04, 0.05, 0.28, shade(m['Ladrillo']))
    # Techo a dos aguas bajo, alero profundo
    D.gable_roof(col, 'Techo', ox, 0, top, w, d, 1.45, 0.85, 0.6, 0.0, m['TechoMarron'], m['SidingBlanco'], m['Moldura'], m['Metal'])
    D.chimney(col, 'Chimenea', ox - w * 0.28, 0.9, top - 0.2, top + 2.0, 0.8, 0.7, m['Ladrillo'], m['PiedraRio'])
    # Garaje doble, retranqueado hacia el frente, con frontón propio
    gx = ox + w / 2 + gw / 2 - 0.1
    gd = d - 0.6
    gz = FZ + 2.6
    bx(col, 'GarajeCimiento', gx, -0.3, 0, gw + 0.2, gd + 0.2, FZ, m['PiedraRio'])
    bx(col, 'Garaje', gx, -0.3, FZ, gw, gd, 2.6, m['SidingBlanco'])
    D.gable_roof(col, 'TechoGaraje', gx, -0.3, gz, gd, gw, 1.25, 0.55, 0.6, math.pi / 2, m['TechoMarron'], m['SidingBlanco'], m['Moldura'], m['Metal'])
    gy = -0.3 - gd / 2
    D.garage_door(col, 'PuertaGaraje', gx, gy, FZ, 4.3, 2.15, 'front', m['Garaje'], m['Moldura'], m['Vidrio_DiaNoche'], rows=4)
    # Ventanas: gran ventanal con contraventanas + dos pequeñas
    fx = ox
    D.window(col, 'Ventanal', fx - w * 0.30, front, FZ + 0.85, 2.3, 1.45, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['PuertaVerde'], bars_x=2)
    D.window(col, 'Ventana', fx + w * 0.30, front, FZ + 0.95, 1.3, 1.3, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['PuertaVerde'])
    if w > 12:
        D.window(col, 'VentanaL', ox - w * 0.1, front, FZ + 0.95, 1.1, 1.3, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'])
    D.window(col, 'VentanaLat', ox - w / 2, 0.0, FZ + 0.95, 1.4, 1.3, 'west', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'])
    # Entrada con porche techado y poste
    px = ox + w * 0.07
    bx(col, 'Porche', px, front - 0.85, 0, 3.0, 1.7, FZ + 0.06, m['Concreto'])
    D.steps(col, 'Escalon', px, front - 1.7, FZ, 1.6, m['Concreto'], 2, 0.32)
    D.gable_roof(col, 'TechoPorche', px, front - 0.85, top - 0.3, 1.8, 3.2, 0.7, 0.2, 0.3, math.pi / 2, m['TechoMarron'], m['SidingBlanco'], m['Moldura'], m['Metal'])
    D.porch_columns(col, 'Poste', (px - 1.35, px + 1.35), front - 1.55, FZ + 0.06, top - 0.15, m['Moldura'], wide=0.16)
    D.door(col, 'Puerta', px, front, FZ, 1.0, 2.1, 'front', m['Moldura'], m['PuertaRoja'], m['Concreto'], glass=m['Vidrio_DiaNoche'], knob=m['Metal'])
    bx(col, 'Lampara', px + 0.95, front - 0.1, FZ + 1.9, 0.14, 0.14, 0.22, m['LuzCalida'])
    bx(col, 'Entrada', gx, gy - 2.6, 0.02, 4.4, 5.2, 0.08, m['Concreto'])
    _garden(col, level, m, ox, front, w * 0.3)


def shade(mat):
    return D.shade(mat, 0.75)


def colonial(col, m, level):
    w, d = 9.4 + 0.4 * level, 7.4
    gw = 5.0
    ox = -gw / 2
    front = -d / 2
    wall_h = 5.1
    top = FZ + wall_h
    _foundation(col, ox, w, d, m)
    bx(col, 'Cuerpo', ox, 0, FZ, w, d, wall_h, m['SidingAmarillo'])
    for k in range(1, 9):
        bx(col, 'Tabla', ox, front - 0.015, FZ + k * 0.6, w + 0.02, 0.03, 0.035, D.shade(m['SidingAmarillo'], 0.82))
    bx(col, 'Cornisa', ox, 0, top - 0.25, w + 0.3, d + 0.3, 0.25, m['Moldura'])
    bx(col, 'Friso', ox, 0, FZ + 2.65, w + 0.12, d + 0.12, 0.14, m['Moldura'])
    D.gable_roof(col, 'Techo', ox, 0, top, w, d, 2.35, 0.55, 0.4, 0.0, m['TechoGris'], m['SidingAmarillo'], m['Moldura'], m['Metal'])
    for sx in (-1, 1):
        D.chimney(col, 'Chimenea', ox + sx * (w / 2 + 0.1), 0, 0.0, top + 2.35 + 0.5, 0.9, 1.5, m['Ladrillo'], m['Moldura'])
    # Fachada simétrica de tres vanos
    for sx in (-1, 1):
        D.window(col, 'VentanaPB', ox + sx * 2.9, front, FZ + 0.85, 1.05, 1.75, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['Negro'], bars_x=1)
        D.window(col, 'VentanaPA', ox + sx * 2.9, front, FZ + 3.2, 1.05, 1.55, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['Negro'])
    D.window(col, 'VentanaPA', ox, front, FZ + 3.2, 1.05, 1.55, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['Negro'])
    D.window(col, 'VentanaLat', ox - w / 2, 0.0, FZ + 0.9, 1.1, 1.6, 'west', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['Negro'])
    D.window(col, 'VentanaLatA', ox - w / 2, 0.0, FZ + 3.2, 1.1, 1.5, 'west', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], shutter=m['Negro'])
    # Pórtico con frontón y columnas
    bx(col, 'Porche', ox, front - 0.8, 0, 3.4, 1.6, FZ + 0.08, m['Concreto'])
    D.steps(col, 'Escalon', ox, front - 1.6, FZ + 0.08, 2.2, m['Concreto'], 3, 0.3)
    D.porch_columns(col, 'Columna', (ox - 1.4, ox + 1.4), front - 1.4, FZ + 0.08, FZ + 3.1, m['Moldura'], wide=0.24)
    D.gable_roof(col, 'Portico', ox, front - 0.85, FZ + 3.1, 1.9, 3.6, 0.85, 0.2, 0.35, math.pi / 2, m['TechoGris'], m['Moldura'], m['Moldura'], m['Metal'])
    D.door(col, 'Puerta', ox, front, FZ + 0.08, 1.05, 2.2, 'front', m['Moldura'], m['PuertaRoja'], m['Concreto'], glass=m['Vidrio_DiaNoche'], knob=m['OroBronce'] if 'OroBronce' in m else m['Metal'], transom=True)
    # Garaje lateral de una planta con frontón
    gx = ox + w / 2 + gw / 2 - 0.05
    gd = d - 1.0
    bx(col, 'GarajeCimiento', gx, 0.1, 0, gw + 0.2, gd + 0.2, FZ, m['Piedra'])
    bx(col, 'Garaje', gx, 0.1, FZ, gw, gd, 2.8, m['SidingAmarillo'])
    D.gable_roof(col, 'TechoGaraje', gx, 0.1, FZ + 2.8, gd, gw, 1.2, 0.5, 0.45, math.pi / 2, m['TechoGris'], m['SidingAmarillo'], m['Moldura'], m['Metal'])
    D.garage_door(col, 'PuertaGaraje', gx, 0.1 - gd / 2, FZ, 3.5, 2.2, 'front', m['SidingBlanco'], m['Moldura'], m['Vidrio_DiaNoche'], rows=4)
    bx(col, 'Entrada', gx, front - 2.5, 0.02, 3.8, 5.0, 0.08, m['Concreto'])
    _garden(col, level, m, ox, front, w * 0.38)


def craftsman(col, m, level):
    w, d = 8.4 + 0.35 * level, 9.4
    gw = 4.4
    ox = -gw / 2
    front = -d / 2
    wall_h = 3.0
    top = FZ + wall_h
    _foundation(col, ox, w, d, m)
    bx(col, 'Cuerpo', ox, 0, FZ, w, d, wall_h, m['SidingSalvia'])
    for k in range(1, 5):
        bx(col, 'Tabla', ox, front - 0.015, FZ + k * 0.6, w + 0.02, 0.03, 0.04, D.shade(m['SidingSalvia'], 0.8))
    bx(col, 'ZocaloPiedra', ox, front - 0.02, FZ, w + 0.04, 0.06, 0.9, m['PiedraRio'])
    # Techo de frontón al frente, alero amplio con vigas vistas
    D.gable_roof(col, 'Techo', ox, 0, top, d, w, 2.2, 0.95, 1.0, math.pi / 2, m['TechoMarron'], m['CedroClaro'], m['Moldura'], m['Metal'])
    for k in range(-4, 5):
        y = k * (d / 9.0)
        for sx in (-1, 1):
            bx(col, 'Cabio', ox + sx * (w / 2 + 0.55), y, top - 0.12, 0.09, 0.09, 0.17, m['CedroOscuro'])
    for sx in (-1, 1):
        bx(col, 'Viga', ox + sx * (w * 0.2), front - 0.55, top + 0.9, 0.12, 0.12, 0.16, m['CedroOscuro'])
    bx(col, 'VigaFrontal', ox, front - 0.62, top + 1.02, w * 0.75, 0.14, 0.14, m['CedroOscuro'])
    D.window(col, 'Frontón', ox, front - 1.04, top + 0.5, 1.4, 0.8, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], cross=True, lintel=False)
    # Porche delantero con pilares de piedra y postes cónicos
    px = ox
    pw = w + 0.4
    bx(col, 'Porche', px, front - 1.2, 0, pw, 2.4, FZ + 0.1, m['Concreto'])
    D.steps(col, 'Escalon', ox - 0.7, front - 2.4, FZ + 0.1, 2.0, m['Concreto'], 3, 0.3)
    D.gable_roof(col, 'TechoPorche', px, front - 1.15, top - 0.35, 2.8, pw + 0.6, 1.0, 0.1, 0.5, math.pi / 2, m['TechoMarron'], m['CedroClaro'], m['Moldura'], m['Metal'])
    D.porch_columns(col, 'Pilar', (px - pw * 0.42, px + pw * 0.42, px - 0.4), front - 2.15, FZ + 0.1, top - 0.35, m['CedroClaro'], m['PiedraRio'], tapered=True, wide=0.2)
    bx(col, 'Baranda', px + pw * 0.21, front - 2.18, FZ + 0.1, pw * 0.38, 0.07, 0.72, m['CedroOscuro'])
    D.door(col, 'Puerta', ox - 0.7, front, FZ + 0.1, 1.05, 2.2, 'front', m['Moldura'], m['CedroOscuro'], m['Concreto'], glass=m['Vidrio_DiaNoche'], knob=m['Metal'])
    D.window(col, 'Ventana', ox + 2.0, front, FZ + 0.9, 2.2, 1.4, 'front', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'], bars_x=2)
    D.window(col, 'VentanaLat1', ox + w / 2, -1.9, FZ + 0.95, 1.4, 1.3, 'east', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'])
    D.window(col, 'VentanaLat2', ox - w / 2, -1.4, FZ + 0.95, 1.4, 1.3, 'west', m['Moldura'], m['Vidrio_DiaNoche'], m['Moldura'])
    D.chimney(col, 'ChimeneaPiedra', ox - w / 2 - 0.35, 1.0, 0.0, top + 1.6, 1.1, 1.5, m['PiedraRio'], m['Concreto'])
    # Garaje adosado con puertas de cochera
    gx = ox + w / 2 + gw / 2 - 0.05
    gd = d - 2.4
    gy = d / 2 - gd / 2
    bx(col, 'GarajeCimiento', gx, gy, 0, gw + 0.2, gd + 0.2, FZ, m['PiedraRio'])
    bx(col, 'Garaje', gx, gy, FZ, gw, gd, 2.7, m['SidingSalvia'])
    D.gable_roof(col, 'TechoGaraje', gx, gy, FZ + 2.7, gd, gw, 1.1, 0.5, 0.6, math.pi / 2, m['TechoMarron'], m['CedroClaro'], m['Moldura'], m['Metal'])
    D.garage_door(col, 'PuertaGaraje', gx, gy - gd / 2, FZ, 3.5, 2.15, 'front', m['CedroClaro'], m['Moldura'], m['Vidrio_DiaNoche'], rows=3)
    bx(col, 'Entrada', gx, gy - gd / 2 - 2.5, 0.02, 3.8, 5.0, 0.08, m['Concreto'])
    _garden(col, level, m, ox, front - 1.0, w * 0.4)


def modern(col, m, level):
    w, d = 8.6 + 0.5 * level, 7.4
    gw = 3.9
    ox = -gw / 2
    front = -d / 2
    zh = 3.1
    _foundation(col, ox, w, d, m, m['Concreto'])
    bx(col, 'PlantaBaja', ox, 0, FZ, w, d, zh, m['SidingBlanco'])
    D.flat_roof(col, 'LosaPB', ox, 0, FZ + zh, w, d, m['Negro'], m['Negro'], 0.3)
    # Volumen superior en voladizo sobre el garaje, revestido en madera
    ux0 = ox - w * 0.12
    ux1 = ox + w / 2 + gw + 0.3
    uw = ux1 - ux0
    ucx = (ux0 + ux1) / 2
    uz = FZ + zh + 0.2
    bx(col, 'Superior', ucx, -0.2, uz, uw, d - 0.5, 2.9, m['CedroClaro'])
    upper_front = -0.2 - (d - 0.5) / 2
    for k in range(int(uw / 0.45)):
        bx(col, 'Listón', ux0 + 0.22 + k * 0.45, upper_front - 0.04, uz, 0.06, 0.08, 2.9, m['CedroOscuro'])
    D.tilt_box(col, 'TechoSup', ucx, -0.2, uz + 2.9, 0.0, (0.0, 0.0, 0.12), (uw + 0.7, d + 0.2, 0.2), -0.05, m['Negro'])
    D.window(col, 'CintaSup', ucx - 0.8, upper_front, uz + 0.8, uw * 0.55, 1.15, 'front', m['Negro'], m['Vidrio_DiaNoche'], m['Negro'], cross=False, lintel=False, bars_x=0)
    for k in (1, 2):
        bx(col, 'DivSup', ucx - 0.8 - uw * 0.275 + uw * 0.55 * k / 3, upper_front - 0.05, uz + 0.8, 0.06, 0.12, 1.15, m['Negro'])
    # Pared de piedra y gran ventanal
    bx(col, 'MuroPiedra', ox - w / 2 + 0.7, front - 0.03, FZ, 1.4, 0.12, zh, m['PiedraRio'])
    D.window(col, 'Ventanal', ox - 0.9, front, FZ + 0.25, 4.6, 2.35, 'front', m['Negro'], m['Vidrio_DiaNoche'], m['Concreto'], cross=True, bars_x=3, lintel=False)
    # Entrada con marquesina de acero y puerta pivotante de madera
    ex = ox + 3.0
    bx(col, 'Marquesina', ex, front - 0.8, FZ + 2.55, 2.4, 1.7, 0.12, m['Negro'])
    bx(col, 'Poste', ex + 1.05, front - 1.5, FZ, 0.09, 0.09, 2.55, m['Negro'])
    bx(col, 'Plataforma', ex, front - 0.8, 0, 2.4, 1.6, FZ + 0.04, m['Concreto'])
    D.door(col, 'Puerta', ex, front, FZ + 0.04, 1.2, 2.3, 'front', m['Negro'], m['CedroOscuro'], m['Concreto'], glass=m['Vidrio_DiaNoche'], knob=m['Metal'])
    # Garaje oscuro bajo el voladizo
    gx = ox + w / 2 + gw / 2
    bx(col, 'Garaje', gx, 0, FZ, gw, d, zh, m['Negro'])
    D.garage_door(col, 'PuertaGaraje', gx, front, FZ, 3.2, 2.3, 'front', m['Negro'], m['Metal'], m['Vidrio_DiaNoche'], rows=5, windows=True)
    bx(col, 'Entrada', gx, front - 2.6, 0.02, 3.6, 5.2, 0.08, m['Concreto'])
    bx(col, 'Camino', ex, front - 3.3, 0.02, 1.3, 4.0, 0.08, m['Concreto'])
    bush(col, 'Arbusto', ox - w * 0.38, front - 0.8, 0.8, m)
    if level >= 3:
        tree(col, 'Arbol', -8.2 - level * 0.3, front - 2.0, 0.8 + level * 0.05, m)
    if level >= 4:
        bx(col, 'Banco', ox - 2.0, front - 0.6, FZ, 2.0, 0.5, 0.45, m['CedroClaro'])
        _mailbox(col, 7.0 + level * 0.5, front - 3.3, m)


def build(col, m, style, level):
    widths = {11: (10.6 + 0.8 * level, 5.6, 4.4), 12: (9.4 + 0.4 * level, 5.0, 3.8),
              13: (8.4 + 0.35 * level, 4.4, 3.8), 14: (8.6 + 0.5 * level, 3.9, 3.6)}
    w, gw, driveway_w = widths[style]
    gx = w / 2 - (0.1 if style == 11 else 0.05 if style in (12, 13) else 0.0)
    hd = (16 + level * 2) / 2
    plot(col, level, 18 + level * 2, 16 + level * 2, m, (gx, driveway_w + 0.3))
    bx(col, 'AccesoGaraje', gx, -hd / 2, 0.02, driveway_w, hd + 0.4, 0.08, m['Concreto'])
    {11: ranch, 12: colonial, 13: craftsman, 14: modern}[style](col, m, level)
