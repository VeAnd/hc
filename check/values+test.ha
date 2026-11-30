@test fn aggregates_by_value() void = {
	assert(error_count(
		"type pt = struct { x: int, y: int }; fn make(x: int) pt = pt { x = x, y = 0 }; fn add(a: pt, b: pt) pt = { a.x += b.x; return a; }; fn f() int = { let p: pt = add(make(1), make(2)); p = make(p.x); make(0); return make(p.x).x; };") == 0);
	assert(error_count(
		"type t = [3]u8; fn rot(a: t) t = [a[1], a[2], a[0]]; fn f(i: size) u8 = { const n: size = len(rot([1, 2, 3])); return rot(rot([1, 2, 3]))[i]; };") == 0);
	assert(error_count(
		"fn g(a: [2]int) [2]int; fn f() int = g(g([1, 2]))[1];") == 0);
	// přes ukazatel z výsledku volání se zapisovat smí
	assert(error_count(
		"type h = struct { p: *int, v: [2]int }; fn g() h; fn f() int = { *g().p = 1; return g().v[1]; };") == 0);
};

@test fn call_results_are_read_only() void = {
	assert(error_count(
		"type pt = struct { x: int }; fn g() pt; fn f() void = { g().x = 1; };") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn g() pt; fn f() void = { let p: *int = &g().x; };") == 1);
	assert(error_count(
		"fn g() [2]int; fn f() void = { g()[0] += 1; };") == 1);
};

@test fn value_type_errors() void = {
	assert(error_count(
		"type a = struct { x: int }; type b = struct { x: int }; fn g(v: a) void; fn f(v: b) void = { g(v); };") == 1);
	assert(error_count(
		"fn g() [2]int; fn f() void = { let a: [3]int = g(); };") == 1);
	assert(error_count("fn f(a: void) void = void;") == 1);
	assert(error_count("fn f() struct { x: void };") == 1);
	assert(error_count(
		"type pt = struct { x: int }; fn f(a: pt) pt = { a.x = 1; };") == 1);
};
