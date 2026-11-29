use ast;

// struct { a: bool, b: size, c: int }
@test fn padding() void = {
	let s = unknown();
	assert(add_field(&s, builtin(ast::builtin::BOOL)) == 0);
	assert(add_field(&s, builtin(ast::builtin::SIZE)) == 8);
	assert(add_field(&s, builtin(ast::builtin::INT)) == 16);
	finish_struct(&s);
	assert(s.bytes == 24 && s.alignment == 8);
};

@test fn integer_ranges() void = {
	assert(largest(ast::builtin::I8) == 127);
	assert(largest(ast::builtin::U8) == 255);
	assert(largest(ast::builtin::INT) == 2147483647);
	assert(largest(ast::builtin::U64) == ~0u64);
	assert(is_signed(ast::builtin::I64));
	assert(!is_signed(ast::builtin::UINT));
	assert(!is_integer(ast::builtin::BOOL));
};

@test fn array_layout() void = {
	let s = store { ... };
	defer finish(&s);
	const narrow = lookup_builtin(&s, ast::builtin::U8)!;
	const wide = lookup_builtin(&s, ast::builtin::INT)!;
	const a = lookup_array(&s, wide, 3)!;
	assert(a.layout.bytes == 12 && a.layout.alignment == 4);
	assert(lookup_array(&s, wide, 3)! == a);
	assert(lookup_array(&s, wide, 4)! != a);
	assert(lookup_array(&s, narrow, 3)!.layout.bytes == 3);
};
