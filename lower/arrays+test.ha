use ir;

@test fn constant_index() void = {
	const out = compile("fn f(a: *[4]int) int = a[2];");
	// alloc, store, čtení a, posun, čtení prvku; meze se nekontrolují
	assert(len(out.funcs[0].blocks) == 1);
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 5);
	assert((insts[3] as ir::binary).right as u64 == 8);
};

@test fn checked_index() void = {
	const out = compile("fn f(a: *[4]int, i: size) int = a[i];");
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 3);
	const inside = blocks[0].insts[len(blocks[0].insts) - 1] as ir::compare;
	assert(inside.rel == ir::relation::ULT);
	assert(inside.right as u64 == 4);
	assert(blocks[0].jump is ir::jnz);
	assert((blocks[1].insts[0] as ir::call).symbol == "abort");
	// násobení, sčítání a čtení
	assert(len(blocks[2].insts) == 3);
};

@test fn narrow_index() void = {
	const out = compile("fn f(a: *[4]u8, i: u8) u8 = a[i];");
	const blocks = out.funcs[0].blocks;
	// index se před porovnáním rozšíří na 64 bitů
	const wide = blocks[0].insts[6] as ir::extend;
	assert(wide.class == ir::class::L && wide.bytes == 4);
	// prvek o velikosti 1 se nenásobí
	assert(len(blocks[2].insts) == 2);
};

@test fn large_copy() void = {
	const out = compile(
		"fn f(a: *[32]i64, b: *[32]i64) void = { *a = *b; };");
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 7);
	const copy = insts[6] as ir::call;
	assert(copy.symbol == "memmove");
	assert(copy.args[2].value as u64 == 256);
};

@test fn length_is_constant() void = {
	const out = compile(
		"fn f() size = { let a: [5]u8 = [1, 2, 3, 4, 5]; return len(a); };");
	const last = out.funcs[0].blocks[0].jump as ir::ret;
	assert(last.value as u64 == 5);
};
