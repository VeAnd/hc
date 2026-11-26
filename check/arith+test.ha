use ast;

@test fn arithmetic_tree() void = {
	let ctx = context { ... };
	run(&ctx, "fn f() int = (2 + 5) * 6;");
	assert(len(ctx.diags) == 0);
	const body = ctx.funcs[0].body as *expr;
	const root = body.value as binary;
	assert(root.op == ast::binop::MUL);
};

@test fn arithmetic_type_errors() void = {
	let ctx = context { ... };
	run(&ctx, "fn f() int = 1 + void; fn g() void = 1 + 2;");
	assert(len(ctx.diags) == 2);
};

@test fn division_by_zero() void = {
	let ctx = context { ... };
	run(&ctx, "fn f() int = 1 / 0; fn g() size = 1 % 0;");
	assert(len(ctx.diags) == 2);
};
