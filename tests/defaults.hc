// Výchozí hodnoty parametrů. Chybná kontrola vrátí své číslo, jinak je 42.
use geom::kinds;
use geom::opts;

type flag = enum u8 { NONE, WIDE = 2 };

def BASE: int = 40;

fn one(a: int, b: int = BASE + 2) int = a + b;
fn many(a: int = 1, b: int = 2, c: int = 3) int = a + b * 10 + c * 100;
fn flags(a: int, f: flag = flag::WIDE) int = a + (f: int);
fn named(s: str = "xyz", ok: bool = true) int = if (ok) len(s): int else 0;
fn rest(a: int, b: int = 5, c: int...) int = a + b + len(c): int;
fn neg(a: i8 = -3) int = a: int;

export fn answer() int = {
	if (one(1) != 43 || one(1, 2) != 3) {
		return 1;
	};
	if (many() != 321 || many(7) != 327 || many(7, 8) != 387
			|| many(7, 8, 9) != 987) {
		return 2;
	};
	if (flags(1) != 3 || flags(1, flag::NONE) != 1) {
		return 3;
	};
	if (named() != 3 || named("ab") != 2 || named("ab", false) != 0) {
		return 4;
	};
	if (rest(1) != 6 || rest(1, 2) != 3 || rest(1, 2, 3, 4) != 5) {
		return 5;
	};
	if (neg() != -3 || neg(4) != 4) {
		return 6;
	};
	// výchozí hodnoty z jiného modulu používají jména tohoto modulu
	if (opts::scaled(1) != 6 + 4 + 2 || opts::scaled(1, 1) != 1 + 4 + 2
			|| opts::scaled(2, 2, kinds::kind::AREA, "x") != 4 + 5 + 1) {
		return 7;
	};
	return 42;
};
