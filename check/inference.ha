// Odvození typu proměnné nebo konstanty z inicializátoru.
use ast;
use typesys;

// Hodnota výrazu z čísel bez přípony. Takové číslo vlastní typ nemá,
// proto se z hodnoty vybere nejmenší vyhovující: int, i64 nebo u64.
type flexible = struct {
	value: i64,
	big: bool, // literál nad největší hodnotou i64, vejde se jen do u64
};

// Typ, který dostane proměnná bez zapsaného typu. Při chybě ji ohlásí
// a vrací void.
fn infer_declared(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (infer_initializer(ctx, e)?) {
	case let t: *typesys::_type =>
		return t;
	case void =>
		// neznámé jméno se ohlásí jako takové
		if (e.repr is ast::name) {
			const before = len(ctx.diags);
			const probe = typesys::lookup_builtin(&ctx.store,
				ast::builtin::INT)?;
			check_expr(ctx, e, probe)?;
			if (len(ctx.diags) != before) {
				return;
			};
		};
		report(ctx, e.pos, "typ proměnné nelze odvodit")?;
		return;
	};
};

fn infer_initializer(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (e.repr) {
	case let a: ast::array_literal =>
		return infer_array(ctx, a);
	case => void;
	};
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		return t;
	case void => void;
	};
	match (flexible_value(ctx, e)?) {
	case let f: flexible =>
		return default_integer(ctx, [f])?;
	case void =>
		return;
	};
};

// "[1, 2, 3]": prvek má typ prvního prvku, který ho má. Jsou-li všechna
// čísla bez přípony, vybere se typ pro všechna dohromady.
fn infer_array(
	ctx: *context,
	a: ast::array_literal,
) (*typesys::_type | void | nomem) = {
	if (len(a.items) == 0) {
		return;
	};
	let elem: nullable *typesys::_type = null;
	let numbers: []flexible = [];
	defer free(numbers);
	for (let item .. a.items) {
		match (infer(ctx, item)?) {
		case let t: *typesys::_type =>
			if (elem == null) {
				elem = t;
			};
		case void =>
			match (flexible_value(ctx, item)?) {
			case let f: flexible =>
				append(numbers, f)?;
			case void =>
				return;
			};
		};
	};
	const t = match (elem) {
	case let t: *typesys::_type =>
		yield t;
	case null =>
		yield default_integer(ctx, numbers)?;
	};
	if (typesys::dealias(t).repr is typesys::invalid
			|| t.layout.bytes == 0) {
		return;
	};
	return typesys::lookup_array(&ctx.store, t, len(a.items))?;
};

// int, pokud se vejdou všechna čísla, jinak i64, jinak u64.
fn default_integer(
	ctx: *context,
	numbers: []flexible,
) (*typesys::_type | nomem) = {
	let kind = ast::builtin::INT;
	for (let n .. numbers) {
		if (n.big) {
			kind = ast::builtin::U64;
		} else if (kind == ast::builtin::INT && (n.value > 2147483647
				|| n.value < -2147483648)) {
			kind = ast::builtin::I64;
		};
	};
	return typesys::lookup_builtin(&ctx.store, kind);
};

// Hodnota výrazu z číselných literálů bez přípony, jinak void.
fn flexible_value(
	ctx: *context,
	e: *ast::expr,
) (flexible | void | nomem) = {
	match (e.repr) {
	case let n: ast::name =>
		// "def" bez typu
		match (find_object(ctx, n.ident)?) {
		case let obj: *object =>
			match (obj.constant) {
			case let v: u64 =>
				if (obj.flexible) {
					return flexible {
						value = v: i64,
						big = !is_signed(obj._type)
							&& v > 9223372036854775807,
					};
				};
			case => void;
			};
		case null => void;
		};
		return;
	case let n: u64 =>
		return flexible { value = n: i64, big = n > 9223372036854775807 };
	case let u: ast::unary =>
		const a = match (flexible_value(ctx, u.operand)?) {
		case let a: flexible =>
			yield a;
		case void =>
			return;
		};
		if (a.big) {
			return;
		};
		switch (u.op) {
		case ast::unop::NEG =>
			return flexible { value = -a.value, big = false };
		case ast::unop::BNOT =>
			return flexible { value = ~a.value, big = false };
		case =>
			return;
		};
	case let b: ast::binary =>
		const l = match (flexible_value(ctx, b.left)?) {
		case let a: flexible =>
			yield a;
		case void =>
			return;
		};
		const r = match (flexible_value(ctx, b.right)?) {
		case let a: flexible =>
			yield a;
		case void =>
			return;
		};
		if (l.big || r.big) {
			return;
		};
		return flexible_binary(b.op, l.value, r.value);
	case =>
		return;
	};
};

fn flexible_binary(op: ast::binop, a: i64, b: i64) (flexible | void) = {
	const v: i64 = switch (op) {
	case ast::binop::ADD =>
		yield a + b;
	case ast::binop::SUB =>
		yield a - b;
	case ast::binop::MUL =>
		yield a * b;
	case ast::binop::DIV =>
		if (b == 0 || b == -1) {
			return;
		};
		yield a / b;
	case ast::binop::MOD =>
		if (b == 0 || b == -1) {
			return;
		};
		yield a % b;
	case ast::binop::BAND =>
		yield a & b;
	case ast::binop::BOR =>
		yield a | b;
	case ast::binop::BXOR =>
		yield a ^ b;
	case ast::binop::SHL =>
		if (b < 0 || b >= 63) {
			return;
		};
		yield a << b;
	case ast::binop::SHR =>
		if (b < 0 || b >= 63) {
			return;
		};
		yield a >> b;
	case =>
		return; // porovnání a logické operace dávají bool
	};
	return flexible { value = v, big = false };
};
