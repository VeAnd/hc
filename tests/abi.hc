// Předávání struktur mezi hc a C v obou směrech, protistrana je abi.c.
// Chybná kontrola vrátí své číslo, jinak je výsledek 42.
export type point = struct { x: int, y: int };
export type triple = struct { a: int, b: int, c: int };
export type mixed = struct { tag: u8, big: i64 };
export type large = struct { v: [4]i64 };
export type pixel = struct { c: [3]u8 };

fn c_point(p: point) int;
fn c_triple(t: triple, k: int) triple;
fn c_mixed(m: mixed) mixed;
fn c_large(l: large) large;
fn c_pixel(p: pixel) pixel;
fn c_many(a: point, b: point, c: point, d: point, e: point, f: point,
	g: point, h: int) int;
fn c_callback() int;

export fn hc_swap(p: point) point = point { x = p.y, y = p.x };

export fn hc_reverse(l: large) large =
	large { v = [l.v[3], l.v[2], l.v[1], l.v[0]] };

export fn hc_pick(t: triple, m: mixed, p: pixel) i64 =
	t.c: i64 + m.big + p.c[2]: i64;

export fn answer() int = {
	if (c_point(point { x = 50, y = 8 }) != 42) {
		return 1;
	};
	const t: triple = c_triple(triple { a = 1, b = 2, c = 3 }, 10);
	if (t.a != 11 || t.b != 12 || t.c != 13) {
		return 2;
	};
	const m: mixed = c_mixed(mixed { tag = 200, big = 5000000000 });
	if (m.tag != 201 || m.big != 10000000000) {
		return 3;
	};
	const l: large = c_large(large { v = [1, 2, 3, 4] });
	if (l.v[0] != 2 || l.v[1] != 4 || l.v[2] != 6 || l.v[3] != 8) {
		return 4;
	};
	const q: pixel = c_pixel(pixel { c = [1, 2, 3] });
	if (q.c[0] != 3 || q.c[1] != 2 || q.c[2] != 1) {
		return 5;
	};
	// sedm struktur a číslo, část se už nevejde do registrů
	if (c_many(point { x = 1, y = 2 }, point { x = 3, y = 4 },
			point { x = 5, y = 6 }, point { x = 7, y = 8 },
			point { x = 9, y = 10 }, point { x = 11, y = 12 },
			point { x = 13, y = 14 }, 15) != 1) {
		return 6;
	};
	return c_callback();
};
