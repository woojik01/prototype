class_name TitleBackdrop
extends Control

## R13 타이틀 배경. 메뉴 뒤에서 실제로 움직이는 한 장면을 보여준다.
##
## 검은 화면에 버튼만 두면 게임의 얼굴이 없다. 여기서는 행성 하나, 그 위를 지나가는
## 우주선 하나, 깜빡이는 별과 성운만 그린다. 텍스처·셰이더 없이 도형으로만 그려서
## 웹 빌드에서도 같은 화면이 나오고, 값은 전부 고정 시드라 매번 같은 장면이다.

const STAR_LAYERS := [
	{"count": 130, "speed": 3.0, "min_size": 0.5, "max_size": 1.05, "alpha": 0.40},
	{"count": 64, "speed": 7.5, "min_size": 0.8, "max_size": 1.6, "alpha": 0.62},
	{"count": 28, "speed": 14.0, "min_size": 1.1, "max_size": 2.4, "alpha": 0.90},
]
const STAR_SEED := 20260117
const SKY_TOP := Color(0.012, 0.022, 0.055)
const SKY_BOTTOM := Color(0.045, 0.055, 0.115)
const NEBULA_PURPLE := Color(0.30, 0.20, 0.52)
const NEBULA_BLUE := Color(0.14, 0.26, 0.46)
const PLANET_LIT := Color(0.30, 0.56, 0.62)
const PLANET_DARK := Color(0.022, 0.045, 0.085)
const PLANET_PATCH := Color(0.06, 0.16, 0.20)
const PLANET_RIM := Color(0.48, 0.84, 0.94)
const LIGHT_DIR := Vector2(-0.42, -0.56)
const SHIP_Y := 0.18
const SHIP_PASS_SECONDS := 34.0

var elapsed := 0.0

var _stars: Array = []
var _nebula: Array = []
var _ship: Ship


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rng := RandomNumberGenerator.new()
	rng.seed = STAR_SEED
	_stars.clear()
	for layer_index in STAR_LAYERS.size():
		var spec: Dictionary = STAR_LAYERS[layer_index]
		var stars: Array = []
		for i in int(spec["count"]):
			stars.append({
				"x": rng.randf(),
				"y": rng.randf(),
				"size": rng.randf_range(float(spec["min_size"]), float(spec["max_size"])),
				"alpha": rng.randf_range(float(spec["alpha"]) * 0.45, float(spec["alpha"])),
				"twinkle": rng.randf_range(0.6, 2.4),
				"phase": rng.randf() * TAU,
			})
		_stars.append({"speed": float(spec["speed"]), "stars": stars})
	_build_ship()
	_nebula = [
		{"center": Vector2(0.20, 0.26), "radius": Vector2(0.36, 0.30), "color": NEBULA_PURPLE, "alpha": 0.16},
		{"center": Vector2(0.72, 0.18), "radius": Vector2(0.30, 0.26), "color": NEBULA_BLUE, "alpha": 0.14},
		{"center": Vector2(0.86, 0.62), "radius": Vector2(0.28, 0.34), "color": NEBULA_PURPLE, "alpha": 0.10},
	]


func _build_ship() -> void:
	_ship = Ship.new()
	_ship.control_enabled = false
	_ship.thrusting = true
	_ship.thrust_power = 0.6
	_ship.set_physics_process(false)
	add_child(_ship)


## 테스트가 시간을 손으로 밀 수 있게 열어 둔다. 렌더 없이도 화면이 움직이는지 검증한다.
func advance(delta: float) -> void:
	elapsed += delta
	# Ship은 스스로 도는 프로세스가 없다(우주 씬이 부른다). 화염 애니메이션도 여기서 민다.
	if _ship != null:
		_ship.advance_visual(delta)
	queue_redraw()


func _process(delta: float) -> void:
	advance(delta)


func star_count() -> int:
	var total := 0
	for layer in _stars:
		total += layer["stars"].size()
	return total


func _draw() -> void:
	var size_now := Vector2(maxf(size.x, 1.0), maxf(size.y, 1.0))
	_draw_sky(size_now)
	_draw_nebula(size_now)
	_draw_stars(size_now)
	_draw_planet(size_now)
	_sync_ship(size_now)


func _draw_sky(size_now: Vector2) -> void:
	var bands := 48
	for i in bands:
		var t := float(i) / float(bands)
		var color := SKY_TOP.lerp(SKY_BOTTOM, t)
		draw_rect(Rect2(0.0, size_now.y * t, size_now.x, size_now.y / float(bands) + 1.0), color)


func _draw_nebula(size_now: Vector2) -> void:
	for blob in _nebula:
		var center: Vector2 = Vector2(blob["center"]) * size_now
		var radius: Vector2 = Vector2(blob["radius"]) * size_now
		var color: Color = blob["color"]
		var alpha := float(blob["alpha"])
		var steps := 14
		for i in steps:
			var t := 1.0 - float(i) / float(steps)
			draw_circle(center, maxf(radius.x, radius.y) * t, Color(color, alpha * 0.09))


func _draw_stars(size_now: Vector2) -> void:
	for layer in _stars:
		var speed := float(layer["speed"])
		for star in layer["stars"]:
			var drift := fposmod(float(star["x"]) * size_now.x - elapsed * speed, size_now.x)
			var position := Vector2(drift, float(star["y"]) * size_now.y)
			var twinkle := 0.62 + 0.38 * sin(elapsed * float(star["twinkle"]) + float(star["phase"]))
			var color := Color(0.86, 0.92, 1.0, float(star["alpha"]) * twinkle)
			draw_circle(position, float(star["size"]), color)


func planet_radius(size_now: Vector2) -> float:
	return minf(size_now.x, size_now.y) * 0.82


func planet_center(size_now: Vector2) -> Vector2:
	return Vector2(size_now.x * 0.92, size_now.y * 1.06)


func _draw_planet(size_now: Vector2) -> void:
	var radius := planet_radius(size_now)
	var center := planet_center(size_now)
	var light := LIGHT_DIR.normalized()
	var steps := 22
	draw_circle(center, radius, PLANET_DARK)
	for step in range(1, steps + 1):
		var t := float(step) / float(steps)
		var ring_radius := radius * (1.0 - t)
		var shade := pow(t, 0.8)
		var color := PLANET_LIT.lerp(PLANET_DARK, shade)
		draw_circle(center + light * (radius - ring_radius) * 0.62, ring_radius, color)
	_draw_planet_patches(center, radius, light)
	draw_arc(center, radius + 1.5, PI * 0.86, TAU * 0.99, 96, Color(PLANET_RIM, 0.50), 2.5)
	draw_arc(center, radius + 8.0, PI * 0.92, TAU * 0.97, 96, Color(PLANET_RIM, 0.14), 7.0)


## 지표 무늬. 행성이 민짜 원으로 보이지 않게 어두운 반점 몇 개만 둔다.
## 반점이 원 밖으로 삐져나오면 우주에 얼룩이 뜬 것처럼 보이므로, 원 안에 들어오는 것만 그린다.
func _draw_planet_patches(center: Vector2, radius: float, light: Vector2) -> void:
	var patches := [
		{"at": Vector2(-0.30, -0.18), "size": Vector2(0.22, 0.09)},
		{"at": Vector2(-0.06, 0.20), "size": Vector2(0.17, 0.07)},
		{"at": Vector2(-0.42, 0.24), "size": Vector2(0.13, 0.06)},
	]
	for patch in patches:
		var offset: Vector2 = (light * 0.35 + Vector2(patch["at"])) * radius
		var patch_size: Vector2 = Vector2(patch["size"]) * radius
		if offset.length() + maxf(patch_size.x, patch_size.y) > radius * 0.94:
			continue
		draw_set_transform(center + offset, -0.32, patch_size)
		draw_circle(Vector2.ZERO, 1.0, Color(PLANET_PATCH, 0.42))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func ship_position(size_now: Vector2) -> Vector2:
	var travel := fposmod(elapsed / SHIP_PASS_SECONDS, 1.0)
	var x := lerpf(-0.10, 1.10, travel) * size_now.x
	var y := (SHIP_Y + sin(elapsed * 0.9) * 0.010) * size_now.y
	return Vector2(x, y)


func ship_rotation() -> float:
	return sin(elapsed * 0.7) * 0.10 - 0.16


func ship_scale(size_now: Vector2) -> float:
	return clampf(minf(size_now.x, size_now.y) / 520.0, 0.8, 2.6)


## 게임에 나오는 우주선을 그대로 띄운다. 타이틀에서 보는 것과 실제 기체가 같아야 한다.
func _sync_ship(size_now: Vector2) -> void:
	if _ship == null:
		return
	_ship.position = ship_position(size_now)
	_ship.rotation = ship_rotation()
	_ship.scale = Vector2.ONE * ship_scale(size_now)
	_ship.thrusting = true
	_ship.thrust_power = 0.6
