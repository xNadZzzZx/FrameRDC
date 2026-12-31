extends Node3D
## VR layout prototype. No remote transport or credentials are implemented yet.
const SAVE_PATH := "user://layout_mixed_resolution_alpha2.json"
# Preset pixel dimensions are independent of VR panel width in meters.
const MONITOR_PIXELS := [Vector2i(3840, 2160), Vector2i(7680, 2160), Vector2i(3840, 2160)]
const DEFAULTS := [
	{"position": [-2.10, 1.48, -2.75], "yaw": 30.0, "width": 1.4},
	{"position": [0.0, 1.48, -3.10], "yaw": 0.0, "width": 2.8},
	{"position": [2.10, 1.48, -2.75], "yaw": -30.0, "width": 1.4}
]
var screens: Array[Node3D] = []
var screen_materials: Array[StandardMaterial3D] = []
var selection := 1
var xr_active := false
var camera: XRCamera3D
var workspace_root: Node3D
var layers: Array[OpenXRCompositionLayerQuad] = []
var layer_backgrounds: Array[ColorRect] = []
var tracking_delay := 1.0
var recentered := false

func _ready() -> void:
	var world := WorldEnvironment.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color("#37566d")
	world.environment = environment
	add_child(world)
	var origin := XROrigin3D.new()
	add_child(origin)
	camera = XRCamera3D.new()
	origin.add_child(camera)
	workspace_root = Node3D.new()
	origin.add_child(workspace_root)
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		get_viewport().use_xr = true
		xr_active = true
		print("FrameRDC alpha2: OpenXR initialized")
	else:
		camera.position = Vector3(0, 1.48, 0.9)
		camera.fov = 85.0
	camera.current = true
	print("FrameRDC alpha2: XR active=", xr_active)
	for index in range(DEFAULTS.size()):
		_make_screen(index)
	_reset_layout()
	_load_layout()
	_highlight()
	_add_label(workspace_root, "FrameRDC alpha2 | Layout preview — no remote connection", Vector3(0, 2.4, -2.5), 28)
	_add_label(workspace_root, "1–3 Select  |  Arrows Move  |  PgUp/PgDn Depth  |  Q/E Rotate  |  +/- Resize  |  S Save  R Reset  F Recenter", Vector3(0, 0.72, -2.5), 19)

func _make_screen(index: int) -> void:
	var panel := Node3D.new()
	workspace_root.add_child(panel)
	screens.append(panel)
	var mesh := QuadMesh.new()
	var pixels: Vector2i = MONITOR_PIXELS[index]
	mesh.size = Vector2(1.0, float(pixels.y) / float(pixels.x))
	var display := MeshInstance3D.new()
	display.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.albedo_color = Color("#253a50")
	display.material_override = material
	panel.add_child(display)
	screen_materials.append(material)
	_add_label(panel, "DISPLAY %d" % (index + 1), Vector3(0, 0.055, 0.015), 24, 0.003)
	_add_label(panel, "%d × %d" % [pixels.x, pixels.y], Vector3(0, 0.0, 0.015), 20, 0.0025)
	_add_label(panel, "Remote feed not connected", Vector3(0, -0.06, 0.015), 15, 0.0025)
	if xr_active:
		_make_composition_layer(index, pixels)

func _make_composition_layer(index: int, pixels: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1024, roundi(1024.0 * float(pixels.y) / float(pixels.x)))
	viewport.disable_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	workspace_root.add_child(viewport)
	var background := ColorRect.new()
	background.size = Vector2(viewport.size)
	background.color = Color("#285e83")
	viewport.add_child(background)
	layer_backgrounds.append(background)
	var label := Label.new()
	label.position = Vector2(18, 12)
	label.size = Vector2(viewport.size) - Vector2(36, 24)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 32)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.text = "FrameRDC alpha 2 — COMPOSITOR\nDISPLAY %d  ·  %d × %d\nRemote feed not connected" % [index + 1, pixels.x, pixels.y]
	viewport.add_child(label)
	var layer := OpenXRCompositionLayerQuad.new()
	layer.sort_order = 1
	layer.layer_viewport = viewport
	workspace_root.add_child(layer)
	layers.append(layer)
	print("FrameRDC: composition layer created for display ", index + 1)

func _process(delta: float) -> void:
	if not xr_active:
		return
	if not recentered:
		tracking_delay -= delta
		if tracking_delay <= 0.0:
			_recenter_workspace()
			recentered = true
			for layer in layers:
				print("FrameRDC: native composition support: ", layer.is_natively_supported())
	for i in range(layers.size()):
		var panel := screens[i]
		var pixels: Vector2i = MONITOR_PIXELS[i]
		layers[i].position = panel.position
		layers[i].rotation = panel.rotation
		layers[i].quad_size = Vector2(panel.scale.x, panel.scale.x * float(pixels.y) / float(pixels.x))

func _recenter_workspace() -> void:
	if not xr_active:
		return
	var forward := -camera.transform.basis.z
	forward.y = 0.0
	if forward.length_squared() < 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	workspace_root.rotation.y = atan2(-forward.x, -forward.z)
	workspace_root.position = camera.position - Vector3(0.0, 1.48, 0.0)
	print("FrameRDC: workspace recentered at ", workspace_root.position, " yaw=", workspace_root.rotation.y)

func _add_label(parent: Node3D, message: String, at: Vector3, size: int, pixels: float = 0.005) -> void:
	var label := Label3D.new()
	label.text = message
	label.font_size = size
	label.pixel_size = pixels
	label.position = at
	label.modulate = Color("#f0f7ff")
	parent.add_child(label)

func _reset_layout() -> void:
	for i in range(screens.size()):
		var d: Dictionary = DEFAULTS[i]
		var p: Array = d.position
		screens[i].position = Vector3(p[0], p[1], p[2])
		screens[i].rotation_degrees.y = d.yaw
		screens[i].scale = Vector3.ONE * d.width

func _highlight() -> void:
	for i in range(screens.size()):
		screen_materials[i].albedo_color = Color("#326b9e") if i == selection else Color("#285e83")
		if i < layer_backgrounds.size():
			layer_backgrounds[i].color = Color("#117a78") if i == selection else Color("#285e83")

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed:
		return
	var panel := screens[selection]
	match event.physical_keycode:
		KEY_1, KEY_2, KEY_3:
			selection = event.physical_keycode - KEY_1
			_highlight()
		KEY_LEFT: panel.position.x -= 0.05
		KEY_RIGHT: panel.position.x += 0.05
		KEY_UP: panel.position.y += 0.05
		KEY_DOWN: panel.position.y -= 0.05
		KEY_PAGEUP: panel.position.z = minf(-0.5, panel.position.z + 0.05)
		KEY_PAGEDOWN: panel.position.z = maxf(-8.0, panel.position.z - 0.05)
		KEY_Q: panel.rotation_degrees.y += 5.0
		KEY_E: panel.rotation_degrees.y -= 5.0
		KEY_EQUAL, KEY_KP_ADD: panel.scale = Vector3.ONE * minf(4.0, panel.scale.x + 0.05)
		KEY_MINUS, KEY_KP_SUBTRACT: panel.scale = Vector3.ONE * maxf(0.35, panel.scale.x - 0.05)
		KEY_S: _save_layout()
		KEY_R: _reset_layout()
		KEY_F: _recenter_workspace()
		_: return
	get_viewport().set_input_as_handled()

func _save_layout() -> void:
	var entries := []
	for panel in screens:
		entries.append({"position": [panel.position.x, panel.position.y, panel.position.z], "yaw": panel.rotation_degrees.y, "width": panel.scale.x})
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(entries))

func _load_layout() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		return
	var entries = JSON.parse_string(file.get_as_text())
	if not entries is Array or entries.size() != screens.size():
		return
	for i in range(screens.size()):
		var d = entries[i]
		if not d is Dictionary or not d.get("position") is Array or d.position.size() != 3:
			continue
		var p: Array = d.position
		if not _numeric(p[0]) or not _numeric(p[1]) or not _numeric(p[2]) or not _numeric(d.get("yaw")) or not _numeric(d.get("width")):
			continue
		screens[i].position = Vector3(clampf(p[0], -10, 10), clampf(p[1], -3, 8), clampf(p[2], -8, -0.5))
		screens[i].rotation_degrees.y = fposmod(d.yaw, 360)
		screens[i].scale = Vector3.ONE * clampf(d.width, 0.35, 4)

func _numeric(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value))
