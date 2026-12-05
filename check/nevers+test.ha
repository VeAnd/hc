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
