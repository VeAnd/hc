use ir;

@test fn aggregate_signature() void = {
	const out = compile(
		"type pt = struct { x: int, y: int }; fn f(p: pt) pt = p;");
	const f = out.funcs[0];
	const shape = f.params[0].class as ir::aggregate;
	assert(shape.bytes == 8 && shape.alignment == 4);
	assert((f.result as ir::aggregate).bytes == 8);
	// slot a zkopírování parametru ve dvou kusech, výsledkem je adresa
	const insts = f.blocks[0].insts;
	assert(len(insts) == 7);
	const slot = (insts[0] as ir::alloc_slot).dest;
	const value = (f.blocks[0].jump as ir::ret).value as ir::temp;
	assert(value.id == slot.id);
};

@test fn earlier_argument_is_copied() void = {
	const out = compile(
		"type pt = struct { x: int }; fn g(a: pt, b: int) void; fn f(p: pt) void = { g(p, 1); };");
	assert(slot_count(out.funcs[0].blocks[0].insts) == 2);
};

@test fn last_argument_is_not_copied() void = {
	const out = compile(
		"type pt = struct { x: int }; fn g(a: int, b: pt) void; fn f(p: pt) void = { g(1, p); };");
	assert(slot_count(out.funcs[0].blocks[0].insts) == 1);
};

@test fn aggregate_result_of_call() void = {
	const out = compile("fn g() [4]u8; fn f() u8 = g()[2];");
	const insts = out.funcs[0].blocks[0].insts;
	// volání, posun a čtení prvku
	assert(len(insts) == 3);
	const result = (insts[0] as ir::call).result as ir::call_result;
	const shape = result.class as ir::aggregate;
	assert(shape.bytes == 4 && shape.alignment == 1);
};

fn slot_count(insts: []ir::inst) size = {
	let n = 0z;
	for (let i .. insts) {
		if (i is ir::alloc_slot) {
			n += 1;
		};
	};
	return n;
};
