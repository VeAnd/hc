@test fn library_names() void = {
	let ctx = context { ... };
	run(&ctx, "fn memcmp(x: int) int = x; let memmove: int = 3; fn f() int = memcmp(memmove);");
	assert(len(ctx.diags) == 0);
	assert(ctx.funcs[0].symbol == "memcmp.0");
	assert(ctx.globals[0].symbol == "memmove.0");
	const body = ctx.funcs[1].body as *expr;
	assert((body.value as call).symbol == "memcmp.0");
	assert(((body.value as call).args[0].value as access).target.name
		== "memmove.0");
};

@test fn library_declarations() void = {
	// bez těla a hodnoty jde o funkci a proměnnou definovanou jinde
	let ctx = context { ... };
	run(&ctx, "fn memcmp(x: int) int; let memmove: int; fn f() int = memcmp(memmove);");
	assert(len(ctx.diags) == 0);
	const body = ctx.funcs[1].body as *expr;
	assert((body.value as call).symbol == "memcmp");
};

@test fn exported_library_names() void = {
	assert(error_count("export fn memcmp() void = void;") == 1);
	assert(error_count("export let memmove: int = 1;") == 1);
	assert(error_count("export fn memcmp() void;") == 0);
};

@test fn symbol_replaces_name() void = {
	let ctx = context { ... };
	run(&ctx, "@symbol(\"puts\") fn c::print(x: int) void; @symbol(\"x.y\") let v: int = 1; fn f() void = c::print(v);");
	assert(len(ctx.diags) == 0);
	assert(ctx.globals[0].symbol == "x.y");
	const body = ctx.funcs[1].body as *expr;
	assert((body.value as call).symbol == "puts");
};

@test fn symbol_main() void = {
	// pravidlo pro "main" se řídí symbolem, ne jménem
	assert(error_count("@symbol(\"main\") fn start() void = void;") == 1);
	assert(error_count(
		"export @symbol(\"main\") fn start() void = void;") == 0);
	assert(error_count(
		"export @symbol(\"other\") fn main() int = 1;") == 0);
};
