extends RefCounted

# Builds one smooth mesh out of bevelled boxes, lofts, and pipes, so a detailed object costs one draw call.
# Made for surface.gdshader: vertex color is the paint, UV is in meters, and UV2 packs the finish:
# x is metal in steps of 1/20, times 2, plus roughness. y is the dye times 16, plus 0.5, plus glow.
enum Dye { NONE, CLOTH, ACCENT, SKIN, FABRIC, HAIR }

static var _made := {}

# Everything is joined in plain arrays. Reading a mesh back from the GPU for each piece takes far too long.
var _joined := []
var _paint := [Color.WHITE, 0.8, 0.0, 0.0, Dye.NONE]


func _init() -> void:
	_joined.resize(Mesh.ARRAY_MAX)
	_joined[Mesh.ARRAY_VERTEX] = PackedVector3Array()
	_joined[Mesh.ARRAY_NORMAL] = PackedVector3Array()
	_joined[Mesh.ARRAY_COLOR] = PackedColorArray()
	_joined[Mesh.ARRAY_TEX_UV] = PackedVector2Array()
	_joined[Mesh.ARRAY_TEX_UV2] = PackedVector2Array()
	_joined[Mesh.ARRAY_INDEX] = PackedInt32Array()


func paint(color: Color, rough := 0.8, metal := 0.0, glow := 0.0, dye := Dye.NONE) -> void:
	_paint = [color, rough, metal, glow, dye]


func box(size: Vector3, at: Vector3, bevel := 0.01, turn := Basis.IDENTITY) -> void:
	var key := [size, bevel, _paint]
	if not _made.has(key):
		_made[key] = _box(size / 2.0, minf(bevel, size[size.min_axis_index()] * 0.45))
	_join(_made[key], Transform3D(turn, at))


## Rings from bottom to top, each [height, radius x, radius z, center z, center x]. A higher `square` is boxier.
func loft(rings: Array, place := Transform3D.IDENTITY, sides := 14, square := 2.0) -> void:
	var key := [rings, sides, square, _paint]
	if not _made.has(key):
		_made[key] = _loft(rings, sides, square)
	_join(_made[key], place)


func pipe(from: Vector3, to: Vector3, radius: float, end := -1.0, sides := 8) -> void:
	var up := (to - from).normalized()
	var right := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.UP).normalized()
	var tip := radius if end < 0.0 else end
	loft([[0.0, radius, radius], [snappedf(from.distance_to(to), 0.001), tip, tip]], Transform3D(Basis(right, up, right.cross(up)), from), sides)


func ball(radius: Vector3, at: Vector3, sides := 14) -> void:
	var rings := []
	for i in 9:
		var angle := lerpf(-PI / 2.0 + 0.05, PI / 2.0 - 0.05, i / 8.0)
		rings.append([sin(angle) * radius.y, cos(angle) * radius.x, cos(angle) * radius.z])
	loft(rings, Transform3D(Basis.IDENTITY, at), sides)


## A closed tube through rows of points, bottom to top. `colors` paints each point.
func sheet(rows: Array[PackedVector3Array], colors := PackedColorArray()) -> void:
	_join(_sheet(rows, colors), Transform3D.IDENTITY)


func mesh() -> ArrayMesh:
	return _with_tangents().commit()


func arrays() -> Array:
	if _joined[Mesh.ARRAY_VERTEX].is_empty():
		return []
	return _with_tangents().commit_to_arrays()


func _with_tangents() -> SurfaceTool:
	var tool := SurfaceTool.new()
	tool.create_from_arrays(_joined)
	tool.generate_tangents()
	return tool


func _join(piece: Array, place: Transform3D) -> void:
	var base: int = _joined[Mesh.ARRAY_VERTEX].size()
	_joined[Mesh.ARRAY_VERTEX].append_array(place * (piece[Mesh.ARRAY_VERTEX] as PackedVector3Array))
	_joined[Mesh.ARRAY_NORMAL].append_array(Transform3D(place.basis, Vector3.ZERO) * (piece[Mesh.ARRAY_NORMAL] as PackedVector3Array))
	for channel in [Mesh.ARRAY_COLOR, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_TEX_UV2]:
		_joined[channel].append_array(piece[channel])
	var order: PackedInt32Array = piece[Mesh.ARRAY_INDEX].duplicate()
	for i in order.size():
		order[i] += base
	_joined[Mesh.ARRAY_INDEX].append_array(order)


func _box(half: Vector3, bevel: float) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var index := {}
	for axis in 3:
		for side: int in [-1, 1]:
			for u: int in [-1, 1]:
				for v: int in [-1, 1]:
					var signs := Vector3i.ZERO
					signs[axis] = side
					signs[(axis + 1) % 3] = u
					signs[(axis + 2) % 3] = v
					var normal := Vector3.ZERO
					normal[axis] = side
					index[[axis, signs]] = points.size()
					points.append(Vector3(signs) * (half - Vector3.ONE * bevel) + normal * bevel)
					normals.append(normal)
					var point := points[-1]
					uvs.append([Vector2(-side * point.z, -point.y), Vector2(point.x, side * point.z), Vector2(side * point.x, -point.y)][axis])
	var order := PackedInt32Array()
	var quad := func(a: int, b: int, c: int, d: int) -> void:
		for corner: Array in [[a, b, c], [b, d, c]]:
			var facing := (points[corner[1]] - points[corner[0]]).cross(points[corner[2]] - points[corner[0]])
			if facing.dot(normals[a] + normals[d]) > 0.0:
				corner.reverse()
			order.append_array(corner)
	for axis in 3:
		var u := (axis + 1) % 3
		var v := (axis + 2) % 3
		for side: int in [-1, 1]:
			var ids := []
			for a: int in [-1, 1]:
				for b: int in [-1, 1]:
					var signs := Vector3i.ZERO
					signs[axis] = side
					signs[u] = a
					signs[v] = b
					ids.append(index[[axis, signs]])
			quad.call(ids[0], ids[1], ids[2], ids[3])
		if bevel <= 0.0:
			continue
		for a: int in [-1, 1]:
			for b: int in [-1, 1]:
				var low := Vector3i.ZERO
				low[axis] = -1
				low[u] = a
				low[v] = b
				var high := low
				high[axis] = 1
				quad.call(index[[u, low]], index[[u, high]], index[[v, low]], index[[v, high]])
	for x: int in [-1, 1] if bevel > 0.0 else []:
		for y: int in [-1, 1]:
			for z: int in [-1, 1]:
				var signs := Vector3i(x, y, z)
				var corner := [index[[0, signs]], index[[1, signs]], index[[2, signs]]]
				if x * y * z > 0:
					corner.reverse()
				order.append_array(corner)
	return _commit(points, normals, uvs, order)


func _loft(rings: Array, sides: int, square: float) -> Array:
	var rows: Array[PackedVector3Array] = []
	for ring: Array in _smooth(rings) if rings.size() > 4 else rings:
		var center := Vector3(ring[4] if ring.size() > 4 else 0.0, ring[0], ring[3] if ring.size() > 3 else 0.0)
		var row := PackedVector3Array()
		for i in sides:
			var angle := TAU * (i + 0.5) / sides
			var x := signf(cos(angle)) * pow(absf(cos(angle)), 2.0 / square)
			var z := signf(sin(angle)) * pow(absf(sin(angle)), 2.0 / square)
			row.append(center + Vector3(x * ring[1], 0, z * ring[2]))
		rows.append(row)
	return _sheet(rows, PackedColorArray())


# Adds a ring between each pair, on a curve through the neighbors.
func _smooth(rings: Array) -> Array:
	var full := rings.map(func(ring: Array) -> Array: return [ring[0], ring[1], ring[2], ring[3] if ring.size() > 3 else 0.0, ring[4] if ring.size() > 4 else 0.0])
	var made := [full[0]]
	for i in range(1, full.size()):
		var between := []
		for k in 5:
			between.append(cubic_interpolate(full[i - 1][k], full[i][k], full[maxi(i - 2, 0)][k], full[mini(i + 1, full.size() - 1)][k], 0.5))
		made.append(between)
		made.append(full[i])
	return made


func _sheet(rows: Array[PackedVector3Array], colors: PackedColorArray) -> Array:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var order := PackedInt32Array()
	var paints := PackedColorArray()
	var sides := rows[0].size()
	# The first column is repeated at the end, so the texture closes without a smear.
	var high := 0.0
	for r in rows.size():
		var row := rows[r]
		var below := rows[maxi(r - 1, 0)]
		var above := rows[mini(r + 1, rows.size() - 1)]
		if r > 0:
			high += row[0].distance_to(below[0])
		var round_length := 0.0
		for i in sides + 1:
			var at := i % sides
			var left := row[(at + sides - 1) % sides]
			if i > 0:
				round_length += row[at].distance_to(left)
			points.append(row[at])
			normals.append((above[at] - below[at]).cross(row[(at + 1) % sides] - left).normalized())
			uvs.append(Vector2(round_length, -high))
			if not colors.is_empty():
				paints.append(colors[r * sides + at])
			if r < rows.size() - 1 and i < sides:
				var a := r * (sides + 1) + i
				order.append_array([a, a + 1, a + sides + 2, a, a + sides + 2, a + sides + 1])
	for top: bool in [false, true]:
		var edge := rows[-1] if top else rows[0]
		var base := points.size()
		for i in sides:
			points.append(edge[i])
			normals.append(Vector3.UP if top else Vector3.DOWN)
			uvs.append(Vector2(edge[i].x, edge[i].z))
			if not colors.is_empty():
				paints.append(colors[((rows.size() - 1) * sides if top else 0) + i])
		for i in range(1, sides - 1):
			order.append_array([base, base + i, base + i + 1] if top else [base, base + i + 1, base + i])
	return _commit(points, normals, uvs, order, paints)


func _commit(points: PackedVector3Array, normals: PackedVector3Array, uvs: PackedVector2Array, order: PackedInt32Array, colors := PackedColorArray()) -> Array:
	if colors.is_empty():
		colors.resize(points.size())
		colors.fill(_paint[0])
	var finish := PackedVector2Array()
	finish.resize(points.size())
	finish.fill(Vector2(roundf(_paint[2] * 20.0) * 2.0 + clampf(_paint[1], 0.02, 1.0), _paint[4] * 16.0 + 0.5 + _paint[3]))
	var made_of := []
	made_of.resize(Mesh.ARRAY_MAX)
	made_of[Mesh.ARRAY_VERTEX] = points
	made_of[Mesh.ARRAY_NORMAL] = normals
	made_of[Mesh.ARRAY_COLOR] = colors
	made_of[Mesh.ARRAY_TEX_UV] = uvs
	made_of[Mesh.ARRAY_TEX_UV2] = finish
	made_of[Mesh.ARRAY_INDEX] = order
	return made_of
