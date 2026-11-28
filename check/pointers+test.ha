@test fn swap_through_pointers() void = {
	assert(error_count(
		"fn swap(a: *int, b: *int) void = { const t: int = *a; *a = *b; *b = t; }; fn f() int = { let x: int = 1; let y: int = 2; swap(&x, &y); return x; };") == 0);
};

@test fn nested_pointers() void = {
	assert(error_count(
		"fn f() bool = { let b: bool = false; let p: *bool = &b; let pp: **bool = &p; **pp = true; return *p == b && p != &b || **pp; };") == 0);
};

@test fn pointer_alias() void = {
	assert(error_count(
		"type ref = *int; fn f(p: ref) int = { *p += 1; return *p; }; fn g() int = { let x: int = 0; return f(&x); };") == 0);
};

@test fn address_errors() void = {
	assert(error_count(
		"fn f() void = { const x: int = 1; let p: *int = &x; };") == 1);
	assert(error_count(
		"fn f() void = { let x: size = 1; let p: *int = &x; };") == 1);
	assert(error_count("fn f() void = { let p: *int = &1; };") == 1);
	assert(error_count("def x = &y;") == 1);
};

@test fn dereference_errors() void = {
	assert(error_count("fn f(a: int) int = *a;") == 1);
	assert(error_count("fn f(p: *size) int = *p;") == 1);
	assert(error_count("fn f() int = *x;") == 1);
	assert(error_count(
		"type s = struct { x: int }; type t = struct { y: int }; fn f(p: *s, q: *t) void = { *p = *q; };") == 1);
};

@test fn indirect_assignment_errors() void = {
	assert(error_count("fn f(p: *int) void = { *p = true; };") == 1);
	assert(error_count("fn f(p: *bool) void = { *p += true; };") == 1);
	assert(error_count("fn f(p: *int) void = { *p /= 0; };") == 1);
	assert(error_count("fn f(p: *int, q: *int) bool = p < q;") == 1);
};
