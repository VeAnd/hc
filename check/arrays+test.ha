@test fn array_values() void = {
	assert(error_count(
		"fn f() int = { let a: [3]int = [1, 2, 3]; let b: [3]int = a; b[0] += a[2]; const n: size = len(b); let i: size = 1; b[i] = b[i + 1]; return b[i]; };") == 0);
	assert(error_count(
		"def N: int = 2; type row = [N * 2]u8; type grid = [N]row; fn f(g: *grid) u8 = { g[1][3] = 7; let p: *u8 = &g[0][0]; return *p + g[1][3]; };") == 0);
	assert(error_count(
		"type pt = struct { x: int, y: int }; type poly = struct { points: [3]pt, used: size }; fn f(p: *poly) int = { p.points[p.used].x = 1; let q: pt = p.points[0]; let all: [2]pt = [q, pt { x = 1, y = 2 }]; return all[1].y + p.points[len(p.points) - 1].x; };") == 0);
	assert(error_count(
		"fn f(a: *[4]int, k: u32) int = { let s: int = a[k]; for (let i: size = 0; i < len(a); i += 1) { s += a[i]; }; return s; };") == 0);
	assert(error_count(
		"fn f() u8 = { let a: [2][2]u8 = [[1, 2], [3, 4]]; a[0] = [5, 6]: [2]u8; return a[0][1]; };") == 0);
};

@test fn array_type_errors() void = {
	assert(error_count("type t = [0]int;") == 1);
	assert(error_count("type t = [-1]int;") == 1);
	assert(error_count("def N: int = -1; type t = [N]int;") == 1);
	assert(error_count("let g: int = 1; type t = [g]int;") == 1);
	assert(error_count("fn f(n: size) void = { let a: [n]int = [1]; };") == 1);
	assert(error_count("type t = [1000000000]i64;") == 1);
	assert(error_count("type t = [2]void;") == 1);
	assert(error_count("type node = struct { next: [2]node };") == 1);
	assert(error_count("fn f(a: [2]int) void = void;") == 1);
	assert(error_count("fn f() [2]int;") == 1);
};

@test fn array_literal_errors() void = {
	assert(error_count("fn f() void = { let a: [2]int = [1]; };") == 1);
	assert(error_count(
		"fn f() void = { let a: [2]int = [1, true]; };") == 1);
	assert(error_count("fn f() void = { let a: int = [1]; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int) void = { let b: [3]int = *a; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int, b: *[2]int) bool = *a == *b;") == 1);
};

@test fn index_errors() void = {
	assert(error_count(
		"fn f() int = { let a: [2]int = [1, 2]; return a[2]; };") == 1);
	assert(error_count("fn f(a: *[2]int, i: int) int = a[i];") == 1);
	assert(error_count("fn f(a: int) int = a[0];") == 1);
	assert(error_count("fn f(a: *[2]int) u8 = a[0];") == 1);
	assert(error_count(
		"fn f() void = { const a: [2]int = [1, 2]; a[0] = 3; };") == 1);
	assert(error_count(
		"fn f() void = { const a: [2]int = [1, 2]; let p: *int = &a[0]; };") == 1);
};

@test fn len_errors() void = {
	assert(error_count(
		"fn f(a: *[2]int) void = { let n: int = len(a); };") == 1);
	assert(error_count("fn f(a: int) size = len(a);") == 1);
	assert(error_count("fn f() size = len(nic);") == 1);
};
