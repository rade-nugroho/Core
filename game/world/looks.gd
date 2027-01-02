extends RefCounted

# Materials and generated textures for everything that Shape builds.
static var _maps := {}
static var _person := {}


## The shared material for a part of a person: "skin", "eye", "teeth", "hair", "fringe", or "cloth".
static func person(part: String) -> Material:
	if not _person.has(part):
		_person[part] = _make_person(part)
	return _person[part]


static func _make_person(part: String) -> ShaderMaterial:
	surface(0.0)
	var material := ShaderMaterial.new()
	material.shader = load("res://actors/%s.gdshader" % {"fringe": "hair", "teeth": "skin"}.get(part, part))
	material.set_shader_parameter("wear", _maps["wear"])
	material.set_shader_parameter("grit", _maps["grit"])
	if part == "fringe":
		material.set_shader_parameter("solid", 1.0)
	elif part == "cloth":
		material.set_shader_parameter("fabrics", _fabrics())
	return material


static func _fabrics() -> Texture2DArray:
	var sheet: Image = load("res://textures/fabrics.png").get_image()
	if sheet.is_compressed():
		sheet.decompress()
	var slices: Array[Image] = []
	for i in sheet.get_height() / sheet.get_width():
		var slice := sheet.get_region(Rect2i(0, i * sheet.get_width(), sheet.get_width(), sheet.get_width()))
		slice.clear_mipmaps()
		slice.generate_mipmaps()
		slices.append(slice)
	var made := Texture2DArray.new()
	made.create_from_images(slices)
	return made


static func surface(wetness: float) -> ShaderMaterial:
	if not _maps.has("weave"):
		_maps.merge({"weave": _weave(), "grit": _noise(0.05, 3.0), "wear": _noise(0.018, 0.0)})
	var material := ShaderMaterial.new()
	material.shader = preload("res://world/surface.gdshader")
	material.set_shader_parameter("wetness", wetness)
	for map: String in ["weave", "grit", "wear"]:
		material.set_shader_parameter(map, _maps[map])
	return material


## One value per grid cell, smoothed between cells. Used by the street and the facades.
static func cloud() -> ImageTexture:
	if not _maps.has("cloud"):
		var image := Image.create(256, 256, false, Image.FORMAT_L8)
		var values := PackedFloat32Array()
		var dice := RandomNumberGenerator.new()
		dice.seed = 11
		for i in 64 * 64:
			values.append(dice.randf())
		for y in 256:
			for x in 256:
				var fx := smoothstep(0.0, 1.0, (x % 4 + 0.5) / 4.0)
				var fy := smoothstep(0.0, 1.0, (y % 4 + 0.5) / 4.0)
				var at := Vector2i(x / 4, y / 4)
				var next := Vector2i((at.x + 1) % 64, (at.y + 1) % 64)
				var top := lerpf(values[at.y * 64 + at.x], values[at.y * 64 + next.x], fx)
				var bottom := lerpf(values[next.y * 64 + at.x], values[next.y * 64 + next.x], fx)
				var value := lerpf(top, bottom, fy)
				image.set_pixel(x, y, Color(value, value, value))
		image.generate_mipmaps()
		_maps["cloud"] = ImageTexture.create_from_image(image)
	return _maps["cloud"]


static func _noise(frequency: float, bump: float) -> ImageTexture:
	var noise := FastNoiseLite.new()
	noise.seed = 4
	noise.frequency = frequency
	noise.fractal_octaves = 5
	var image := noise.get_seamless_image(256, 256)
	return _finish(image, bump)


# Over-and-under threads, for the normal map of cloth.
static func _weave() -> ImageTexture:
	var image := Image.create(64, 64, false, Image.FORMAT_L8)
	for x in 64:
		for y in 64:
			var over := (x / 8 + y / 8) % 2 == 0
			var thread := sin(PI * ((y if over else x) % 8 + 0.5) / 8.0)
			var arch := sin(PI * ((x if over else y) % 8 + 0.5) / 8.0)
			image.set_pixel(x, y, Color.from_hsv(0, 0, thread * (0.45 + 0.55 * arch)))
	return _finish(image, 2.5)


static func _finish(image: Image, bump: float) -> ImageTexture:
	if bump > 0.0:
		image.convert(Image.FORMAT_RGBA8)
		image.bump_map_to_normal_map(bump)
	image.generate_mipmaps(bump > 0.0)
	return ImageTexture.create_from_image(image)
