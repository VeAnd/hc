// Struktury: literál, pole, kopírování a předání ukazatelem. Chybná
// kontrola vrátí své číslo, jinak je výsledek 42.
type point = struct { x: int, y: int };
type rect = struct { visible: bool, min: point, max: point };
type packet = struct { tag: u8, value: i16, big: i64 };
type flags = struct { a: bool, b: bool, c: bool };

fn translate(p: *point, dx: int, dy: int) void = {
	p.x += dx;
	p.y += dy;
};

fn width(r: *rect) int = r.max.x - r.min.x;

fn reset(p: *point) void = {
	*p = point { x = 0, y = 0 };
};

export fn answer() int = {
	let a: point = point { x = 1, y = 2 };
	let b: point = a; // kopie
	translate(&b, 10, 20);
	if (a.x != 1 || a.y != 2) {
		return 1;
	};
	if (b.x != 11 || b.y != 22) {
		return 2;
	};

	// literál čte proměnnou, do které se přiřazuje
	b = point { y = b.x, x = b.y };
	if (b.x != 22 || b.y != 11) {
		return 3;
	};

	// vnořená struktura je kopie
	let r: rect = rect { visible = true, min = a, max = b };
	a.x = 100;
	if (r.min.x != 1) {
		return 4;
	};
	r.max.x += 8;
	if (width(&r) != 29) {
		return 5;
	};

	let corner: *point = &r.max;
	corner.y = 40;
	if (r.max.y != 40) {
		return 6;
	};
	r.min = *corner;
	if (r.min.x != 30 || r.min.y != 40 || !r.visible) {
		return 7;
	};
	reset(&r.min);
	if (r.min.x != 0 || r.min.y != 0 || r.max.x != 30) {
		return 8;
	};

	// pole různé šířky
	let first: packet = packet {
		tag = 200,
		value = -300,
		big = 5000000000,
	};
	const second: packet = first;
	first.tag += 100;
	if (first.tag != 44 || second.tag != 200 || second.value != -300
			|| second.big != 5000000000) {
		return 9;
	};

	// struktura zarovnaná na jeden bajt
	let f: flags = flags { a = true, b = false, c = true };
	const g: flags = f;
	f.b = true;
	if (!g.a || g.b || !g.c || !f.b) {
		return 10;
	};

	const pr: *rect = &r;
	return pr.max.x + a.y * 6;
};
