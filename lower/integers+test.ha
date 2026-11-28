use ir;

@test fn narrow_arithmetic() void = {
	const out = compile("fn f(a: u8, b: u8) u8 = a + b;");
	// 2x alloc, 2x zápis, 2x čtení, součet a oříznutí na u8
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 8);
	const loaded = insts[4] as ir::load;
	assert(loaded.bytes == 1 && !loaded.signed);
	const sum = insts[6] as ir::binary;
	const result = insts[7] as ir::extend;
	assert(result.bytes == 1 && !result.signed);
	assert((result.value as ir::temp).id == sum.dest.id);
};

@test fn widening() void = {
	const out = compile("fn f(a: i8) i64 = a: i64;");
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 4);
	const loaded = insts[2] as ir::load;
	assert(loaded.bytes == 1 && loaded.signed);
	const wide = insts[3] as ir::extend;
	assert(wide.class == ir::class::L);
	assert(wide.bytes == 4 && wide.signed);
};

@test fn narrowing() void = {
	const out = compile(
		"fn f(a: i64) i16 = a: i16; fn g(a: u64) u32 = a: u32;");
	const short = out.funcs[0].blocks[0].insts[3] as ir::extend;
	assert(short.class == ir::class::W);
	assert(short.bytes == 2 && short.signed);
	assert(out.funcs[1].blocks[0].insts[3] is ir::truncate);
};

@test fn unsigned_compare() void = {
	const out = compile("fn f(a: u32, b: u32) bool = a < b;");
	const insts = out.funcs[0].blocks[0].insts;
	const last = insts[len(insts) - 1] as ir::compare;
	assert(last.rel == ir::relation::ULT);
};
