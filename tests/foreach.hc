// for-each: pole, slice, konstantní pole, ukazatele, n-tice, break a návěští.
// Výsledek 42 znamená, že všechno prošlo; jinak se vrátí chybný součet.
type point = struct { x: int, y: int };

fn make() [3]int = [10, 20, 30];

fn sum(s: []int) int = {
	let n = 0;
	for (let v .. s) {
		n += v;
	};
	return n;
};

export fn answer() int = {
	const table: [4]int = [1, 2, 3, 4];
	let total = 0;

	// pole, slice, konstantní pole, výsledek volání, literál
	let a = [1, 2, 3];
	for (let v .. a) {
		total += v;
	};
	total += sum(a[..]);
	for (const v .. table) {
		total += v;
	};
	for (let v .. make()) {
		total += v;
	};
	for (let v .. [5, 6]) {
		total += v;
	};

	// ukazatel na pole a na slice
	const pa = &a;
	for (let v .. pa) {
		total += v;
	};
	let sl = a[1..];
	const ps = &sl;
	for (let v .. ps) {
		total += v;
	};

	// zápis přes ukazatele na prvky
	for (let p &.. a) {
		*p *= 2;
	};
	for (let v .. a) {
		total += v;
	};

	// typ vazby, struktury, n-tice
	let pts = [point { x = 1, y = 2 }, point { x = 3, y = 4 }];
	for (let p .. pts) {
		total += p.x * p.y;
	};
	for (let p &.. pts) {
		p.x += 100;
	};
	total += pts[0].x + pts[1].x;
	let pairs = [(1, 2), (3, 4)];
	for (let (l, r) .. pairs) {
		total += l * r;
	};
	for (const (l, _) .. pairs) {
		total += l;
	};
	for (let w: i64 .. [1i64, 2i64]) {
		total += w: int;
	};

	// break, continue, návěští a vnoření
	for (let v .. [1, 2, 3, 4, 5, 6]) {
		if (v == 2) continue;
		if (v == 5) break;
		total += v;
	};
	for :outer (let x .. [1, 2, 3]) {
		for (let y .. [10, 20, 30]) {
			if (y == 20) continue :outer;
			if (x == 3) break :outer;
			total += x * y;
		};
	};

	// prázdný slice a proměnná těla smí zastínit vazbu
	let none: []int = [];
	for (let v .. none) {
		total += 1000;
	};
	for (let v .. [7]) {
		let v = v + 1;
		total += v;
	};
	if (total != 401) {
		return total;
	};
	return 42;
};
