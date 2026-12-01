// Funkce s proměnným počtem argumentů: "a: T..." z Hare a "..." jako v C.
// Chybná kontrola vrátí své číslo, jinak je výsledek 42.
type point = struct { x: int, y: int };

fn sum(items: int...) int = {
	let total: int = 0;
	for (let i: size = 0; i < len(items); i += 1) {
		total += items[i];
	};
	return total;
};

fn farthest(base: int, points: point...) int = {
	let best: int = base;
	for (let i: size = 0; i < len(points); i += 1) {
		const d: int = points[i].x + points[i].y;
		if (d > best) best = d;
	};
	return best;
};

fn same(words: str...) bool = {
	for (let i: size = 1; i < len(words); i += 1) {
		if (words[i] != words[0]) return false;
	};
	return true;
};

// Pozdější položka mění proměnnou, ze které vznikla dřívější.
fn change(p: *point) int = {
	p.x = 100;
	return 0;
};

fn order(a: int...) int = a[0] * 10 + a[1];

fn bump(p: *int) int = {
	*p += 1;
	return *p;
};

fn first(p: point...) int = p[0].x;
fn changed(p: *point) point = {
	change(p);
	return *p;
};

// definované v variadic.c
fn c_sum(count: int, ...) i64;
fn c_pointers(count: int, ...) int;
fn c_check() int;

// "..." jako v C smí mít i funkce napsaná tady, argumenty navíc zatím
// přečíst neumí
export fn leading(a: int, ...) int = a;

export fn answer() int = {
	if (sum() != 0 || sum(5) != 5 || sum(1, 2, 3,) != 6) return 1;
	let a: [4]int = [1, 2, 3, 4];
	if (sum(a...) != 10 || sum(a[1..3]...) != 5) return 2;
	let p: *[4]int = &a;
	if (sum(p...) != 10 || sum([]...) != 0) return 3;
	if (farthest(3) != 3) return 4;
	let q: point = point { x = 4, y = 5 };
	if (farthest(3, q, point { x = 1, y = 1 }) != 9) return 5;
	if (!same("a", "a", "a") || same("a", "b") || !same()) return 6;

	// položky se vyhodnotí a zkopírují zleva doprava
	let n: int = 0;
	if (order(bump(&n), bump(&n)) != 12) return 7;
	if (first(q, changed(&q)) != 4 || q.x != 100) return 8;

	// každé volání má vlastní pole, vnořené volání ho nepřepíše
	if (sum(sum(1, 2), sum(3, 4), 5) != 15) return 9;
	let total: int = 0;
	for (let i: int = 0; i < 3; i += 1) {
		total += sum(i, i);
	};
	if (total != 6) return 10;

	const small: i8 = -3;
	const byte: u8 = 200;
	const half: i16 = -1000;
	const wide: i64 = -5000000000;
	if (c_sum(0) != 0) return 11;
	if (c_sum(4, small, byte, half, true) != -802) return 12;
	// šest registrů nestačí, zbytek jde přes zásobník
	if (c_sum(10, 1, 2, 3, 4, 5, 6, 7, 8, 9, -10) != 35) return 13;
	let x: int = 7;
	let y: int = 8;
	if (c_pointers(2, &x, &y) != 15) return 14;
	if (leading(21, wide, &x) != 21) return 15;
	const failed: int = c_check();
	if (failed != 0) return failed;
	return 42;
};
