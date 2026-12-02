extends RefCounted
## Monumentos emblemáticos de las capitales bolivianas, hechos solo con formas del lote SceneryBatch
## (caja, cono, cilindro, esfera, prisma): sin nodos ni materiales propios. Coordenadas locales: x ancho,
## y arriba, el frente mira hacia -z de `basis`.

const Batch = preload("res://games/french-truck/world/scenery_batch.gd")

static func _plain(tone: Color) -> Color:
	return Batch.finish(tone, Batch.PLASTER)

static func _hard(tone: Color) -> Color:
	return Batch.finish(tone, 1.0)

static func _cyl(batch, at: Vector3, basis: Basis, size: Vector3, tone: Color, detail := false) -> void:
	batch.add("cylinder", Transform3D(basis.scaled_local(size), at), tone, detail)

static func _cone(batch, at: Vector3, basis: Basis, size: Vector3, tone: Color, detail := false) -> void:
	batch.add("cone", Transform3D(basis.scaled_local(size), at), tone, detail)

static func _ball(batch, at: Vector3, basis: Basis, size: Vector3, tone: Color, detail := false) -> void:
	batch.add("round", Transform3D(basis.scaled_local(size), at), tone, detail)

## Cerro con perfil suave y crestas (forma "mound"); `peak` colorea la cumbre (nieve, roca clara) en el 45 % superior.
static func hill(batch, at: Vector3, basis: Basis, radius: float, height: float, tone: Color, peak: Color) -> void:
	var base := at - Vector3.UP * height * 0.08
	batch.add("mound", Transform3D(basis.scaled_local(Vector3(radius * 2.0, height, radius * 2.0)), base), _plain(tone))
	var side := basis.rotated(Vector3.UP, 0.9)
	batch.add("mound", Transform3D(side.scaled_local(Vector3(radius * 1.3, height * 0.7, radius * 1.4)),
		base + basis * Vector3(radius * 0.7, 0.0, radius * 0.35)), _plain(tone.darkened(0.07)))
	if peak != tone:
		batch.add("mound", Transform3D(basis.rotated(Vector3.UP, 0.3).scaled_local(Vector3(radius * 1.3, height * 0.5, radius * 1.3)),
			base + Vector3.UP * height * 0.56), _plain(peak))

## Estatua monumental de pie con los brazos abiertos (Cristo) o junto al cuerpo. `k` escala (1 = 6 m).
static func statue(batch, at: Vector3, basis: Basis, k: float, tone: Color, open_arms := true, mantle := Color(0, 0, 0, 0)) -> void:
	var robe := _plain(tone)
	var cape := _plain(mantle) if mantle.a > 0.0 else robe
	_cone(batch, at + Vector3.UP * 1.75 * k, basis, Vector3(2.1, 3.5, 1.35) * k, cape)
	batch.box(at + basis * Vector3(0, 3.35 * k, 0), Vector3(1.25, 1.5, 0.85) * k, robe, basis)
	_ball(batch, at + Vector3.UP * 5.05 * k, basis, Vector3(1.0, 1.3, 1.0) * k, robe)
	if open_arms:
		for side: float in [-1.0, 1.0]:
			var arm := basis.rotated(basis.z, side * 0.06)
			batch.box(at + basis * Vector3(side * 1.9 * k, 3.7 * k, 0), Vector3(2.8, 0.5, 0.6) * k, robe, arm)
			_ball(batch, at + basis * Vector3(side * 3.35 * k, 3.7 * k, 0), basis, Vector3(0.5, 0.5, 0.5) * k, robe)
	else:
		for side: float in [-1.0, 1.0]:
			batch.box(at + basis * Vector3(side * 0.85 * k, 2.6 * k, 0), Vector3(0.4, 2.4, 0.5) * k, robe, basis)

## Cristo de la Concordia (Cochabamba): colina, plataforma y estatua colosal blanca.
static func cristo_concordia(batch, at: Vector3, basis: Basis, scale := 5.0) -> void:
	batch.box(at + Vector3.UP * 0.8 * scale * 0.5, Vector3(3.0, 0.8, 2.4) * scale, _hard(Color("c9c3b5")), basis)
	statue(batch, at + Vector3.UP * 0.8 * scale, basis, scale, Color("f1efe8"), true)

## Cristo Redentor (Santa Cruz): fuste alto y estriado de hormigón con la estatua encima.
static func cristo_redentor(batch, at: Vector3, basis: Basis) -> void:
	batch.box(at + Vector3.UP * 0.6, Vector3(5.0, 1.2, 5.0), _hard(Color("b9b2a2")), basis)
	_cyl(batch, at + Vector3.UP * 9.0, basis, Vector3(2.6, 16.0, 2.6), _plain(Color("c9bba0")))
	_cyl(batch, at + Vector3.UP * 17.3, basis, Vector3(3.4, 0.7, 3.4), _hard(Color("a89f8c")))
	statue(batch, at + Vector3.UP * 17.65, basis, 2.0, Color("f0eee6"), true)

## Virgen del Socavón (Oruro): manto azul y blanco, corona dorada y aureola.
static func virgen_socavon(batch, at: Vector3, basis: Basis, k := 4.0) -> void:
	batch.box(at + Vector3.UP * 0.6 * k, Vector3(2.2, 1.2, 2.2) * k, _hard(Color("d2cbb9")), basis)
	_cone(batch, at + Vector3.UP * (1.2 + 3.6) * k, basis, Vector3(3.6, 7.2, 2.6) * k, _plain(Color("3f6fb0")))
	_cone(batch, at + Vector3.UP * (1.2 + 3.0) * k, basis, Vector3(2.0, 6.0, 1.6) * k, _plain(Color("f0ece2")))
	_ball(batch, at + Vector3.UP * 8.9 * k, basis, Vector3(1.1, 1.3, 1.1) * k, _plain(Color("f0d9c0")))
	_cone(batch, at + Vector3.UP * 10.3 * k, basis, Vector3(1.6, 1.1, 1.6) * k, _hard(Color("d9b44a")))
	_cyl(batch, at + basis * Vector3(0, 8.0 * k, 0.9 * k), basis.rotated(basis.x, PI * 0.5), Vector3(5.2, 0.1, 5.2) * k, Batch.finish(Color("f2d36a"), Batch.GLOW))

## Torre del teleférico: pilar de acero en A con travesaños y soporte de cables a 16 m.
static func teleferico_tower(batch, at: Vector3, basis: Basis, tone := Color("c63f35")) -> void:
	var steel := _hard(Color("8d9794"))
	for side: float in [-1.0, 1.0]:
		batch.box(at + basis * Vector3(side * 0.55, 7.0, 0), Vector3(0.38, 14.2, 0.38), steel, basis.rotated(basis.z, -side * 0.05))
	batch.box(at + basis * Vector3(0, 14.2, 0), Vector3(5.2, 0.45, 0.7), _hard(tone), basis)
	batch.box(at + basis * Vector3(0, 8.0, 0), Vector3(1.4, 0.3, 0.3), steel, basis, true)
	batch.box(at + Vector3.UP * 0.25, Vector3(2.4, 0.5, 1.6), _hard(Color("a9a597")), basis)

static func teleferico_cabin(batch, at: Vector3, basis: Basis, tone: Color) -> void:
	batch.box(at + Vector3.UP * 1.3, Vector3(0.12, 2.2, 0.12), _hard(Color("55595a")), basis, true)
	batch.box(at + Vector3.UP * 0.1, Vector3(2.0, 1.5, 1.7), _hard(tone), basis)
	batch.box(at + basis * Vector3(0, 0.25, 0), Vector3(2.04, 0.72, 1.74), _hard(Color("36474f")), basis, true)

## Casa de la Libertad (Sucre): palacio blanco colonial con arcada, balcones y dos cúpulas.
static func casa_libertad(batch, at: Vector3, facing: Basis, w := 18.0, d := 11.0) -> void:
	var white := _plain(Color("f3efe4"))
	var teja := Batch.finish(Color("a85238"), Batch.TILE)
	var dark := _hard(Color("33302d"))
	batch.box(at + Vector3.UP * 3.9, Vector3(w, 7.8, d), white, facing)
	batch.box(at + Vector3.UP * 7.95, Vector3(w + 0.5, 0.4, d + 0.5), _hard(Color("e2dccb")), facing, true)
	# Arcada de planta baja y balcones corridos en el piso alto.
	for i in 7:
		var x := (float(i) - 3.0) * (w - 3.0) / 6.0
		batch.box(at + facing * Vector3(x, 1.7, -d * 0.5 - 0.05), Vector3(1.8, 3.2, 0.14), dark, facing, true)
		_cyl(batch, at + facing * Vector3(x, 3.3, -d * 0.5 - 0.05), facing.rotated(facing.x, PI * 0.5), Vector3(1.8, 0.14, 1.8), dark, true)
		batch.box(at + facing * Vector3(x, 5.6, -d * 0.5 - 0.05), Vector3(1.2, 1.9, 0.14), dark, facing, true)
		batch.box(at + facing * Vector3(x, 4.5, -d * 0.5 - 0.5), Vector3(1.7, 0.1, 1.0), _hard(Color("d6d0c0")), facing, true)
	batch.box(at + facing * Vector3(0, 5.0, -d * 0.5 - 0.36), Vector3(w - 1.0, 0.7, 0.04), _hard(Color("1e1c1a")), facing, true)
	# Torres con cúpula en las esquinas del frente y campanario central.
	for x: float in [-w * 0.5 + 1.8, w * 0.5 - 1.8]:
		batch.box(at + facing * Vector3(x, 9.3, -d * 0.5 + 1.8), Vector3(3.0, 2.6, 3.0), white, facing)
		_ball(batch, at + facing * Vector3(x, 11.2, -d * 0.5 + 1.8), facing, Vector3(3.4, 3.0, 3.4), _hard(Color("c9c2b2")))
		_cone(batch, at + facing * Vector3(x, 13.2, -d * 0.5 + 1.8), facing, Vector3(0.6, 1.8, 0.6), _hard(Color("d8b14a")))
	batch.box(at + facing * Vector3(0, 9.6, -d * 0.5 + 1.2), Vector3(4.4, 3.2, 2.4), white, facing)
	batch.box(at + facing * Vector3(0, 9.4, -d * 0.5 - 0.02), Vector3(1.6, 1.9, 0.12), dark, facing, true)
	_cone(batch, at + facing * Vector3(0, 12.2, -d * 0.5 + 1.2), facing, Vector3(4.6, 2.4, 2.8), teja)
	# Cubierta a dos aguas de teja detrás.
	var along := Basis(facing.y.cross(facing.x), facing.y, facing.x)
	batch.add("gable", Transform3D(Basis(along.x * (d - 3.0), along.y * 2.2, along.z * (w - 2.0)),
		at + facing * Vector3(0, 0, 1.2) + Vector3.UP * 9.2), teja)

## Casa Nacional de Moneda (Potosí): bloque ocre con portada barroca, cúpula y balconada de hierro.
static func casa_moneda(batch, at: Vector3, facing: Basis, w := 18.0, d := 12.0) -> void:
	var ochre := _plain(Color("dcc08a"))
	var cream := _plain(Color("efe2c0"))
	var dark := _hard(Color("2d2926"))
	batch.box(at + Vector3.UP * 4.0, Vector3(w, 8.0, d), ochre, facing)
	batch.box(at + Vector3.UP * 8.2, Vector3(w + 0.5, 0.5, d + 0.5), _hard(Color("f0e7cf")), facing, true)
	batch.box(at + Vector3.UP * 0.5, Vector3(w + 0.3, 1.0, d + 0.3), _hard(Color("8a7a60")), facing, true)
	for i in 6:
		var x := (float(i) - 2.5) * (w - 5.0) / 5.0
		if absf(x) < 1.5:
			continue
		batch.box(at + facing * Vector3(x, 2.4, -d * 0.5 - 0.04), Vector3(1.1, 1.8, 0.12), dark, facing, true)
		batch.box(at + facing * Vector3(x, 5.6, -d * 0.5 - 0.04), Vector3(1.2, 2.0, 0.12), dark, facing, true)
		batch.box(at + facing * Vector3(x, 4.2, -d * 0.5 - 0.5), Vector3(1.6, 0.1, 0.9), dark, facing, true)
	# Portada central: dos cuerpos, arco, hornacina y frontón.
	batch.box(at + facing * Vector3(0, 5.2, -d * 0.5 - 0.6), Vector3(5.0, 10.4, 1.2), cream, facing)
	batch.box(at + facing * Vector3(0, 2.0, -d * 0.5 - 1.25), Vector3(2.4, 4.0, 0.1), dark, facing, true)
	_cyl(batch, at + facing * Vector3(0, 4.0, -d * 0.5 - 1.25), facing.rotated(facing.x, PI * 0.5), Vector3(2.4, 0.1, 2.4), dark, true)
	batch.box(at + facing * Vector3(0, 6.9, -d * 0.5 - 1.25), Vector3(1.5, 2.0, 0.1), dark, facing, true)
	batch.box(at + facing * Vector3(0, 10.8, -d * 0.5 - 0.6), Vector3(5.6, 0.6, 1.4), cream, facing, true)
	batch.add("gable", Transform3D(facing.scaled_local(Vector3(5.6, 1.4, 1.4)), at + facing * Vector3(0, 11.8, -d * 0.5 - 0.6)), cream)
	for x: float in [-2.2, 2.2]:
		batch.box(at + facing * Vector3(x, 4.0, -d * 0.5 - 1.3), Vector3(0.35, 8.0, 0.35), _hard(Color("f5ecd2")), facing, true)
	# Cúpula con linterna y mástil con bandera.
	_cyl(batch, at + Vector3.UP * 9.4, facing, Vector3(4.6, 1.6, 4.6), _hard(Color("d8cdb2")))
	_ball(batch, at + Vector3.UP * 10.8, facing, Vector3(4.6, 3.4, 4.6), _hard(Color("a65a42")))
	_cyl(batch, at + Vector3.UP * 12.8, facing, Vector3(1.0, 1.3, 1.0), _hard(Color("f0e7cf")))
	batch.box(at + facing * Vector3(w * 0.38, 11.0, -d * 0.5 + 1.0), Vector3(0.12, 5.0, 0.12), _hard(Color("77777a")), facing, true)
	batch.box(at + facing * Vector3(w * 0.38 + 0.9, 12.9, -d * 0.5 + 1.0), Vector3(1.6, 0.8, 0.05), _hard(Color("c8473c")), facing, true)

## Casa Dorada (Tarija): palacete amarillo dorado con columnas blancas, cúpula central y balaustrada.
static func casa_dorada(batch, at: Vector3, facing: Basis, w := 16.0, d := 11.0) -> void:
	var gold := _plain(Color("e8b83f"))
	var trim := _hard(Color("f6f0df"))
	var dark := _hard(Color("2d3a46"))
	batch.box(at + Vector3.UP * 3.8, Vector3(w, 7.6, d), gold, facing)
	batch.box(at + Vector3.UP * 7.8, Vector3(w + 0.5, 0.5, d + 0.5), trim, facing, true)
	batch.box(at + Vector3.UP * 8.3, Vector3(w + 0.3, 0.6, 0.2), trim, facing, true)
	for i in 5:
		var x := (float(i) - 2.0) * (w - 3.0) / 4.0
		for y: float in [2.0, 5.2]:
			batch.box(at + facing * Vector3(x, y, -d * 0.5 - 0.05), Vector3(1.1, 2.0, 0.12), dark, facing, true)
			batch.box(at + facing * Vector3(x, y + 1.15, -d * 0.5 - 0.1), Vector3(1.5, 0.22, 0.14), trim, facing, true)
		batch.box(at + facing * Vector3(x + (w - 3.0) / 8.0, 3.8, -d * 0.5 - 0.3), Vector3(0.35, 7.4, 0.5), trim, facing, true)
	batch.box(at + facing * Vector3(0, 4.6, -d * 0.5 - 0.8), Vector3(5.0, 0.3, 1.8), trim, facing, true)
	for x: float in [-2.0, 0.0, 2.0]:
		batch.box(at + facing * Vector3(x, 2.4, -d * 0.5 - 1.5), Vector3(0.45, 4.6, 0.45), trim, facing, true)
	# Torre central con cúpula y pabellones laterales con techo cónico azul.
	batch.box(at + Vector3.UP * 9.6, Vector3(4.6, 3.6, 4.6), gold, facing)
	batch.box(at + facing * Vector3(0, 9.8, -2.34), Vector3(1.4, 2.0, 0.1), dark, facing, true)
	_ball(batch, at + Vector3.UP * 12.2, facing, Vector3(4.8, 3.6, 4.8), _hard(Color("3a5f8c")))
	_cone(batch, at + Vector3.UP * 14.6, facing, Vector3(0.7, 2.4, 0.7), _hard(Color("d9b44a")))
	for x: float in [-w * 0.5 + 1.8, w * 0.5 - 1.8]:
		batch.box(at + facing * Vector3(x, 9.0, 0), Vector3(3.2, 2.4, 3.6), gold, facing)
		_cone(batch, at + facing * Vector3(x, 11.6, 0), facing, Vector3(3.8, 3.0, 4.0), _hard(Color("3a5f8c")))

## Cementerio de trenes de Uyuni: vía muerta con locomotoras de vapor y vagones oxidados. `at` = centro de la vía;
## la vía corre a lo largo de z local.
static func train_cemetery(batch, at: Vector3, basis: Basis, rng: RandomNumberGenerator) -> void:
	var rust := [Color("8a4f2f"), Color("7a4a35"), Color("6d5a4a"), Color("94583a")]
	var iron := _hard(Color("4a3f38"))
	for rail: float in [-0.75, 0.75]:
		batch.box(at + basis * Vector3(rail, 0.12, 0), Vector3(0.1, 0.18, 70.0), _hard(Color("6b5645")), basis, true)
	var s := -30.0
	var index := 0
	while s < 30.0:
		var tone := Batch.finish(rust[rng.randi_range(0, rust.size() - 1)], Batch.TIN)
		var p := at + basis * Vector3(0, 0, s)
		if index % 3 == 0:
			# Locomotora: caldera cilíndrica, cabina, chimenea y ruedas.
			var side := basis.rotated(basis.x, PI * 0.5)
			_cyl(batch, p + Vector3.UP * 2.3, side, Vector3(1.9, 6.0, 1.9), tone)
			batch.box(p + basis * Vector3(0, 2.3, 3.6), Vector3(2.3, 3.0, 2.4), tone.darkened(0.1), basis)
			batch.box(p + basis * Vector3(0, 4.0, 3.6), Vector3(2.6, 0.2, 2.8), iron, basis, true)
			_cyl(batch, p + basis * Vector3(0, 3.7, -2.2), basis, Vector3(0.55, 1.6, 0.55), iron)
			batch.box(p + basis * Vector3(0, 1.0, 0.3), Vector3(1.6, 0.4, 8.2), iron, basis, true)
			for wz: float in [-2.2, -0.8, 0.6, 2.0, 3.6]:
				for ws: float in [-1.0, 1.0]:
					_cyl(batch, p + basis * Vector3(ws, 0.75, wz), basis.rotated(basis.z, PI * 0.5), Vector3(1.5 if wz < 3.0 else 1.1, 0.18, 1.5 if wz < 3.0 else 1.1), iron, true)
			s += 11.0
		else:
			# Vagón de carga o de pasajeros.
			batch.box(p + Vector3.UP * 1.8, Vector3(2.7, 2.4, 9.0), tone, basis)
			batch.box(p + Vector3.UP * 3.1, Vector3(2.9, 0.2, 9.2), iron, basis, true)
			for wz: float in [-3.0, -2.0, 2.0, 3.0]:
				for ws: float in [-1.0, 1.0]:
					_cyl(batch, p + basis * Vector3(ws, 0.5, wz), basis.rotated(basis.z, PI * 0.5), Vector3(1.0, 0.16, 1.0), iron, true)
			for wz: float in [-3.0, -1.0, 1.0, 3.0]:
				batch.box(p + basis * Vector3(-1.37, 2.3, wz), Vector3(0.05, 0.9, 0.7), _hard(Color("1e1c1a")), basis, true)
			s += 10.0
		index += 1
