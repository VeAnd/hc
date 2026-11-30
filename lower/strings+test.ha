use ir;

@test fn string_global() void = {
	const out = compile(`export let s: str = "ahoj"; const e: str = "";`);
	assert(len(out.data) == 3);
	const bytes = out.data[0];
	assert(!bytes.exported && bytes.value as ir::text == "ahoj");
	const s = out.data[1].value as ir::string_header;
	assert(out.data[1].symbol == "s" && out.data[1].bytes == 8);
	assert(s.symbol == bytes.symbol && s.length == 4);
	// prázdný řetězec nemá žádné bajty
	assert((out.data[2].value as ir::string_header).length == 0);
};

@test fn string_literal() void = {
	const out = compile(`fn f() str = "ahoj";`);
	assert(len(out.data) == 1);
	assert(out.data[0].value as ir::text == "ahoj");
	const f = out.funcs[0];
	assert((f.result as ir::aggregate).bytes == 24);
	const insts = f.blocks[0].insts;
	// slot, adresa bajtů, tři zápisy hlavičky
	assert((insts[0] as ir::alloc_slot).bytes == 24);
	assert((insts[1] as ir::symbol_addr).symbol == out.data[0].symbol);
	assert(((insts[2] as ir::store).value as ir::temp).id
		== (insts[1] as ir::symbol_addr).dest.id);
};

@test fn empty_literal() void = {
	const out = compile(`fn f() str = "";`);
	assert(len(out.data) == 0);
	const insts = out.funcs[0].blocks[0].insts;
	assert((insts[1] as ir::store).value as u64 == 0);
};

@test fn string_comparison() void = {
	const out = compile("fn f(a: str, b: str) bool = a == b;");
	const blocks = out.funcs[0].blocks;
	// délky, obsah jen při shodě délek, výsledek
	assert(len(blocks) == 3);
	assert(blocks[0].jump is ir::jnz);
	let calls = 0;
	for (let i .. blocks[1].insts) {
		match (i) {
		case let c: ir::call =>
			assert(c.symbol == "memcmp" && len(c.args) == 3);
			calls += 1;
		case => void;
		};
	};
	assert(calls == 1);
};
