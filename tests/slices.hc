// Slicy: řezy polí a slicí, délka, indexování, předávání a vracení.
// Chybná kontrola vrátí své číslo, jinak je výsledek 42.
type list = struct { items: []int, used: size };
type node = struct { kids: []node, value: int };

fn sum(s: []int) int = {
	let total: int = 0;
	for (let i: size = 0; i < len(s); i += 1) {
		total += s[i];
	};
	return total;
};

fn tail(s: []int) []int = s[1..];

fn cut(s: *[]int) void = {
	*s = s[..len(s) - 1];
};

fn push(l: *list, x: int) void = {
	l.items[l.used] = x;
	l.used += 1;
};

fn leaf(value: int) node = node { kids = [], value = value };

export fn answer() int = {
	let a: [6]int = [1, 2, 3, 4, 5, 6];

	// všechny tvary řezu
	let all: []int = a[..];
	let mid: []int = a[1..4];
	let end: []int = a[4..];
	let head: []int = a[..2];
	if (len(all) != 6 || len(mid) != 3 || len(end) != 2
			|| len(head) != 2) {
		return 1;
	};
	if (sum(all) != 21 || sum(mid) != 9 || sum(end) != 11
			|| sum(head) != 3) {
		return 2;
	};

	// slice sdílí prvky s polem
	mid[0] = 20;
	a[2] = 30;
	if (a[1] != 20 || mid[1] != 30 || head[1] != 20) {
		return 3;
	};

	// řez řezu a meze zadané proměnnými různých typů
	let i: u8 = 1;
	let j: u32 = 3;
	let part: []int = all[i..][i..j];
	if (len(part) != 2 || part[0] != 30 || part[i] != 4) {
		return 4;
	};

	// kopie slicu je nezávislá, prvky společné
	let copy: []int = mid;
	cut(&copy);
	cut(&copy);
	if (len(copy) != 1 || len(mid) != 3 || copy[0] != 20) {
		return 5;
	};

	// slice, který se zkracuje sám
	let rest: []int = all;
	let total: int = 0;
	for (len(rest) > 0) {
		total += rest[0];
		rest = tail(rest);
	};
	if (total != sum(all) || len(all) != 6) {
		return 6;
	};

	// prázdné slicy
	let none: []int = [];
	if (len(none) != 0 || len(none[..]) != 0 || len(all[6..]) != 0
			|| sum([]) != 0 || len(tail(a[5..])) != 0) {
		return 7;
	};
	none = a[3..3];
	if (len(none) != 0) {
		return 8;
	};

	// slice ve struktuře
	let buffer: [4]int = [0, 0, 0, 0];
	let l: list = list { items = buffer[..], used = 0 };
	push(&l, 7);
	push(&l, 8);
	if (buffer[0] != 7 || buffer[1] != 8 || sum(l.items[..l.used]) != 15
			|| len(l.items) != 4) {
		return 9;
	};

	// přes konstantní slice se nezapisuje, přes jeho kopii ano
	const view: []int = a[..];
	let shared: []int = view;
	shared[5] = 60;
	if (view[5] != 60 || a[5] != 60) {
		return 10;
	};

	// řez pole přes ukazatel, ukazatel na prvek slicu
	let p: *[6]int = &a;
	let through: []int = p[2..5];
	let item: *int = &through[1];
	*item = 40;
	if (len(through) != 3 || a[3] != 40) {
		return 11;
	};

	// slice slicí a řez vícerozměrného pole
	let two: [2][]int = [a[..2], a[4..]];
	let outer: [][]int = two[..];
	outer[1][0] = 50;
	let grid: [3][2]u8 = [[1, 2], [3, 4], [5, 6]];
	let rows: [][2]u8 = grid[1..];
	let row: []u8 = rows[1][..];
	row[0] += 100;
	if (a[4] != 50 || len(outer[0]) != 2 || len(rows) != 2
			|| grid[2][0] != 105) {
		return 12;
	};

	// struktura, která obsahuje slice sama sebe
	let leaves: [2]node = [leaf(20), leaf(22)];
	let root: node = node { kids = leaves[..], value = 0 };
	if (len(root.kids[0].kids) != 0) {
		return 13;
	};

	return root.kids[0].value + root.kids[1].value;
};
