# CharModTest - Autoload entry point (override.cfg + autoload_prepend)
extends Node

const MOD_DIR = "res://charmodtest/"

const StatsApplier := preload("res://charmodtest/scripts/stats_applier.gd")

var registry: Node
var config: Node


func _init() -> void:
	print("CharModTest: Mod initializing...")


func _ready() -> void:
	registry = Node.new()
	registry.name = "CharacterRegistry"
	registry.set_script(load(MOD_DIR + "scripts/character_registry.gd"))
	add_child(registry)
	registry.scan()

	config = Node.new()
	config.name = "CharacterConfig"
	config.set_script(load(MOD_DIR + "scripts/character_config.gd"))
	add_child(config)
	config.setup(registry)

	var injector := Node.new()
	injector.name = "PickerInjector"
	injector.set_script(load(MOD_DIR + "ui/picker_injector.gd"))
	add_child(injector)
	injector.setup(registry, config)

	var modded_scene: PackedScene = load(MOD_DIR + "player_modded.tscn")
	if modded_scene == null:
		push_error("CharModTest: could not load player_modded.tscn")
		return

	# main.gd assigns Globals.MAIN_NODE in its own _ready, which runs after autoloads.
	while not is_instance_valid(Globals.MAIN_NODE):
		await get_tree().process_frame

	# main.gd instantiates player_scene when it builds a level.
	Globals.MAIN_NODE.player_scene = modded_scene
	print("CharModTest: All systems ready.")


func on_player_ready(player: Node) -> void:
	var id: String = config.get_selected()
	var def: Dictionary = registry.get_character(id)
	StatsApplier.apply(player, def.get("stats", {}))
	player.disabled_abilities = def.get("disable", [])
	_add_abilities(player, def.get("abilities", {}))
	if FileAccess.file_exists(def["dir"] + "model.glb"):
		var gltf = GLTFDocument.new()
		var state = GLTFState.new()
		state.use_named_skin_binds = true
		gltf.append_from_file(def["dir"] + "model.glb", state)
		var dai = gltf.generate_scene(state)
		var skel = player.get_node("%Skin/Armature/Skeleton3D")
		for mesh in skel.get_children():
			if mesh is MeshInstance3D:
				mesh.visible = false
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.8, 0.8, 0.85) # TODO: Daiyousei Textures
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		for mesh in dai.find_children("*", "MeshInstance3D", true, false):
			mesh.reparent(skel, false)
			mesh.skeleton = NodePath("..")
			mesh.material_override = mat
		dai.free()
	var wheel = Globals.GAME_HUD_NODE.get_node("StaminaWheel")
	wheel.texture_progress = load("res://sprites/gameplay_ui/stamina/StaminaWheelFull.png")
	if FileAccess.file_exists(def["dir"] + "stamina_wheel.png"):
		wheel.texture_progress = ImageTexture.create_from_image(Image.load_from_file(def["dir"] + "stamina_wheel.png"))
	var item_mat = load("res://models/src/Items/Item_texshader_Special.tres")
	item_mat.set_shader_parameter("texture_albedo", load("res://models/src/Items/SpecialItem_Texture.png"))
	if FileAccess.file_exists(def["dir"] + "special_item.png"):
		item_mat.set_shader_parameter("texture_albedo", ImageTexture.create_from_image(Image.load_from_file(def["dir"] + "special_item.png")))
	var impostor_mat = load("res://models/src/Items/impostor_draw_special.tres")
	impostor_mat.set_shader_parameter("texture_albedo", load("res://models/src/Items/SpecialImpostor.png"))
	if FileAccess.file_exists(def["dir"] + "special_impostor.png"):
		impostor_mat.set_shader_parameter("texture_albedo", ImageTexture.create_from_image(Image.load_from_file(def["dir"] + "special_impostor.png")))
	print("CharModTest: player ready as %s" % registry.display_name(id))


# Abilities are Nodes parented to the player, so they tick with it and die with it.
func _add_abilities(player: Node, abilities: Dictionary) -> void:
	for name in abilities:
		var path := MOD_DIR + "abilities/%s.gd" % name
		if not FileAccess.file_exists(path):
			push_warning("CharModTest: no ability script at %s" % path)
			continue
		var node := Node.new()
		node.name = str(name)
		node.set_script(load(path))
		player.add_child(node)
		node.setup(player, abilities[name])
		player.mod_abilities.append(node)
