// Struktury a pole jako parametry a výsledky funkcí. Chybná kontrola
// vrátí své číslo, jinak je výsledek 42.
type point = struct { x: int, y: int };
type series = struct { values: [12]i64, used: size };
type triple = [3]u8;

fn make(x: int, y: int) point = point { x = x, y = y };

fn add(a: point, b: point) point = {
	a.x += b.x; // parametr je kopie
	a.y += b.y;
	return a;
};

fn walk(p: point, steps: int) point = {
	if (steps == 0) {
		return p;
	};
	return walk(make(p.x + 1, p.y + 2), steps - 1);
};

fn zero(p: *point) int = {
	p.x = 0;
	return 0;
};

fn first(p: point, ignored: int) int = p.x;

fn rotate(t: triple) triple = [t[1], t[2], t[0]];

fn fill(n: int) series = {
	let s: series = series {
		values = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
		used = 0,
	};
	for (let i: size = 0; i < len(s.values); i += 1) {
		s.values[i] = i: i64 + n: i64;
		s.used += 1;
	};
	return s;
};

fn total(s: series) i64 = {
	let sum: i64 = 0;
	for (let i: size = 0; i < s.used; i += 1) {
		sum += s.values[i];
	};
	return sum;
};

fn bump(s: series) series = {
	s.values[0] += 100;
	return s;
};

export fn answer() int = {
	const a: point = make(1, 2);
	const b: point = add(a, make(10, 20));
	if (a.x != 1 || a.y != 2) {
		return 1;
	};
	if (b.x != 11 || b.y != 22) {
		return 2;
	};
	if (make(5, 6).y != 6 || walk(a, 5).y != 12) {
		return 3;
	};
	let c: point = a;
	c = add(c, c);
	if (c.x != 2 || c.y != 4) {
		return 4;
	};
	// hodnota argumentu se bere v okamžiku vyhodnocení
	if (first(c, zero(&c)) != 2 || c.x != 0) {
		return 5;
	};
	const t: triple = rotate(rotate([1, 2, 3]));
	if (t[0] != 3 || t[1] != 1 || t[2] != 2) {
		return 6;
	};
	if (rotate(t)[0] != 1 || len(rotate(t)) != 3) {
		return 7;
	};
	// stejné volání ve smyčce
	let sum: i64 = 0;
	for (let n: int = 0; n < 3; n += 1) {
		sum += total(fill(n));
	};
	if (sum != 234) {
		return 8;
	};
	const data: series = fill(1);
	const changed: series = bump(data);
	if (data.values[0] != 1 || changed.values[0] != 101
			|| changed.values[11] != 12 || changed.used != 12) {
		return 9;
	};
	return b.x + b.y + t[0]: int + make(5, 6).y;
};
