// defer a návěští smyček.

@test fn defers() void = {
	assert(error_count("fn g() void = void; fn f() void = { defer g(); g(); };") == 0);
	assert(error_count("fn g() void = void; fn f() void = { defer g(); defer g(); };") == 0);
	assert(error_count("fn g() void = void; fn f() void = { for (true) { defer g(); break; }; };") == 0);
	assert(error_count("fn g() void = void; fn f(c: bool) void = { if (c) defer g(); };") == 1);
	assert(error_count("fn f() int = { defer return 1; return 0; };") == 1);
	assert(error_count("fn f() void = { for (true) { defer break; }; };") == 1);
};

@test fn labels() void = {
	assert(error_count("fn f() void = { for :a (true) { for (true) { break :a; }; }; };") == 0);
	assert(error_count("fn f() void = { for :a (true) { for :b (true) { if (true) continue :a; break; }; break; }; };") == 0);
	assert(error_count("fn f() void = { for :a (true) { break :b; }; };") == 1);
	assert(error_count("fn f() void = { for (true) { break :a; }; };") == 1);
	assert(error_count("fn f() void = { break :a; };") == 1);
};
