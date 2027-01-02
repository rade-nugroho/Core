extends RefCounted

# Street objects as paint-and-shape recipes. Each function draws into the given shape around `place`.
const Shape := preload("res://world/shape.gd")
const RUBBER := Color("15161a")
const STEEL := Color("4b515b")
const DARK := Color("23272e")
const CONCRETE := Color("8a8c8e")
const WARNING := Color("d9a52c")
const LENGTHWAYS := Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1))


## A parked car pointing along +X, 4.2 m long.
static func car(s: Shape, place: Transform3D, paint: Color) -> void:
	var hull := place * Transform3D(LENGTHWAYS, Vector3.ZERO)
	s.paint(paint, 0.24, 0.45)
	s.loft([[-2.1, 0.2, 0.74, 0, -0.58], [-2.02, 0.3, 0.84, 0, -0.6], [-1.3, 0.34, 0.9, 0, -0.62], [0.9, 0.34, 0.9, 0, -0.6], [1.7, 0.27, 0.87, 0, -0.55], [2.04, 0.2, 0.78, 0, -0.5], [2.12, 0.1, 0.66, 0, -0.46]], hull, 24, 4.5)
	s.loft([[1.44, 0.82, 0.66, 0, -0.22], [1.53, 0.72, 0.6, 0, -0.22]], place, 20, 4.0)
	s.paint(Color("0b0e13"), 0.06, 0.3)
	s.loft([[0.86, 1.42, 0.8, 0, -0.2], [1.2, 1.12, 0.74, 0, -0.22], [1.46, 0.8, 0.65, 0, -0.22]], place, 20, 4.0)
	s.paint(DARK, 0.7)
	_at(s, place, Vector3(3.7, 0.16, 1.66), Vector3(0, 0.3, 0), 0.05)
	_at(s, place, Vector3(0.12, 0.16, 1.5), Vector3(2.06, 0.34, 0), 0.04)
	_at(s, place, Vector3(0.12, 0.16, 1.5), Vector3(-2.06, 0.36, 0), 0.04)
	for side: float in [-1.0, 1.0]:
		for x: float in [-1.05, -0.18, 0.72]:
			_at(s, place, Vector3(0.012, 0.52, 0.01), Vector3(x, 0.66, side * 0.902), 0.003)
		_at(s, place, Vector3(0.16, 0.11, 0.1), Vector3(0.78, 1.0, side * 0.93), 0.03)
		s.paint(RUBBER, 0.85)
		for x: float in [-1.28, 1.28]:
			s.pipe(place * Vector3(x, 0.33, side * 0.68), place * Vector3(x, 0.33, side * 0.915), 0.34, 0.33, 20)
		s.paint(Color("8c939e"), 0.3, 0.8)
		for x: float in [-1.28, 1.28]:
			s.pipe(place * Vector3(x, 0.33, side * 0.9), place * Vector3(x, 0.33, side * 0.925), 0.2, 0.17, 10)
		s.paint(Color("dfe9ff"), 0.15, 0.0, 0.5)
		_at(s, place, Vector3(0.05, 0.05, 0.42), Vector3(2.07, 0.56, side * 0.5), 0.015)
		s.paint(DARK, 0.7)
	s.paint(Color("ff2b22"), 0.2, 0.0, 1.1)
	_at(s, place, Vector3(0.03, 0.045, 1.4), Vector3(-2.1, 0.7, 0), 0.01)


## A delivery van pointing along +X.
static func van(s: Shape, place: Transform3D, paint: Color) -> void:
	s.paint(paint, 0.4, 0.3)
	_at(s, place, Vector3(3.3, 1.5, 1.78), Vector3(-0.44, 1.15, 0), 0.13)
	s.loft([[1.1, 0.72, 0.89, 0, -1.1], [1.7, 0.6, 0.86, 0, -1.0], [2.0, 0.42, 0.82, 0, -0.84], [2.12, 0.3, 0.74, 0, -0.72]], place * Transform3D(LENGTHWAYS, Vector3.ZERO), 20, 4.5)
	s.paint(Color("0b0e13"), 0.06, 0.3)
	_at(s, place, Vector3(0.03, 0.56, 1.5), Vector3(1.66, 1.42, 0), 0.01, Basis(Vector3.BACK, 0.62))
	for side: float in [-1.0, 1.0]:
		_at(s, place, Vector3(0.72, 0.44, 0.02), Vector3(0.95, 1.45, side * 0.89), 0.008)
	s.paint(DARK, 0.7)
	_at(s, place, Vector3(3.9, 0.2, 1.7), Vector3(0, 0.36, 0), 0.05)
	for side: float in [-1.0, 1.0]:
		for x: float in [-2.0, -1.2, -0.3, 0.5]:
			_at(s, place, Vector3(0.014, 1.2, 0.01), Vector3(x, 1.1, side * 0.892), 0.003)
	_at(s, place, Vector3(0.9, 0.16, 1.1), Vector3(-0.9, 1.97, 0), 0.05)
	for side: float in [-1.0, 1.0]:
		for x: float in [-1.35, 1.35]:
			s.paint(RUBBER, 0.85)
			s.pipe(place * Vector3(x, 0.35, side * 0.68), place * Vector3(x, 0.35, side * 0.91), 0.36, 0.35, 20)
			s.paint(Color("8c939e"), 0.3, 0.8)
			s.pipe(place * Vector3(x, 0.35, side * 0.9), place * Vector3(x, 0.35, side * 0.92), 0.2, 0.17, 10)
		s.paint(Color("ff2b22"), 0.2, 0.0, 1.0)
		_at(s, place, Vector3(0.03, 0.3, 0.07), Vector3(-2.1, 1.0, side * 0.8), 0.01)


## The convoy truck: container behind, cab toward +Z.
static func truck(s: Shape, at: Vector3, stripe: Color) -> void:
	var place := Transform3D(Basis.IDENTITY, at)
	s.paint(Color("59606a"), 0.55, 0.4)
	_at(s, place, Vector3(2.9, 2.3, 6.4), Vector3(0, 1.7, -1.5), 0.05)
	s.paint(Color("474d56"), 0.6, 0.4)
	for side: float in [-1.0, 1.0]:
		for i in 16:
			_at(s, place, Vector3(0.07, 2.1, 0.18), Vector3(side * 1.46, 1.7, -4.5 + i * 0.4), 0.025)
	for i in 4:
		_at(s, place, Vector3(0.05, 2.1, 0.05), Vector3(-0.9 + i * 0.6, 1.7, -4.74), 0.015)
	s.paint(stripe, 0.4, 0.0, 0.7)
	for side: float in [-1.0, 1.0]:
		_at(s, place, Vector3(0.02, 0.1, 6.0), Vector3(side * 1.505, 2.5, -1.5), 0.005)
	s.paint(Color("6d6250"), 0.4, 0.3)
	_at(s, place, Vector3(2.5, 1.3, 1.9), Vector3(0, 0.98, 3.0), 0.12)
	_at(s, place, Vector3(2.3, 0.95, 1.5), Vector3(0, 1.95, 2.8), 0.14)
	s.paint(Color("0b0e13"), 0.06, 0.3)
	_at(s, place, Vector3(2.0, 0.6, 0.04), Vector3(0, 1.97, 3.55), 0.01, Basis(Vector3.RIGHT, -0.06))
	for side: float in [-1.0, 1.0]:
		_at(s, place, Vector3(0.03, 0.5, 0.9), Vector3(side * 1.145, 1.98, 2.9), 0.01)
	s.paint(DARK, 0.6, 0.3)
	_at(s, place, Vector3(2.5, 0.3, 0.2), Vector3(0, 0.45, 3.98), 0.05)
	_at(s, place, Vector3(1.3, 0.42, 0.06), Vector3(0, 1.0, 3.95), 0.02)
	_at(s, place, Vector3(1.6, 0.25, 7.4), Vector3(0, 0.45, -0.9), 0.04)
	s.paint(Color("ffe3b0"), 0.2, 0.0, 3.5)
	for side: float in [-1.0, 1.0]:
		_at(s, place, Vector3(0.34, 0.14, 0.05), Vector3(side * 0.95, 0.82, 3.96), 0.02)
	for side: float in [-1.0, 1.0]:
		for z: float in [-3.9, -2.9, 2.8]:
			s.paint(RUBBER, 0.85)
			s.pipe(at + Vector3(side * 1.0, 0.48, z), at + Vector3(side * 1.42, 0.48, z), 0.48, 0.47, 20)
			s.paint(Color("7b828c"), 0.35, 0.8)
			s.pipe(at + Vector3(side * 1.4, 0.48, z), at + Vector3(side * 1.45, 0.48, z), 0.26, 0.2, 10)


## Concrete road barriers in a row along X.
static func barrier(s: Shape, place: Transform3D, length: float) -> void:
	var count := maxi(1, roundi(length / 1.5))
	var wide := length / count
	for i in count:
		var x := (i + 0.5) * wide - length / 2.0
		s.paint(CONCRETE.darkened(0.12 * (i % 3)), 0.85)
		_at(s, place, Vector3(wide - 0.03, 0.24, 0.6), Vector3(x, 0.12, 0), 0.03)
		_at(s, place, Vector3(wide - 0.04, 0.36, 0.4), Vector3(x, 0.34, 0), 0.11)
		_at(s, place, Vector3(wide - 0.05, 0.62, 0.24), Vector3(x, 0.77, 0), 0.035)
		s.paint(WARNING if i % 2 else Color("c9c9c4"), 0.6)
		for side: float in [-1.0, 1.0]:
			_at(s, place, Vector3(wide * 0.5, 0.11, 0.012), Vector3(x, 0.86, side * 0.121), 0.004)
	s.paint(Color("ff5a30"), 0.3, 0.0, 2.6)
	for side: float in [-1.0, 1.0]:
		_at(s, place, Vector3(0.1, 0.09, 0.1), Vector3(side * (length / 2.0 - 0.3), 1.12, 0), 0.03)


## A 1.6 m supply crate under a strap.
static func crate(s: Shape, at: Vector3, paint: Color, size := Vector3(1.55, 1.2, 1.55)) -> void:
	var place := Transform3D(Basis.IDENTITY, at)
	var half := size / 2.0
	s.paint(paint, 0.6, 0.2)
	_at(s, place, size - Vector3(0.08, 0.06, 0.08), Vector3(0, half.y, 0), 0.03)
	s.paint(paint.darkened(0.4), 0.55, 0.4)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_at(s, place, Vector3(0.1, size.y, 0.1), Vector3(x * (half.x - 0.05), half.y, z * (half.z - 0.05)), 0.02)
	for y: float in [0.05, size.y * 0.72, size.y - 0.04]:
		_at(s, place, Vector3(size.x, 0.07, size.z), Vector3(0, y, 0), 0.02)
	s.paint(RUBBER, 0.9)
	_at(s, place, Vector3(0.09, size.y + 0.02, size.z + 0.02), Vector3(size.x * 0.22, half.y, 0), 0.01)


## A street lamp. The light itself hangs at `head`, and the pole stands at `foot`.
static func lamp(s: Shape, foot: Vector3, head: Vector3) -> void:
	var top := Vector3(foot.x, head.y + 0.45, foot.z)
	s.paint(DARK, 0.45, 0.6)
	s.pipe(foot, foot + Vector3.UP * 0.7, 0.13, 0.11, 10)
	s.pipe(foot + Vector3.UP * 0.7, top - Vector3.UP * 0.5, 0.075, 0.055, 8)
	s.pipe(top - Vector3.UP * 0.5, top.lerp(head + Vector3.UP * 0.5, 0.12), 0.055, 0.045, 8)
	s.pipe(top.lerp(head + Vector3.UP * 0.5, 0.12), head + Vector3.UP * 0.2, 0.045, 0.035, 8)
	var out := head - foot
	var turn := atan2(-out.z, out.x)
	s.box(Vector3(0.95, 0.11, 0.34), head + Vector3.UP * 0.15, 0.045, Basis(Vector3.UP, turn))
	s.box(Vector3(0.24, 0.34, 0.16), foot + Vector3.UP * 1.5, 0.03, Basis(Vector3.UP, turn))


static func dumpster(s: Shape, place: Transform3D) -> void:
	s.paint(Color("2f4a3d"), 0.65, 0.3)
	_at(s, place, Vector3(1.6, 0.95, 0.85), Vector3(0, 0.6, 0), 0.04)
	s.paint(Color("1e2b26"), 0.7, 0.2)
	_at(s, place, Vector3(1.66, 0.07, 0.92), Vector3(0, 1.11, 0), 0.025, Basis(Vector3.RIGHT, 0.06))
	for i in 5:
		_at(s, place, Vector3(0.06, 0.8, 0.9), Vector3(-0.66 + i * 0.33, 0.6, 0), 0.015)
	s.paint(Color("191a1d"), 0.35)
	s.ball(Vector3(0.34, 0.3, 0.3), place * Vector3(1.15, 0.26, 0.05), 12)
	s.ball(Vector3(0.28, 0.24, 0.27), place * Vector3(1.5, 0.21, -0.12), 12)


## A vending machine with its back to the wall, facing +Z.
static func vending(s: Shape, place: Transform3D, glow: Color) -> void:
	s.paint(glow.darkened(0.72), 0.4, 0.3)
	_at(s, place, Vector3(1.0, 1.9, 0.7), Vector3(0, 0.96, 0), 0.05)
	s.paint(Color("0c0e12"), 0.2)
	_at(s, place, Vector3(0.62, 1.15, 0.03), Vector3(-0.12, 1.2, 0.35), 0.01)
	_at(s, place, Vector3(0.6, 0.2, 0.03), Vector3(-0.12, 0.36, 0.35), 0.01)
	for row in 4:
		for i in 5:
			s.paint(Color.from_hsv(fmod(row * 0.37 + i * 0.21 + glow.h, 1.0), 0.6, 0.95), 0.4, 0.0, 0.8)
			_at(s, place, Vector3(0.07, 0.17, 0.02), Vector3(-0.35 + i * 0.115, 0.79 + row * 0.27, 0.368), 0.012)
	s.paint(glow, 0.3, 0.0, 1.8)
	_at(s, place, Vector3(0.9, 0.05, 0.02), Vector3(0, 1.84, 0.355), 0.006)
	_at(s, place, Vector3(0.12, 0.2, 0.02), Vector3(0.34, 1.35, 0.355), 0.006)


static func _at(s: Shape, place: Transform3D, size: Vector3, at: Vector3, bevel: float, turn := Basis.IDENTITY) -> void:
	s.box(size, place * at, bevel, place.basis * turn)
