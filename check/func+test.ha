use ast;
use parse;
use strings;

fn run(ctx: *context, src: str) void = {
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	unit(ctx, subs)!;
};

@test fn answer() void = {
	let ctx = context { ... };
	run(&ctx, "export fn answer() int = 42;");
	assert(len(ctx.diags) == 0);
	assert(len(ctx.funcs) == 1);
	assert(ctx.funcs[0].symbol == "answer");
	assert(ctx.funcs[0].exported);
	match (ctx.funcs[0].body) {
	case let body: *expr =>
		assert(body.value as u64 == 42);
	case null =>
		abort();
	};
};

@test fn result_through_alias() void = {
	let ctx = context { ... };
	run(&ctx, "fn f() t = 42; type t = int;");
	assert(len(ctx.diags) == 0);
};

@test fn wrong_result() void = {
	let ctx = context { ... };
	run(&ctx, "fn f() void = 1; fn g() int = void;");
	assert(len(ctx.diags) == 2);
};

@test fn valid_main() void = {
	let ctx = context { ... };
	run(&ctx, "export fn main() void = void;");
	assert(len(ctx.diags) == 0);
};

@test fn invalid_main() void = {
	let ctx = context { ... };
	run(&ctx, "export fn main() int = 42;");
	assert(len(ctx.diags) == 1);
};
