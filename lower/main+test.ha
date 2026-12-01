use ir;

@test fn main_returns_zero() void = {
	const out = compile(
		"fn g() int = 42; export fn main() void = { if (g() == 1) { return; }; let x: int = g(); };");
	const f = out.funcs[1];
	assert(f.symbol == "main");
	assert(f.result as ir::class == ir::class::W);
	let returns = 0;
	for (let b .. f.blocks) {
		match (b.jump) {
		case let r: ir::ret =>
			assert(r.value as u64 == 0);
			returns += 1;
		case => void;
		};
	};
	assert(returns == 2);
};

@test fn other_void_function() void = {
	const out = compile("fn mainly() void = void;");
	assert(out.funcs[0].result is void);
	assert((out.funcs[0].blocks[0].jump as ir::ret).value is void);
};
