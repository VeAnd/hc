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
