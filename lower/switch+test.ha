use ir;

fn count_jnz(src: str) size = {
	const out = compile(src);
	let n = 0z;
	for (let b .. out.funcs[0].blocks) {
		if (b.jump is ir::jnz) {
			n += 1;
		};
	};
	return n;
};

@test fn value_if() void = {
	// jedna větvicí instrukce, výsledek přes slot
	assert(count_jnz("fn f(c: bool) int = if (c) 1 else 2;") == 1);
};

@test fn switch_tests_each_option() void = {
	// tři možnosti = tři porovnání
	assert(count_jnz("fn f(a: int) int = switch (a) { case 1 => yield 1; case 2, 3 => yield 2; case => yield 0; };") == 3);
};

@test fn expandable_array_stores_every_slot() void = {
	const out = compile("fn f() [4]int = [1, 2...];");
	let stores = 0z;
	for (let b .. out.funcs[0].blocks) {
		for (let i .. b.insts) {
			if (i is ir::store) {
				stores += 1;
			};
		};
	};
	assert(stores == 4);
};

@test fn tuple_is_stored_by_offset() void = {
	const out = compile("fn f() (int, u8, u64) = (1, 2u8, 3u64);");
	let stores = 0z;
	for (let b .. out.funcs[0].blocks) {
		for (let i .. b.insts) {
			if (i is ir::store) {
				stores += 1;
			};
		};
	};
	assert(stores == 3);
};
