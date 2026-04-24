extends RefCounted
class_name IsoSpriteHelpers
## Procedural cyber-neon sprites tuned for [WorldEnvironment] bloom (additive layers).

const CYAN := Color(0.25, 1.0, 1.0, 1.0)
const MAGENTA := Color(1.0, 0.2, 0.92, 1.0)
const DARK := Color(0.04, 0.03, 0.08, 1.0)

const _RELAY_HUB_TEX_PATHS: Array[String] = [
	"res://assets/tiles/RELAY_HUB_1.png",
	"res://assets/tiles/TOWERS/Relay Hub/RELAY_HUB_1.png",
	"res://assets/tiles/REPAIR_HUB_1.png",
	"res://assets/tiles/TOWERS/Repair Hub/REPAIR_HUB_1.png",
]
static var _relay_hub_tex: Texture2D


static func relay_hub_texture() -> Texture2D:
	if _relay_hub_tex != null:
		return _relay_hub_tex
	for p in _RELAY_HUB_TEX_PATHS:
		var img := Image.new()
		var err: Error = img.load(p)
		if err == OK and not img.is_empty():
			_relay_hub_tex = ImageTexture.create_from_image(img)
			break
	return _relay_hub_tex


static func tower_base_texture() -> Texture2D:
	var w := 56
	var h := 28
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	_draw_octagon_plate(img, w, h, DARK, Color(0.08, 0.06, 0.14, 1.0), CYAN, MAGENTA)
	return ImageTexture.create_from_image(img)


static func tower_body_texture() -> Texture2D:
	var w := 44
	var h := 96
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	for y in range(h):
		var t: float = float(y) / float(max(1, h - 1))
		var col: Color = Color(0.06, 0.05, 0.12, 1.0).lerp(Color(0.12, 0.08, 0.2, 1.0), t)
		## Vertical energy beam (pillar light).
		var beam: float = exp(-pow(float(y) / float(h) - 0.35, 2.0) * 18.0) * 0.85
		col = col.lerp(CYAN, beam * 0.55)
		col = col.lerp(MAGENTA, beam * 0.15 * sin(float(y) * 0.35))
		for x in range(w):
			var dx: float = absf(float(x) - cx) / (float(w) * 0.5)
			if dx > 0.94:
				continue
			var edge: float = smoothstep(0.35, 0.92, dx)
			var c: Color = col.lerp(MAGENTA.darkened(0.35), edge * 0.4)
			## Hot core strip.
			if dx < 0.18:
				c = c.lerp(CYAN.lightened(0.35), (1.0 - dx / 0.18) * 0.7)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func enemy_blob_texture() -> Texture2D:
	var w := 32
	var h := 40
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.5
	## Compact cyber-soldier silhouette.
	for y in range(h):
		for x in range(w):
			var px := float(x) - cx
			var py := float(y)
			var body: bool = absf(px) < 9.0 and py > 14.0 and py < 34.0
			var head: bool = absf(px) < 7.0 and py > 6.0 and py <= 16.0
			var pack: bool = px > 5.0 and px < 11.0 and py > 18.0 and py < 28.0
			if not (body or head or pack):
				continue
			var c: Color = Color(0.07, 0.06, 0.12, 1.0)
			if head and absf(px) < 6.0 and py > 9.0 and py < 13.0:
				c = CYAN ## Visor glow.
			elif pack:
				c = c.lerp(MAGENTA.darkened(0.2), 0.45)
			elif body:
				c = c.lerp(Color(0.12, 0.1, 0.18, 1.0), 0.35)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


static func projectile_texture() -> Texture2D:
	return projectile_texture_homing()


## Elongated slug — default homing / generic bullet (wider core, higher opacity so it reads kinetic, not laser-wisp).
static func projectile_texture_homing() -> Texture2D:
	var w := 30
	var h := 12
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.58
	var cy := float(h) * 0.5
	for y in range(h):
		for x in range(w):
			var px := (float(x) - cx) / (float(w) * 0.36)
			var py := (float(y) - cy) / (float(h) * 0.46)
			var e: float = px * px + py * py
			if e > 1.05:
				continue
			var k: float = sqrt(maxf(0.0, 1.0 - e))
			var col: Color = Color(0.12, 0.06, 0.14, 1.0).lerp(MAGENTA.darkened(0.15), smoothstep(0.0, 0.85, k))
			col = col.lerp(CYAN, k * 0.65)
			col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), pow(k, 2.2) * 0.55)
			var a: float = k * (0.78 + 0.22 * smoothstep(0.0, 0.4, float(x) / float(w)))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, a))
	return ImageTexture.create_from_image(img)


## Short brass-copper tracer streak (slightly longer / denser for readable mass at high RPM).
static func projectile_texture_minigun() -> Texture2D:
	var w := 18
	var h := 7
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var cx := float(w) * 0.56
	var cy := float(h) * 0.5
	var core := Color(1.0, 0.92, 0.55, 1.0)
	var jacket := Color(0.55, 0.2, 0.06, 1.0)
	for y in range(h):
		for x in range(w):
			var px := (float(x) - cx) / (float(w) * 0.36)
			var py := (float(y) - cy) / (float(h) * 0.5)
			if px * px + py * py > 1.0:
				continue
			var k: float = 1.0 - (px * px + py * py)
			var col: Color = jacket.lerp(core, pow(k, 1.15))
			img.set_pixel(x, y, Color(col.r, col.g, col.b, k * 0.96))
	return ImageTexture.create_from_image(img)


## Forked energy knot for chain-lightning carry shots.
static func projectile_texture_tesla() -> Texture2D:
	var s := 20
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(float(s) * 0.5, float(s) * 0.5)
	for y in range(s):
		for x in range(s):
			var p := Vector2(float(x), float(y))
			var d: float = p.distance_to(c)
			var ang: float = (p - c).angle()
			var spokes: float = absf(sin(ang * 2.5 + d * 0.08))
			var k: float = clampf(1.0 - d / 9.5 + spokes * 0.12, 0.0, 1.0)
			if k < 0.08:
				continue
			var col: Color = Color(0.75, 0.35, 1.0, 1.0).lerp(Color(1.0, 0.55, 1.0, 1.0), k)
			col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), pow(k, 3.0) * 0.55)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, k * 0.88))
	return ImageTexture.create_from_image(img)


## Forward ice shard with cool rim (cryo dart).
static func projectile_texture_cryo() -> Texture2D:
	var w := 18
	var h := 14
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var ice := Color(0.45, 0.95, 1.0, 1.0)
	var rim := Color(0.75, 1.0, 1.0, 1.0)
	for y in range(h):
		for x in range(w):
			var tip: float = float(x) / float(w)
			var py: float = absf(float(y) - float(h) * 0.5) / (float(h) * 0.42)
			if tip + py * 0.85 > 0.96:
				continue
			var k: float = clampf(1.0 - (tip * 0.55 + py), 0.0, 1.0)
			var col: Color = ice.lerp(rim, smoothstep(0.2, 0.95, tip))
			col = col.lerp(Color(1.0, 1.0, 1.0, 1.0), (1.0 - py) * 0.25 * k)
			img.set_pixel(x, y, Color(col.r, col.g, col.b, k * 0.9))
	return ImageTexture.create_from_image(img)


static func _draw_octagon_plate(img: Image, w: int, h: int, fill: Color, inner: Color, c_edge: Color, m_edge: Color) -> void:
	var cx := float(w) * 0.5
	var cy := float(h) * 0.5
	var rw := float(w) * 0.48
	var rh := float(h) * 0.48
	for y in range(h):
		for x in range(w):
			var px := (float(x) + 0.5 - cx) / rw
			var py := (float(y) + 0.5 - cy) / rh
			if absf(px) + absf(py) > 1.0:
				continue
			var t: float = absf(px) + absf(py)
			var c: Color = fill.lerp(inner, smoothstep(0.0, 0.75, t))
			if t > 0.82:
				var e: float = smoothstep(0.82, 1.0, t)
				var use_c: bool = px > py
				c = c.lerp(c_edge if use_c else m_edge, e)
			img.set_pixel(x, y, c)


static func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / maxf(0.0001, edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Feet/base at node origin: texture centered, shifted up by half height.
static func apply_feet_offset(sprite: Sprite2D) -> void:
	if sprite.texture == null:
		return
	var h: float = sprite.texture.get_height()
	sprite.centered = true
	sprite.offset = Vector2(0, -h * 0.5)
