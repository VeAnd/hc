use ast;
use check;
use ir;
use parse;
use strings;

@test fn answer() void = {
	const src = "export fn answer() int = 42;";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;

	const out = program(ctx.funcs)!;
	assert(len(out.funcs) == 1);
	assert(out.funcs[0].result as ir::class == ir::class::W);
	const jump = out.funcs[0].blocks[0].jump as ir::ret;
	assert(jump.value as u64 == 42);
};
