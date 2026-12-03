// N-tice.

@test fn tuples() void = {
	assert(error_count("fn f() (int, str) = (1, \"a\");") == 0);
	assert(error_count("fn f(t: (int, int)) int = t.0 + t.1;") == 0);
	assert(error_count("fn f() int = { let t = (1, 2); return t.1; };") == 0);
	assert(error_count("fn f() int = { let (a, b) = (1, 2); return a + b; };") == 0);
	assert(error_count("fn f() int = { let (a, _) = (1, 2); return a; };") == 0);
	assert(error_count("fn f() (int, (int, u8)) = (1, (2, 3u8));") == 0);
	assert(error_count("fn f() (int, int) = (1, 2, 3);") == 1);
	assert(error_count("fn f() (int, u8) = (1, 2, 3);") == 1);
	assert(error_count("fn f() int = { let t = (1, 2); return t.2; };") == 1);
	assert(error_count("fn f() int = { let (a, b, c) = (1, 2); return 0; };") == 1);
	assert(error_count("fn f() int = { let (a, b) = 5; return 0; };") == 1);
	assert(error_count("fn f() int = { const (a, b) = (1, 2); a = 3; return a; };") == 1);
	assert(error_count("fn f() (int, int) = 5;") == 1);
};
