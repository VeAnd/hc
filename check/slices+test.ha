@test fn slice_values() void = {
	assert(error_count(
		"fn f() int = { let a: [4]int = [1, 2, 3, 4]; let s: []int = a[..]; let t: []int = s[1..3]; t = s[..len(s)]; t[0] = a[0] + s[3]; let p: *int = &t[1]; return *p + len(t): int; };") == 0);
	assert(error_count(
		"fn id(s: []u8) []u8 = s[0..]; fn f() u8 = { let a: [2]u8 = [1, 2]; return id(a[..])[1] + id(id(a[1..]))[0]; };") == 0);
	assert(error_count(
		"type ints = []int; type box = struct { items: ints, rest: [2][]int }; fn f(b: *box) size = { b.items = b.rest[1][..]; b.rest[0] = []; let s: []int = b.items[1..]; return len(b.items) + len(&b.items) + len(s); };") == 0);
	assert(error_count(
		"type node = struct { kids: []node, v: int }; fn f(n: node) int = n.kids[0].kids[1].v + n.kids[1..][0].v;") == 0);
	assert(error_count(
		"fn f(p: *[]int, q: *[3]int, k: u8) int = { *p = q[k..]; p[0] = 1; return (*p)[k] + p[..k][0]; };") == 0);
	assert(error_count(
		"fn g(s: []int) void = { s[0] = 1; }; fn f() void = { let s: []int = []; g([]); g(s[..0]); };") == 0);
};

// přes konstantní slice se nezapisuje
@test fn constant_slice() void = {
	const sources: [_]str = [
		"fn f() void = { const s: []int = []; s = []; };",
		"fn f() void = { const s: []int = []; s[0] = 3; };",
		"fn f() void = { const s: []int = []; s[0] += 3; };",
		"fn f() void = { const s: []int = []; s[1..][0] = 3; };",
		"fn f() void = { const s: [][]int = []; s[0][0] = 3; };",
		"fn f() void = { const s: [][2]int = []; s[0][1] = 3; };",
		"fn f() void = { const s: [][2]int = []; s[0][..][1] = 3; };",
		"type t = struct { x: int }; fn f() void = { const s: []t = []; s[0].x = 3; };",
		"type t = struct { s: []int }; fn f() void = { const v: t = t { s = [] }; v.s[0] = 3; };",
		"type t = struct { s: []int }; fn f() void = { const v: []t = []; v[0].s = []; };",
	];
	for (let src .. sources) {
		assert(error_count(src) == 1);
	};
};

// zákaz se týká jen přímého zápisu přes jméno konstanty
@test fn indirect_writes() void = {
	const sources: [_]str = [
		"fn f() int = { const s: []int = []; let p: *int = &s[1]; *p = 2; return s[0] + s[..][1]; };",
		"fn f() void = { const s: []int = []; let t: []int = s; t[0] = 3; };",
		"fn f() void = { const s: []int = []; let t: []int = s[1..]; t[0] = 3; };",
		"fn g(s: []int) void = { s[0] = 1; }; fn f() void = { const s: []int = []; g(s); };",
		"fn f(a: *[]int) void = { const p: *[]int = a; p[0] = 3; (*p)[1] = 3; p[..][2] = 3; *p = []; };",
		"type t = struct { x: int }; fn f(a: *t) void = { const s: []*t = []; s[0].x = 3; };",
		"fn f() void = { const s: [][2]int = []; let r: []int = s[0][..]; r[0] = 1; };",
	];
	for (let src .. sources) {
		assert(error_count(src) == 0);
	};
};

@test fn slicing_errors() void = {
	assert(error_count("fn f(a: int) void = { let s: []int = a[..]; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int) void = { let s: []u8 = a[..]; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int) void = { let s: []int = a; };") == 1);
	assert(error_count("fn f() void = { let s: []int = [1]; };") == 1);
	assert(error_count(
		"fn f() void = { const a: [2]int = [1, 2]; let s: []int = a[..]; };") == 1);
	assert(error_count(
		"fn g() [2]int = [1, 2]; fn f() void = { let s: []int = g()[..]; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int) void = { a[..] = []; };") == 1);
	assert(error_count(
		"fn f(a: *[2]int) void = { let p: *[]int = &a[..]; };") == 1);
	assert(error_count(
		"fn f(a: []int, b: []int) bool = a == b;") == 1);
	assert(error_count("fn f(s: []void) size = len(s[..]);") == 1);
};

@test fn bound_errors() void = {
	assert(error_count(
		"fn f(a: *[3]int) size = len(a[0..3]) + len(a[3..]) + len(a[..0]);") == 0);
	assert(error_count("fn f(a: *[3]int) size = len(a[4..]);") == 1);
	assert(error_count("fn f(a: *[3]int) size = len(a[..4]);") == 1);
	assert(error_count("fn f(a: *[3]int) size = len(a[2..1]);") == 1);
	assert(error_count("fn f(s: []int) size = len(s[2..1]);") == 1);
	assert(error_count("fn f(s: []int, i: int) size = len(s[i..]);") == 1);
	assert(error_count("fn f(s: []int, i: int) int = s[i];") == 1);
	assert(error_count("fn f(s: []int) int = s[1000000000];") == 1);
};
