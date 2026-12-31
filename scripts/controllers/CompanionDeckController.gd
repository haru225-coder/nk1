extends RefCounted
## 从 Main.gd 原样搬出（lane wp-s6）：伙伴舱单浮页控制器。

const _COMPANION_DECK := preload("res://scripts/ui/CompanionDeckPage.gd")


static func _open_companion_deck(main: Control, focus_id := "") -> void:
	main._close_companion_preview()
	main._close_ledger()
	main._dismiss_banner()
	main._close_chars_wire()
	main._close_vision_stage()
	if is_instance_valid(main._codex) and not bool(main._codex.get("_closing")):
		main._codex.call("close_codex")
	if is_instance_valid(main._companion_deck) and not bool(main._companion_deck.get("_closing")):
		main._companion_deck.call("refresh")
		return
	var ov: Control = _COMPANION_DECK.new()
	main.add_child(ov)
	ov.call("open_page", focus_id)
	main._companion_deck = ov
	ov.connect("formation_changed", func(_ids: Array) -> void:
		if is_instance_valid(main):
			main.update_status_panel()
	)
	ov.tree_exited.connect(func() -> void:
		if main._companion_deck == ov:
			main._companion_deck = null
	)


static func _close_companion_deck(main: Control) -> void:
	if is_instance_valid(main._companion_deck) and not bool(main._companion_deck.get("_closing")):
		main._companion_deck.call("close_overlay")
