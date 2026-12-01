@test fn collected_arguments() void = {
	assert(error_count(
		"fn f(a: int, b: u8...) size = len(b); fn g() size = f(1) + f(1, 2) + f(1, 2, 3,);") == 0);
	assert(error_count(
		"type p = struct { x: int }; fn f(a: p...) void = void; fn g(v: p) void = f(v, p { x = 2 });") == 0);
	assert(error_count(
		"fn f(a: u8...) void = void; fn g() void = f(256);") == 1);
	assert(error_count(
		"fn f(a: int, b: int...) void = void; fn g() void = f();") == 1);
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: []int) void = f(s);") == 1);
};

@test fn spread_arguments() void = {
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: []int, p: *[2]int) void = { let a: [3]int = [1, 2, 3]; f(s...); f(a...); f(p...); f(&a...); f(a[1..]...); f([]...); };") == 0);
	assert(error_count(
		"type list = []int; fn f(a: int...) void = void; fn g(s: list) void = f(s...);") == 0);
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: []u8) void = f(s...);") == 1);
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: *[]int) void = f(s...);") == 1);
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: int) void = f(s...);") == 1);
	assert(error_count(
		"fn f(a: int...) void = void; fn g(s: []int) void = f(1, s...);") == 1);
	assert(error_count(
		"fn f(a: int, b: int...) void = void; fn g(s: []int) void = f(s...);") == 1);
	assert(error_count(
		"fn f(a: []int) void = void; fn g(s: []int) void = f(s...);") == 1);
	assert(error_count(
		"fn f(a: int, ...) void; fn g(s: []int) void = f(1, s...);") == 1);
};

@test fn c_variadic_arguments() void = {
	assert(error_count(
		"fn f(a: int, ...) int; fn g(p: *u8, c: i8) void = { f(1); f(1, 2, -3, true, p, c, &c, f(2)); };") == 0);
	assert(error_count(
		"fn f(...) void; fn g() void = { f(); f(5000000000: i64); };") == 0);
	assert(error_count(
		"fn f(a: int, ...) int = a; fn g() int = f();") == 1);
	assert(error_count("fn f(...) void; fn g() void = f(\"a\");") == 1);
	assert(error_count(
		"fn f(...) void; fn g(s: []int) void = f(s);") == 1);
	assert(error_count("fn f(...) void; fn g() void = f(void);") == 1);
	assert(error_count("fn f(...) void; fn g() void = f(x);") == 1);
};
