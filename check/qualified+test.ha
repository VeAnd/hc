@test fn qualified_symbols() void = {
	let ctx = context { ... };
	run(&ctx, "let a::v: int = 1; fn a::b::f(x: int) int = x; fn g() int = a::b::f(a::v);");
	assert(len(ctx.diags) == 0);
	assert(ctx.globals[0].symbol == "a.v");
	assert(ctx.funcs[0].symbol == "a.b.f");
	assert(ctx.funcs[1].symbol == "g");
	const body = ctx.funcs[1].body as *expr;
	assert((body.value as call).symbol == "a.b.f");
	assert(((body.value as call).args[0].value as access).target.name
		== "a.v");
};

@test fn qualified_prototype() void = {
	// bez těla jde o funkci definovanou jinde
	let ctx = context { ... };
	run(&ctx, "fn a::f() int; fn g() int = a::f();");
	assert(len(ctx.diags) == 0);
	const body = ctx.funcs[1].body as *expr;
	assert((body.value as call).symbol == "a.f");
};

@test fn qualified_main() void = {
	// pravidlo pro "main" se jmen s "::" netýká
	let ctx = context { ... };
	run(&ctx, "fn a::main(x: int) int = x;");
	assert(len(ctx.diags) == 0);
	assert(ctx.funcs[0].symbol == "a.main");
};

@test fn qualified_library_names() void = {
	let ctx = context { ... };
	run(&ctx, "export fn a::memcmp() void = void; export let a::memmove: int = 1;");
	assert(len(ctx.diags) == 0);
	assert(ctx.funcs[0].symbol == "a.memcmp");
	assert(ctx.globals[0].symbol == "a.memmove");
};

@test fn local_and_qualified_name() void = {
	// lokální proměnná "a" nezastíní "a::f"
	assert(error_count(
		"fn a::f() int = 1; fn g() int = { let a: int = 2; return a::f() + a; };") == 0);
	assert(error_count("fn a::f() int = 1; fn g() int = f();") == 1);
};
