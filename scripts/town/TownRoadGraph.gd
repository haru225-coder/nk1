class_name TownRoadGraph
extends RefCounted
## 城镇鸟瞰坊市无向路网：邻接表、字典序确定性 BFS 与折点路径拼接。
## 零 autoload 依赖，可在无头探针与主工程之间直接复用。

const _DEDUP_EPS := 0.0001

var _nodes: Dictionary = {} # id: String -> Vector2
var _adj: Dictionary = {} # id: String -> PackedStringArray (sorted)
var _edge_waypoints: Dictionary = {} # "a|b" (a < b) -> PackedVector2Array


static func _edge_key(a: String, b: String) -> String:
	return "%s|%s" % [a, b] if a < b else "%s|%s" % [b, a]


static func _to_vec2(raw: Variant) -> Vector2:
	if raw is Vector2:
		return raw
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO


static func build(map_data: Dictionary):
	var g = new()
	g.load_from_dict(map_data)
	return g


func load_from_dict(map_data: Dictionary) -> void:
	_nodes.clear()
	_adj.clear()
	_edge_waypoints.clear()
	var adj_lists: Dictionary = {}

	var landmarks: Variant = map_data.get("landmarks", [])
	if landmarks is Array:
		for item in landmarks:
			if not (item is Dictionary):
				continue
			var lm_id := str(item.get("id", "")).strip_edges()
			if lm_id.is_empty():
				push_warning("TownRoadGraph: 忽略空地标 id")
				continue
			if _nodes.has(lm_id):
				push_warning("TownRoadGraph: 重复地标 id '%s'，保留首条" % lm_id)
				continue
			_nodes[lm_id] = _to_vec2(item.get("pos", [0.0, 0.0]))
			adj_lists[lm_id] = []

	var roads: Variant = map_data.get("roads", [])
	if roads is Array:
		for edge in roads:
			if not (edge is Dictionary):
				continue
			var u := str(edge.get("from", "")).strip_edges()
			var v := str(edge.get("to", "")).strip_edges()
			if u.is_empty() or v.is_empty():
				push_warning("TownRoadGraph: 忽略端点为空的边")
				continue
			if u == v:
				push_warning("TownRoadGraph: 忽略自环边 '%s'" % u)
				continue
			if not _nodes.has(u) or not _nodes.has(v):
				push_warning("TownRoadGraph: 忽略悬空边 '%s' <-> '%s'" % [u, v])
				continue
			var key := _edge_key(u, v)
			if _edge_waypoints.has(key):
				push_warning("TownRoadGraph: 忽略重复无向边 '%s' <-> '%s'" % [u, v])
				continue
			var wps := PackedVector2Array()
			var raw_wps: Variant = edge.get("waypoints", [])
			if raw_wps is Array:
				for p in raw_wps:
					if p is Array and p.size() >= 2:
						wps.append(Vector2(float(p[0]), float(p[1])))
					elif p is Vector2:
						wps.append(p)
			# 统一按字典序小端点 -> 大端点存储，反向遍历时倒序取出。
			if u > v:
				wps.reverse()
			_edge_waypoints[key] = wps
			(adj_lists[u] as Array).append(v)
			(adj_lists[v] as Array).append(u)

	for lm_id in adj_lists.keys():
		var arr: Array = adj_lists[lm_id]
		arr.sort()
		var packed := PackedStringArray()
		for nb in arr:
			packed.append(str(nb))
		_adj[lm_id] = packed


func has_node(id: String) -> bool:
	return _nodes.has(id)


func node_ids() -> PackedStringArray:
	var keys: Array = _nodes.keys()
	keys.sort()
	var out := PackedStringArray()
	for k in keys:
		out.append(str(k))
	return out


func node_pos(id: String) -> Vector2:
	return _nodes.get(id, Vector2.ZERO)


func neighbors(id: String) -> PackedStringArray:
	if not _adj.has(id):
		return PackedStringArray()
	return _adj[id]


func edge_waypoints(from_id: String, to_id: String) -> PackedVector2Array:
	if from_id == to_id:
		return PackedVector2Array()
	var key := _edge_key(from_id, to_id)
	if not _edge_waypoints.has(key):
		return PackedVector2Array()
	var stored: PackedVector2Array = _edge_waypoints[key]
	var out := PackedVector2Array(stored)
	if from_id > to_id:
		out.reverse()
	return out


func find_node_path(from_id: String, to_id: String) -> PackedStringArray:
	if not _nodes.has(from_id) or not _nodes.has(to_id):
		return PackedStringArray()
	if from_id == to_id:
		return PackedStringArray([from_id])

	var visited: Dictionary = {from_id: true}
	var parent: Dictionary = {}
	var queue: Array[String] = [from_id]
	var head := 0
	var found := false

	while head < queue.size():
		var cur := queue[head]
		head += 1
		var nbs: PackedStringArray = _adj.get(cur, PackedStringArray())
		for nb in nbs:
			if visited.has(nb):
				continue
			visited[nb] = true
			parent[nb] = cur
			if nb == to_id:
				found = true
				break
			queue.append(nb)
		if found:
			break

	if not found:
		return PackedStringArray()

	var rev: Array[String] = []
	var step := to_id
	rev.append(step)
	while step != from_id:
		step = str(parent[step])
		rev.append(step)
	rev.reverse()

	var out := PackedStringArray()
	for node_id in rev:
		out.append(node_id)
	return out


func _append_unique(poly: PackedVector2Array, pt: Vector2) -> void:
	if poly.is_empty() or poly[poly.size() - 1].distance_to(pt) >= _DEDUP_EPS:
		poly.append(pt)


func find_polyline(from_id: String, to_id: String) -> PackedVector2Array:
	if not _nodes.has(from_id) or not _nodes.has(to_id):
		push_warning("TownRoadGraph: 折线查询含未知地标 '%s' -> '%s'" % [from_id, to_id])
		return PackedVector2Array()
	if from_id == to_id:
		return PackedVector2Array([node_pos(from_id)])

	var node_path := find_node_path(from_id, to_id)
	if node_path.is_empty():
		push_warning("TownRoadGraph: 路网断开 '%s' -> '%s'，降级为两点直线" % [from_id, to_id])
		var fallback := PackedVector2Array()
		_append_unique(fallback, node_pos(from_id))
		_append_unique(fallback, node_pos(to_id))
		return fallback

	var poly := PackedVector2Array()
	_append_unique(poly, node_pos(node_path[0]))
	for i in range(node_path.size() - 1):
		var u := node_path[i]
		var v := node_path[i + 1]
		var wps := edge_waypoints(u, v)
		for wp in wps:
			_append_unique(poly, wp)
		_append_unique(poly, node_pos(v))
	return poly


func reachable_from(start_id: String) -> PackedStringArray:
	if not _nodes.has(start_id):
		return PackedStringArray()
	var visited: Dictionary = {start_id: true}
	var queue: Array[String] = [start_id]
	var head := 0
	while head < queue.size():
		var cur := queue[head]
		head += 1
		var nbs: PackedStringArray = _adj.get(cur, PackedStringArray())
		for nb in nbs:
			if visited.has(nb):
				continue
			visited[nb] = true
			queue.append(nb)
	var keys: Array = visited.keys()
	keys.sort()
	var out := PackedStringArray()
	for k in keys:
		out.append(str(k))
	return out


func is_graph_connected() -> bool:
	if _nodes.size() <= 1:
		return true
	var ids := node_ids()
	return reachable_from(ids[0]).size() == _nodes.size()
