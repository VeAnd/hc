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

// konstantní je jen slice sám, prvky leží jinde
@test fn constant_slice() void = {
	assert(error_count(
		"fn f() void = { let a: [2]int = [1, 2]; const s: []int = a[..]; s[0] = 3; let p: *int = &s[1]; };") == 0);
	assert(error_count(
		"fn f() void = { const s: []int = []; s = []; };") == 1);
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
