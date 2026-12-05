// Výčty ("enum"): hodnoty, implicitní číslování, operace, switch, převody a
// výčet z jiného modulu. Chybná kontrola vrátí své číslo, jinak je výsledek 42.
use geom::kinds;

type color = enum { RED, GREEN = 5, BLUE };
type flags = enum u8 { A = 1, B = 2, C = A | B << 1 };
def LIMIT: color = color::GREEN;
type signed = enum i8 { LOW = -1, ZERO, ONE };

fn code(c: color) int = {
	switch (c) {
	case color::RED =>
		return 10;
	case color::GREEN, color::BLUE =>
		return 20;
	case =>
		return 30;
	};
};

export fn answer() int = {
	if (color::RED: int != 0 || color::GREEN: int != 5 || color::BLUE: int != 6) {
		return 1;
	};
	if (flags::C: int != 5 || signed::LOW: int != -1 || signed::ONE: int != 1) {
		return 2;
	};
	let c = color::GREEN;
	if (c != color::GREEN || !(c < color::BLUE) || c == color::RED) {
		return 3;
	};
	if (code(color::RED) != 10 || code(c) != 20 || code(7: color) != 30) {
		return 4;
	};
	let f = flags::A | flags::B;
	if ((f & flags::B) != flags::B || (f & flags::C) != flags::A) {
		return 5;
	};
	// výčet se povýší na širší celé číslo
	let i: int = color::BLUE;
	let w: u16 = flags::C;
	if (i != 6 || w != 5) {
		return 6;
	};
	let a: [color::BLUE]int = [0...];
	if (len(a) != 6) {
		return 7;
	};
	if (LIMIT: int != 5) {
		return 8;
	};
	if (kinds::name(kinds::kind::LINE) != 2
			|| kinds::name(kinds::kind::AREA) != 3
			|| kinds::kind::AREA: int != 5) {
		return 9;
	};
	return 42;
};
