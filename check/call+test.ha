@test fn calls() void = {
	assert(error_count(
		"fn answer() int = add(40, 2); fn add(a: int, b: int) int = a + b;") == 0);
	assert(error_count(
		"fn f(a: int) void = { a = 1; }; fn g() void = { f(2); return f(3); };") == 0);
};

@test fn argument_count() void = {
	assert(error_count(
		"fn f(a: int) int = a; fn g() int = f();") == 1);
};

@test fn argument_type() void = {
	assert(error_count(
		"fn f(a: size) int = 1; fn g(b: int) int = f(b);") == 1);
};

@test fn call_result_type() void = {
	assert(error_count(
		"fn f() size = 1; fn g() int = f();") == 1);
};

@test fn not_a_function() void = {
	assert(error_count(
		"def x: int = 1; fn g() int = x();") == 1);
	assert(error_count(
		"fn g(g: int) int = g();") == 1);
	assert(error_count("fn g() int = h();") == 1);
};

@test fn parameter_errors() void = {
	assert(error_count("fn f(a: int, a: int) void = void;") == 1);
	assert(error_count(
		"type s = struct { x: void }; fn f(a: s) void = void;") == 1);
	assert(error_count(
		"fn f(a: int) void = void; fn g() int = a;") == 1);
	assert(error_count("export fn main(a: int) void = void;") == 1);
};
