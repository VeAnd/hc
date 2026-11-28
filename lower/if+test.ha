use ast;
use check;
use ir;
use parse;
use strings;

fn compile(src: str) ir::program = {
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs: []ast::subunit = [];
	append(subs, parse::subunit(&p)!)!;
	let ctx = check::context { ... };
	check::unit(&ctx, subs)!;
	assert(len(ctx.diags) == 0);
	return program(ctx.funcs, ctx.globals...)!;
};

@test fn factorial() void = {
	const out = compile(
		"fn fact(n: int) int = { if (n <= 1) { return 1; }; return n * fact(n - 1); };");
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 3);
	assert(blocks[0].jump is ir::jnz);
	assert((blocks[1].jump as ir::ret).value as u64 == 1);
	assert(blocks[2].jump is ir::ret);
};

@test fn slots_in_entry_block() void = {
	const out = compile(
		"fn f(a: bool) int = { if (a) { let x: int = 1; return x; }; return 0; };");
	const entry = out.funcs[0].blocks[0];
	assert(entry.insts[0] is ir::alloc_slot);
	assert(entry.insts[1] is ir::alloc_slot);
	assert((entry.insts[2] as ir::store).bytes == 1);
	assert((entry.insts[3] as ir::load).bytes == 1);
};

@test fn join_block() void = {
	const out = compile(
		"fn f(a: bool) int = { let x: int = 0; if (a) x = 1 else x = 2; return x; };");
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 4);
	assert((blocks[1].jump as ir::jmp).target == blocks[3].label);
	assert((blocks[2].jump as ir::jmp).target == blocks[3].label);
};
