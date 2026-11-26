use parse;
use strings;
use typesys;

@test fn struct_layout() void = {
	const src = "type s = struct { a: bool, b: *s, c: int };";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs = [parse::subunit(&p)!];
	let ctx = context { ... };
	unit(&ctx, subs[..])!;
	assert(len(ctx.diags) == 0);
	assert(ctx.objects[0]._type.layout.bytes == 24);
	assert(ctx.objects[0]._type.layout.alignment == 8);
};

@test fn recursive_struct() void = {
	const src = "type s = struct { x: s };";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs = [parse::subunit(&p)!];
	let ctx = context { ... };
	unit(&ctx, subs[..])!;
	assert(len(ctx.diags) == 1);
};

// Aliasy jsou různé typy, ale *int pod nimi existuje jen jednou.
@test fn shared_pointer_type() void = {
	const src = "type a = *int; type b = *int;";
	let p = parse::init(strings::toutf8(src), 0)!;
	let subs = [parse::subunit(&p)!];
	let ctx = context { ... };
	unit(&ctx, subs[..])!;
	const a = ctx.objects[0]._type;
	const b = ctx.objects[1]._type;
	assert(a != b);
	assert(typesys::dealias(a) == typesys::dealias(b));
};
