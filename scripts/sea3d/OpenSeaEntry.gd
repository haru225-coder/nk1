class_name OpenSeaEntry
extends RefCounted
## 主流程直入 3D 开放海疆（OpenSea3D.tscn）的出港门槛与验引放行入口。
## 复刻 PortSessionController.on_set_sail 的全部门槛口径，不修改原拆出件。


static func check_depart_gate(main: Control) -> Dictionary:
	if GameState.is_ended():
		main.log_msg("【此局已终】%s。船不再出港了。" % GameState.ended)
		return {"ok": false, "reason": "ended", "short": "此局已终，不再出港。"}
	if not Fleet.can_sail():
		var bad: Array = Fleet.crew_shortfall()
		if bad.is_empty():
			main.log_msg("【无法出海】水手不足，船开不动。先去船屋雇人。")
		else:
			var parts := PackedStringArray()
			for b in bad:
				parts.append("%s　水手 %d / %d" % [b["name"], b["crew"], b["crew_min"]])
			main.log_msg("【无法出海】水手不足　%s。先去船屋雇人。" % "、".join(parts))
		main.update_status_panel()
		return {"ok": false, "reason": "crew", "short": "水手不足，先去船屋雇人。"}
	if Fleet.supply_days() < 2:
		main.log_msg("【补给不足】水粮撑不过两日，此时出海是拿全船人的命赌。")
		main.update_status_panel()
		return {"ok": false, "reason": "supply", "short": "水粮撑不过两日，先补给再启航。"}
	return {"ok": true, "reason": "", "short": ""}


static func depart_to_open_sea(main: Control, allow_scene_change: bool = true) -> Dictionary:
	var gate: Dictionary = check_depart_gate(main)
	if not bool(gate.get("ok", false)):
		return gate
	var res: Dictionary = GameState.depart_inspection()
	var msg: String = str(res.get("msg", ""))
	main.log_msg(msg)
	main.update_status_panel()
	if not bool(res.get("passed", false)):
		return {"ok": false, "reason": "inspection", "short": "市舶抽解未清，暂不能出港。", "msg": msg}
	GameManager.depart_permit = GameState.has_customs_permit
	GameState.consume_permit()
	GameManager.depart_note = msg
	main._CINE.note_departure(GameState.last_port, Calendar.absolute_day())
	Fleet.at_sea = true
	if allow_scene_change:
		main.get_tree().change_scene_to_file("res://scenes/OpenSea3D.tscn")
	return {"ok": true, "reason": "", "msg": msg}
