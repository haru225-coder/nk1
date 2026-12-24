class_name BrokerSlip
extends RefCounted
## 柜上三样。舱里有货占第一席，最便宜的土产占下一席。
## 其余按买价从低到高轮转。本脚本不在解析期写 autoload 名。


static func deal(goods: Array, salt: int, held_id: String) -> PackedStringArray:
	var rows: Array = []
	var seen := {}
	for raw in goods:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw
		var gid := str(row.get("id", ""))
		if gid == "" or seen.has(gid):
			continue
		seen[gid] = true
		rows.append({
			"id": gid,
			"role": str(row.get("role", "")),
			"buy": int(row.get("buy", 0)),
		})
	var seats := PackedStringArray()
	if held_id != "" and seen.has(held_id):
		seats.append(held_id)
	var origins: Array = []
	var rest: Array = []
	for raw_row in rows:
		var item: Dictionary = raw_row
		var item_id := str(item.get("id", ""))
		if item_id in seats:
			continue
		if str(item.get("role", "")) == "origin":
			origins.append(item)
		else:
			rest.append(item)
	origins.sort_custom(_before)
	if not origins.is_empty():
		var top: Dictionary = origins[0]
		var origin_id := str(top.get("id", ""))
		if origin_id != "":
			seats.append(origin_id)
		for extra in origins:
			var extra_row: Dictionary = extra
			var extra_id := str(extra_row.get("id", ""))
			if extra_id != origin_id:
				rest.append(extra_row)
	rest.sort_custom(_before)
	if rest.is_empty():
		return seats
	var start := posmod(salt, rest.size())
	var i := 0
	while seats.size() < 3 and i < rest.size():
		var pick: Dictionary = rest[(start + i) % rest.size()]
		var pick_id := str(pick.get("id", ""))
		if pick_id != "" and pick_id not in seats:
			seats.append(pick_id)
		i += 1
	return seats


static func _before(a: Dictionary, b: Dictionary) -> bool:
	var ba := int(a.get("buy", 0))
	var bb := int(b.get("buy", 0))
	if ba != bb:
		return ba < bb
	return str(a.get("id", "")) < str(b.get("id", ""))


static func _shock_category_of(shock: Dictionary) -> String:
	var cat := str(shock.get("category", ""))
	if cat != "":
		return cat
	var sid := str(shock.get("id", ""))
	if sid.find("sea_ban") >= 0:
		return "sea_ban"
	if sid.find("siege") >= 0:
		return "siege"
	if sid.find("war") >= 0 or sid.find("fallen") >= 0:
		return "war"
	if sid.find("monsoon") >= 0 or sid.find("winter_wind") >= 0 or sid.find("champa") >= 0:
		return "monsoon"
	return "harvest"


static func shock_marker(shock: Dictionary, good_id: String = "") -> String:
	if good_id != "":
		var raw_goods = shock.get("goods", {})
		if typeof(raw_goods) == TYPE_DICTIONARY and (raw_goods as Dictionary).has(good_id):
			var mul := float((raw_goods as Dictionary).get(good_id, 1.0))
			if mul > 1.005:
				return "涨"
			if mul < 0.995:
				return "跌"
			return "平"
	match _shock_category_of(shock):
		"sea_ban":
			return "海禁"
		"siege":
			return "围城"
		"war":
			return "战乱"
		"monsoon":
			return "风信"
		_:
			return "丰歉"


static func shock_markers(shocks: Array) -> PackedStringArray:
	var out := PackedStringArray()
	for raw in shocks:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var mark := shock_marker(raw as Dictionary)
		if mark != "" and mark not in out:
			out.append(mark)
	return out


static func good_marker(good_id: String, shocks: Array) -> String:
	var product := 1.0
	var found := false
	for raw in shocks:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var goods = (raw as Dictionary).get("goods", {})
		if typeof(goods) != TYPE_DICTIONARY or not (goods as Dictionary).has(good_id):
			continue
		product *= float((goods as Dictionary).get(good_id, 1.0))
		found = true
	if not found:
		return ""
	if product > 1.005:
		return "涨"
	if product < 0.995:
		return "跌"
	return "平"


static func route_hint(estimate: Dictionary) -> String:
	if estimate.is_empty() or not bool(estimate.get("ok", false)):
		return ""
	var from_name := str(estimate.get("from_name", estimate.get("from_port", "")))
	var to_name := str(estimate.get("to_name", estimate.get("to_port", "")))
	var good_name := str(estimate.get("good_name", estimate.get("good_id", "")))
	if from_name == "" or to_name == "" or good_name == "":
		return ""
	var qty := maxi(1, int(estimate.get("qty", 1)))
	var unit_profit := int(estimate.get("profit_per_unit", 0))
	var total_profit := int(estimate.get("profit", 0))
	var dir := "持平"
	if unit_profit > 0:
		dir = "每件约赚 %d 钱" % unit_profit
	elif unit_profit < 0:
		dir = "每件约亏 %d 钱" % absi(unit_profit)
	var line := "%s→%s %s×%d：%s，合计%s %d 钱" % [
		from_name, to_name, good_name, qty, dir,
		"盈余" if total_profit >= 0 else "亏",
		absi(total_profit),
	]
	var to_mul := float(estimate.get("to_shock_mul", 1.0))
	var from_mul := float(estimate.get("from_shock_mul", 1.0))
	if to_mul > 1.05:
		line += "（销地看涨）"
	elif to_mul < 0.95:
		line += "（销地价软）"
	if from_mul < 0.95:
		line += "（产地货足）"
	elif from_mul > 1.05:
		line += "（产地价昂）"
	return line


static func route_reference(estimate: Dictionary) -> String:
	return route_hint(estimate)


static func slip_notes(shocks: Array, route_estimate: Dictionary = {}) -> PackedStringArray:
	var out := PackedStringArray()
	for mark in shock_markers(shocks):
		out.append(mark)
	var hint := route_hint(route_estimate)
	if hint != "":
		out.append(hint)
	return out


static func deal_with_hints(goods: Array, salt: int, held_id: String, shocks: Array = [], route_estimate: Dictionary = {}) -> Dictionary:
	return {
		"seats": deal(goods, salt, held_id),
		"markers": shock_markers(shocks),
		"route_hint": route_hint(route_estimate),
	}
