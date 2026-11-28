@test fn loop_factorial() void = {
	assert(error_count(
		"fn fact(n: int) int = { let r: int = 1; for (let i: int = 2; i <= n; i = i + 1) { r = r * i; }; return r; };") == 0);
};

@test fn exit_outside_loop() void = {
	assert(error_count("fn f() void = { break; };") == 1);
	assert(error_count("fn f() void = { continue; };") == 1);
	assert(error_count("fn f() void = { for (true; break) void; };") == 1);
};

@test fn loop_termination() void = {
	assert(error_count(
		"fn f() int = { for (true) { continue; }; };") == 0);
	assert(error_count("fn f() int = { for (true) { break; }; };") == 1);
	assert(error_count(
		"fn f() int = { for (true) { for (true) { break; }; }; };") == 0);
	assert(error_count(
		"fn f(a: bool) int = { for (a) { return 1; }; };") == 1);
	assert(error_count(
		"fn f() void = { for (true) { break; return; }; };") == 1);
};

@test fn loop_scope() void = {
	assert(error_count(
		"fn f() int = { for (let i: int = 0; i < 3; i = i + 1) void; return i; };") == 1);
};

@test fn loop_condition_and_step() void = {
	assert(error_count("fn f() void = { for (1) void; };") == 1);
	assert(error_count("fn f() void = { for (true; return) void; };") == 1);
};
