fn error_count(src: str) size = {
	let ctx = context { ... };
	run(&ctx, src);
	return len(ctx.diags);
};

@test fn local_variables() void = {
	assert(error_count("fn f() int = { let x: int = 6; const y: int = 7; x = x * y; return x; };") == 0);
};

@test fn constant_assignment() void = {
	assert(error_count(
		"fn f() void = { const x: int = 1; x = 2; };") == 1);
};

@test fn missing_return() void = {
	assert(error_count("fn f() int = { let x: int = 1; };") == 1);
};

@test fn unreachable_code() void = {
	assert(error_count("fn f() void = { return; return; };") == 1);
};

@test fn block_scope() void = {
	assert(error_count(
		"fn f() int = { { let x: int = 1; }; return x; };") == 1);
};

@test fn variable_type() void = {
	assert(error_count(
		"fn f() int = { let x: size = 1; return x; };") == 1);
};

@test fn shadowing() void = {
	assert(error_count(
		"fn f() int = { let x: int = 1; { let x: size = 2; x = 3; }; return x; };") == 0);
};

@test fn initializer_scope() void = {
	assert(error_count(
		"fn f() int = { let x: int = x; return x; };") == 1);
};
