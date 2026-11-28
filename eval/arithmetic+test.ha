use ast;

@test fn int_wraps() void = {
	const sum = binary(ast::binop::ADD, kind::INT, 2147483647, 1) as u64;
	assert(sum: i64 == -2147483648);
	const same = binary(ast::binop::ADD, kind::SIZE, 2147483647, 1) as u64;
	assert(same == 2147483648);
};

@test fn signedness() void = {
	const minus_one = unary(ast::unop::NEG, kind::INT, 1);
	assert(binary(ast::binop::LT, kind::INT, minus_one, 0) as u64 == 1);
	assert(binary(ast::binop::LT, kind::SIZE, minus_one, 0) as u64 == 0);
	const minus_seven = unary(ast::unop::NEG, kind::INT, 7);
	const half = binary(ast::binop::DIV, kind::INT, minus_seven, 2) as u64;
	assert(half: i64 == -3);
};

@test fn zero_divisor() void = {
	assert(binary(ast::binop::DIV, kind::INT, 1, 0) is zero_division);
	assert(binary(ast::binop::MOD, kind::SIZE, 1, 0) is zero_division);
};

@test fn negation_of_bool() void = {
	assert(unary(ast::unop::NOT, kind::BOOL, 1) == 0);
	assert(unary(ast::unop::NOT, kind::BOOL, 0) == 1);
};
