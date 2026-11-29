// Pole: literál, indexování, len, kopírování a předání ukazatelem.
// Chybná kontrola vrátí své číslo, jinak je výsledek 42.
def N: size = 5;

type row = [3]u8;
type point = struct { x: int, y: int };
type path = struct { points: [3]point, used: size };

fn sum(a: *[N]int) int = {
	let total: int = 0;
	for (let i: size = 0; i < len(a); i += 1) {
		total += a[i];
	};
	return total;
};

fn push(p: *path, x: int, y: int) void = {
	p.points[p.used] = point { x = x, y = y };
	p.used += 1;
};

export fn answer() int = {
	let a: [N]int = [1, 2, 3, 4, 5];
	let b: [N]int = a; // kopie
	b[0] = 100;
	if (a[0] != 1 || b[0] != 100 || b[4] != 5) {
		return 1;
	};
	if (len(a) != 5 || sum(&a) != 15 || sum(&b) != 114) {
		return 2;
	};

	// literál čte pole, do kterého se přiřazuje
	let pair: [2]int = [1, 2];
	pair = [pair[1], pair[0]];
	if (pair[0] != 2 || pair[1] != 1) {
		return 3;
	};

	// vícerozměrné pole a index typu u8
	let grid: [2]row = [[1, 2, 3], [4, 5, 6]];
	let k: u8 = 2;
	grid[1][k] += 250; // 6 + 250 přeteče na 0
	if (grid[1][2] != 0 || grid[0][k] != 3 || len(grid) != 2
			|| len(grid[0]) != 3) {
		return 4;
	};
	grid[0] = grid[1];
	if (grid[0][0] != 4 || grid[0][1] != 5) {
		return 5;
	};

	// pole struktur uvnitř struktury
	let p: path = path {
		points = [
			point { x = 0, y = 0 },
			point { x = 0, y = 0 },
			point { x = 0, y = 0 },
		],
		used = 0,
	};
	push(&p, 1, 2);
	push(&p, 3, 4);
	if (p.used != 2 || p.points[0].y != 2 || p.points[1].x != 3
			|| p.points[2].x != 0) {
		return 6;
	};

	// pole větší než 64 bajtů se kopíruje voláním memmove
	let big: [10]i64 = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9];
	let other: [10]i64 = big;
	big[9] = 1000;
	big = big;
	if (other[9] != 9 || big[9] != 1000 || big[7] != 7) {
		return 7;
	};

	let first: *int = &a[0];
	*first = 10;
	const view: *[N]int = &a;
	view[1] = 20; // konstantní je ukazatel, ne pole za ním
	if (a[0] != 10 || a[1] != 20 || len(view) != 5) {
		return 8;
	};

	return sum(view);
};
