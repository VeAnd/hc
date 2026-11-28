use ir;

@test fn address_and_load() void = {
	const out = compile(
		"fn f() int = { let x: int = 1; let p: *int = &x; *p = 2; return *p; };");
	// 2x alloc, zápis x a p, čtení p, zápis *p, čtení p a *p
	const block = out.funcs[0].blocks[0];
	const insts = block.insts;
	assert(len(insts) == 8);
	const x = (insts[0] as ir::alloc_slot).dest;
	const stored = insts[3] as ir::store;
	assert(stored.class == ir::class::L);
	assert((stored.value as ir::temp).id == x.id);
	const loaded = insts[4] as ir::load;
	assert((insts[5] as ir::store).addr.id == loaded.dest.id);
	const result = (block.jump as ir::ret).value as ir::temp;
	assert(result.id == (insts[7] as ir::load).dest.id);
};

@test fn compound_evaluates_target_once() void = {
	const out = compile("fn f(p: *int) void = { *p += 2; };");
	// alloc, store parametru, čtení p, čtení *p, add, zápis *p
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 6);
	const addr = (insts[2] as ir::load).dest;
	assert((insts[3] as ir::load).addr.id == addr.id);
	assert((insts[4] as ir::binary).op == ir::op::ADD);
	assert((insts[5] as ir::store).addr.id == addr.id);
};
