@test fn logical_operators() void = {
	assert(error_count(
		"fn f(a: int, b: bool) bool = a > 0 && !b || a == -1;") == 0);
	assert(error_count(
		"type flag = bool; fn f(a: flag, b: flag) void = { if (a && !b) return; };") == 0);
	assert(error_count("fn f() bool = 1 && true;") == 1);
	assert(error_count("fn f() int = true || false;") == 1);
	assert(error_count("fn f(a: int) bool = !a;") == 1);
};

@test fn unary_minus() void = {
	assert(error_count("fn f(a: int) int = -a + -2147483648;") == 0);
	assert(error_count("def x: int = -1;") == 0);
	assert(error_count("fn f() int = 2147483648;") == 1);
	assert(error_count("fn f() int = -2147483649;") == 1);
	assert(error_count("fn f(a: size) size = -a;") == 1);
};

@test fn compound_assignment() void = {
	assert(error_count(
		"fn f() int = { let x: int = 1; x += 2; x -= 1; x *= 3; x /= 2; x %= 2; return x; };") == 0);
	assert(error_count(
		"fn f() void = { const x: int = 1; x += 1; };") == 1);
	assert(error_count(
		"fn f() void = { let x: bool = true; x += true; };") == 1);
	assert(error_count(
		"fn f() void = { let x: int = 1; x /= 0; };") == 1);
};
