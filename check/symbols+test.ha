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
