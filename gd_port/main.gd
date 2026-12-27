extends Node3D
const CFG_PATH := "user://settings.cfg"
enum UIState { NONE, TITLE, SETTINGS, GAMEOVER }
var brightness := 0.8
var sensitivity := 1.0
var vol_master := 1.0
var vol_sfx := 1.0
var vol_amb := 1.0
var _state: UIState = UIState.TITLE
var _return_to: UIState = UIState.TITLE
var _selected := 0
var _dark_rect: ColorRect
var _flash_rect: TextureRect
var _stam_bar: ProgressBar
var _panel: PanelContainer
var _title_lbl: Label
const END_QUOTES: Array[String] = ["NO", "It's not about whether you die or not, it's about when you die.", "NICE", "Welcome to NIL"]
var _end_quote := "GAME OVER"
var _items: Array[Label] = []
@onready var _player: Node3D = $Player
@onready var _env: Environment = $WorldEnvironment.environment
func _ensure_bus(bname: String) -> int:
	var idx := AudioServer.get_bus_index(bname)
	if idx == -1:
		AudioServer.add_bus(); idx = AudioServer.bus_count - 1; AudioServer.set_bus_name(idx, bname); AudioServer.set_bus_send(idx, "Master")
	return idx
func _set_bus_vol(bname: String, lin: float) -> void:
	var idx := AudioServer.get_bus_index(bname) if bname == "Master" else _ensure_bus(bname)
	AudioServer.set_bus_mute(idx, lin <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(lin, 0.001)))
func _ready() -> void:
	randomize()
	_ensure_bus("SFX"); _ensure_bus("Ambient")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player.process_mode = Node.PROCESS_MODE_PAUSABLE
	$SegmentManager.process_mode = Node.PROCESS_MODE_PAUSABLE
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		brightness = clampf(float(cfg.get_value("video", "brightness", 0.8)), 0.3, 1.3)
		sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", 1.0)), 0.4, 2.5)
		vol_master = clampf(float(cfg.get_value("audio", "master", 1.0)), 0.0, 1.0)
		vol_sfx = clampf(float(cfg.get_value("audio", "sfx", 1.0)), 0.0, 1.0)
		vol_amb = clampf(float(cfg.get_value("audio", "ambient", 1.0)), 0.0, 1.0)
	var layer := CanvasLayer.new(); layer.layer = 10; add_child(layer)
	_dark_rect = ColorRect.new(); _dark_rect.color = Color(0, 0, 0, 0.65); _dark_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dark_rect.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(_dark_rect)
	_stam_bar = ProgressBar.new(); _stam_bar.min_value = 0.0; _stam_bar.max_value = 15.0; _stam_bar.value = 15.0; _stam_bar.show_percentage = false
	_stam_bar.position = Vector2(18, 452); _stam_bar.size = Vector2(140, 10); layer.add_child(_stam_bar)
	_flash_rect = TextureRect.new(); _flash_rect.visible = false; _flash_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE; _flash_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT); layer.add_child(_flash_rect)
	_panel = PanelContainer.new(); _panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = -205; _panel.offset_right = 205; _panel.offset_top = -135; _panel.offset_bottom = 135
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(0.03, 0.03, 0.04, 0.94); sb.border_color = Color(0.38, 0.34, 0.3, 0.9); sb.set_border_width_all(2); sb.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", sb); layer.add_child(_panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 10); _panel.add_child(box)
	_title_lbl = Label.new(); _title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _title_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(_title_lbl)
	for _i in range(6):
		var l := Label.new(); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; box.add_child(l); _items.append(l)
	_apply(); _enter_state(UIState.TITLE)
func _restart() -> void:
	get_tree().paused = false; get_tree().reload_current_scene()
func set_stamina(v: float) -> void:
	if _stam_bar: _stam_bar.value = clampf(v, 0.0, 15.0)
func set_hunt_darkness(a: float) -> void:
	if _state == UIState.NONE and _dark_rect: _dark_rect.color.a = clampf(a, 0.0, 0.88)
func trigger_game_over(tex: Texture2D) -> void:
	if _state == UIState.GAMEOVER: return
	_end_quote = END_QUOTES[randi() % END_QUOTES.size()]
	if tex:
		_state = UIState.GAMEOVER; get_tree().paused = true; _panel.visible = false
		_flash_rect.texture = tex; _flash_rect.visible = true
		get_tree().create_timer(0.55).timeout.connect(func():
			_flash_rect.visible = false
			_enter_state(UIState.GAMEOVER)
		)
	else:
		_enter_state(UIState.GAMEOVER)
func _save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("video", "brightness", brightness)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "master", vol_master)
	cfg.set_value("audio", "sfx", vol_sfx)
	cfg.set_value("audio", "ambient", vol_amb)
	cfg.save(CFG_PATH)
func _apply() -> void:
	if _player.has_method("apply_settings"): _player.apply_settings(brightness, sensitivity)
	_env.ambient_light_energy = 0.002 * brightness
	_set_bus_vol("Master", vol_master)
	_set_bus_vol("SFX", vol_sfx)
	_set_bus_vol("Ambient", vol_amb)
func _enter_state(st: UIState) -> void:
	_state = st; _selected = 0
	var active := st != UIState.NONE
	get_tree().paused = active; _panel.visible = active
	if _stam_bar: _stam_bar.visible = not active
	if st == UIState.NONE: _dark_rect.color.a = 0.0
	elif st == UIState.GAMEOVER: _dark_rect.color.a = 0.9
	else: _dark_rect.color.a = 0.65
	_refresh()
func _bar(v: float) -> String:
	var n := clampi(int(round(v * 10.0)), 0, 10)
	return "[" + "#".repeat(n) + "-".repeat(10 - n) + "]"
func _refresh() -> void:
	if _state == UIState.NONE: return
	var rows: Array[String] = ["", "", "", "", "", ""]
	if _state == UIState.TITLE:
		_title_lbl.text = "SCP-087-B"
		rows = ["PLAY", "RESTART", "SETTINGS", "QUIT", "", ""]
	elif _state == UIState.SETTINGS:
		_title_lbl.text = "SETTINGS"
		rows = ["BRIGHTNESS %s %.0f%%" % [_bar((brightness - 0.3) / 1.0), brightness * 100.0], "STICK SENS %s %.0f%%" % [_bar((sensitivity - 0.4) / 2.1), sensitivity * 100.0], "MASTER VOL %s %.0f%%" % [_bar(vol_master), vol_master * 100.0], "SFX VOL %s %.0f%%" % [_bar(vol_sfx), vol_sfx * 100.0], "AMBIENT VOL %s %.0f%%" % [_bar(vol_amb), vol_amb * 100.0], "BACK"]
	elif _state == UIState.GAMEOVER:
		_title_lbl.text = _end_quote
		rows = ["AGAIN", "QUIT", "", "", "", ""]
	for i in range(6):
		_items[i].visible = rows[i] != ""
		_items[i].text = ("> " if i == _selected else "  ") + rows[i]
		_items[i].modulate = Color(0.95, 0.88, 0.78, 1) if i == _selected else Color(0.6, 0.58, 0.56, 1)
func _input(ev: InputEvent) -> void:
	var esc: bool = (ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode == KEY_ESCAPE and ev.physical_keycode == KEY_ESCAPE) or (ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_START)
	if esc:
		if _state == UIState.NONE: _return_to = UIState.TITLE; _enter_state(UIState.TITLE)
		elif _state == UIState.SETTINGS: _save(); _enter_state(_return_to)
		elif _state == UIState.TITLE: _enter_state(UIState.NONE)
		get_viewport().set_input_as_handled(); return
	if (ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_R) or (ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_BACK):
		_restart(); get_viewport().set_input_as_handled(); return
	if _state == UIState.NONE: return
	var cnt := 4 if _state == UIState.TITLE else (2 if _state == UIState.GAMEOVER else 6)
	var up: bool = ev.is_action_pressed("ui_up") or ev.is_action_pressed("MoveForward") or (ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_W or ev.physical_keycode == KEY_UP))
	var dn: bool = ev.is_action_pressed("ui_down") or ev.is_action_pressed("MoveBackward") or (ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_S or ev.physical_keycode == KEY_DOWN))
	var lf: bool = ev.is_action_pressed("ui_left") or ev.is_action_pressed("MoveLeft") or (ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_A or ev.physical_keycode == KEY_LEFT))
	var rg: bool = ev.is_action_pressed("ui_right") or ev.is_action_pressed("MoveRight") or (ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_D or ev.physical_keycode == KEY_RIGHT))
	var ok: bool = ev.is_action_pressed("ui_accept") or (ev is InputEventJoypadButton and ev.pressed and ev.button_index == JOY_BUTTON_A) or (ev is InputEventKey and ev.pressed and not ev.echo and (ev.physical_keycode == KEY_ENTER or ev.physical_keycode == KEY_KP_ENTER))
	if up: _selected = (_selected + cnt - 1) % cnt; _refresh(); get_viewport().set_input_as_handled()
	elif dn: _selected = (_selected + 1) % cnt; _refresh(); get_viewport().set_input_as_handled()
	elif _state == UIState.SETTINGS and lf: _adj(-1.0); get_viewport().set_input_as_handled()
	elif _state == UIState.SETTINGS and rg: _adj(1.0); get_viewport().set_input_as_handled()
	elif ok:
		if _state == UIState.TITLE:
			if _selected == 0: _enter_state(UIState.NONE)
			elif _selected == 1: _restart()
			elif _selected == 2: _return_to = UIState.TITLE; _enter_state(UIState.SETTINGS)
			else: get_tree().quit()
		elif _state == UIState.SETTINGS and _selected == 5: _save(); _enter_state(_return_to)
		elif _state == UIState.GAMEOVER:
			if _selected == 0: _restart()
			else: get_tree().quit()
		get_viewport().set_input_as_handled()
func _adj(d: float) -> void:
	if _selected == 0: brightness = clampf(snappedf(brightness + d * 0.1, 0.1), 0.3, 1.3)
	elif _selected == 1: sensitivity = clampf(snappedf(sensitivity + d * 0.1, 0.1), 0.4, 2.5)
	elif _selected == 2: vol_master = clampf(snappedf(vol_master + d * 0.1, 0.1), 0.0, 1.0)
	elif _selected == 3: vol_sfx = clampf(snappedf(vol_sfx + d * 0.1, 0.1), 0.0, 1.0)
	elif _selected == 4: vol_amb = clampf(snappedf(vol_amb + d * 0.1, 0.1), 0.0, 1.0)
	_apply(); _save(); _refresh()
