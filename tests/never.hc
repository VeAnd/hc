fn halt(code: int) never;

type packed = struct @packed { a: u8, b: u32, c: u8 };
type loose = struct { a: u8, b: u32, c: u8 };

fn pick(x: int) int = {
	if (x > 0) {
		return x;
	};
	halt(1);
};

export fn answer() int = {
	let n = 3;
	let p = &n: uintptr;
	let q = p: *int;
	*q += 4;                                  // n = 7
	let v: packed = packed { a = 1, b = 2, c = 3 };
	// size(packed) = 6, size(loose) = 12
	return pick(n) + size(packed): int + size(loose): int + v.a: int
		+ v.b: int + v.c: int + 11;
};
