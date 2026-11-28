use ir;

@test fn field_offsets() void = {
	const out = compile(
		"type s = struct { a: u8, b: i64 }; fn f(p: *s) i64 = p.b; fn g(p: *s) u8 = p.a;");
	// alloc, store, čtení p, posun, čtení pole
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 5);
	const moved = insts[3] as ir::binary;
	assert(moved.class == ir::class::L);
	assert(moved.right as u64 == 8);
	assert((insts[4] as ir::load).bytes == 8);
	// první pole posun nepotřebuje
	assert(len(out.funcs[1].blocks[0].insts) == 4);
};

@test fn copy_by_alignment() void = {
	const out = compile(
		"type pt = struct { x: int, y: int }; fn f(a: *pt, b: *pt) void = { *a = *b; };");
	// 2x alloc a store, čtení a i b, dva kusy po 4 bajtech
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 12);
	assert((insts[6] as ir::load).bytes == 4);
	assert(insts[11] is ir::store);
};

@test fn literal_through_temporary() void = {
	const out = compile(
		"type pt = struct { x: int, y: int }; fn f() int = { let p: pt = pt { x = 1, y = 2 }; return p.y; };");
	// 2 sloty, literál (3), kopie (6), čtení pole (2)
	const insts = out.funcs[0].blocks[0].insts;
	assert(len(insts) == 13);
	assert((insts[0] as ir::alloc_slot).bytes == 8);
	assert((insts[1] as ir::alloc_slot).bytes == 8);
};
