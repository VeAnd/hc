// Povýšení celých čísel a "..." v literálech polí.

@test fn promotion() void = {
	assert(error_count("fn f(a: u8, b: u16) u16 = a + b;") == 0);
	assert(error_count("fn f(a: u8) u64 = a;") == 0);
	assert(error_count("fn f(a: i8, b: i64) bool = a == b;") == 0);
	assert(error_count("fn g(a: u32) u32 = a; fn f(a: u8) u32 = g(a);") == 0);
	assert(error_count("fn f(a: int) i32 = a;") == 0);
	assert(error_count("fn f(a: u8) int = a;") == 1);
	assert(error_count("fn f(a: u16) u8 = a;") == 1);
	assert(error_count("fn f(a: int, b: i32) int = a + b;") == 1);
	assert(error_count("fn f(a: u8, b: i16) i16 = a + b;") == 1);
};

@test fn expandable_arrays() void = {
	assert(error_count("fn f() [4]int = [1, 2...];") == 0);
	assert(error_count("fn f() [2]int = [1, 2...];") == 0);
	assert(error_count("fn f() [2]int = [1, 2, 3...];") == 1);
	assert(error_count("fn f() void = { let a = [1...]; };") == 1);
	assert(error_count("fn f() [2]int = [1, 2];") == 0);
	assert(error_count("fn f() [3]int = [1, 2];") == 1);
};
