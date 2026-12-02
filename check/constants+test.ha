@test fn constant_expressions() void = {
	assert(error_count(
		"def A: int = 6 * 7; def B: bool = A == 42 && !false; fn f() int = { if (B) return A; return 0; };") == 0);
	assert(error_count(
		"fn f() int = B; def B: int = A + 1; def A: int = 1;") == 0);
	assert(error_count(
		"def N: int = -5; let g: int = N * 2; fn f() int = g + N;") == 0);
};

@test fn constant_zero_division() void = {
	assert(error_count(
		"def Z: int = 1 - 1; fn f() int = 1 / Z;") == 1);
	assert(error_count("def A: int = 1 % (2 - 2);") == 1);
	assert(error_count("fn f(a: int) int = a / (3 - 3);") == 1);
};

@test fn constant_errors() void = {
	assert(error_count("def A: int = B; def B: int = A;") == 1);
	assert(error_count("def A = [1, 2];") == 1);
	assert(error_count("def A: int = nic; fn f() int = A;") == 1);
	assert(error_count("def A: int = f(); fn f() int = 1;") == 1);
	assert(error_count("def A: int = 1; fn f() size = A;") == 1);
	assert(error_count("def A: int = 1; fn f() void = { A = 2; };") == 1);
	assert(error_count(
		"def A: int = 1; fn f() void = { let p: *int = &A; };") == 1);
};

@test fn global_variables() void = {
	assert(error_count(
		"let n: int = 1; const k: size = 2; fn f() int = { n += 1; let p: *int = &n; *p = n; return n; };") == 0);
	// lokální jméno zastíní globální
	assert(error_count("let n: int = 1; fn f(n: size) size = n;") == 0);
	// bez hodnoty jde o proměnnou definovanou jinde
	assert(error_count("let x: int; fn f() int = x;") == 0);
};

@test fn global_errors() void = {
	assert(error_count("const k: int = 1; fn f() void = { k = 2; };") == 1);
	assert(error_count(
		"const k: int = 1; fn f() void = { let p: *int = &k; };") == 1);
	assert(error_count("let a: int = 1; let b: int = a;") == 1);
	assert(error_count("let x: int = x;") == 1);
	assert(error_count("let a = []; fn f() int = 1;") == 1);
};

@test fn global_data() void = {
	let ctx = context { ... };
	run(&ctx, "export let g: int = -2147483648; let b: bool = 1 < 2;");
	assert(len(ctx.diags) == 0);
	assert(len(ctx.globals) == 2);
	assert(ctx.globals[0].exported);
	assert(ctx.globals[0].value: i64 == -2147483648);
	assert(ctx.globals[1].value == 1);
};
