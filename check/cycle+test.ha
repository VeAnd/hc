use ast;
use source;

// type a = a;
@test fn self_cycle() void = {
	let id = ["a"];
	let t = ast::_type {
		pos = source::pos { ... },
		repr = ast::name { ident = id[..] },
	};
	let decls = [ast::decl {
		pos = source::pos { ... },
		exported = false,
		symbol = "",
		decl = ast::decl_type { ident = id[..], _type = &t, is_error = false, is_enum = false },
	}];
	let subs = [ast::subunit { imports = [], decls = decls[..] }];

	let ctx = context { ... };
	unit(&ctx, subs[..])!;
	assert(len(ctx.diags) == 1);
};
