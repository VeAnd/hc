type inner = struct { a: int, b: int };
type point = struct {
	x: int,
	y: int,
	flag: bool,
	name: str,
	next: nullable *point,
	items: []int,
	in: inner,
	arr: [3]u8,
};

export fn answer() int = {
	let a = point { x = 5, ... };
	let b = point { y = 7, x = 2, ... };
	let n = 0;
	if (a.next is null) { n += 1; };
	if (!a.flag) { n += 1; };
	let c = 1, d = c + 1, e: u8 = 3;
	return a.x + a.y + b.x + b.y + n + len(a.name): int + len(a.items): int
		+ a.in.a + a.arr[2]: int + c + d + e: int + 20;
};
