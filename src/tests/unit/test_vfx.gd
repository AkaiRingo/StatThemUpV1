extends GutTest

## Unit tests for VfxSheetLoader, VfxDefinition, VfxPlayer, and main.tscn VFX buttons.

const TEST_ACT_JSON: String = "user://test_pixelfx_act.json"


func before_each() -> void:
	VfxSheetLoader.clear_cache()
	if FileAccess.file_exists(TEST_ACT_JSON):
		DirAccess.remove_absolute(TEST_ACT_JSON)


func after_each() -> void:
	VfxSheetLoader.clear_cache()
	if FileAccess.file_exists(TEST_ACT_JSON):
		DirAccess.remove_absolute(TEST_ACT_JSON)


func test_load_example_vfx_definitions() -> void:
	var burst_a: VfxDefinition = VfxSheetLoader.load_by_name("spark_burst")
	var burst_b: VfxDefinition = VfxSheetLoader.load_by_name("spark_burst")
	assert_not_null(burst_a, "spark_burst should load from res://assets/vfx/spark_burst.json.")
	assert_same(burst_a, burst_b, "Repeated load_by_name should reuse cache.")
	assert_eq(burst_a.id, "custom/spark-burst")
	assert_eq(burst_a.effect_name, "spark_burst")
	assert_false(burst_a.loop)
	assert_almost_eq(burst_a.fps, 24.0, 0.01)
	assert_eq(burst_a.frame_size, Vector2i(64, 64))
	assert_eq(burst_a.pivot, Vector2(32.0, 36.0))
	assert_gt(burst_a.frame_count, 1)
	assert_true(burst_a.sprite_frames.get_frame_texture(burst_a.animation_name, 0) is AtlasTexture)

	var ring: VfxDefinition = VfxSheetLoader.load_by_name("pulse_ring")
	assert_not_null(ring, "pulse_ring should load from res://assets/vfx/pulse_ring.json.")
	assert_eq(ring.id, "custom/pulse-ring")
	assert_true(ring.loop)
	assert_eq(ring.frame_size, Vector2i(64, 64))
	assert_eq(ring.pivot, Vector2(32.0, 42.0))
	assert_eq(ring.frame_count, 24)


func test_pivot_offset_math_normal_and_flipped() -> void:
	var def: VfxDefinition = VfxDefinition.new()
	def.frame_size = Vector2i(64, 64)
	def.pivot = Vector2(20.0, 40.0)

	assert_eq(def.get_sprite_offset(false), Vector2(12.0, -8.0))
	assert_eq(def.get_sprite_offset(true), Vector2(-12.0, -8.0))

	var burst: VfxDefinition = VfxSheetLoader.load_by_name("spark_burst")
	assert_eq(burst.get_sprite_offset(false), Vector2(0.0, -4.0))


func test_vfx_player_one_shot_emits_finished_and_auto_frees() -> void:
	var stage: Node2D = Node2D.new()
	add_child_autofree(stage)

	var player: VfxPlayer = VfxPlayer.spawn_at(stage, "spark_burst", Vector2(100.0, 120.0))
	assert_not_null(player)
	var finished_names: Array[String] = []
	player.vfx_finished.connect(func(effect_name: String) -> void: finished_names.append(effect_name))
	assert_true(player.is_playing())
	assert_eq(player.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST)
	assert_eq(player.offset, Vector2(0.0, -4.0))

	assert_true(await wait_for_signal(player.vfx_finished, 2.5), "One-shot VFX should emit vfx_finished.")
	await get_tree().process_frame
	assert_eq(finished_names, ["spark_burst"])
	assert_false(is_instance_valid(player), "auto_free one-shot VfxPlayer should free itself on finish.")
	assert_eq(stage.get_child_count(), 0)


func test_vfx_player_loop_and_additive_material() -> void:
	var stage: Node2D = Node2D.new()
	add_child_autofree(stage)

	var player: VfxPlayer = VfxPlayer.spawn_at(
		stage,
		"pulse_ring",
		Vector2(50.0, 60.0),
		Vector2(2.0, 2.0),
		true,
		true
	)
	assert_not_null(player)
	assert_false(player.auto_free, "Looping VFX should not auto_free.")
	assert_true(player.flip_h)
	assert_true(player.is_playing())
	assert_true(player.material is CanvasItemMaterial)
	assert_eq((player.material as CanvasItemMaterial).blend_mode, CanvasItemMaterial.BLEND_MODE_ADD)

	player.stop_effect()
	assert_false(player.is_playing())


func test_vfx_player_act_hit_timers_from_json() -> void:
	var tex: Texture2D = load("res://assets/vfx/spark_burst.png") as Texture2D
	assert_not_null(tex)

	var payload: Dictionary = {
		"frames": [
			{
				"filename": "act-test 0",
				"frame": {"x": 0, "y": 0, "w": 64, "h": 64},
				"duration": 150,
			},
			{
				"filename": "act-test 1",
				"frame": {"x": 64, "y": 0, "w": 64, "h": 64},
				"duration": 150,
			},
		],
		"meta": {
			"image": "spark_burst.png",
			"frameTags": [{"name": "act-test"}],
			"pixelfx": {
				"id": "custom/act-test",
				"fps": 24,
				"loop": false,
				"frameSize": [64, 64],
				"pivot": [32, 36],
				"act": {
					"hits": [
						{"t": 0.03, "freeze": 0.09},
					],
				},
			},
		},
	}
	var file: FileAccess = FileAccess.open(TEST_ACT_JSON, FileAccess.WRITE)
	assert_not_null(file)
	file.store_string(JSON.stringify(payload))
	file.close()

	var def: VfxDefinition = VfxSheetLoader.load_from_json(TEST_ACT_JSON, tex, false)
	assert_not_null(def)
	assert_eq(def.hit_times.size(), 1)
	assert_almost_eq(def.freeze_times[0], 0.09, 0.001)

	var player: VfxPlayer = VfxPlayer.new()
	add_child_autofree(player)
	var hits: Array[Array] = []
	player.hit_triggered.connect(func(hit_idx: int, freeze_sec: float) -> void: hits.append([hit_idx, freeze_sec]))
	assert_true(player.play_definition(def, false))
	assert_true(await wait_for_signal(player.hit_triggered, 1.0), "hit_triggered should fire at act hit timestamp.")
	assert_eq(hits.size(), 1)
	assert_eq(int(hits[0][0]), 0)
	assert_almost_eq(float(hits[0][1]), 0.09, 0.0001)


func test_main_scene_vfx_buttons_spawn_and_toggle() -> void:
	var main_packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	var main_inst: Control = main_packed.instantiate() as Control
	add_child_autofree(main_inst)

	var stage: Node2D = main_inst.get_node("%VfxStage") as Node2D
	var burst_btn: Button = main_inst.get_node("%PlayBurstVfxButton") as Button
	var toggle_btn: Button = main_inst.get_node("%ToggleLoopVfxButton") as Button
	assert_not_null(stage)
	assert_not_null(burst_btn)
	assert_not_null(toggle_btn)

	burst_btn.pressed.emit()
	assert_eq(stage.get_child_count(), 1, "PlayBurstVfxButton should spawn spark_burst on VfxStage.")

	toggle_btn.pressed.emit()
	assert_eq(stage.get_child_count(), 2, "First ToggleLoopVfxButton press should spawn pulse_ring.")

	toggle_btn.pressed.emit()
	await get_tree().process_frame
	assert_eq(stage.get_child_count(), 1, "Second ToggleLoopVfxButton press should stop and free pulse_ring.")


func test_vfx_player_speed_scale_modulate_and_rotation() -> void:
	var stage: Node2D = Node2D.new()
	add_child_autofree(stage)

	var tint: Color = Color(0.45, 0.95, 0.50, 1.0)
	var player: VfxPlayer = VfxPlayer.spawn_at(
		stage,
		"vfx_proj_arrow",
		Vector2(40.0, 50.0),
		Vector2(1.5, 1.5),
		false,
		false,
		VfxSheetLoader.DEFAULT_VFX_DIR,
		2.0,
		tint,
		0.75
	)
	assert_not_null(player)
	assert_almost_eq(player.speed_scale, 2.0, 0.01)
	assert_eq(player.modulate, tint)
	assert_almost_eq(player.rotation, 0.75, 0.001)
	player.set_playback_speed(1.5)
	assert_almost_eq(player.speed_scale, 1.5, 0.01)
	player.stop_effect()

	# Act hit timer scales inversely with speed_scale
	var tex: Texture2D = load("res://assets/vfx/spark_burst.png") as Texture2D
	assert_not_null(tex)
	var payload: Dictionary = {
		"frames": [
			{"filename": "spd 0", "frame": {"x": 0, "y": 0, "w": 64, "h": 64}, "duration": 200},
			{"filename": "spd 1", "frame": {"x": 64, "y": 0, "w": 64, "h": 64}, "duration": 200},
		],
		"meta": {
			"image": "spark_burst.png",
			"frameTags": [{"name": "spd"}],
			"pixelfx": {
				"id": "custom/spd-test",
				"fps": 24,
				"loop": false,
				"frameSize": [64, 64],
				"pivot": [32, 36],
				"act": {"hits": [{"t": 0.24, "freeze": 0.0}]},
			},
		},
	}
	var file: FileAccess = FileAccess.open(TEST_ACT_JSON, FileAccess.WRITE)
	assert_not_null(file)
	file.store_string(JSON.stringify(payload))
	file.close()

	var def: VfxDefinition = VfxSheetLoader.load_from_json(TEST_ACT_JSON, tex, false)
	var fast_player: VfxPlayer = VfxPlayer.new()
	add_child_autofree(fast_player)
	assert_true(fast_player.play_definition(def, false, false, false, 3.0, Color.WHITE))
	assert_true(await wait_for_signal(fast_player.hit_triggered, 0.18), "Hit timer at 3x speed (0.08s) should fire well before unscaled 0.24s.")


func test_combat_and_status_pixelfx_sheets_load_cleanly() -> void:
	var one_shot_names: Array[String] = [
		"vfx_melee_slash",
		"vfx_shield_bash",
		"vfx_guard_strike",
		"vfx_iron_bastion",
		"vfx_melee_cleave",
		"vfx_impact_hit",
		"vfx_impact_crit",
		"vfx_impact_block",
		"vfx_holy_heal",
		"vfx_wind_stride",
		"vfx_radiant_aegis",
		"vfx_heal_aoe",
		"vfx_frost_nova",
		"vfx_arcane_burst",
		"vfx_poison_splash",
		"vfx_slime_purple_splash",
		"vfx_fire_burst",
		"vfx_boss_cataclysm",
		"vfx_boss_slime_slam",
	]
	for effect_name: String in one_shot_names:
		var def: VfxDefinition = VfxSheetLoader.load_by_name(effect_name)
		assert_not_null(def, "Expected combat VFX '%s' to load." % effect_name)
		if def != null:
			assert_false(def.loop, "One-shot VFX '%s' should not loop." % effect_name)
			assert_gt(def.frame_count, 0)
			assert_true(def.sprite_frames.get_frame_texture(def.animation_name, 0) is AtlasTexture)

	var loop_names: Array[String] = [
		"vfx_proj_arrow",
		"vfx_proj_pierce",
		"vfx_proj_venom_arrow",
		"vfx_proj_fireball",
		"vfx_proj_poison",
		"vfx_proj_slime_purple",
		"vfx_proj_arcane",
		"vfx_proj_holy",
		"vfx_status_stunned",
		"vfx_status_shield",
		"vfx_status_burn",
		"vfx_status_poison",
		"vfx_status_haste",
		"vfx_status_slow",
		"vfx_status_regen",
		"vfx_status_taunt",
		"vfx_status_buff",
		"vfx_status_debuff",
	]
	for effect_name: String in loop_names:
		var def: VfxDefinition = VfxSheetLoader.load_by_name(effect_name)
		assert_not_null(def, "Expected looping VFX '%s' to load." % effect_name)
		if def != null:
			assert_true(def.loop, "Projectile/status VFX '%s' should loop." % effect_name)
			assert_gt(def.frame_count, 0)
			assert_true(def.sprite_frames.get_frame_texture(def.animation_name, 0) is AtlasTexture)
			if effect_name.begins_with("vfx_status_"):
				assert_eq(def.frame_size, Vector2i(64, 72), "Status VFX '%s' should match 64x72 chibi overlay size." % effect_name)
				assert_eq(def.pivot, Vector2(32.0, 62.0), "Status VFX '%s' should pivot at feet (32, 62)." % effect_name)
