@test fn pointers_to_opaque() void = {
	assert(error_count(
		"type vp = *opaque; let g: *opaque; fn f(p: *opaque) *opaque = p; fn h(a: *int, b: vp) void = { let p: *opaque = a; p = b; p = &p; f(a); f(b); let v: [2]*opaque = [a, p]; }; fn i(a: *u8) vp = a;") == 0);
	assert(error_count(
		"fn f(p: *opaque...) void = void; fn g(a: *int) void = f(a, &a);") == 0);
	assert(error_count(
		"fn f(a: *int, p: *opaque) bool = p == a && a != p;") == 0);
};

@test fn opaque_casts() void = {
	assert(error_count(
		"type s = struct { x: int }; fn f(p: *opaque) int = (p: *s).x; fn g(a: *int) *u8 = a: *opaque: *u8;") == 0);
	assert(error_count("fn f(p: *opaque) *int = p;") == 1);
	assert(error_count("fn f(p: *opaque) size = p: size;") == 1);
	assert(error_count("fn f(a: size) *opaque = a: *opaque;") == 1);
	assert(error_count("fn f(a: *int, b: *u8) bool = a == b;") == 1);
	assert(error_count("fn f(a: **int) **opaque = a;") == 1);
};

@test fn opaque_values() void = {
	assert(error_count("fn f(p: *opaque) void = { *p; };") == 1);
	assert(error_count("fn f(p: *opaque) int = *p;") == 1);
	assert(error_count("fn f(p: *opaque) void = { *p = 1; };") == 1);
	assert(error_count("fn f(p: *opaque) int = p.x;") == 1);
	assert(error_count("fn f(p: *opaque) int = p[0];") == 1);
	assert(error_count("fn f() void = { let x: opaque = 1; };") == 1);
	assert(error_count("fn f(x: opaque) void;") == 1);
	assert(error_count("type s = struct { x: opaque };") == 1);
	assert(error_count("type a = [2]opaque;") == 1);
	assert(error_count("type o = opaque; fn f(a: *int) *o = a;") == 1);
};
