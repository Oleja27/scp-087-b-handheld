extends Node3D
const STEP_Y := -2.0
const KEEP_COUNT := 10
const FLOOR_PATHS := ["res://Floors/map.glb","res://Floors/map1.glb","res://Floors/map2.glb","res://Floors/map3.glb","res://Floors/map4.glb","res://Floors/map5.glb","res://Floors/map6.glb"]
var _scenes: Array[PackedScene] = []
var _shapes: Dictionary = {}
var _segments: Dictionary = {}
var _variants: Dictionary = {}
var _player: Node3D
var _cam: Camera3D
var _mental_scene: PackedScene
var _tex_b1: Texture2D
var _tex_b2: Texture2D
var _horror_streams: Array[AudioStream] = []
var _mental_streams: Array[AudioStream] = []
var _dontlook_stream: AudioStream
var _stone_stream: AudioStream
var _radio_streams: Array[AudioStream] = []
var _glimpse_tex: Array[Texture2D] = []
var _radio_floors: Array[int] = []
var _radio_triggered: Dictionary = {}
var _glimpse_done: Dictionary = {}
var _b1_rolled: Dictionary = {}
var _sealed: Dictionary = {}
var _hunt_time: Dictionary = {}
var _hunt_front: Dictionary = {}
var _b2_seen: Dictionary = {}
var _b2_away: Dictionary = {}
var _hole_armed := false
var _hole_dwell := 0.0
var _hole_edge_pos := Vector3.ZERO
var _b2_active := false
var _b1_jump_chance := 0.01
var _max_floor := 175
var _run_time := 0.0
var _last_scare_floor := -3
var _last_b1_floor := -6
var _sfx: AudioStreamPlayer
var _watch_sfx: AudioStreamPlayer
var _death_sfx: AudioStreamPlayer
var _radio_player: AudioStreamPlayer
var _static_player: AudioStreamPlayer
var _radio_bus_idx := -1
var _radio_filter: AudioEffectBandPassFilter
var _radio_dist: AudioEffectDistortion
var _dead := false
func _ready() -> void:
	randomize()
	if ResourceLoader.exists("res://Sounds/Gathering Darkness.ogg"):
		var _bg := load("res://Sounds/Gathering Darkness.ogg") as AudioStreamOggVorbis
		if _bg != null:
			_bg.loop = true
			var _bgp := AudioStreamPlayer.new()
			_bgp.stream = _bg
			_bgp.volume_db = -9.0
			_bgp.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(_bgp)
			_bgp.play()
	_b1_jump_chance = randf_range(0.0000003, 0.0000006) if (randi() % 2 == 0) else 0.0
	set_meta("easter_armed", _b1_jump_chance > 0.0 and randf() < _b1_jump_chance)
	_max_floor = randi_range(150, 200)
	_player = get_parent().get_node("Player")
	_cam = _player.get_node("Camera3D")
	_mental_scene = load("res://Enemies/Mental/mental.glb") as PackedScene
	if ResourceLoader.exists("res://Enemies/Mental/mental.jpg"): _tex_b1 = load("res://Enemies/Mental/mental.jpg") as Texture2D
	if ResourceLoader.exists("res://Enemies/Mental/173.jpg"): _tex_b2 = load("res://Enemies/Mental/173.jpg") as Texture2D
	if ResourceLoader.exists("res://Sounds/dontlook.ogg"): _dontlook_stream = load("res://Sounds/dontlook.ogg") as AudioStream
	_sfx = AudioStreamPlayer.new(); _sfx.process_mode = Node.PROCESS_MODE_ALWAYS; _sfx.bus = "SFX"; _sfx.volume_db = 6.0; add_child(_sfx)
	_watch_sfx = AudioStreamPlayer.new(); _watch_sfx.process_mode = Node.PROCESS_MODE_ALWAYS; _watch_sfx.bus = "Ambient"; _watch_sfx.volume_db = -12.0; add_child(_watch_sfx)
	_death_sfx = AudioStreamPlayer.new(); _death_sfx.process_mode = Node.PROCESS_MODE_ALWAYS; _death_sfx.bus = "SFX"; _death_sfx.stream = load("res://Player/death.ogg"); _death_sfx.volume_db = 9.0; add_child(_death_sfx)
	_setup_radio_bus(); _load_radio_streams()
	var pool: Array[int] = [1, 2, 3, 4, 5, 6]; pool.shuffle(); _radio_floors = [pool[0], pool[1]]; _radio_floors.sort()
	for hp in ["res://Sounds/horror1.ogg","res://Sounds/horror2.ogg","res://Sounds/horror3.ogg"]:
		if ResourceLoader.exists(hp):
			var st := load(hp) as AudioStream
			if st: _mental_streams.append(st)
	var sdir := DirAccess.open("res://Sounds")
	if sdir:
		sdir.list_dir_begin(); var sfn := sdir.get_next()
		while sfn != "":
			var low := sfn.to_lower()
			if not sdir.current_is_dir() and (low.ends_with(".ogg") or low.ends_with(".wav")):
				if "stone" in low and not _stone_stream: _stone_stream = load("res://Sounds/" + sfn) as AudioStream
				elif not low.begins_with("radio") and not low.begins_with("music") and not low.begins_with("breath") and not low.begins_with("horror") and not low.begins_with("dontlook") and not ("fire" in low):
					var extra := load("res://Sounds/" + sfn) as AudioStream
					if extra: _horror_streams.append(extra)
			sfn = sdir.get_next()
		sdir.list_dir_end()
	if _horror_streams.is_empty():
		for ai in range(1, 10):
			var ast := load("res://Sounds/Ambient/ambient%d.ogg" % ai) as AudioStream
			if ast: _horror_streams.append(ast)
	for gp in ["res://Enemies/Glimpse/glimpse1.png","res://Enemies/Glimpse/glimpse2.png"]:
		if ResourceLoader.exists(gp):
			var tx := load(gp) as Texture2D
			if tx: _glimpse_tex.append(tx)
	for fp in FLOOR_PATHS:
		var s := load(fp) as PackedScene
		if s:
			_scenes.append(s)
			var tmp := s.instantiate() as Node3D
			var list: Array = []
			for ch in tmp.find_children("*","MeshInstance3D",true,false):
				var mi := ch as MeshInstance3D
				if mi.mesh:
					for si in range(mi.mesh.get_surface_count()):
						var mat := mi.mesh.surface_get_material(si)
						if mat is BaseMaterial3D: (mat as BaseMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
					list.append([mi.transform, mi.mesh.create_trimesh_shape()])
			_shapes[_scenes.size() - 1] = list; tmp.free()
	var cm := StandardMaterial3D.new(); cm.albedo_color = Color(0.02, 0.02, 0.02, 1.0)
	var cap := MeshInstance3D.new(); var box := BoxMesh.new(); box.size = Vector3(12.0, 0.25, 10.0); cap.mesh = box; cap.position = Vector3(4.0, 0.14, 3.5); cap.material_override = cm; add_child(cap)
	var brick := load("res://Materials/Brick.tres") as Material
	var wb := StaticBody3D.new(); wb.position = Vector3(0.22, -0.85, 0.72)
	var wcs := CollisionShape3D.new(); var wbx := BoxShape3D.new(); wbx.size = Vector3(0.48, 2.5, 2.4); wcs.shape = wbx; wb.add_child(wcs)
	var wmi := MeshInstance3D.new(); var wbm := BoxMesh.new(); wbm.size = Vector3(0.48, 2.5, 2.4); wmi.mesh = wbm; wmi.material_override = brick if brick else cm; wb.add_child(wmi)
	add_child(wb)
	var conc := load("res://Materials/Concrete.tres") as Material
	var fp := StaticBody3D.new(); fp.position = Vector3(0.45, -2.14, 0.72)
	var fcs := CollisionShape3D.new(); var fbx := BoxShape3D.new(); fbx.size = Vector3(1.4, 0.12, 2.4); fcs.shape = fbx; fp.add_child(fcs)
	var fmi := MeshInstance3D.new(); var fbm := BoxMesh.new(); fbm.size = Vector3(1.4, 0.12, 2.4); fmi.mesh = fbm; fmi.material_override = conc if conc else cm; fp.add_child(fmi)
	add_child(fp)
	var ew := StaticBody3D.new(); ew.position = Vector3(0.42, -0.85, 1.18)
	var ecs := CollisionShape3D.new(); var ebx := BoxShape3D.new(); ebx.size = Vector3(1.8, 2.6, 0.38); ecs.shape = ebx; ew.add_child(ecs)
	var emi := MeshInstance3D.new(); var ebm := BoxMesh.new(); ebm.size = Vector3(1.8, 2.6, 0.38); emi.mesh = ebm; emi.material_override = brick if brick else cm; ew.add_child(emi)
	add_child(ew)
	_update_window(0)
	get_tree().create_timer(0.8).timeout.connect(func(): _trigger_radio(0, 0))
func _setup_radio_bus() -> void:
	_radio_bus_idx = AudioServer.get_bus_index("RadioFX")
	if _radio_bus_idx == -1:
		AudioServer.add_bus(); _radio_bus_idx = AudioServer.bus_count - 1; AudioServer.set_bus_name(_radio_bus_idx, "RadioFX")
		if AudioServer.get_bus_index("SFX") != -1: AudioServer.set_bus_send(_radio_bus_idx, "SFX")
		_radio_filter = AudioEffectBandPassFilter.new(); _radio_dist = AudioEffectDistortion.new(); _radio_dist.mode = AudioEffectDistortion.MODE_CLIP
		AudioServer.add_bus_effect(_radio_bus_idx, _radio_filter, 0); AudioServer.add_bus_effect(_radio_bus_idx, _radio_dist, 1)
	else:
		_radio_filter = AudioServer.get_bus_effect(_radio_bus_idx, 0) as AudioEffectBandPassFilter; _radio_dist = AudioServer.get_bus_effect(_radio_bus_idx, 1) as AudioEffectDistortion
	_radio_player = AudioStreamPlayer.new(); _radio_player.bus = "RadioFX"; add_child(_radio_player)
	_static_player = AudioStreamPlayer.new(); _static_player.bus = "SFX"; var gen := AudioStreamGenerator.new(); gen.mix_rate = 16000.0; gen.buffer_length = 0.25; _static_player.stream = gen; add_child(_static_player)
func _load_radio_streams() -> void:
	var found: Array[String] = []; var dir := DirAccess.open("res://Sounds")
	if dir:
		dir.list_dir_begin(); var fn := dir.get_next()
		while fn != "":
			if not dir.current_is_dir() and fn.to_lower().begins_with("radio") and not fn.ends_with(".import"): found.append("res://Sounds/" + fn)
			fn = dir.get_next()
		dir.list_dir_end()
	found.sort()
	for rp in found:
		var st := load(rp) as AudioStream
		if st: _radio_streams.append(st)
func _trigger_radio(fl: int, stage: int) -> void:
	if _radio_triggered.has(fl) or _radio_streams.is_empty() or _dead: return
	_radio_triggered[fl] = true; _radio_player.stream = _radio_streams[mini(stage, _radio_streams.size() - 1)]
	if stage == 0: _radio_filter.cutoff_hz = 1600.0; _radio_filter.resonance = 0.55; _radio_dist.drive = 0.05; _radio_player.volume_db = 3.5; _radio_player.play()
	elif stage == 1: _radio_filter.cutoff_hz = 1250.0; _radio_filter.resonance = 1.4; _radio_dist.drive = 0.42; _radio_player.volume_db = 5.5; _radio_player.play(); _play_noise(2.2, -14.0)
	else: _radio_filter.cutoff_hz = 980.0; _radio_filter.resonance = 2.4; _radio_dist.drive = 0.78; _radio_player.volume_db = 6.5; _radio_player.play(); _play_noise(3.0, -8.5)
func _play_noise(dur: float, vol: float) -> void:
	_static_player.volume_db = vol; _static_player.play()
	var pb := _static_player.get_stream_playback() as AudioStreamGeneratorPlayback
	if pb:
		for _i in range(pb.get_frames_available()):
			var v := randf_range(-1.0, 1.0) * 0.45; pb.push_frame(Vector2(v, v))
	get_tree().create_timer(dur).timeout.connect(func():
		if is_instance_valid(_static_player): _static_player.stop()
	)
func _apply_skin(m: Node3D, tex: Texture2D) -> void:
	if not tex: return
	for ch in m.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		var sm := StandardMaterial3D.new(); sm.albedo_texture = tex; sm.roughness = 0.9; mi.material_override = sm
func _fit_enemy_height(m: Node3D, target_h: float) -> void:
	var min_y := 999.0; var max_y := -999.0
	for ch in m.find_children("*", "MeshInstance3D", true, false):
		var mi := ch as MeshInstance3D
		if mi.mesh:
			var ab := mi.get_aabb()
			min_y = minf(min_y, ab.position.y); max_y = maxf(max_y, ab.position.y + ab.size.y)
	if max_y > min_y:
		var sc := target_h / (max_y - min_y)
		m.scale = Vector3.ONE * sc
		var fy := -1.96 - min_y * sc
		m.set_meta("floor_y", fy); m.position.y = fy
func _seal_behind(seg: Node3D, fl: int) -> void:
	if _sealed.has(fl): return
	_sealed[fl] = true
	if fl != 6 and randf() > 0.22: return
	var brick := load("res://Materials/Brick.tres") as Material
	var fwd_s := -_cam.global_transform.basis.z; fwd_s.y = 0.0
	if fwd_s.length() < 0.01:
		return
	fwd_s = fwd_s.normalized()
	var back_world := _player.global_position - fwd_s * 4.5
	if (_player.global_position - back_world).dot(fwd_s) <= 3.6:
		return
	var behind_local := seg.to_local(back_world)
	var sb := StaticBody3D.new(); sb.position = Vector3(behind_local.x, -1.0, 0.72)
	var cs := CollisionShape3D.new(); var bx := BoxShape3D.new(); bx.size = Vector3(0.28, 2.1, 1.5); cs.shape = bx; sb.add_child(cs)
	var mi := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.28, 2.1, 1.5); mi.mesh = bm
	if brick: mi.material_override = brick
	sb.add_child(mi); seg.add_child(sb)
	if false and _stone_stream: pass
func _try_spawn_b1(seg: Node3D, fl: int) -> void:
	if _b2_active or _b1_rolled.has(fl) or not _mental_scene: return
	if int(_variants.get(fl, 0)) != 0: return
	_b1_rolled[fl] = true
	if bool(get_meta("easter_armed", false)):
		set_meta("easter_armed", false)
		var jmp := _mental_scene.instantiate() as Node3D
		_apply_skin(jmp, _tex_b1); seg.add_child(jmp); _fit_enemy_height(jmp, 1.65)
		var fwd := -_cam.global_transform.basis.z; fwd.y = 0.0
		var gp := _player.global_position + fwd.normalized() * 1.15
		jmp.global_position = Vector3(gp.x, seg.global_position.y + float(jmp.get_meta("floor_y", -1.96)), gp.z)
		jmp.look_at(Vector3(_player.global_position.x, jmp.global_position.y, _player.global_position.z), Vector3.UP)
		if not _mental_streams.is_empty(): _play_sfx_async(_mental_streams[randi() % _mental_streams.size()], 6.0)
		var jmp_ref: WeakRef = weakref(jmp)
		get_tree().create_timer(0.55).timeout.connect(func():
			var j: Node = jmp_ref.get_ref() as Node
			if j: j.queue_free()
		)
		return
	if randf() > 0.03: return
	_last_b1_floor = fl; _hunt_time[fl] = 0.0
	var in_front := seg.to_local(_player.global_position).x < 2.8
	_hunt_front[fl] = in_front
	var m := _mental_scene.instantiate() as Node3D; m.name = "Mental"
	_apply_skin(m, _tex_b1)
	m.position = Vector3(7.75 if in_front else 0.15, -1.96, 0.65); seg.add_child(m); _fit_enemy_height(m, 1.65)
	if not _mental_streams.is_empty(): _play_sfx_async(_mental_streams[randi() % _mental_streams.size()], 4.5)
func _kill_by_entity(seg: Node3D, tex: Texture2D) -> void:
	if _dead: return
	_dead = true
	if _mental_scene:
		var m := _mental_scene.instantiate() as Node3D
		_apply_skin(m, tex)
		for cs in m.find_children("*", "CollisionShape3D", true, false):
			(cs as CollisionShape3D).disabled = true
		_cam.add_child(m); _fit_enemy_height(m, 1.65)
		m.position = Vector3(0.0, -1.25, -2.0)
		m.rotation = Vector3(0.0, 0.0, 0.0)
		create_tween().tween_property(m, "position", Vector3(0.0, -1.25, -0.46), 0.28).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	if not _mental_streams.is_empty(): _sfx.stream = _mental_streams[randi() % _mental_streams.size()]; _sfx.volume_db = 9.0; _sfx.play()
	_death_sfx.volume_db = 9.0; _death_sfx.play()
	get_tree().create_timer(1.0).timeout.connect(func(): get_parent().call("trigger_game_over", null))
func _spawn_glimpse(seg: Node3D, fl: int) -> void:
	if _glimpse_done.has(fl) or _glimpse_tex.is_empty() or fl - _last_scare_floor < 3: return
	_glimpse_done[fl] = true; _last_scare_floor = fl
	var spr := Sprite3D.new(); spr.name = "Glimpse"; spr.texture = _glimpse_tex[0]
	spr.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; spr.pixel_size = 0.0038; spr.shaded = false
	var local_px := seg.to_local(_player.global_position).x
	spr.position = Vector3(7.9 if local_px < 3.5 else 0.15, -1.05, 0.72)
	var spr_ref_a: WeakRef = weakref(spr)
	get_tree().create_timer(0.55).timeout.connect(func():
		var sa: Node = spr_ref_a.get_ref() as Node
		if sa: sa.queue_free()
	)
	seg.add_child(spr)
	if not _horror_streams.is_empty(): _play_sfx_async(_horror_streams[randi() % _horror_streams.size()], 3.0)
	var spr_ref: WeakRef = weakref(spr)
	get_tree().create_timer(0.75).timeout.connect(func():
		var s: Node = spr_ref.get_ref() as Node
		if s: s.queue_free()
	)
func _process(delta: float) -> void:
	if _scenes.is_empty() or _dead: return
	_run_time += delta
	if _run_time >= 1800.0:
		_dead = true; get_parent().call("trigger_game_over", null); return
	var cur := clampi(int(floor(-_player.global_position.y / 2.0)), 0, _max_floor)
	if cur >= _max_floor:
		_dead = true; get_parent().call("trigger_game_over", null); return
	_update_window(cur)
	_b2_active = false
	for ck in _segments.keys():
		if (_segments[ck] as Node3D).has_node("RedMonster"):
			var fd := int(ck) - cur
			if fd >= 0 and fd <= 2: _b2_active = true; break
	for idx in range(_radio_floors.size()):
		if cur == _radio_floors[idx]: _trigger_radio(cur, idx + 1)
	if _segments.has(cur):
		var cur_seg := _segments[cur] as Node3D
		var lp := cur_seg.to_local(_player.global_position)
		if cur > 5 and randf() < 0.14 and int(_variants.get(cur, 0)) == 0 and lp.x > 3.6 and lp.x < 4.5: _seal_behind(cur_seg, cur)
		if cur >= 1 and cur <= 18 and lp.x < 2.1: _spawn_glimpse(cur_seg, cur)
		if cur >= 6 and cur - _last_b1_floor >= 6 and (lp.x < 2.8 or lp.x > 5.0): _try_spawn_b1(cur_seg, cur)
		var fwd_h := -_cam.global_transform.basis.z; fwd_h.y = 0.0
		if fwd_h.length() > 0.05:
			var probe := _player.global_position + fwd_h.normalized() * 0.55
			var q := PhysicsRayQueryParameters3D.create(probe + Vector3(0.0, 0.3, 0.0), probe + Vector3(0.0, -2.4, 0.0))
			q.exclude = [_player.get_rid()]
			var over_hole := get_world_3d().direct_space_state.intersect_ray(q).is_empty()
			if cur >= 4 and int(_variants.get(cur, 0)) != 0 and over_hole:
				_hole_dwell += delta
				if _hole_dwell >= 0.85: _hole_armed = true; _hole_edge_pos = _player.global_position
			else:
				_hole_dwell = 0.0
			if _hole_armed and not over_hole and _player.global_position.distance_to(_hole_edge_pos) >= 0.55:
				_hole_armed = false; _kill_by_entity(cur_seg, _tex_b2); return
	var cam_fwd := -_cam.global_transform.basis.z
	var hunting_dark := 0.0
	var sees_watcher := false
	var b2_prox := 0.0
	for k in _segments.keys():
		var seg := _segments[k] as Node3D
		var gl := seg.get_node_or_null("Glimpse") as Node3D
		if gl and gl.global_position.distance_to(_player.global_position) < 2.4: gl.queue_free()
		var ww := seg.get_node_or_null("WindowWatcher") as Node3D
		if ww:
			var to_w := ww.global_position - _player.global_position
			if to_w.length() < 7.0 and cam_fwd.dot(to_w.normalized()) > 0.6: sees_watcher = true
		var rm := seg.get_node_or_null("RedMonster") as Node3D
		if rm:
			var floor_diff := int(k) - cur
			var to_r := rm.global_position - _player.global_position
			var dr := to_r.length()
			if floor_diff >= 0 and floor_diff <= 2: b2_prox = maxf(b2_prox, clampf(1.0 - (dr - 2.0) / 10.0, 0.08, 1.0))
			var looking := dr < 8.0 and cam_fwd.dot(to_r.normalized()) > 0.48
			if looking and not _b2_seen.has(k):
				_b2_seen[k] = true
				if _dontlook_stream: _play_sfx_async(_dontlook_stream, 6.0)
			elif _b2_seen.has(k) and floor_diff == 0 and not looking and dr < 7.5:
				_b2_away[k] = float(_b2_away.get(k, 0.0)) + delta
				if float(_b2_away[k]) >= 0.35:
					_kill_by_entity(seg, _tex_b2); return
			elif looking:
				_b2_away[k] = 0.0
		var m := seg.get_node_or_null("Mental") as Node3D
		if not m: continue
		var fl := int(k)
		_hunt_time[fl] = float(_hunt_time.get(fl, 0.0)) + delta
		if float(_hunt_time[fl]) >= 7.5: m.queue_free(); continue
		var to_player := _player.global_position - m.global_position
		var flat := Vector3(to_player.x, 0.0, to_player.z)
		var d := flat.length()
		if d > 0.85:
			m.look_at(Vector3(_player.global_position.x, m.global_position.y, _player.global_position.z), Vector3.UP)
			var _dir := flat / d
			var _space := get_world_3d().direct_space_state
			var _orig := m.global_position + Vector3(0.0, 0.75, 0.0)
			var _rq := PhysicsRayQueryParameters3D.create(_orig, _orig + _dir * 0.55)
			_rq.exclude = [_player.get_rid()]
			var _hit := _space.intersect_ray(_rq)
			if not _hit.is_empty():
				var _n := Vector3(_hit.normal.x, 0.0, _hit.normal.z).normalized()
				var _slide := _dir - _n * _dir.dot(_n)
				if _slide.length() < 0.05:
					_slide = _n.cross(Vector3.UP)
					if _slide.dot(_dir) < 0.0: _slide = -_slide
				_dir = _slide.normalized()
			m.global_position += _dir * 2.15 * delta
			var _fq := PhysicsRayQueryParameters3D.create(m.global_position + Vector3(0.0, 1.2, 0.0), m.global_position + Vector3(0.0, -1.6, 0.0))
			_fq.exclude = [_player.get_rid()]
			var _fhit := _space.intersect_ray(_fq)
			var _target_y := float(_fhit.position.y) if not _fhit.is_empty() else (_player.global_position.y - 0.85)
			m.global_position.y = lerpf(m.global_position.y, _target_y, clampf(delta * 10.0, 0.0, 1.0))
		if bool(_hunt_front.get(fl, false)):
			hunting_dark = maxf(hunting_dark, clampf((7.5 - float(_hunt_time[fl])) / 7.5 * 0.82, 0.25, 0.85))
		if d < 0.55: _kill_by_entity(seg, _tex_b1); return
	var want_watch := sees_watcher or b2_prox > 0.0
	if want_watch:
		_watch_sfx.volume_db = lerpf(-28.0, -1.0, b2_prox) if b2_prox > 0.0 else -6.0
		if not _watch_sfx.playing and not _horror_streams.is_empty():
			_watch_sfx.stream = _horror_streams[randi() % _horror_streams.size()]; _watch_sfx.play()
	elif _watch_sfx.playing:
		_watch_sfx.stop()
	get_parent().call("set_hunt_darkness", maxf(hunting_dark, 0.0))
func _pick_variant(i: int) -> int:
	if i == 0 or _scenes.size() <= 1: return 0
	if randf() < 0.89: return 0
	return 1 + (randi() % (_scenes.size() - 1))
func _update_window(cur: int) -> void:
	var min_i := maxi(0, cur - 3); var max_i := mini(_max_floor, cur + KEEP_COUNT - 3)
	for i in range(min_i, max_i + 1):
		if not _segments.has(i): _spawn_floor(i)
	var rm: Array[int] = []
	for k in _segments.keys():
		if int(k) < min_i or int(k) > max_i: rm.append(int(k))
	for idx in rm:
		(_segments[idx] as Node3D).queue_free(); _segments.erase(idx)
func _spawn_floor(i: int) -> void:
	var variant := _pick_variant(i); _variants[i] = variant
	var inst := _scenes[variant].instantiate() as Node3D
	var y := float(i) * STEP_Y
	inst.transform = Transform3D(Basis.IDENTITY, Vector3(0.0, y, 0.0)) if i % 2 == 0 else Transform3D(Basis.from_euler(Vector3(0.0, PI, 0.0)), Vector3(8.0, y, 7.0))
	var body := StaticBody3D.new()
	for pair in _shapes[variant]:
		var cs := CollisionShape3D.new(); cs.transform = pair[0]; cs.shape = pair[1]; body.add_child(cs)
	inst.add_child(body)
	if i >= 1:
		var lbl := Label3D.new()
		var r := randi() % 400
		if i >= 140: lbl.text = ["NIL","?","stop","NO",""][randi() % 5]
		else: lbl.text = "NIL" if r == 0 else ("?" if r == 1 else ("stop" if r == 2 else str(i + 1)))
		var sf := SystemFont.new(); sf.font_names = PackedStringArray(["Liberation Serif","DejaVu Serif","serif"]); sf.font_weight = 300
		lbl.font = sf; lbl.font_size = 28; lbl.outline_size = 1; lbl.outline_modulate = Color(0.05,0.04,0.04,0.65)
		lbl.shaded = false; lbl.pixel_size = 0.0034; lbl.modulate = Color(0.24,0.21,0.19,0.92)
		lbl.transform = Transform3D(Basis.from_euler(Vector3(0.0, PI / 2.0, 0.0)), Vector3(0.046, -0.6, 0.5))
		var plate := MeshInstance3D.new(); var pbox := BoxMesh.new(); pbox.size = Vector3(0.015, 0.28, 0.28); plate.mesh = pbox; plate.position = Vector3(0.032, -0.6, 0.5)
		var om := load("res://Materials/Sign.tres") as Material
		if om: plate.material_override = om
		inst.add_child(plate); inst.add_child(lbl)
	if not _glimpse_tex.is_empty() and i >= 1 and randf() < 0.012:
		var ww := Sprite3D.new(); ww.name = "WindowWatcher"; ww.texture = _glimpse_tex[1] if _glimpse_tex.size() > 1 else _glimpse_tex[0]
		ww.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y; ww.pixel_size = 0.0036; ww.shaded = false; ww.modulate = Color(0.88, 0.85, 0.82, 0.95)
		ww.position = Vector3(3.55, -0.88, 1.72); inst.add_child(ww)
	if _mental_scene and i >= 15 and randf() < 0.07:
		var rm := _mental_scene.instantiate() as Node3D; rm.name = "RedMonster"
		_apply_skin(rm, _tex_b2); rm.position = Vector3(6.8, -1.96, 4.7); inst.add_child(rm); _fit_enemy_height(rm, 1.65)
	add_child(inst); _segments[i] = inst

var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_idx := 0

func _play_sfx_async(st: AudioStream, vol_db: float = 0.0) -> void:
	if st == null:
		return
	if _sfx_pool.is_empty():
		for _i in range(8):
			var ap := AudioStreamPlayer.new()
			ap.bus = "SFX"
			ap.process_mode = Node.PROCESS_MODE_ALWAYS
			add_child(ap)
			_sfx_pool.append(ap)
	for ap in _sfx_pool:
		if ap.playing and ap.stream == st:
			return
	var chosen: AudioStreamPlayer = null
	for ap in _sfx_pool:
		if not ap.playing:
			chosen = ap
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_idx % _sfx_pool.size()]
		_sfx_idx += 1
	chosen.stream = st
	chosen.volume_db = vol_db
	chosen.play()
