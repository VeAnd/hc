// Typy never, uintptr a @packed.

@test fn never_functions() void = {
	assert(error_count("fn die(c: int) never; fn f(x: int) int = { if (x > 0) { return 1; }; die(2); };") == 0);
	assert(error_count("fn die(c: int) never; fn g() never = { die(1); };") == 0);
	assert(error_count("fn g() never = { let x = 1; };") == 1);
	assert(error_count("fn g() never = { return; };") == 1);
	assert(error_count("fn f(x: int) int = { if (x > 0) { return 1; }; };") == 1);
};

@test fn uintptr_and_packed() void = {
	assert(error_count("fn f(p: *int) uintptr = p: uintptr;") == 0);
	assert(error_count("fn f(p: uintptr) *int = p: *int;") == 0);
	assert(error_count("fn f(p: uintptr, q: u64) uintptr = p + q;") == 1);
	assert(error_count("type h = struct @packed { a: u8, b: u32 }; fn f() size = size(h);") == 0);
	assert(error_count("type h = struct @packed { a: u8, b: u32 }; type g = struct { a: u8, b: u32 }; fn f(x: h) g = x;") == 1);
};

@test fn unbounded_arrays() void = {
	assert(error_count("fn f(p: *[*]int) int = p[3];") == 0);
	assert(error_count("fn f(p: *[*]int) []int = p[..2];") == 0);
	assert(error_count("fn f(p: *[*]int) []int = p[1..];") == 1);
	assert(error_count("fn f(p: *[*]int) size = len(p);") == 1);
	assert(error_count("fn f(p: [*]int) int = 1;") == 1);
	assert(error_count("fn g(p: *[*]int) int = 1; fn f() int = { let a: [2]int = [1, 2]; return g(&a); };") == 0);
	assert(error_count("fn g(p: *[*]int) int = 1; fn f() int = { let a: [2]u8 = [1, 2]; return g(&a); };") == 1);
	assert(error_count("fn f(s: []u8) *[*]u8 = s: *[*]u8;") == 0);
	assert(error_count("fn f(s: []u8) *[*]int = s: *[*]int;") == 1);
};

@test fn undefined_values() void = {
	assert(error_count("fn f() int = { let x: int = @undefined; x = 1; return x; };") == 0);
	assert(error_count("fn f() int = { let x = @undefined; return 1; };") == 1);
	assert(error_count("type p = struct { a: int, b: int }; fn f() p = p { a = 1, b = @undefined };") == 0);
};
