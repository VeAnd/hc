use ast;
use check;
use ir;
use parse;
use strings;

@test fn parameters_and_call() void = {
	const src = "fn add(a: int, b: int) int = a + b; export fn answer() int = add(40, 2);";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;
	assert(len(ctx.diags) == 0);

	const out = program(ctx.funcs)!;
	assert(len(out.funcs) == 2);
	// 2x alloc a store, 2x load, add
	assert(len(out.funcs[0].params) == 2);
	assert(len(out.funcs[0].blocks[0].insts) == 7);
	const c = out.funcs[1].blocks[0].insts[0] as ir::call;
	assert(c.symbol == "add");
	assert(len(c.args) == 2);
	assert(c.args[0].value as u64 == 40);
};
