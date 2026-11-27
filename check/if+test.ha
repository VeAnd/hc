@test fn factorial() void = {
	assert(error_count(
		"fn fact(n: int) int = { if (n <= 1) { return 1; }; return n * fact(n - 1); };") == 0);
};

@test fn booleans() void = {
	assert(error_count(
		"fn f(a: size, b: bool) bool = { let c: bool = 1 < a; if (c == b) { return false; } else if (c) { c = a != 2; }; return c; };") == 0);
};

@test fn returning_branches() void = {
	assert(error_count(
		"fn f(a: bool) int = { if (a) { return 1; } else { return 2; }; };") == 0);
	assert(error_count(
		"fn f(a: bool) int = { if (a) { return 1; }; };") == 1);
	assert(error_count(
		"fn f(a: bool) int = { if (a) return 1 else return 2; return 3; };") == 1);
};

@test fn condition_type() void = {
	assert(error_count("fn f(a: int) void = { if (a) return; };") == 1);
	assert(error_count("fn f() void = { if (1) return; };") == 1);
	assert(error_count(
		"type flag = bool; fn f(a: flag) void = { if (a) return; };") == 0);
};

@test fn comparison_types() void = {
	assert(error_count("fn f() int = 1 < 2;") == 1);
	assert(error_count("fn f(a: bool, b: bool) bool = a < b;") == 1);
	assert(error_count("fn f(a: int, b: size) bool = a == b;") == 1);
	assert(error_count("fn f() bool = 1 == true;") == 1);
};

@test fn discarded_branch_value() void = {
	assert(error_count("fn f() void = { if (true) 1; };") == 1);
};
