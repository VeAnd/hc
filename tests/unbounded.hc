type view = struct { data: *[*]int, n: size };

fn sum(p: *[*]int, n: size) int = {
	let t = 0;
	for (let i = 0z; i < n; i += 1) {
		t += p[i];
	};
	return t;
};

fn first(p: *[*]u8) u8 = p[0];

export fn answer() int = {
	let a: [5]int = [1, 2, 3, 4, 5];
	let v = view { data = &a, n = 5 };       // *[5]int se změní na *[*]int
	let total = sum(v.data, v.n);            // 15
	v.data[1] = 10;                          // a[1] = 10
	let s = v.data[1..4];                    // 10, 3, 4
	let backing: [3]u8 = [7, 8, 9];
	let bytes = backing[..];
	let raw = bytes: *[*]u8;                 // ukazatel na data slicu
	let part = raw[1..3];                    // 8, 9
	let x: int = @undefined;
	x = 2;
	let h: [3]u8 = @undefined;
	h[0] = 1;
	// 15 + 3 + 10 + 7 + 9 + 2 + 1 = 47
	return total + len(s): int + s[0] + first(raw): int + part[1]: int + x
		+ h[0]: int - 5;
};
