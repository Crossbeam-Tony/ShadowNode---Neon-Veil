extends Node2D
class_name IsoMapWireframeDecor
## Sparse clusters of [IsoWireframeStructure] on grass. Parents to [member scraps_root] (e.g. [code]YSort/ScrapsOverlay[/code]).

const SCRAPS_BUCKET_NAME := "WireframeScraps"

@export var enabled: bool = false
## Max scraps placed (may be lower if the map is tight).
@export var structure_count: int = 36
## How many clusters to seed; centers are forced apart for a sparse look.
@export var cluster_count: int = 10
## Manhattan distance between cluster centers (at least this far apart).
@export var min_center_separation: int = 14
## Scraps are picked within this Manhattan radius of each center (tight clumps).
@export var cluster_radius: int = 2
@export var cluster_size_min: int = 2
@export var cluster_size_max: int = 5


func setup_from_level(_tile_map: TileMap, layer: TileMapLayer, scraps_root: Node2D, gw: int, gh: int, path_lu: Dictionary, build_lu: Dictionary, decor_lu: Dictionary = {}) -> void:
	var legacy: Node = layer.get_node_or_null(SCRAPS_BUCKET_NAME)
	if legacy != null:
		legacy.queue_free()
	var bucket: Node2D = _scraps_bucket(scraps_root)
	for c in bucket.get_children():
		c.queue_free()
	if not enabled or gw < 2 or gh < 2:
		return
	var eligible: Array[Vector2i] = []
	var eligible_lu: Dictionary = {}
	for y in range(gh):
		for x in range(gw):
			var cell := Vector2i(x, y)
			if path_lu.has(cell) or build_lu.has(cell) or decor_lu.has(cell):
				continue
			eligible.append(cell)
			eligible_lu[cell] = true
	if eligible.is_empty():
		return
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	eligible.shuffle()
	var sep: int = maxi(3, min_center_separation)
	sep = mini(sep, (gw + gh) / 2 + 2)
	var want_clusters: int = clampi(cluster_count, 1, maxi(4, eligible.size() / maxi(1, cluster_size_min)))
	var centers: Array[Vector2i] = []
	var center_attempts: int = 0
	var max_center_attempts: int = maxi(eligible.size() * 6, want_clusters * 80)
	while centers.size() < want_clusters and center_attempts < max_center_attempts:
		center_attempts += 1
		var cand: Vector2i = eligible[rng.randi_range(0, eligible.size() - 1)]
		if not eligible_lu.has(cand):
			continue
		var ok: bool = true
		for ec: Vector2i in centers:
			if absi(cand.x - ec.x) + absi(cand.y - ec.y) < sep:
				ok = false
				break
		if ok:
			centers.append(cand)
	var placed: Dictionary = {}
	var total_cap: int = mini(structure_count, eligible.size())
	var sz_min: int = maxi(1, mini(cluster_size_min, cluster_size_max))
	var sz_max: int = maxi(sz_min, maxi(cluster_size_min, cluster_size_max))
	for center: Vector2i in centers:
		if placed.size() >= total_cap:
			break
		var pool: Array[Vector2i] = _cells_in_manhattan_ring(eligible_lu, center, cluster_radius)
		if pool.is_empty():
			continue
		pool.shuffle()
		var take: int = rng.randi_range(sz_min, sz_max)
		take = mini(take, total_cap - placed.size())
		var added: int = 0
		for c: Vector2i in pool:
			if added >= take:
				break
			if placed.has(c):
				continue
			placed[c] = true
			added += 1
	for cell_key in placed:
		var cell: Vector2i = cell_key as Vector2i
		var scrap := IsoDestructibleScrap.new()
		var seed: int = int(abs(int(hash(Vector3(cell.x, cell.y, float(gw ^ gh))))))
		if seed == 0:
			seed = 1
		scrap.set_scrap_seed(seed)
		bucket.add_child(scrap)
		scrap.global_position = layer.to_global(layer.map_to_local(cell))
		scrap.y_sort_enabled = true


func _cells_in_manhattan_ring(eligible_lu: Dictionary, center: Vector2i, rad: int) -> Array[Vector2i]:
	var r: int = maxi(0, rad)
	var out: Array[Vector2i] = []
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if absi(dx) + absi(dy) > r:
				continue
			var c := Vector2i(center.x + dx, center.y + dy)
			if eligible_lu.has(c):
				out.append(c)
	return out


func _scraps_bucket(root: Node2D) -> Node2D:
	var b: Node = root.get_node_or_null(SCRAPS_BUCKET_NAME)
	if b is Node2D:
		return b as Node2D
	var bucket := Node2D.new()
	bucket.name = SCRAPS_BUCKET_NAME
	bucket.y_sort_enabled = true
	root.add_child(bucket)
	return bucket
