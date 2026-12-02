// defer a návěští smyček. Vrací 42, jinak číslo první neprošlé zkoušky.

let trace = 0;

fn mark(d: int) void = {
	trace = trace * 10 + d;
};

fn plain() void = {
	defer mark(1);
	defer mark(2);
	mark(3);
};

fn early(c: bool) int = {
	defer mark(4);
	if (c) {
		defer mark(5);
		return 7;
	};
	mark(6);
	return 8;
};

fn in_loop() void = {
	for (let i = 0; i < 3; i += 1) {
		defer mark(i + 1);
		if (i == 1) continue;
		if (i == 2) break;
		mark(9);
	};
};

fn labeled() int = {
	let n = 0;
	for :outer (let i = 0; i < 5; i += 1) {
		for :inner (let j = 0; j < 5; j += 1) {
			if (j == 2) continue :outer;
			if (i == 3) break :outer;
			n += 1;
		};
	};
	return n;
};

fn valued() int = {
	let x: int = {
		defer mark(7);
		yield 5;
	};
	return x;
};

export fn answer() int = {
	trace = 0;
	plain();
	if (trace != 321) return 1;
	trace = 0;
	if (early(true) != 7 || trace != 54) return 2;
	trace = 0;
	if (early(false) != 8 || trace != 64) return 3;
	trace = 0;
	in_loop();
	if (trace != 9129 * 0 + 91 * 100 + 2 * 10 + 3) return 4;
	if (labeled() != 6) return 5;
	trace = 0;
	if (valued() != 5 || trace != 7) return 6;
	return 42;
};
