extends CharacterBody3D
var _match_once_played := false
const SPEED_WALK := 1.85
const SPEED_RUN := 3.05
const MAX_STAMINA := 7.0
const RECOVER_TIME := 10.0
const BASE_LOOK_SPEED := 2.2
var is_running := false
var _stamina := MAX_STAMINA
var _exhausted := false
var _look_mult := 1.0
var _cur_bright := 0.8
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _step_dist := 0.0
var _step_player: AudioStreamPlayer
var _breath_player: AudioStreamPlayer
var _music_player: AudioStreamPlayer
var _amb_player: AudioStreamPlayer
var _match_sfx: AudioStreamPlayer
var _match_timer :=999999.0
var _match_phase := 0
var _intro_wait := 2.2
var _amb_timer := 10.0
var _amb_streams: Array[AudioStream] = []
@onready var _camera: Camera3D = $Camera3D
@onready var _light: OmniLight3D = $Camera3D/OmniLight3D
func _ready() -> void:
	floor_max_angle = deg_to_rad(52.0); floor_snap_length = 0.22; max_slides = 3
	_light.omni_attenuation = 3.0; _light.light_color = Color(0.92, 0.87, 0.8, 1.0)
	if not Engine.has_meta("intro_match_done"):
		_match_phase = -1
		_light.omni_range = 0.65; _light.light_energy = 0.14
		get_parent().call_deferred("set_hunt_darkness", 0.82)
	else:
		_match_phase = 0
		_light.omni_range = 1.25 + 0.45 * _cur_bright; _light.light_energy = 0.78 * _cur_bright
	_step_player = AudioStreamPlayer.new(); _step_player.bus = "SFX"; _step_player.stream = load("res://Player/step.wav"); _step_player.volume_db = -6.0; add_child(_step_player)
	_breath_player = AudioStreamPlayer.new(); _breath_player.bus = "SFX"
	var br := load("res://Sounds/breath.ogg") as AudioStream
	if br: _breath_player.stream = br; _breath_player.volume_db = -2.0
	add_child(_breath_player)
	_music_player = AudioStreamPlayer.new(); _music_player.bus = "Ambient"; var mus := load("res://Sounds/music.ogg")
	if mus:
		if mus is AudioStreamOggVorbis: mus.loop = true
		_music_player.stream = mus; _music_player.volume_db = -14.0; add_child(_music_player); _music_player.play()
	_amb_player = AudioStreamPlayer.new(); _amb_player.bus = "Ambient"; _amb_player.volume_db = -22.0; add_child(_amb_player)
	_match_sfx = AudioStreamPlayer.new(); _match_sfx.bus = "SFX"; _match_sfx.volume_db = -1.0; add_child(_match_sfx)
	var sd := DirAccess.open("res://Sounds")
	if sd:
		sd.list_dir_begin(); var fn := sd.get_next()
		while fn != "":
			var lw := fn.to_lower()
			if not sd.current_is_dir() and (lw.ends_with(".ogg") or lw.ends_with(".wav")) and ("fire" in lw or "match" in lw or "light" in lw):
				_match_sfx.stream = load("res://Sounds/" + fn) as AudioStream; break
			fn = sd.get_next()
		sd.list_dir_end()
	for i in range(1, 10):
		var st := load("res://Sounds/Ambient/ambient%d.ogg" % i) as AudioStream
		if st: _amb_streams.append(st)
func apply_settings(bright: float, sens: float) -> void:
	_look_mult = sens; _cur_bright = bright
	if _light and _match_phase == 0: _light.light_energy = 0.78 * bright; _light.omni_range = 1.25 + 0.45 * bright
func _physics_process(delta: float) -> void:
	var look := Input.get_vector("LookLeft", "LookRight", "LookUp", "LookDown")
	var kx := float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT))
	var ky := float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP))
	look.x = clampf(look.x + kx, -1.0, 1.0); look.y = clampf(look.y + ky, -1.0, 1.0)
	var turn := BASE_LOOK_SPEED * _look_mult
	rotate_y(-look.x * turn * delta)
	_camera.rotation.x = clampf(_camera.rotation.x - look.y * turn * delta, deg_to_rad(-75.0), deg_to_rad(75.0))
	if not is_on_floor(): velocity.y -= _gravity * delta
	var want_run := Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_E) or Input.is_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_F) or Input.is_physical_key_pressed(KEY_SPACE) or Input.is_joy_button_pressed(0, JOY_BUTTON_LEFT_SHOULDER) or Input.is_joy_button_pressed(0, JOY_BUTTON_RIGHT_SHOULDER) or Input.is_joy_button_pressed(0, JOY_BUTTON_B)
	var move := Input.get_vector("MoveLeft", "MoveRight", "MoveForward", "MoveBackward")
	var dir := (transform.basis * Vector3(move.x, 0.0, move.y)).normalized()
	is_running = (not _exhausted) and want_run and dir.length() > 0.1 and _stamina > 0.0
	if is_running:
		_stamina = maxf(0.0, _stamina - delta)
		if _stamina <= MAX_STAMINA * 0.25 and _breath_player.stream and not _breath_player.playing:
			_breath_player.volume_db = 1.0; _breath_player.play()
		if _stamina <= 0.0:
			_exhausted = true
	else:
		_stamina = minf(MAX_STAMINA, _stamina + delta * (MAX_STAMINA / RECOVER_TIME))
		if _exhausted and _stamina >= MAX_STAMINA: _exhausted = false
	get_parent().call("set_stamina", (_stamina / MAX_STAMINA) * 15.0)
	var spd := SPEED_RUN if is_running else SPEED_WALK
	velocity.x = dir.x * spd; velocity.z = dir.z * spd; move_and_slide()
	if is_on_floor() and dir.length() > 0.1:
		_step_dist += spd * delta
		if _step_dist >= (0.95 if is_running else 1.25): _step_dist = 0.0; _step_player.pitch_scale = randf_range(1.02, 1.14) if is_running else randf_range(0.92, 1.08); _step_player.play()
	set_meta("match_dark", 0.0)
	if _match_phase == -1:
		_intro_wait -= delta
		if _intro_wait <= 0.0 or global_position.x > 1.35:
			Engine.set_meta("intro_match_done", true)
			_match_phase = 2; _match_timer = 999999.0
			if not _match_once_played:
				_match_once_played = true
				if _match_sfx.stream: _match_sfx.play()
			set_meta("match_dark", 0.0)
	elif _match_phase == 0 and (global_position.y < -1.8 or global_position.x > 2.2):
		_match_timer -= delta
		if _match_timer <= 0.0:
			_match_phase = 1; _match_timer = 999999.0
	elif _match_phase == 1:
		_light.omni_range = lerpf(_light.omni_range, 0.52, delta * 8.0)
		_light.light_energy = lerpf(_light.light_energy, 0.14 * _cur_bright, delta * 8.0)
		set_meta("match_dark", 0.0)
		if _match_timer <= 0.0:
			_match_phase = 2; _match_timer = 999999.0
			if not _match_once_played:
				_match_once_played = true
				if _match_sfx.stream: _match_sfx.play()
			set_meta("match_dark", 0.0)
	elif _match_phase == 2:
		_light.light_color = _light.light_color.lerp(Color(1.0, 0.72, 0.42, 1.0), delta * 6.0)
		_light.omni_range = lerpf(_light.omni_range, 1.45 + 0.45 * _cur_bright, delta * 5.0)
		var flicker := 1.0 + sin(Time.get_ticks_msec() * 0.017) * 0.05 + sin(Time.get_ticks_msec() * 0.041) * 0.03
		_light.light_energy = lerpf(_light.light_energy, 1.05 * _cur_bright * flicker, delta * 5.0)
		if _match_timer <= 0.0:
			_match_phase = 0; _match_timer =999999.0
			_light.light_color = Color(0.92, 0.87, 0.8, 1.0)
	var depth := clampf((-global_position.y / 2.0) / 15.0, 0.0, 1.0)
	_amb_timer -= delta
	if _amb_timer <= 0.0 and not _amb_streams.is_empty():
		_amb_timer = lerpf(20.0, 7.5, depth) + randf_range(0.0, 5.0)
		_amb_player.volume_db = lerpf(-26.0, -6.0, depth)
		_amb_player.stream = _amb_streams[randi() % _amb_streams.size()]
		_amb_player.play()
