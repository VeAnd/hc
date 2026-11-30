use ir;

@test fn global_access() void = {
	const out = compile("let n: int = 5; fn f() int = { n = 7; return n; };");
	assert(len(out.data) == 1);
	assert(out.data[0].symbol == "n");
	assert(out.data[0].bytes == 4 && out.data[0].value as u64 == 5);
	// adresa, zápis, adresa, čtení
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 4);
	assert((insts[0] as ir::symbol_addr).symbol == "n");
	assert((insts[1] as ir::store).addr.id
		== (insts[0] as ir::symbol_addr).dest.id);
	assert((insts[3] as ir::load).addr.id
		== (insts[2] as ir::symbol_addr).dest.id);
};

@test fn constant_is_substituted() void = {
	const out = compile("def N: int = 2 * 3; fn f() int = N * 7;");
	assert(len(out.data) == 0);
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 1);
	assert((insts[0] as ir::binary).left as u64 == 6);
};
