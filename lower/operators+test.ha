use ir;

@test fn short_circuit_and() void = {
	const out = compile("fn f(a: bool, b: bool) bool = a && b;");
	// start, pravá strana, konec
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 3);
	const branch = blocks[0].jump as ir::jnz;
	assert(branch.if_true == blocks[1].label);
	assert(branch.if_false == blocks[2].label);
	assert((blocks[1].jump as ir::jmp).target == blocks[2].label);
	assert(blocks[2].jump is ir::ret);
};

@test fn short_circuit_or() void = {
	const out = compile("fn f(a: bool, b: bool) bool = a || b;");
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 3);
	const branch = blocks[0].jump as ir::jnz;
	assert(branch.if_true == blocks[2].label);
	assert(branch.if_false == blocks[1].label);
};

@test fn unary_operations() void = {
	const out = compile(
		"fn f(a: int) int = -a; fn g(a: bool) bool = !a;");
	// alloc, store, load a vlastní operace
	const neg = out.funcs[0].blocks[0].insts;
	assert(len(neg) == 4);
	assert((neg[3] as ir::binary).op == ir::op::SUB);
	assert((neg[3] as ir::binary).left as u64 == 0);
	const inverted = out.funcs[1].blocks[0].insts;
	assert(len(inverted) == 4);
	assert((inverted[3] as ir::compare).rel == ir::relation::EQ);
};
