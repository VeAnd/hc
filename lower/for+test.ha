use ir;

@test fn loop_with_step() void = {
	const out = compile(
		"fn f(n: int) void = { for (let i: int = 0; i < n; i = i + 1) void; };");
	// start, podmínka, tělo, krok, konec
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 5);
	assert((blocks[0].jump as ir::jmp).target == blocks[1].label);
	assert(blocks[1].jump is ir::jnz);
	assert((blocks[2].jump as ir::jmp).target == blocks[3].label);
	assert((blocks[3].jump as ir::jmp).target == blocks[1].label);
	assert(blocks[4].jump is ir::ret);
};

@test fn loop_break() void = {
	const out = compile(
		"fn f() int = { for (true) { break; }; return 1; };");
	// start, podmínka, tělo, konec
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 4);
	assert((blocks[1].jump as ir::jmp).target == blocks[2].label);
	assert((blocks[2].jump as ir::jmp).target == blocks[3].label);
};

@test fn endless_loop() void = {
	const out = compile("fn f() int = { for (true) { continue; }; };");
	const blocks = out.funcs[0].blocks;
	assert(len(blocks) == 3);
	assert((blocks[2].jump as ir::jmp).target == blocks[1].label);
};
