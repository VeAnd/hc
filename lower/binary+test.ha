use ast;
use check;
use ir;
use parse;
use strings;

@test fn arithmetic() void = {
	const src = "export fn answer() int = (2 + 5) * 6;";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;

	const out = program(ctx.funcs)!;
	const block = out.funcs[0].blocks[0];
	assert(len(block.insts) == 2);
	assert((block.insts[0] as ir::binary).op == ir::op::ADD);
	assert((block.insts[1] as ir::binary).op == ir::op::MUL);
	const result = (block.jump as ir::ret).value as ir::temp;
	assert(result.id == 1);
};
