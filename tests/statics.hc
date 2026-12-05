type pair = struct { a: int, b: u8, s: str };

static assert(size(int) == 4);
static assert(size(pair) == 32, "pair");

let table: [4]u8 = [1, 2, 3, 4];
let origin: pair = pair { a = 5, b = 6, s = "xy" };

fn counter() int = {
	static let c = 0;
	c += 1;
	return c;
};

fn other() int = {
	static let c = 100;
	c += 1;
	return c;
};

export fn answer() int = {
	counter();
	counter();
	let n = counter();            // 3
	n += other() - 100;           // 3 + 1 = 4
	static let hist: [3]int = [10, 20, 30];
	hist[1] += 1;
	static let p = pair { a = 1, b = 2, s = "abc" };
	p.a += 4;
	let buf: [4]int = [0...];
	let s = buf[..0];
	static append(s, 4)!;
	static append(s, 5)!;
	static insert(s[1], 6)!;
	static append(s, 7)!;
	let full = static append(s, 8);
	if (full is nomem) { n += 1; };
	return n + hist[1] - 21 + p.a + len(p.s): int + s[1] + table[2]: int
		+ origin.a + origin.b: int + len(origin.s): int - 5 - 2 - 6 - 5
		+ len(s): int * 3 + 13;
};
