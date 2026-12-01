use ir;

@test fn c_variadic_lowering() void = {
	const out = compile(
		"fn f(a: int, ...) int; export fn g(x: int, ...) void = { f(1, 2); f(x); };");
	assert(out.funcs[0].variadic);
	let found = 0;
	for (let i .. out.funcs[0].blocks[0].insts) {
		match (i) {
		case let c: ir::call =>
			assert(c.fixed as size == 1);
			assert(len(c.args) == (if (found == 0) 2z else 1z));
			found += 1;
		case => void;
		};
	};
	assert(found == 2);
};

@test fn collected_lowering() void = {
	const out = compile("fn f(a: int...) void; fn g() void = f(1, 2);");
	assert(!out.funcs[0].variadic);
	let calls = 0;
	for (let i .. out.funcs[0].blocks[0].insts) {
		match (i) {
		case let c: ir::call =>
			assert(c.fixed is void);
			assert(len(c.args) == 1);
			assert(c.args[0].class is ir::aggregate);
			calls += 1;
		case => void;
		};
	};
	assert(calls == 1);
};
