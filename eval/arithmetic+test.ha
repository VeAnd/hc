use ast;

@test fn int_wraps() void = {
	const sum = binary(ast::binop::ADD, ast::builtin::INT, 2147483647, 1) as u64;
	assert(sum: i64 == -2147483648);
	const same = binary(ast::binop::ADD, ast::builtin::SIZE, 2147483647, 1) as u64;
	assert(same == 2147483648);
};

@test fn signedness() void = {
	const minus_one = unary(ast::unop::NEG, ast::builtin::INT, 1);
	assert(binary(ast::binop::LT, ast::builtin::INT, minus_one, 0) as u64 == 1);
	assert(binary(ast::binop::LT, ast::builtin::SIZE, minus_one, 0) as u64 == 0);
	const minus_seven = unary(ast::unop::NEG, ast::builtin::INT, 7);
	const half = binary(ast::binop::DIV, ast::builtin::INT, minus_seven, 2) as u64;
	assert(half: i64 == -3);
};

@test fn zero_divisor() void = {
	assert(binary(ast::binop::DIV, ast::builtin::INT, 1, 0) is zero_division);
	assert(binary(ast::binop::MOD, ast::builtin::SIZE, 1, 0) is zero_division);
};

@test fn negation_of_bool() void = {
	assert(unary(ast::unop::NOT, ast::builtin::BOOL, 1) == 0);
	assert(unary(ast::unop::NOT, ast::builtin::BOOL, 0) == 1);
};

@test fn narrow_types() void = {
	const wrapped = truncate(ast::builtin::I8, 200);
	assert(wrapped: i64 == -56);
	assert(truncate(ast::builtin::U8, 300) == 44);
	assert(truncate(ast::builtin::U16, 65536) == 0);
	assert(binary(ast::binop::ADD, ast::builtin::U8, 200, 100) as u64 == 44);
};

@test fn smallest_by_minus_one() void = {
	const min = truncate(ast::builtin::I64, 9223372036854775808);
	const minus_one = unary(ast::unop::NEG, ast::builtin::I64, 1);
	const q = binary(ast::binop::DIV, ast::builtin::I64, min, minus_one);
	assert(q as u64 == min);
	const r = binary(ast::binop::MOD, ast::builtin::I64, min, minus_one);
	assert(r as u64 == 0);
};

@test fn bit_operations() void = {
	assert(binary(ast::binop::BAND, ast::builtin::U8, 0xf0, 0x3c) as u64 == 0x30);
	assert(binary(ast::binop::BOR, ast::builtin::U8, 0xf0, 0x0f) as u64 == 0xff);
	assert(binary(ast::binop::BXOR, ast::builtin::U8, 0xff, 0x0f) as u64 == 0xf0);
	assert(binary(ast::binop::LXOR, ast::builtin::BOOL, 1, 1) as u64 == 0);
	assert(unary(ast::unop::BNOT, ast::builtin::U8, 0x0f) == 0xf0);
	assert(unary(ast::unop::BNOT, ast::builtin::I32, 0): i64 == -1);
};

@test fn shifts() void = {
	assert(binary(ast::binop::SHL, ast::builtin::U8, 0x81, 1) as u64 == 0x02);
	assert(binary(ast::binop::SHL, ast::builtin::INT, 1, 31) as u64: i64 == -2147483648);
	assert(binary(ast::binop::SHR, ast::builtin::U32, 0x80000000, 31) as u64 == 1);
	// vpravo se znaménkem se rozšiřuje znaménko
	const minus_eight = unary(ast::unop::NEG, ast::builtin::INT, 8);
	assert(binary(ast::binop::SHR, ast::builtin::INT, minus_eight, 1) as u64: i64 == -4);
	assert(binary(ast::binop::SHR, ast::builtin::U64, ~0u64, 60) as u64 == 15);
};
