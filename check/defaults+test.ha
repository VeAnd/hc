// Výchozí hodnoty parametrů a "..." v unii.

@test fn default_parameters() void = {
	assert(error_count("fn g(a: int, b: int = 5) int = a + b; fn f() int = g(1) + g(1, 2);") == 0);
	assert(error_count("fn g(a: int, b: int = 5) int = a + b; fn f() int = g();") == 1);
	assert(error_count("fn g(a: int, b: int = 5) int = a + b; fn f() int = g(1, 2, 3);") == 1);
	assert(error_count("fn g(a: int = 5, b: int) int = a + b;") == 1);
	assert(error_count("fn g(a: int, b: int = nothing) int = a + b;") == 1);
	assert(error_count("fn h() int = 1; fn g(a: int, b: int = h()) int = a + b;") == 1);
	assert(error_count("fn g(a: int, b: int = 1, c: int...) int = a + b; fn f() int = g(1);") == 0);
};

@test fn union_spread() void = {
	assert(error_count("type a = (i8 | i16); type b = (...a | bool); fn f() b = true;") == 0);
};
