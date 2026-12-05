use ast;
use source;
use typesys;

// "for (let x .. pole) tělo" a "for (let p &.. pole) tělo" se rozepíše na
// obyčejné "for" se skrytými proměnnými "$s" (pole nebo slice, vyhodnocené
// jednou) a "$i" (index):
//
//	{ let $s = zdroj; for (let $i = 0z; $i < len($s); $i += 1) {
//		let x = $s[$i]; tělo } }
//
// Pole se neprochází přes kopii, ale přes ukazatel na něj, aby fungovalo i pro
// konstantní pole. Výsledek volání, který nemá adresu, se nejdřív uloží do
// skryté proměnné "$a".
fn check_for_each(
	ctx: *context,
	pos: source::pos,
	f: ast::for_each,
	result: *typesys::_type,
) (*expr | void | nomem) = {
	const t = match (infer_declared(ctx, f.source)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		// ohlásí příčinu, např. neznámou proměnnou
		object_type(ctx, f.source.pos, f.source,
			"for-each vyžaduje pole nebo slice")?;
		return;
	};
	let is_array = false;
	match (sequence_of(t)) {
	case typesys::array_type =>
		is_array = true;
	case typesys::slice_type => void;
	case void =>
		report(ctx, f.source.pos,
			"for-each vyžaduje pole nebo slice")?;
		return;
	};

	let exprs: []*ast::expr = [];
	let source = f.source;
	// ukazatel (i na pole) a slice se použijí přímo
	if (is_array && !is_pointer(t)) {
		let copy = !has_address(f.source);
		if (!copy) {
			// přes konstantu se ukazatel vzít nedá
			match (object_place(ctx, pos, f.source, t)?) {
			case let l: place =>
				copy = l.is_const || l.temporary;
			case void =>
				return;
			};
		};
		if (copy) {
			append(exprs, each_binding(pos, "$a", f.source, false)?)?;
			source = each_name(pos, "$a")?;
		};
		source = alloc(ast::expr {
			pos = pos,
			repr = ast::unary {
				op = ast::unop::ADDR,
				operand = source,
			},
		})?;
	};
	append(exprs, each_binding(pos, "$s", source, true)?)?;

	const index = each_name(pos, "$i")?;
	const element = alloc(ast::expr {
		pos = pos,
		repr = ast::indexing {
			object = each_name(pos, "$s")?,
			index = index,
		},
	})?;
	let value = element;
	if (f.kind == ast::each_kind::POINTER) {
		value = alloc(ast::expr {
			pos = pos,
			repr = ast::unary {
				op = ast::unop::ADDR,
				operand = element,
			},
		})?;
	};
	let binding: *ast::expr = if (f.tuple) {
		yield alloc(ast::expr {
			pos = pos,
			repr = ast::unpack_binding {
				names = f.names,
				is_const = f.is_const,
				_type = f._type,
				init = value,
			},
		})?;
	} else {
		yield alloc(ast::expr {
			pos = pos,
			repr = ast::binding {
				name = f.names[0],
				is_const = f.is_const,
				_type = f._type,
				init = value,
			},
		})?;
	};
	const body = alloc(ast::expr {
		pos = pos,
		repr = ast::block {
			label = "",
			exprs = alloc([binding, f.body]...)?,
		},
	})?;

	const zero = alloc(ast::expr {
		pos = pos,
		repr = ast::typed_literal {
			value = 0,
			kind = ast::builtin::SIZE,
		},
	})?;
	const init = alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = "$i",
			is_const = false,
			_type = null,
			init = zero,
		},
	})?;
	const cond = alloc(ast::expr {
		pos = pos,
		repr = ast::binary {
			op = ast::binop::LT,
			left = each_name(pos, "$i")?,
			right = alloc(ast::expr {
				pos = pos,
				repr = ast::len_expr {
					operand = each_name(pos, "$s")?,
				},
			})?,
		},
	})?;
	const one = alloc(ast::expr {
		pos = pos,
		repr = ast::typed_literal {
			value = 1,
			kind = ast::builtin::SIZE,
		},
	})?;
	const after = alloc(ast::expr {
		pos = pos,
		repr = ast::assign {
			op = ast::binop::ADD,
			target = each_name(pos, "$i")?,
			value = one,
		},
	})?;
	append(exprs, alloc(ast::expr {
		pos = pos,
		repr = ast::for_loop {
			label = f.label,
			init = init,
			cond = cond,
			after = after,
			body = body,
		},
	})?)?;

	const block = ast::expr {
		pos = pos,
		repr = ast::block { label = "", exprs = exprs },
	};
	return check_stmt(ctx, &block, result)?;
};

fn each_name(pos: source::pos, name: str) (*ast::expr | nomem) = {
	return alloc(ast::expr {
		pos = pos,
		repr = ast::name { ident = alloc([name])? },
	})?;
};

fn each_binding(
	pos: source::pos,
	name: str,
	init: *ast::expr,
	is_const: bool,
) (*ast::expr | nomem) = {
	return alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = name,
			is_const = is_const,
			_type = null,
			init = init,
		},
	})?;
};

// Má výraz adresu? Jen pojmenované místo, položka, prvek nebo dereference.
fn has_address(e: *ast::expr) bool = {
	match (e.repr) {
	case ast::name =>
		return true;
	case ast::member =>
		return true;
	case ast::indexing =>
		return true;
	case let u: ast::unary =>
		return u.op == ast::unop::DEREF;
	case =>
		return false;
	};
};
