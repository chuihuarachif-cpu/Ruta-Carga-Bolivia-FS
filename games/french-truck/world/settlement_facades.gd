extends RefCounted
## Casas, tiendas, iglesia y mobiliario de calle de aspecto boliviano.
## Todo se emite como instancias de un SceneryBatch (mallas fusionadas, material
## compartido facade.gdshader). Coordenadas locales: x ancho, y arriba, frente en -z.

const Batch = preload("res://games/french-truck/world/scenery_batch.gd")
const HouseLots = preload("res://games/french-truck/world/house_lots.gd")

const GLASS := Color("3f5963")
const FRAME := Color("e9e3d2")
const CONCRETE := Color("a8a398")
const REBAR := Color("8a4f2f")
const POLE := Color("8d8b82")
const WIRE := Color("26292b")
const DOORS := [Color("3d5a4a"), Color("2f4f7a"), Color("5b4636"), Color("7a3a34"), Color("56606a")]
const AWNINGS := [Color("c8473c"), Color("2f6fa5"), Color("e0a82e"), Color("3f8a5c"), Color("8a4a8f")]
const CREAM := Color("efe6d0")
const SHOPS := ["Tienda", "Pensión", "Llantería", "Farmacia", "Ferretería", "Panadería",
	"Librería", "Restaurante", "Internet", "Zapatería", "Carnicería", "Alojamiento"]
const PLASTERS := ["dcb56f", "c9754f", "8fbbd1", "8ecdb8", "ebdcb8", "e2c35c", "dba0a0", "efe9db", "9cbf8b"]
const BRICKS := ["a8573a", "9b4b33", "b36342"]
const ADOBES := ["c8a578", "b99568", "d2b88e"]
const TEJAS := ["b05a3c", "a24d34", "bb6a44"]
const CALAMINAS := ["8f9a9c", "a1a8a2", "8a8f8c", "b0a999"]
const TANKS := ["2d3236", "3d6fa3", "d8d8d0"]

## Color de muro con el acabado en el alfa: ladrillo visto, adobe o revoque de color.
## Tinte andino por edificio (paleta por departamento): multiplica el color del muro.
## Seis colores andinos saturados: rojo teja, ocre, azul colonial, verde, rosa y blanco (con franja de color).
const ANDEAN_TINTS := [Color("b5533c"), Color("e0b040"), Color("3f6fa3"), Color("4f8a5a"), Color("d9789a"), Color("efe9dc")]
const TRIM_FOR_WHITE := Color("2f6fa3")
## Paletas por región. Altiplano: ocres, terracotas y azul apagado. Valle: encalado, ocre y azul colonial. Oriente: pasteles.
const ALTIPLANO_TINTS := [Color("c9963f"), Color("a85a3a"), Color("5d7f9a"), Color("d6a85a"), Color("b98a5e")]
const VALLEY_TINTS := [Color("efe9dc"), Color("f2ecdf"), Color("d9a441"), Color("3f6fa3")]

static func wall_color(rng: RandomNumberGenerator, profile: int, tint := Color.WHITE) -> Color:
	# Edificio con color andino: el muro es ese color (con una leve variación por instancia).
	if tint != Color.WHITE:
		var vary := rng.randf_range(0.94, 1.04)
		return Batch.finish(Color(clampf(tint.r * vary, 0.0, 1.0), clampf(tint.g * vary, 0.0, 1.0),
			clampf(tint.b * vary, 0.0, 1.0)), Batch.PLASTER)
	# Valle: encalado blanco. Altiplano: adobe. Trópico: madera (con algún revoque).
	if profile == 0:
		return Batch.finish(Color(["efe9db", "f2ecdf", "e9e2cf"][rng.randi_range(0, 2)]), Batch.PLASTER)
	if profile == 1:
		# Altiplano sin revoque: cerca del 40 % de los muros son ladrillo visto.
		if rng.randf() < 0.4:
			return Batch.finish(Color(BRICKS[rng.randi_range(0, BRICKS.size() - 1)]), Batch.BRICK)
		return Batch.finish(Color(ADOBES[rng.randi_range(0, ADOBES.size() - 1)]), Batch.PLASTER)
	if rng.randf() < 0.7:
		return Batch.finish(Color(["8a6a4b", "7a5b3f", "9a7656"][rng.randi_range(0, 2)]), Batch.PLASTER)
	var roll := rng.randf()
	var brick_share: float = [0.18, 0.40, 0.14][profile]
	var adobe_share: float = [0.20, 0.34, 0.08][profile]
	if roll < brick_share:
		return Batch.finish(Color(BRICKS[rng.randi_range(0, BRICKS.size() - 1)]), Batch.BRICK)
	if roll < brick_share + adobe_share:
		return Batch.finish(Color(ADOBES[rng.randi_range(0, ADOBES.size() - 1)]), Batch.PLASTER)
	var count := PLASTERS.size() if profile != 1 else 6
	return Batch.finish(Color(PLASTERS[rng.randi_range(0, count - 1)]), Batch.PLASTER)

static func _tone(code: String, kind: float) -> Color:
	return Batch.finish(Color(code), kind)

## Edificio de calle. `at` es el centro de la base sobre el terreno. `shop` pone tienda
## con toldo, persiana metálica y letrero en planta baja.
static func building(batch, at: Vector3, basis: Basis, w: float, d: float, floors: int,
		rng: RandomNumberGenerator, profile: int, shop: bool, flat_roof := false, sign := true, compact := false,
		tint := Color.WHITE) -> void:
	var wall := wall_color(rng, profile, tint)
	var floor_h := 2.9 if shop else 2.8
	var unfinished := not shop and floors >= 2 and floors <= 3 and rng.randf() < 0.3
	var built := floors - 1 if unfinished else floors
	var h := built * floor_h
	var front := -d * 0.5
	batch.box(at + Vector3.UP * h * 0.5, Vector3(w, h, d), wall, basis)
	batch.box(at + Vector3.UP * 0.34, Vector3(w + 0.07, 0.68, d + 0.07), wall.darkened(0.28), basis, true)
	# Franja de color en el primer piso para los edificios blancos; cartel plano grande en el segundo.
	if tint == ANDEAN_TINTS[5]:
		batch.box(at + basis * Vector3(0, 2.2, front - 0.04), Vector3(w + 0.02, 0.5, d + 0.02), TRIM_FOR_WHITE, basis, true)
	if built >= 3 and rng.randf() < 0.45:
		var board: Color = ANDEAN_TINTS[rng.randi_range(0, ANDEAN_TINTS.size() - 2)].darkened(0.25)
		batch.box(at + basis * Vector3(0, h - 1.0, front - 0.05), Vector3(w * 0.72, 1.1, 0.12), board, basis, true)
	if shop or flat_roof or unfinished:
		batch.box(at + Vector3.UP * (h + 0.1), Vector3(w + 0.26, 0.22, d + 0.26), Batch.finish(CONCRETE, 1.0), basis)
		batch.box(at + basis * Vector3(0, h + 0.42, front - 0.05), Vector3(w + 0.26, 0.45, 0.16), wall.lightened(0.07), basis, true)
	if unfinished:
		_unfinished_floor(batch, at, basis, w, d, h, floor_h, rng)
	elif shop or flat_roof:
		var tank_roll := rng.randf()
		if not compact and tank_roll < 0.55:
			_tank(batch, at + basis * Vector3(w * rng.randf_range(-0.28, 0.28), h + 0.2, d * 0.22), basis, rng)
	else:
		_pitched_roof(batch, at, basis, w, d, h, wall, profile, rng)
	for floor in built:
		var y := floor * floor_h + 1.75
		var storefront := shop and floor == 0
		if storefront:
			continue
		var count := maxi(1, floori(w / 3.2))
		for i in count:
			var x := ((i + 0.5) / count - 0.5) * (w - 1.4)
			_window(batch, at + basis * Vector3(x, y, front), basis, 1.08 if not shop else 1.25, 1.12, rng.randf() < 0.45)
	if shop:
		_storefront(batch, at, basis, w, d, floor_h, rng, sign, compact)
		if built >= 2:
			if rng.randf() < 0.35:
				_balcony(batch, at + basis * Vector3(0, floor_h, front), basis, w * 0.64)
	else:
		_house_door(batch, at + basis * Vector3(w * 0.22 if built > 1 else 0.0, 0, front), basis, rng)
	if floors >= 4:
		batch.box(at + basis * Vector3(0, h * 0.5, front - 0.06), Vector3(w * 0.12, h - 0.6, 0.1),
			wall.lightened(0.12), basis, true)

const TOWER_GLASS := ["587985", "718994", "506b7a", "869ba0", "3f6e86", "6c8f8a", "4a5f78", "8c9aa3", "7d8f9e"]
const TOWER_CONCRETE := ["c9c4b8", "b9b5aa", "d6cfbf", "a8a8a2", "c7b9a5"]
const TOWER_RIBBON := ["d4d0c6", "c1b8a8", "9aa3a8", "e0d6c2", "b08a6b"]

## Torre del centro. `kind` 0 vidrio liso, 1 oficina de hormigón con ventanas, 2 ventana corrida, 3 retranqueada
## con corona, 4 cilíndrica de vidrio, 5 doble prisma (dos volúmenes de distinta altura). Siempre una sola
## malla de caja/cilindro por volumen: la cuadrícula la dibuja el shader en todas las caras.
## Devuelve la altura para el horizonte lejano.
static func tower(batch, at: Vector3, basis: Basis, w: float, d: float, floors: int, rng: RandomNumberGenerator,
		kind := 0, far = null) -> float:
	var h := floors * 3.1
	var glass := Color(TOWER_GLASS[rng.randi_range(0, TOWER_GLASS.size() - 1)])
	var podium := Color("b8b7ad")
	var cap := Color("c1c4bc")
	var plain := Batch.finish(glass, Batch.GLASS)
	if kind == 1:
		plain = Batch.finish(Color(TOWER_CONCRETE[rng.randi_range(0, TOWER_CONCRETE.size() - 1)]), Batch.OFFICE)
	elif kind == 2:
		plain = Batch.finish(Color(TOWER_RIBBON[rng.randi_range(0, TOWER_RIBBON.size() - 1)]), Batch.RIBBON)
	var top := h
	match kind:
		3:
			# Cuerpo inferior ancho, torre central más alta y corona escalonada con antena.
			var h1 := h * 0.55
			batch.box(at + Vector3.UP * h1 * 0.5, Vector3(w, h1, d), plain, basis)
			batch.box(at + Vector3.UP * (h1 + (h - h1) * 0.5), Vector3(w * 0.7, h - h1, d * 0.7), plain, basis)
			batch.box(at + Vector3.UP * (h + 1.6), Vector3(w * 0.5, 3.2, d * 0.5), Batch.finish(glass.darkened(0.2), Batch.GLASS), basis)
			batch.box(at + Vector3.UP * (h + 5.2), Vector3(0.18, 4.4, 0.18), Batch.finish(Color("8d8b82"), 1.0), basis, true)
			top = h + 7.4
		4:
			var r := minf(w, d)
			batch.add("cylinder", Transform3D(basis.scaled_local(Vector3(r, h, r)), at + Vector3.UP * h * 0.5), Batch.finish(glass, Batch.GLASS))
			batch.add("cylinder", Transform3D(basis.scaled_local(Vector3(r + 0.5, 0.5, r + 0.5)), at + Vector3.UP * (h + 0.25)), cap)
			batch.add("cone", Transform3D(basis.scaled_local(Vector3(r * 0.5, 4.0, r * 0.5)), at + Vector3.UP * (h + 2.5)), Batch.finish(Color("a3a8a6"), 1.0), true)
			top = h + 4.5
		5:
			var h2 := h * rng.randf_range(0.55, 0.75)
			batch.box(at + basis * Vector3(-w * 0.2, h * 0.5, 0), Vector3(w * 0.6, h, d), plain, basis)
			var second := Batch.finish(glass.lightened(0.12), Batch.GLASS) if kind != 1 else plain
			batch.box(at + basis * Vector3(w * 0.3, h2 * 0.5, 0), Vector3(w * 0.42, h2, d * 0.9), second, basis)
			batch.box(at + basis * Vector3(-w * 0.2, h + 0.22, 0), Vector3(w * 0.66, 0.44, d + 0.1), cap, basis)
		_:
			batch.box(at + Vector3.UP * h * 0.5, Vector3(w, h, d), plain, basis)
			if rng.randf() < 0.5:
				# Pequeña azotea técnica y mástil.
				batch.box(at + Vector3.UP * (h + 1.0), Vector3(w * 0.45, 2.0, d * 0.45), Batch.finish(Color("9aa09c"), 1.0), basis, true)
				batch.box(at + Vector3.UP * (h + 3.4), Vector3(0.12, 3.0, 0.12), Batch.finish(Color("6a6e6c"), 1.0), basis, true)
	batch.box(at + Vector3.UP * 1.3, Vector3(w + 0.35, 2.6, d + 0.35), podium, basis)
	if kind != 5 and kind != 4:
		batch.box(at + Vector3.UP * (h + 0.18), Vector3(w + 0.4, 0.36, d + 0.4), cap, basis)
	batch.box(at + basis * Vector3(0, 1.25, -d * 0.5 - 0.2), Vector3(w * 0.72, 2.1, 0.08), GLASS, basis, true)
	if far != null:
		far.add("box", Transform3D(basis.scaled_local(Vector3(w, top, d)), at + Vector3.UP * top * 0.5), plain)
	return top

## Bloque de apartamentos de 4 a 8 pisos: ventanas por shader y balcones por piso en el frente.
static func apartment(batch, at: Vector3, basis: Basis, w: float, d: float, floors: int, rng: RandomNumberGenerator,
		balconies := true, far = null) -> float:
	var wall := Color(["e4d9c3", "d6a78a", "c9d0c4", "d9c48e", "b98f7c", "e9e3d6", "9fb4bd"][rng.randi_range(0, 6)])
	var h := floors * 2.9 + 0.7
	var tone := Batch.finish(wall, Batch.APARTMENT)
	batch.box(at + Vector3.UP * h * 0.5, Vector3(w, h, d), tone, basis)
	batch.box(at + Vector3.UP * 0.35, Vector3(w + 0.1, 0.7, d + 0.1), Batch.finish(wall.darkened(0.3), 1.0), basis, true)
	batch.box(at + Vector3.UP * (h + 0.15), Vector3(w + 0.4, 0.3, d + 0.4), Batch.finish(CONCRETE, 1.0), basis)
	batch.box(at + basis * Vector3(0, 1.0, -d * 0.5 - 0.03), Vector3(w * 0.34, 2.1, 0.06), Batch.finish(GLASS, 1.0), basis, true)
	batch.box(at + basis * Vector3(0, 2.35, -d * 0.5 - 0.7), Vector3(w * 0.42, 0.12, 1.4), Batch.finish(AWNINGS[rng.randi_range(0, 4)], 1.0), basis, true)
	if balconies:
		var bays := maxi(1, int(w / 3.0))
		for floor in range(1, floors):
			if floor % 2 == 1 or floors < 5:
				for bay in bays:
					if (bay + floor) % 2 == 0:
						continue
					var x := ((bay + 0.5) / bays - 0.5) * w
					var y := floor * 2.9 + 0.7
					batch.box(at + basis * Vector3(x, y, -d * 0.5 - 0.5), Vector3(1.9, 0.12, 1.0), Batch.finish(CONCRETE, 1.0), basis, true)
					batch.box(at + basis * Vector3(x, y + 0.5, -d * 0.5 - 0.98), Vector3(1.9, 0.9, 0.04), Batch.finish(Color("2b2e30"), 1.0), basis, true)
	if rng.randf() < 0.5:
		_tank(batch, at + basis * Vector3(w * rng.randf_range(-0.25, 0.25), h + 0.3, d * 0.2), basis, rng)
	if far != null and h > 14.0:
		far.add("box", Transform3D(basis.scaled_local(Vector3(w, h, d)), at + Vector3.UP * h * 0.5), tone)
	return h

## Casa de suburbio estadounidense: planta baja o dos pisos, tejado a dos aguas, garaje con rampa, porche,
## buzón, césped y cerca baja. `at` = centro del lote (cara superior del césped); el frente mira hacia -z.
## `lot_w` x `lot_d` es el lote entero. Solo cajas y prismas del lote (sin nodos propios).
static func suburb_house(batch, at: Vector3, basis: Basis, lot_w: float, lot_d: float, rng: RandomNumberGenerator,
		style := 0) -> Vector3:
	if style > 0:
		var model_center := _suburb_model(batch, at, basis, lot_w, lot_d, rng, style)
		if model_center != Vector3.INF:
			return model_center
	HouseLots.last_footprint = Rect2()
	var sidings := ["ece3cf", "cfd8dc", "d9c79a", "b7c4a5", "e8e8e2", "c99f84", "a9b6c4", "d9d2c2", "9db0a2", "e5c9a8"]
	var roofs := ["4b4a4c", "5d4a40", "6a3f33", "3f4a52", "58585a"]
	var siding := Color(sidings[rng.randi_range(0, sidings.size() - 1)])
	var brick := rng.randf() < 0.18
	var wall := Batch.finish(Color(BRICKS[rng.randi_range(0, 2)]), Batch.BRICK) if brick else Batch.finish(siding, Batch.PLASTER)
	var roof := Batch.finish(Color(roofs[rng.randi_range(0, roofs.size() - 1)]), Batch.PLAIN)
	var trim := Color("f2eee4")
	var two := rng.randf() < 0.45
	var hw := minf(lot_w - 5.2, rng.randf_range(7.2, 8.6))
	var hd := minf(lot_d - 7.8, rng.randf_range(6.6, 8.2))
	var gw := 3.5
	var front_gap := 4.6
	# Frente del lote en z = -lot_d/2; la casa se retrasa front_gap metros.
	var hz := -lot_d * 0.5 + front_gap + hd * 0.5
	var flip := -1.0 if rng.randf() < 0.5 else 1.0
	# El garaje va a un lado (flip) y la casa al otro.
	var total := hw + gw
	var garage_x := flip * (total * 0.5 - gw * 0.5)
	var house_x := -flip * (total * 0.5 - hw * 0.5)
	var floor_h := 2.6
	var h := floor_h * (2 if two else 1)
	var front_z := hz - hd * 0.5
	var center := at + basis * Vector3(house_x, 0, hz)
	batch.box(center + Vector3.UP * h * 0.5, Vector3(hw, h, hd), wall, basis)
	batch.box(center + Vector3.UP * 0.2, Vector3(hw + 0.08, 0.4, hd + 0.08), Batch.finish(CONCRETE, 1.0), basis, true)
	if two:
		batch.box(center + Vector3.UP * floor_h, Vector3(hw + 0.1, 0.12, hd + 0.1), Batch.finish(trim, 1.0), basis, true)
	# Tejado lateral (cumbrera a lo largo de x) y, sobre el garaje, un frontón.
	var along := Basis(basis.y.cross(basis.x), basis.y, basis.x)
	var rise := hd * 0.34
	batch.add("gable", Transform3D(Basis(along.x * (hd + 0.9), along.y * rise, along.z * (hw + 0.9)),
		at + basis * Vector3(house_x, 0, hz) + Vector3.UP * (h + rise * 0.5)), roof)
	# Ventanas: simétricas en el frente.
	var windows := 2
	for floor in (2 if two else 1):
		for i in windows:
			if floor == 0 and i == 1:
				continue
			_window(batch, center + basis * Vector3((i - 0.5) * hw * 0.58, floor * floor_h + 1.55, -hd * 0.5), basis, 1.1, 1.25, false)
	# Puerta con porche y escalón; el frontón del porche repite el tejado.
	var door_x := hw * 0.22
	_house_door(batch, center + basis * Vector3(door_x, 0, -hd * 0.5), basis, rng)
	batch.box(center + basis * Vector3(door_x, 2.55, -hd * 0.5 - 0.85), Vector3(2.6, 0.12, 1.7), Batch.finish(trim, 1.0), basis, true)
	for px: float in [-1.15, 1.15]:
		batch.box(center + basis * Vector3(door_x + px, 1.25, -hd * 0.5 - 1.6), Vector3(0.14, 2.5, 0.14), Batch.finish(trim, 1.0), basis, true)
	batch.add("gable", Transform3D(basis.scaled_local(Vector3(2.9, 0.75, 1.9)),
		center + basis * Vector3(door_x, 2.97, -hd * 0.5 - 0.85)), roof, true)
	# Garaje adosado.
	var gcenter := at + basis * Vector3(garage_x, 0, hz + 0.6)
	var gd := hd - 1.2
	batch.box(gcenter + Vector3.UP * 1.3, Vector3(gw, 2.6, gd), wall, basis)
	batch.add("gable", Transform3D(basis.scaled_local(Vector3(gw + 0.7, 1.0, gd + 0.8)), gcenter + Vector3.UP * 3.1), roof)
	var door_tone := Batch.finish(Color(["e9e6dc", "d6d3c8", "b5b9b8"][rng.randi_range(0, 2)]), 1.0)
	batch.box(gcenter + basis * Vector3(0, 1.05, -gd * 0.5 - 0.04), Vector3(gw - 0.5, 2.1, 0.08), door_tone, basis, true)
	for k in 3:
		batch.box(gcenter + basis * Vector3(0, 0.6 + k * 0.55, -gd * 0.5 - 0.09), Vector3(gw - 0.5, 0.03, 0.03), Batch.finish(Color("8a8c88"), 1.0), basis, true)
	# Chimenea en las casas de dos aguas altas.
	if rng.randf() < 0.55:
		batch.box(center + basis * Vector3(-hw * 0.3, h + rise * 0.65 + 0.3, 0.3), Vector3(0.7, rise + 0.9, 0.7), Batch.finish(Color("a8573a"), Batch.BRICK), basis, true)
	# Rampa de entrada (hormigón) desde el garaje hasta la calle, camino a la puerta y acera del lote.
	var drive_front := -lot_d * 0.5
	var drive_len := (gcenter - at).dot(basis.z) - gd * 0.5 - drive_front
	batch.box(at + basis * Vector3(garage_x, 0.03, drive_front + drive_len * 0.5), Vector3(gw - 0.3, 0.06, drive_len), Batch.finish(Color("b5b1a7"), 1.0), basis, true)
	var path_len := front_z - drive_front
	batch.box(at + basis * Vector3(house_x + door_x, 0.03, drive_front + path_len * 0.5), Vector3(1.1, 0.06, path_len), Batch.finish(Color("c4bfb2"), 1.0), basis, true)
	var gaps: Array[Vector2] = [Vector2(garage_x - gw * 0.5 - 0.4, garage_x + gw * 0.5 + 0.4),
		Vector2(house_x + door_x - 0.9, house_x + door_x + 0.9)]
	_lot_fence(batch, at, basis, lot_w, lot_d, gaps, clampf(garage_x + flip * (gw * 0.5 + 0.9), -lot_w * 0.5 + 0.5, lot_w * 0.5 - 0.5))
	return center

## Cerca blanca baja con huecos (x local, ordenables) y buzón junto a la acera en x = `mail_x`.
static func _lot_fence(batch, at: Vector3, basis: Basis, lot_w: float, lot_d: float, gaps: Array[Vector2], mail_x: float) -> void:
	var fence_z := -lot_d * 0.5 + 0.55
	var fence_tone := Batch.finish(Color("f1eee6"), 1.0)
	gaps.sort_custom(func(p: Vector2, q: Vector2) -> bool: return p.x < q.x)
	var cursor := -lot_w * 0.5 + 0.2
	for gap in gaps:
		if gap.x - cursor > 0.4:
			batch.box(at + basis * Vector3((cursor + gap.x) * 0.5, 0.62, fence_z), Vector3(gap.x - cursor, 0.1, 0.05), fence_tone, basis, true)
		cursor = maxf(cursor, gap.y)
	if lot_w * 0.5 - 0.2 - cursor > 0.4:
		batch.box(at + basis * Vector3((cursor + lot_w * 0.5 - 0.2) * 0.5, 0.62, fence_z), Vector3(lot_w * 0.5 - 0.2 - cursor, 0.1, 0.05), fence_tone, basis, true)
	var x := -lot_w * 0.5 + 0.2
	while x < lot_w * 0.5 - 0.1:
		var in_gap := false
		for gap in gaps:
			in_gap = in_gap or (x > gap.x - 0.1 and x < gap.y + 0.1)
		if not in_gap:
			batch.box(at + basis * Vector3(x, 0.45, fence_z), Vector3(0.1, 0.9, 0.1), fence_tone, basis, true)
		x += 2.5
	var mail := at + basis * Vector3(mail_x, 0.0, fence_z - 0.2)
	batch.box(mail + Vector3.UP * 0.55, Vector3(0.08, 1.1, 0.08), Batch.finish(Color("5b4636"), 1.0), basis, true)
	batch.box(mail + Vector3.UP * 1.15, Vector3(0.28, 0.24, 0.5), Batch.finish(Color("2f4f7a"), 1.0), basis, true)

## Versión con modelo GLB: la casa va en un MultiMesh por estilo (cerca) y un sustituto de cajas (lejos).
## Devuelve Vector3.INF si el modelo no está disponible.
static func _suburb_model(batch, at: Vector3, basis: Basis, lot_w: float, lot_d: float, rng: RandomNumberGenerator, style: int) -> Vector3:
	var placed := HouseLots.place(style, at, basis, lot_w, lot_d)
	if placed.is_empty():
		return Vector3.INF
	var tint := Color(rng.randf_range(0.9, 1.0), rng.randf_range(0.9, 1.0), rng.randf_range(0.9, 1.0))
	batch.house(style, placed.pose, tint)
	var foot := HouseLots.last_footprint
	var size: Vector3 = placed.size
	var sidings := ["ece3cf", "cfd8dc", "d9c79a", "b7c4a5", "e8e8e2", "c99f84"]
	var roofs := ["4b4a4c", "5d4a40", "6a3f33", "3f4a52"]
	var core := Vector3(foot.size.x * 0.85, maxf(2.6, size.y * 0.5), foot.size.y * 0.8)
	var center := at + basis * Vector3(foot.position.x + foot.size.x * 0.5, 0.0, foot.position.y + foot.size.y * 0.5)
	batch.add("box", Transform3D(basis.scaled_local(core), center + Vector3.UP * core.y * 0.5),
		Batch.finish(Color(sidings[rng.randi_range(0, sidings.size() - 1)]), Batch.PLASTER), false, true)
	var along := Basis(basis.y.cross(basis.x), basis.y, basis.x)
	var rise := maxf(1.2, size.y * 0.3)
	batch.add("gable", Transform3D(Basis(along.x * (core.z + 0.9), along.y * rise, along.z * (core.x + 0.9)),
		center + Vector3.UP * (core.y + rise * 0.5)), Batch.finish(Color(roofs[rng.randi_range(0, roofs.size() - 1)]), Batch.PLAIN), false, true)
	var gaps: Array[Vector2] = []
	var widest := Vector2(-0.5, 0.5)
	for g: Vector2 in placed.gaps:
		gaps.append(Vector2(g.x - 0.3, g.y + 0.3))
		if g.y - g.x > widest.y - widest.x:
			widest = g
	# Buzón del lado del camino más ancho, hacia fuera del hueco (o del otro lado si no cabe).
	var mail_x := widest.y + 0.9 if widest.y + 0.9 < lot_w * 0.5 - 0.5 else widest.x - 0.9
	_lot_fence(batch, at, basis, lot_w, lot_d, gaps, clampf(mail_x, -lot_w * 0.5 + 0.5, lot_w * 0.5 - 0.5))
	return center

## Poste de alumbrado moderno con brazo largo y lámpara (se ve en avenidas principales).
static func lamp_post(batch, at: Vector3, basis: Basis, toward := 1.0) -> void:
	batch.box(at + Vector3.UP * 3.9, Vector3(0.16, 7.8, 0.16), Batch.finish(Color("5f6663"), 1.0), basis, true)
	batch.box(at + basis * Vector3(toward * 1.2, 7.7, 0.0), Vector3(2.5, 0.1, 0.1), Batch.finish(Color("5f6663"), 1.0), basis, true)
	batch.box(at + basis * Vector3(toward * 2.2, 7.6, 0.0), Vector3(0.9, 0.12, 0.34), Batch.finish(Color("f4e9b8"), Batch.GLOW), basis, true)

## Semáforo de brazo: poste en la esquina, brazo sobre la calzada y tres cabezas (solo la verde es emisiva).
static func signal_mast(batch, at: Vector3, basis: Basis, reach: float, toward := 1.0) -> void:
	var grey := Batch.finish(Color("4a4f50"), 1.0)
	batch.box(at + Vector3.UP * 3.0, Vector3(0.22, 6.0, 0.22), grey, basis, true)
	batch.box(at + basis * Vector3(toward * reach * 0.5, 5.8, 0.0), Vector3(reach, 0.14, 0.14), grey, basis, true)
	var lamps := [Color("c8473c"), Color("e0a82e"), Color("3fb06c")]
	for head in 2:
		var hx := toward * (reach * (0.55 + 0.38 * head))
		batch.box(at + basis * Vector3(hx, 5.35, 0.0), Vector3(0.42, 1.2, 0.42), Batch.finish(Color("22282a"), 1.0), basis, true)
		for i in 3:
			var tone: Color = Batch.finish(lamps[i], Batch.GLOW) if i == 2 else lamps[i].darkened(0.55)
			batch.box(at + basis * Vector3(hx, 5.75 - i * 0.38, -0.23), Vector3(0.3, 0.3, 0.06), tone, basis, true)

static func _unfinished_floor(batch, at: Vector3, basis: Basis, w: float, d: float, h: float,
		floor_h: float, rng: RandomNumberGenerator) -> void:
	var top := h + 0.2
	for x: float in [-0.5, -0.17, 0.17, 0.5]:
		for z: float in [-0.5, 0.5]:
			var pillar := at + basis * Vector3(x * (w - 0.34), top + floor_h * 0.5 - 0.1, z * (d - 0.34))
			batch.box(pillar, Vector3(0.26, floor_h - 0.2, 0.26), Batch.finish(CONCRETE, 1.0), basis)
			if x in [-0.5, 0.5]:
				batch.box(pillar + Vector3.UP * (floor_h * 0.5 + 0.38), Vector3(0.045, 0.85, 0.045),
					Batch.finish(REBAR, 1.0), basis, true)
				batch.box(pillar + basis * Vector3(0.06, floor_h * 0.5 + 0.32, 0.0) + Vector3.UP * 0.1,
					Vector3(0.04, 0.7, 0.04), Batch.finish(REBAR, 1.0), Basis(basis * Vector3.BACK, 0.25) * basis, true)
	var brick := Batch.finish(Color(BRICKS[rng.randi_range(0, BRICKS.size() - 1)]), Batch.BRICK)
	batch.box(at + basis * Vector3(0, top + 0.6, d * 0.5 - 0.1), Vector3(w - 0.4, 1.2, 0.2), brick, basis)
	batch.box(at + basis * Vector3(-w * 0.5 + 0.1, top + 0.55, 0), Vector3(0.2, 1.1, d - 0.4), brick, basis)
	batch.box(at + basis * Vector3(w * 0.22, top + 0.45, -d * 0.5 + 0.1), Vector3(w * 0.42, 0.9, 0.2), brick, basis, true)
	batch.box(at + basis * Vector3(w * 0.1, top + 0.2, d * 0.1), Vector3(1.4, 0.4, 0.9), brick, basis, true)

static func _pitched_roof(batch, at: Vector3, basis: Basis, w: float, d: float, h: float,
		wall: Color, profile: int, rng: RandomNumberGenerator) -> void:
	# Valle: teja. Altiplano y trópico: calamina.
	var tin_chance: float = [0.04, 0.5, 0.5][profile]
	if rng.randf() < tin_chance:
		var rise := rng.randf_range(0.5, 0.95)
		var tone := _tone(CALAMINAS[rng.randi_range(0, CALAMINAS.size() - 1)], Batch.TIN)
		batch.shed(at + basis * Vector3(0, h + rise * 0.5, -0.1), basis, w + 0.55, d + 0.75, rise, tone, true)
		batch.box(at + basis * Vector3(0, h + 0.05, -d * 0.5 - 0.35), Vector3(w + 0.55, 0.1, 0.12),
			Batch.finish(Color("6d6a62"), 1.0), basis, true)
		for stone in 3:
			batch.box(at + basis * Vector3(rng.randf_range(-0.4, 0.4) * w, h + rise * 0.55, rng.randf_range(-0.2, 0.3) * d),
				Vector3(0.5, 0.18, 0.4), Batch.finish(Color("7b756a"), 1.0), basis, true)
		return
	var rise := rng.randf_range(0.9, 1.5) if profile != 1 else rng.randf_range(0.7, 1.1)
	var tone := _tone(TEJAS[rng.randi_range(0, TEJAS.size() - 1)], Batch.TILE)
	if rng.randf() < 0.5:
		batch.add("gable", Transform3D(basis.scaled_local(Vector3(w + 0.5, rise, d + 0.55)),
			at + Vector3.UP * (h + rise * 0.5)), tone)
	else:
		var along := Basis(basis.y.cross(basis.x), basis.y, basis.x)
		batch.add("gable", Transform3D(Basis(along.x * (d + 0.6), along.y * rise, along.z * (w + 0.55)),
			at + Vector3.UP * (h + rise * 0.5)), tone)

static func _window(batch, point: Vector3, basis: Basis, ww: float, wh: float, bars: bool) -> void:
	batch.box(point - basis.z * 0.012, Vector3(ww + 0.2, wh + 0.2, 0.05), FRAME, basis)
	batch.box(point - basis.z * 0.03, Vector3(ww, wh, 0.07), GLASS, basis, true)
	batch.box(point + basis * Vector3(0, -wh * 0.5 - 0.12, -0.07), Vector3(ww + 0.3, 0.07, 0.16), FRAME.darkened(0.12), basis, true)
	if bars:
		for k in 3:
			batch.box(point + basis * Vector3((k - 1) * ww * 0.3, 0, -0.085), Vector3(0.035, wh, 0.035),
				Color("2b2e30"), basis, true)
	else:
		batch.box(point - basis.z * 0.07, Vector3(0.04, wh, 0.03), FRAME, basis, true)

static func _house_door(batch, point: Vector3, basis: Basis, rng: RandomNumberGenerator) -> void:
	var tone: Color = DOORS[rng.randi_range(0, DOORS.size() - 1)]
	if rng.randf() < 0.45:
		batch.box(point + basis * Vector3(0, 1.1, -0.05), Vector3(1.3, 2.25, 0.1), Batch.finish(tone, Batch.TIN), basis)
	else:
		batch.box(point + basis * Vector3(0, 1.08, -0.04), Vector3(1.0, 2.15, 0.1), tone, basis)
	batch.box(point + basis * Vector3(0, 1.1, -0.01), Vector3(1.4, 2.32, 0.06), FRAME.darkened(0.15), basis, true)
	batch.box(point + basis * Vector3(0, 0.05, -0.28), Vector3(1.6, 0.1, 0.55), Batch.finish(CONCRETE, 1.0), basis, true)

static func _storefront(batch, at: Vector3, basis: Basis, w: float, d: float, floor_h: float,
		rng: RandomNumberGenerator, sign := true, compact := false) -> void:
	var front := -d * 0.5
	var width := w * 0.84
	var awning: Color = AWNINGS[rng.randi_range(0, AWNINGS.size() - 1)]
	batch.box(at + basis * Vector3(0, 1.2, front - 0.04), Vector3(width, 2.35, 0.1),
		Batch.finish(Color("6d7779"), Batch.TIN), basis)
	batch.box(at + basis * Vector3(-width * 0.3, 1.0, front - 0.1), Vector3(width * 0.28, 1.5, 0.05),
		GLASS.lightened(0.1), basis, true)
	batch.box(at + basis * Vector3(width * 0.28, 1.05, front - 0.1), Vector3(1.1, 2.1, 0.06),
		DOORS[rng.randi_range(0, DOORS.size() - 1)], basis, true)
	var strips := 5
	for i in strips:
		var x := ((i + 0.5) / strips - 0.5) * (width + 0.4)
		var tone := awning if i % 2 == 0 else CREAM
		if compact:
			# Toldo plano en caja: reutiliza la malla de caja ya emitida en el lote.
			batch.box(at + basis * Vector3(x, 2.62, front - 0.62), Vector3((width + 0.4) / strips, 0.12, 1.25),
				Batch.finish(tone, 1.0), basis, true)
		else:
			batch.shed(at + basis * Vector3(x, 2.62, front - 0.62), basis, (width + 0.4) / strips, 1.25, 0.38,
				Batch.finish(tone, 1.0), true, true)
	var board := Color("2f4f6b") if rng.randf() < 0.5 else Color("7a2f2a")
	batch.box(at + basis * Vector3(0, 3.03, front - 0.08), Vector3(width * 0.78, 0.46, 0.1), board, basis)
	# Cada letrero es una etiqueta propia (un dibujo más): con `sign` falso el tablero queda en blanco.
	var shop_name: String = SHOPS[rng.randi_range(0, SHOPS.size() - 1)]
	if sign:
		batch.sign(shop_name.to_upper(), at + basis * Vector3(0, 3.03, front - 0.15), basis, 0.34)
	batch.box(at + basis * Vector3(width * 0.5 + 0.18, 2.1, front - 0.2), Vector3(0.3, 0.3, 0.3),
		Batch.finish(Color("e0d8b8"), Batch.GLOW), basis, true)
	if floor_h > 0.0:
		batch.box(at + basis * Vector3(0, floor_h + 0.02, front - 0.07), Vector3(w + 0.08, 0.2, 0.2),
			Batch.finish(CONCRETE, 1.0), basis, true)

static func _balcony(batch, point: Vector3, basis: Basis, width: float) -> void:
	batch.box(point + basis * Vector3(0, 0.08, -0.55), Vector3(width, 0.14, 1.1), Batch.finish(CONCRETE, 1.0), basis)
	batch.box(point + basis * Vector3(0, 0.62, -1.06), Vector3(width, 0.06, 0.06), Color("2b2e30"), basis, true)
	for i in 6:
		batch.box(point + basis * Vector3((i / 5.0 - 0.5) * (width - 0.1), 0.38, -1.06), Vector3(0.04, 0.5, 0.04),
			Color("2b2e30"), basis, true)

static func _tank(batch, at: Vector3, basis: Basis, rng: RandomNumberGenerator) -> void:
	var tone := Color(TANKS[rng.randi_range(0, TANKS.size() - 1)])
	batch.add("cylinder", Transform3D(basis.scaled_local(Vector3(1.15, 1.2, 1.15)), at + Vector3.UP * 0.7), tone, true)
	batch.add("cone", Transform3D(basis.scaled_local(Vector3(1.15, 0.28, 1.15)), at + Vector3.UP * 1.46), tone, true)

## Galería de columnas con alero que sobresale, delante de una casa baja.
static func gallery(batch, at: Vector3, basis: Basis, length: float, deep: float) -> void:
	var front := -deep * 0.5 - 1.1
	var height := 3.0
	for x: float in [-length * 0.42, 0.0, length * 0.42]:
		batch.box(at + basis * Vector3(x, height * 0.5, front), Vector3(0.28, height, 0.28), Color("efe6d0"), basis, true)
	batch.box(at + basis * Vector3(0, height + 0.15, front - 0.4), Vector3(length + 0.4, 0.22, 2.2), Color("b05a3c"), basis)
	batch.box(at + basis * Vector3(0, 0.12, front - 0.4), Vector3(length, 0.24, 2.2), Color("c9bfa8"), basis, true)

## Poste de concreto con travesaño de cables y, opcionalmente, luminaria sobre la calle.
static func pole(batch, at: Vector3, basis: Basis, toward := 1.0, lamp := true) -> void:
	batch.box(at + Vector3.UP * 4.1, Vector3(0.2, 8.2, 0.2), Batch.finish(POLE, 1.0), basis, true)
	batch.box(at + Vector3.UP * 7.7, Vector3(1.5, 0.1, 0.1), Batch.finish(Color("5e5a52"), 1.0), basis, true)
	if lamp:
		batch.box(at + basis * Vector3(toward * 0.8, 7.55, 0.0), Vector3(0.5, 0.12, 0.32),
			Batch.finish(Color("f0e2a8"), Batch.GLOW), basis, true)

## Bordillo de acera entre dos puntos (sigue la pendiente).
static func curb(batch, from: Vector3, to: Vector3) -> void:
	var span := to - from
	var length := span.length()
	if length < 0.5:
		return
	var basis := Basis.looking_at(span / length, Vector3.UP)
	batch.box((from + to) * 0.5, Vector3(0.2, 0.2, length), Batch.finish(Color("bdb7a9"), 1.0), basis, true)

## Cable entre dos puntos (tensado, sin curva).
static func wire(batch, from: Vector3, to: Vector3, width := 0.035) -> void:
	var span := to - from
	var length := span.length()
	if length < 0.5:
		return
	var basis := Basis.looking_at(span / length, Vector3.UP)
	batch.box((from + to) * 0.5, Vector3(width, width, length), Batch.finish(WIRE, 1.0), basis, true)

static func bench(batch, at: Vector3, basis: Basis) -> void:
	batch.box(at + Vector3.UP * 0.46, Vector3(1.7, 0.09, 0.46), Color("8c6a47"), basis, true)
	batch.box(at + basis * Vector3(0, 0.76, 0.2), Vector3(1.7, 0.4, 0.07), Color("8c6a47"), basis, true)
	for x: float in [-0.7, 0.7]:
		batch.box(at + basis * Vector3(x, 0.22, 0), Vector3(0.1, 0.44, 0.44), Color("5d5f5a"), basis, true)

## Iglesia colonial blanca con campanario. `at` = centro de la nave; fachada hacia -z.
static func church(batch, at: Vector3, basis: Basis, profile: int, scale := 1.0, tone := Color(0, 0, 0, 0)) -> void:
	var white := Batch.finish(Color("f0ead8") if profile != 1 else Color("e6dccb"), Batch.PLASTER)
	if tone.a > 0.0:
		white = Batch.finish(tone, Batch.PLASTER)
	var teja := _tone("a85238", Batch.TILE)
	var dark := Color("3a3330")
	var gold := Batch.finish(Color("c9a24a"), 1.0)
	var nave := Vector3(8.2, 6.4, 13.4) * scale
	batch.box(at + Vector3.UP * nave.y * 0.5, nave, white, basis)
	batch.add("gable", Transform3D(basis.scaled_local(Vector3(nave.x + 0.7, 2.1 * scale, nave.z + 0.7)),
		at + Vector3.UP * (nave.y + 1.05 * scale)), teja)
	var front := -nave.z * 0.5
	var facade_h := 8.6 * scale
	batch.box(at + basis * Vector3(0, facade_h * 0.5, front - 0.35 * scale), Vector3(nave.x + 0.5, facade_h, 0.9 * scale), white, basis)
	batch.box(at + basis * Vector3(0, facade_h + 0.35 * scale, front - 0.35 * scale), Vector3(nave.x * 0.72, 0.7 * scale, 0.9 * scale), white, basis)
	batch.box(at + basis * Vector3(0, facade_h + 1.0 * scale, front - 0.35 * scale), Vector3(nave.x * 0.36, 0.7 * scale, 0.9 * scale), white, basis)
	batch.add("cone", Transform3D(basis.scaled_local(Vector3(0.9, 0.9, 0.9) * scale),
		at + basis * Vector3(0, facade_h + 1.8 * scale, front - 0.35 * scale)), white)
	batch.box(at + basis * Vector3(0, facade_h + 2.5 * scale, front - 0.35 * scale), Vector3(0.1, 1.0, 0.1) * scale, gold, basis, true)
	batch.box(at + basis * Vector3(0, facade_h + 2.7 * scale, front - 0.35 * scale), Vector3(0.55, 0.1, 0.1) * scale, gold, basis, true)
	# Portal con arco, nicho y rosetón.
	var door_z := front - 0.82 * scale
	batch.box(at + basis * Vector3(0, 1.7 * scale, door_z), Vector3(2.5, 3.4, 0.12) * scale, Color("5b4332"), basis)
	batch.add("cylinder", Transform3D((basis * Basis(Vector3.RIGHT, PI * 0.5)).scaled_local(Vector3(2.5, 0.14, 2.5) * scale),
		at + basis * Vector3(0, 3.4 * scale, door_z)), Color("5b4332"))
	batch.box(at + basis * Vector3(0, 1.8 * scale, door_z + 0.02), Vector3(3.5, 3.9, 0.08) * scale, white.darkened(0.12), basis, true)
	batch.add("cylinder", Transform3D((basis * Basis(Vector3.RIGHT, PI * 0.5)).scaled_local(Vector3(1.3, 0.12, 1.3) * scale),
		at + basis * Vector3(0, 6.6 * scale, door_z)), Batch.finish(GLASS, 1.0), true)
	for x: float in [-2.7, 2.7]:
		batch.box(at + basis * Vector3(x * scale, 4.4 * scale, door_z), Vector3(0.7, 1.4, 0.1) * scale, dark, basis, true)
	# Campanario: fuste, cuerpo de campanas con arcos, cúpula y cruz.
	var tower := at + basis * Vector3(nave.x * 0.5 + 1.8 * scale, 0, front - 0.2 * scale)
	batch.box(tower + Vector3.UP * 4.2 * scale, Vector3(3.2, 8.4, 3.2) * scale, white, basis)
	batch.box(tower + Vector3.UP * 9.8 * scale, Vector3(3.0, 2.8, 3.0) * scale, white.lightened(0.04), basis)
	for side: float in [-1.0, 1.0]:
		batch.box(tower + basis * Vector3(side * 1.52, 9.8, 0) * scale, Vector3(0.1, 1.9, 1.5) * scale, dark, basis, true)
		batch.box(tower + basis * Vector3(0, 9.8, side * 1.52) * scale, Vector3(1.5, 1.9, 0.1) * scale, dark, basis, true)
	batch.box(tower + Vector3.UP * 8.5 * scale, Vector3(3.4, 0.22, 3.4) * scale, white.darkened(0.1), basis, true)
	batch.add("cone", Transform3D(basis.scaled_local(Vector3(3.5, 2.5, 3.5) * scale), tower + Vector3.UP * 12.4 * scale), teja)
	batch.box(tower + Vector3.UP * 14.0 * scale, Vector3(0.1, 1.1, 0.1) * scale, gold, basis, true)
	batch.box(tower + Vector3.UP * 14.2 * scale, Vector3(0.6, 0.1, 0.1) * scale, gold, basis, true)
	batch.box(tower + basis * Vector3(0, 6.6, -1.62) * scale, Vector3(0.9, 1.3, 0.1) * scale, dark, basis, true)
	# Contrafuertes laterales.
	for side: float in [-1.0, 1.0]:
		for z: float in [-3.5, 0.5, 4.5]:
			batch.box(at + basis * Vector3(side * (nave.x * 0.5 + 0.28), 2.6, z * scale), Vector3(0.6, 5.2, 0.7) * scale, white.darkened(0.04), basis, true)

## Casa abandonada: adobe sin techo, una pared derrumbada, huecos vacios en lugar de ventanas,
## puerta rota, escombros y un corral caido. `at` es el centro de la base sobre el terreno y el frente
## mira hacia -z de `basis`. Se queda en el campo solo si esta abandonada (ver tests/house_probe.gd).
static func abandoned(batch, at: Vector3, basis: Basis, w: float, d: float, rng: RandomNumberGenerator,
		profile: int, corral := true) -> void:
	var adobe := Color(ADOBES[rng.randi_range(0, ADOBES.size() - 1)]).darkened(0.30).lerp(Color("85785f"), 0.38)
	if profile == 2:
		adobe = Color("6e5b45").lerp(Color("8a7d68"), rng.randf() * 0.4)
	var wall := Batch.finish(adobe, Batch.PLASTER)
	var stained := Batch.finish(adobe.darkened(0.18), Batch.PLASTER)
	var hole := Color("1a1612")
	var timber := Color("4d3b2b")
	var h := rng.randf_range(2.3, 2.6)
	var front := -d * 0.5
	var back := d * 0.5
	# Losa de tierra pisada.
	batch.box(at + Vector3.UP * 0.05, Vector3(w + 0.9, 0.1, d + 0.9), Batch.finish(Color("857a66"), 1.0), basis, true)
	# Muro trasero entero con una ventana vacia, y un hueco irregular en lo alto.
	batch.box(at + basis * Vector3(0, h * 0.5, back - 0.15), Vector3(w, h, 0.3), wall, basis)
	batch.box(at + basis * Vector3(-w * 0.18, h * 0.5 + 0.2, back - 0.31), Vector3(0.85, 0.75, 0.06), hole, basis, true)
	batch.box(at + basis * Vector3(w * 0.28, h - 0.12, back - 0.15), Vector3(w * 0.3, 0.55, 0.34), stained, basis.rotated(basis.z, 0.18), true)
	# Pared lateral izquierda casi entera; la derecha se vino abajo hasta media altura.
	batch.box(at + basis * Vector3(-w * 0.5 + 0.15, h * 0.46, 0), Vector3(0.3, h * 0.92, d), wall, basis)
	var low := rng.randf_range(0.55, 1.05)
	batch.box(at + basis * Vector3(w * 0.5 - 0.15, low * 0.5, back * 0.35), Vector3(0.3, low, d * 0.6), wall, basis)
	batch.box(at + basis * Vector3(w * 0.5 - 0.15, 0.3, front * 0.7), Vector3(0.34, 0.6, d * 0.3), stained, basis, true)
	# Frente: pilar izquierdo alto con hueco de ventana, hueco de puerta, pilar derecho roto.
	var left_w := w * 0.36
	var right_w := w * 0.3
	batch.box(at + basis * Vector3(-w * 0.5 + left_w * 0.5, h * 0.5, front + 0.15), Vector3(left_w, h, 0.3), wall, basis)
	batch.box(at + basis * Vector3(-w * 0.5 + left_w * 0.5, 1.55, front - 0.01), Vector3(0.9, 0.95, 0.06), hole, basis, true)
	var broken := h * rng.randf_range(0.55, 0.72)
	batch.box(at + basis * Vector3(w * 0.5 - right_w * 0.5, broken * 0.5, front + 0.15), Vector3(right_w, broken, 0.3), wall, basis)
	batch.box(at + basis * Vector3(w * 0.5 - right_w * 0.5, broken + 0.18, front + 0.15), Vector3(right_w * 0.55, 0.36, 0.3),
		stained, basis.rotated(basis.z, -0.25), true)
	# Puerta: marco sin dintel y una hoja caida apoyada en la jamba.
	var door_x := (-w * 0.5 + left_w + w * 0.5 - right_w) * 0.5
	batch.box(at + basis * Vector3(door_x - 0.62, 1.1, front + 0.15), Vector3(0.14, 2.2, 0.18), timber, basis, true)
	batch.box(at + basis * Vector3(door_x + 0.1, 0.85, front - 0.35), Vector3(0.9, 1.8, 0.08), timber.lightened(0.1),
		basis.rotated(basis.x, -0.42).rotated(basis.y, 0.1), true)
	# Techo: unas vigas sueltas y una calamina doblada.
	for i in 3:
		var x := (float(i) - 1.0) * w * 0.36
		var tilt := rng.randf_range(-0.22, 0.22)
		batch.box(at + basis * Vector3(x, h + 0.1 + tilt * 0.3, 0), Vector3(0.14, 0.16, d - 0.1), timber,
			basis.rotated(basis.x, tilt), true)
	if profile != 0:
		var sheet := Batch.finish(Color(CALAMINAS[rng.randi_range(0, CALAMINAS.size() - 1)]).darkened(0.25), Batch.TIN)
		batch.box(at + basis * Vector3(w * 0.22, 0.45, back * 0.4), Vector3(1.8, 0.06, 1.3), sheet,
			basis.rotated(basis.z, 0.35).rotated(basis.y, 0.5), true)
	# Escombros dentro y fuera.
	for i in 7:
		var rx := rng.randf_range(-0.6, 0.6) * (w + 1.6)
		var rz := rng.randf_range(-0.62, 0.62) * (d + 1.4)
		var size := rng.randf_range(0.28, 0.7)
		batch.box(at + basis * Vector3(rx, size * 0.4, rz), Vector3(size, size * 0.8, size * rng.randf_range(0.7, 1.3)),
			stained if i % 2 == 0 else wall, basis.rotated(basis.y, rng.randf() * TAU), true)
	# Corral caido: tramos bajos de adobe y postes tumbados.
	if corral:
		var span := w * 1.15
		var yard := back + 1.2
		for i in 3:
			var piece := rng.randf_range(1.8, 3.4)
			var x := (float(i) - 1.0) * (span / 2.2) + rng.randf_range(-0.4, 0.4)
			var drop := rng.randf_range(0.5, 1.2)
			batch.box(at + basis * Vector3(x, drop * 0.5, yard + d * 0.45 + rng.randf_range(0.0, 1.2)),
				Vector3(piece, drop, 0.3), wall, basis, true)
		for i in 2:
			batch.box(at + basis * Vector3(-span * 0.5 + i * span, 0.7, yard + d * 0.2), Vector3(0.16, 1.4, 0.16), timber,
				basis.rotated(basis.z, 0.3 * (1.0 - 2.0 * i)), true)
		batch.box(at + basis * Vector3(0.4, 0.1, yard + d * 0.28), Vector3(span * 0.7, 0.1, 0.1), timber,
			basis.rotated(basis.y, 0.2), true)
