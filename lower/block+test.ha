use ast;
use check;
use ir;
use parse;
use strings;

@test fn locals() void = {
	const src = "export fn answer() int = { let x: int = 6; const y: int = 7; x = x * y; return x; };";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;
	assert(len(ctx.diags) == 0);

	const out = program(ctx.funcs)!;
	const body = out.funcs[0].blocks[0];
	assert(len(body.insts) == 9);
	assert(body.insts[0] is ir::alloc_slot);
	assert(body.insts[1] is ir::alloc_slot);
	assert(body.insts[2] is ir::store);
	assert(body.insts[6] is ir::binary);
	const result = (body.jump as ir::ret).value as ir::temp;
	assert(result.id == 5);
};

@test fn nested_return() void = {
	const src = "export fn answer() int = { { return 42; }; };";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;
	assert(len(ctx.diags) == 0);

	const out = program(ctx.funcs)!;
	const jump = out.funcs[0].blocks[0].jump as ir::ret;
	assert(jump.value as u64 == 42);
};
