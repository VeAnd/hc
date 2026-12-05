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
	if (f.kind == ast::each_kind::ITERATOR) {
		return check_each_iterator(ctx, pos, f, result, t)?;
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
	const binding = each_user_binding(pos, f, value)?;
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

// "for (let x => výraz) tělo" se rozepíše na
//
//	for (true) { let $v = výraz; if ($v is done) { break; }; let x = $v as T;
//		tělo }
//
// kde T je unie bez členu done, nebo její jediný zbývající člen.
fn check_each_iterator(
	ctx: *context,
	pos: source::pos,
	f: ast::for_each,
	result: *typesys::_type,
	t: *typesys::_type,
) (*expr | void | nomem) = {
	const done_t = builtin_done(ctx)?._type;
	let rest: []*typesys::_type = [];
	defer free(rest);
	let found = false;
	match (typesys::dealias(t).repr) {
	case let u: typesys::union_type =>
		for (let i = 0z; i < len(u.members); i += 1) {
			if (u.members[i] == done_t) {
				found = true;
			} else {
				append(rest, u.members[i])?;
			};
		};
	case => void;
	};
	if (!found || len(rest) == 0) {
		report(ctx, f.source.pos,
			"výraz musí mít typ unie s členem done a dalším členem")?;
		return;
	};
	let item = rest[0];
	if (len(rest) > 1) {
		item = typesys::lookup_union(&ctx.store, rest)?;
	};

	const subject = each_name(pos, "$v")?;
	const finish = alloc(ast::expr {
		pos = pos,
		repr = ast::block {
			label = "",
			exprs = alloc([alloc(ast::expr {
				pos = pos,
				repr = ast::break_stmt { label = "" },
			})?]...)?,
		},
	})?;
	const test = alloc(ast::expr {
		pos = pos,
		repr = ast::if_expr {
			cond = alloc(ast::expr {
				pos = pos,
				repr = ast::type_test {
					operand = subject,
					_type = resolved_type(pos, done_t)?,
				},
			})?,
			then = finish,
			otherwise = null,
		},
	})?;
	const value = alloc(ast::expr {
		pos = pos,
		repr = ast::type_assert {
			operand = each_name(pos, "$v")?,
			_type = resolved_type(pos, item)?,
		},
	})?;
	const binding = each_user_binding(pos, f, value)?;
	const body = alloc(ast::expr {
		pos = pos,
		repr = ast::block {
			label = "",
			exprs = alloc([
				each_binding(pos, "$v", f.source, true)?,
				test, binding, f.body,
			]...)?,
		},
	})?;
	const loop = ast::expr {
		pos = pos,
		repr = ast::for_loop {
			label = f.label,
			init = null,
			cond = alloc(ast::expr { pos = pos, repr = true })?,
			after = null,
			body = body,
		},
	};
	return check_stmt(ctx, &loop, result)?;
};

// Vazba proměnné nebo n-tice z těla cyklu.
fn each_user_binding(
	pos: source::pos,
	f: ast::for_each,
	value: *ast::expr,
) (*ast::expr | nomem) = {
	if (f.tuple) {
		return alloc(ast::expr {
			pos = pos,
			repr = ast::unpack_binding {
				names = f.names,
				is_const = f.is_const,
				_type = f._type,
				init = value,
			},
		})?;
	};
	return alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = f.names[0],
			is_const = f.is_const,
			_type = f._type,
			init = value,
		},
	})?;
};
