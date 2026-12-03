extends Node3D

## Main End-Craft bootstrapper connecting VoxelWorld, RTXEnvironment,
## SynthAudio, PlayerController, and GameHUD.

var voxel_world: VoxelWorld
var rtx_env: RTXEnvironment
var synth_audio: SynthAudio
var player: PlayerController
var hud: GameHUD


func _ready() -> void:
	_register_input_actions()

	synth_audio = SynthAudio.new()
	synth_audio.name = "SynthAudio"
	add_child(synth_audio)

	rtx_env = RTXEnvironment.new()
	rtx_env.name = "RTXEnvironment"
	add_child(rtx_env)

	voxel_world = VoxelWorld.new()
	voxel_world.name = "VoxelWorld"
	add_child(voxel_world)

	player = PlayerController.new()
	player.name = "Player"
	add_child(player)

	player.setup_world(voxel_world, synth_audio)

	hud = GameHUD.new()
	hud.name = "GameHUD"
	add_child(hud)
	hud.setup(player, voxel_world, rtx_env)


func _register_input_actions() -> void:
	_ensure_key("move_forward", KEY_W)
	_ensure_key("move_backward", KEY_S)
	_ensure_key("move_left", KEY_A)
	_ensure_key("move_right", KEY_D)
	_ensure_key("jump", KEY_SPACE)
	_ensure_key("sneak", KEY_C)
	_ensure_key("sprint", KEY_SHIFT)
	_ensure_key("toggle_inventory", KEY_E)
	_ensure_key("toggle_pause", KEY_ESCAPE)


func _ensure_key(action_name: String, keycode: Key) -> void:
	if not InputMap.has_action(action_name):
		InputMap.add_action(action_name)
	var ev := InputEventKey.new()
	ev.physical_keycode = keycode
	if not InputMap.action_has_event(action_name, ev):
		InputMap.action_add_event(action_name, ev)
