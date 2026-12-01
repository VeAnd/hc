use ir;

@test fn qualified_lowering() void = {
	const out = compile(
		"let a::v: int = 1; fn a::f() int = a::v; export fn a::main() int = a::f();");
	assert(out.data[0].symbol == "a.v");
	assert(out.funcs[0].symbol == "a.f");
	const read = out.funcs[0].blocks[0].insts[0] as ir::symbol_addr;
	assert(read.symbol == "a.v");
	const main_func = out.funcs[1];
	assert(main_func.symbol == "a.main");
	// není to hlavní funkce, takže výsledek nenahradí nula
	const call_inst = main_func.blocks[0].insts[0] as ir::call;
	assert(call_inst.symbol == "a.f");
	const value = (main_func.blocks[0].jump as ir::ret).value;
	assert(value is ir::temp);
};
