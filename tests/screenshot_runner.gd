extends SceneTree

## 시각 검증 보조: 우주 화면/은하 지도/워프 연출을 캡처해 PNG로 저장한다.
## 창 모드로 실행해야 한다 (headless에서는 렌더링 없음).

const OUT_DIR := "D:/godot/edgeward/tests/shots"


func _initialize() -> void:
	call_deferred("_run")


func _wait_frames(count: int) -> void:
	for i in count:
		await process_frame


func _capture(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image: Image = root.get_texture().get_image()
	image.save_png("%s/%s" % [OUT_DIR, file_name])
	print("captured %s" % file_name)


func _run() -> void:
	var gs = root.get_node("GameState")
	gs.auto_change_scenes = false
	gs.generate_universe(20261226)
	gs.reset_progress()
	var space = load("res://scenes/space_scene.tscn").instantiate()
	root.add_child(space)
	await _wait_frames(30)
	await _capture("shot_space.png")

	# 은하 지도: 먼 미방문 항성계 선택 (미확인 신호)
	var current: Dictionary = gs.get_system_by_id(gs.current_system_id)
	var far_id := ""
	var near_id := ""
	for system in gs.galaxy_systems:
		if String(system.id) == String(current.id):
			continue
		var distance: float = Vector2(current.position).distance_to(Vector2(system.position))
		if distance > 55.0 and far_id.is_empty():
			far_id = String(system.id)
		if distance <= 42.0 and near_id.is_empty():
			near_id = String(system.id)
	space._open_galaxy_map()
	space._galaxy_map.selected_system_id = far_id
	await _wait_frames(10)
	await _capture("shot_map_far.png")
	space._galaxy_map.selected_system_id = near_id
	await _wait_frames(10)
	await _capture("shot_map_near.png")
	space._close_galaxy_map()

	# 워프 연출 중간 캡처
	gs.fuel = 100.0
	space.ship.fuel = 100.0
	space._request_warp(near_id)
	await _wait_frames(45)
	await _capture("shot_warp.png")
	await _wait_frames(90)
	await _capture("shot_arrival.png")
	print("arrived system=%s" % String(gs.current_system_id))
	quit(0)
