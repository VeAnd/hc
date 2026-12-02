use ir;

fn ops(src: str) []ir::op = {
	const out = compile(src);
	let result: []ir::op = [];
	for (let inst .. out.funcs[0].blocks[0].insts) {
		match (inst) {
		case let b: ir::binary =>
			append(result, b.op)!;
		case => void;
		};
	};
	return result;
};

@test fn bit_operations() void = {
	const o = ops("fn f(a: int, b: int) int = a & b | a ^ b;");
	assert(len(o) == 3);
	assert(o[0] == ir::op::AND);
	assert(o[1] == ir::op::XOR);
	assert(o[2] == ir::op::OR);
};

@test fn shifts() void = {
	assert(ops("fn f(a: int) int = a << 3;")[0] == ir::op::SHL);
	assert(ops("fn f(a: int) int = a >> 3;")[0] == ir::op::SAR);
	assert(ops("fn f(a: uint) uint = a >> 3;")[0] == ir::op::SHR);
	assert(ops("fn f(a: u8) u8 = a >> 3;")[0] == ir::op::SHR);
	assert(ops("fn f(a: i8) i8 = a >> 3;")[0] == ir::op::SAR);
};

@test fn complement() void = {
	const o = ops("fn f(a: u8) u8 = ~a;");
	assert(o[0] == ir::op::XOR);
	const q = ops("fn f(a: i64) i64 = ~a;");
	assert(q[0] == ir::op::XOR);
};

@test fn logical_xor_does_not_branch() void = {
	const out = compile("fn f(a: bool, b: bool) bool = a ^^ b;");
	assert(len(out.funcs[0].blocks) == 1);
	assert(ops("fn f(a: bool, b: bool) bool = a ^^ b;")[0] == ir::op::XOR);
};
