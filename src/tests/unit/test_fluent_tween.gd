extends GutTest

## Unit tests for FluentTween (fade, scale, translate, rotate, sequence,
## parallel + on_complete ordering, delay, transition, and freed-target safety).


func test_fade_in_and_out() -> void:
	var ctrl: Control = Control.new()
	add_child_autofree(ctrl)

	var ft_in: FluentTween = FluentTween.new(ctrl)
	var tw_in: Tween = ft_in.sequence([
		ft_in.fade(ctrl, true, 0.25, 0.04),
	]).play()
	assert_not_null(tw_in)
	assert_almost_eq(ctrl.modulate.a, 0.25, 0.01, "Fade-in should initialize alpha from 'from'.")
	assert_true(await wait_for_signal(tw_in.finished, 1.0), "Fade-in tween should finish.")
	assert_almost_eq(ctrl.modulate.a, 1.0, 0.01, "Fade-in should reach alpha 1.0.")

	var ft_out: FluentTween = FluentTween.new(ctrl)
	var tw_out: Tween = ft_out.sequence([
		ft_out.fade(ctrl, false, null, 0.04),
	]).play()
	assert_true(await wait_for_signal(tw_out.finished, 1.0), "Fade-out tween should finish.")
	assert_almost_eq(ctrl.modulate.a, 0.0, 0.01, "Fade-out should reach alpha 0.0.")


func test_scale_in_and_out_centers_pivot() -> void:
	var ctrl: Control = Control.new()
	ctrl.size = Vector2(120.0, 60.0)
	add_child_autofree(ctrl)

	var ft_in: FluentTween = FluentTween.new(ctrl)
	var tw_in: Tween = ft_in.sequence([
		ft_in.scale(ctrl, true, Vector2(0.5, 0.5), Vector2(1.0, 1.0), 0.04),
	]).play()
	assert_eq(ctrl.pivot_offset, Vector2(60.0, 30.0))
	assert_almost_eq(ctrl.scale.x, 0.5, 0.01)
	assert_true(await wait_for_signal(tw_in.finished, 1.0))
	assert_eq(ctrl.scale, Vector2.ONE)

	var ft_out: FluentTween = FluentTween.new(ctrl)
	var tw_out: Tween = ft_out.sequence([
		ft_out.scale(ctrl, false, null, Vector2(0.25, 0.25), 0.04),
	]).play()
	assert_true(await wait_for_signal(tw_out.finished, 1.0))
	assert_almost_eq(ctrl.scale.x, 0.25, 0.01)
	assert_almost_eq(ctrl.scale.y, 0.25, 0.01)


func test_translate_in_and_out_uses_offset_transform() -> void:
	var ctrl: Control = Control.new()
	ctrl.offset_transform_position = Vector2(10.0, 20.0)
	add_child_autofree(ctrl)

	var ft_in: FluentTween = FluentTween.new(ctrl)
	var tw_in: Tween = ft_in.sequence([
		ft_in.translate(ctrl, true, null, null, 0.04),
	]).play()
	assert_true(ctrl.offset_transform_enabled)
	assert_eq(ctrl.offset_transform_position, Vector2(10.0, 50.0))
	assert_true(await wait_for_signal(tw_in.finished, 1.0))
	assert_eq(ctrl.offset_transform_position, Vector2(10.0, 20.0))

	var ft_out: FluentTween = FluentTween.new(ctrl)
	var tw_out: Tween = ft_out.sequence([
		ft_out.translate(ctrl, false, null, Vector2(0.0, 40.0), 0.04),
	]).play()
	assert_true(await wait_for_signal(tw_out.finished, 1.0))
	assert_eq(ctrl.offset_transform_position, Vector2(0.0, 40.0))


func test_rotate_sets_pivot_and_degrees() -> void:
	var ctrl: Control = Control.new()
	ctrl.size = Vector2(80.0, 40.0)
	add_child_autofree(ctrl)

	var ft: FluentTween = FluentTween.new(ctrl)
	var tw: Tween = ft.sequence([
		ft.rotate(ctrl, -15.0, 30.0, 0.04),
	]).play()
	assert_eq(ctrl.pivot_offset, Vector2(40.0, 20.0))
	assert_almost_eq(ctrl.rotation_degrees, -15.0, 0.01)
	assert_true(await wait_for_signal(tw.finished, 1.0))
	assert_almost_eq(ctrl.rotation_degrees, 30.0, 0.01)


func test_parallel_and_on_complete_ordering() -> void:
	var host: Control = Control.new()
	var ctrl_a: Control = Control.new()
	var ctrl_b: Control = Control.new()
	host.add_child(ctrl_a)
	host.add_child(ctrl_b)
	add_child_autofree(host)

	var log: Array[String] = []
	var completed_state: Dictionary = {"a_alpha": -1.0, "b_scale": Vector2.ZERO}

	var ft: FluentTween = FluentTween.new(host).transition(Tween.TRANS_BACK)
	var tw: Tween = ft.sequence([
		ft.delay(0.02),
		ft.create_action(func() -> void: log.append("start")),
		ft.create_parallel_action([
			ft.fade(ctrl_a, true, 0.0, 0.03),
			ft.scale(ctrl_b, true, Vector2(0.2, 0.2), Vector2.ONE, 0.08),
		]),
	]).parallel([
		ft.fade(ctrl_a, false, null, 0.03),
		ft.scale(ctrl_b, false, Vector2.ONE, Vector2(0.5, 0.5), 0.06),
	]).on_complete(func() -> void:
		completed_state["a_alpha"] = ctrl_a.modulate.a
		completed_state["b_scale"] = ctrl_b.scale
		log.append("complete")
	).play()

	assert_true(await wait_for_signal(tw.finished, 1.0))
	assert_eq(log, ["start", "complete"])
	assert_almost_eq(float(completed_state["a_alpha"]), 0.0, 0.01, "on_complete must run after fade finishes.")
	assert_almost_eq((completed_state["b_scale"] as Vector2).x, 0.5, 0.01, "on_complete must run after parallel scale finishes.")


func test_freed_control_mid_tween_and_null_target_guard() -> void:
	var host: Node = Node.new()
	var ephemeral: Control = Control.new()
	host.add_child(ephemeral)
	add_child_autofree(host)

	var ft: FluentTween = FluentTween.new(host)
	var tw: Tween = ft.parallel([
		ft.fade(ephemeral, true, 0.0, 0.06),
		ft.scale(ephemeral, true, Vector2(0.5, 0.5), Vector2.ONE, 0.06),
		ft.translate(ephemeral, true, Vector2(0.0, 12.0), Vector2.ZERO, 0.06),
		ft.rotate(ephemeral, 0.0, 20.0, 0.06),
	]).play()

	ephemeral.free()
	assert_true(await wait_for_signal(tw.finished, 1.0), "Tween on freed child control should finish cleanly without errors.")

	var null_tw: Tween = FluentTween.new(null).play()
	assert_null(null_tw)
	assert_push_error("target node is null")
