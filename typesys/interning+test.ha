use ast;

@test fn each_type_once() void = {
	let s = store { ... };
	defer finish(&s);
	const a = lookup_builtin(&s, ast::builtin::INT)!;
	const b = lookup_builtin(&s, ast::builtin::INT)!;
	assert(a == b);
	assert(lookup_pointer(&s, a)! == lookup_pointer(&s, b)!);
	assert(new_alias(&s, "x")! != new_alias(&s, "x")!);
};

// type node = struct { value: int, next: *node };
@test fn recursive_alias() void = {
	let s = store { ... };
	defer finish(&s);
	const node = new_alias(&s, "node")!;
	let fields: []field = [];
	append(fields, field {
		name = "value",
		off = 0,
		_type = lookup_builtin(&s, ast::builtin::INT)!,
	})!;
	append(fields, field {
		name = "next",
		off = 0,
		_type = lookup_pointer(&s, node)!,
	})!;
	complete_alias(node, lookup_struct(&s, fields)!);
	assert(node.layout.bytes == 16);
	match (dealias(node).repr) {
	case let st: struct_type =>
		assert(st.fields[1].off == 8);
	case =>
		abort();
	};
};

@test fn func_types() void = {
	let s = store { ... };
	defer finish(&s);
	const t = lookup_builtin(&s, ast::builtin::INT)!;
	let a: []*_type = [];
	append(a, t)!;
	let b: []*_type = [];
	append(b, t)!;
	const f = lookup_func(&s, a, t, ast::variadism::NONE)!;
	assert(lookup_func(&s, b, t, ast::variadism::NONE)! == f);
	assert(lookup_func(&s, [], t, ast::variadism::NONE)! != f);
};
