// Typovaný strom → IL.
// Hodnotou výrazu typu struktura, pole, slice nebo str je adresa, na které
// leží.
use ast;
use check;
use fmt;
use ir;
use strings;
use typesys;

export type error = !str;

// Větší struktury a pole kopíruje memmove(), menší řada čtení a zápisů.
def INLINE_COPY: size = 64;

// Kde na zásobníku leží lokální proměnná.
type slot = struct {
	target: *check::variable,
	addr: ir::temp,
};

// Stav při překladu jedné funkce.
type builder = struct {
	out: *ir::program, // sem patří bajty řetězcových literálů
	allocs: []ir::inst, // sloty, patří na začátek prvního bloku
	blocks: []ir::block, // uzavřené bloky
	label: str, // jméno rozpracovaného bloku
	insts: []ir::inst, // jeho instrukce
	labels: uint, // počet vytvořených jmen bloků
	temps: uint, // počet použitých dočasných hodnot
	slots: []slot,
	loops: []loop_target, // rozpracované smyčky, vnitřní na konci
	scopes: []scope, // rozpracované bloky, vnitřní na konci
	yields: []yield_target, // rozpracované bloky, na které míří "yield"
	is_main: bool, // překládáme funkci "main"
};

export fn program(
	funcs: []check::func,
	globals: check::global...
) (ir::program | error | nomem) = {
	let result = ir::program { data = [], funcs = [] };
	for (let g .. globals) {
		if (g.aggregate) {
			const layout = typesys::dealias(g._type).layout;
			let parts: []ir::part = [];
			let cursor = 0z;
			for (let part .. g.parts) {
				if (part.off > cursor) {
					append(parts, ir::part {
						width = part.off - cursor,
						value = void,
					})?;
				};
				match (part.text) {
				case let s: check::string_constant =>
					append(parts, ir::part {
						width = 24,
						value = add_text(&result, s.data)?,
					})?;
				case void =>
					append(parts, ir::part {
						width = part.width,
						value = part.value,
					})?;
				};
				cursor = part.off + part.width;
			};
			if (layout.bytes > cursor) {
				append(parts, ir::part {
					width = layout.bytes - cursor,
					value = void,
				})?;
			};
			append(result.data, ir::data {
				symbol = g.symbol,
				exported = g.exported,
				bytes = layout.alignment,
				value = parts,
			})?;
			continue;
		};
		const value: (u64 | ir::string_header) = match (g.text) {
		case let s: check::string_constant =>
			yield add_text(&result, s.data)?;
		case void =>
			yield g.value;
		};
		append(result.data, ir::data {
			symbol = g.symbol,
			exported = g.exported,
			bytes = g._type.layout.alignment,
			value = value,
		})?;
	};
	for (let f &.. funcs) {
		if (f.hook != ast::hook::NONE) {
			append(result.data, ir::data {
				symbol = strings::concat(f.symbol, ".hook")?,
				exported = false,
				bytes = 8,
				value = ir::hook {
					section = if (f.hook == ast::hook::INIT)
						".init_array" else ".fini_array",
					target = f.symbol,
				},
			})?;
		};
		const body = match (f.body) {
		case let e: *check::expr =>
			yield e;
		case null =>
			continue; // jen prototyp
		};
		const signature = typesys::dealias(f._type).repr
			as typesys::func_type;
		// "main" je void, ale C si z ní čte návratový kód
		const is_main = f.symbol == "main";
		let returns = result_abi(signature.result)?;
		if (is_main) {
			returns = ir::class::W;
		};
		let bld = builder {
			out = &result,
			allocs = [],
			blocks = [],
			label = "start",
			insts = [],
			labels = 0,
			temps = 0,
			slots = [],
			loops = [],
			scopes = [],
			yields = [],
			is_main = is_main,
		};
		const params = lower_params(&bld, f.params)?;
		const value = lower_expr(&bld, body)?;
		if (!body.terminates) {
			close_return(&bld, value)?;
		};
		hoist_slots(&bld)?;
		append(result.funcs, ir::func {
			symbol = f.symbol,
			exported = f.exported,
			params = params,
			result = returns,
			variadic = signature.variadism == ast::variadism::C,
			blocks = bld.blocks,
		})?;
	};
	return result;
};

// Parametry dostanou sloty jako lokální proměnné, aby do nich šlo
// přiřazovat.
fn lower_params(
	bld: *builder,
	targets: []*check::variable,
) ([]ir::param | error | nomem) = {
	let params: []ir::param = [];
	for (let target .. targets) {
		const class = abi_of(target._type)?;
		const value = new_temp(bld);
		append(params, ir::param { temp = value, class = class })?;
	};
	for (let i = 0z; i < len(targets); i += 1) {
		const addr = add_slot(bld, targets[i])?;
		// u struktury a pole se zkopíruje hodnota z předané adresy
		store_value(bld, targets[i]._type, params[i].temp, addr)?;
	};
	return params;
};

// Doplní instrukce a vrátí místo, kde je výsledek.
fn lower_expr(
	bld: *builder,
	e: *check::expr,
) (u64 | ir::temp | void | error | nomem) = {
	return match (e.value) {
	case let n: u64 =>
		yield if (is_float(e.result)) float_constant(bld, e.result, n)?
			else n;
	case let v: bool =>
		yield if (v) 1u64 else 0u64;
	case void =>
		yield void;
	case let b: check::binary =>
		yield if (ast::is_comparison(b.op)) lower_compare(bld, b)?
			else if (ast::is_logical(b.op) && b.op != ast::binop::LXOR)
				lower_logical(bld, b)?
			else lower_binary(bld, e.result, b)?;
	case let u: check::unary =>
		yield lower_unary(bld, e.result, u)?;
	case let c: check::cast =>
		yield lower_cast(bld, e.result, c)?;
	case let n: check::non_null =>
		yield lower_non_null(bld, n)?;
	case let a: check::alloc_expr =>
		yield lower_alloc(bld, e.result, a)?;
	case let f: check::free_expr =>
		lower_free(bld, f)?;
		yield void;
	case let a: check::alloc_slice =>
		yield lower_alloc_slice(bld, e.result, a)?;
	case let a: check::alloc_fill =>
		yield lower_alloc_fill(bld, e.result, a)?;
	case let a: check::append_expr =>
		yield lower_append(bld, e.result, a)?;
	case let a: check::insert_expr =>
		yield lower_insert(bld, e.result, a)?;
	case let d: check::delete_expr =>
		lower_delete(bld, d)?;
		yield void;
	case let f: check::func_address =>
		const dest = new_temp(bld);
		append(bld.insts, ir::symbol_addr {
			dest = dest,
			symbol = f.symbol,
		})?;
		yield dest;
	case let t: check::tagged =>
		yield lower_tagged(bld, e.result, t)?;
	case let w: check::widen_union =>
		yield lower_widen(bld, e.result, w)?;
	case let t: check::tag_test =>
		yield lower_tag_test(bld, t)?;
	case let t: check::tag_assert =>
		yield lower_tag_assert(bld, e.result, t)?;
	case let f: check::field_address =>
		yield lower_field_address(bld, f)?;
	case let s: check::struct_literal =>
		yield lower_literal(bld, e.result, s)?;
	case let a: check::element_address =>
		yield lower_element_address(bld, a)?;
	case let a: check::slice_element =>
		yield lower_slice_element(bld, a)?;
	case let s: check::subslice =>
		yield lower_subslice(bld, e.result, s)?;
	case let s: check::string_constant =>
		yield lower_string(bld, e.result, s)?;
	case let t: check::temporary_address =>
		// hodnotou volání s takovým výsledkem je už adresa
		yield operand(bld, t.value)?;
	case let l: check::length_of =>
		// počet je známý, adresa se počítá jen kvůli vedlejším účinkům
		pointer_operand(bld, l.addr)?;
		yield l.count;
	case let c: check::if_expr =>
		yield lower_if(bld, e.result, c)?;
	case let s: check::switch_expr =>
		yield lower_switch(bld, e.result, s)?;
	case let y: check::yield_expr =>
		lower_yield(bld, y)?;
		yield void;
	case let l: check::for_loop =>
		lower_for(bld, l)?;
		yield void;
	case let b: check::break_stmt =>
		const target = bld.loops[len(bld.loops) - 1 - b.depth];
		run_defers(bld, target.scopes)?;
		close_block(bld, ir::jmp { target = target.break_label })?;
		yield void;
	case let c: check::continue_stmt =>
		const target = bld.loops[len(bld.loops) - 1 - c.depth];
		run_defers(bld, target.scopes)?;
		close_block(bld, ir::jmp { target = target.continue_label })?;
		yield void;
	case let d: check::defer_expr =>
		append(bld.scopes[len(bld.scopes) - 1].items, d.value)?;
		yield void;
	case let a: check::access =>
		yield lower_access(bld, a)?;
	case let a: check::address =>
		yield address_of(bld, a.target)?;
	case let d: check::deref =>
		yield lower_deref(bld, e.result, d)?;
	case let a: check::indirect_assign =>
		lower_indirect_assign(bld, a)?;
		yield void;
	case let c: check::call =>
		const r = lower_call(bld, e.result, c)?;
		if (e.terminates) {
			// volaná funkce se nevrací (typ "never")
			close_block(bld, ir::hlt)?;
		};
		yield r;
	case let b: check::block =>
		yield lower_block(bld, e, b)?;
	case let b: check::binding =>
		lower_binding(bld, b)?;
		yield void;
	case let a: check::assign =>
		lower_store(bld, a.target, a.value)?;
		yield void;
	case let r: check::return_expr =>
		lower_return(bld, r)?;
		yield void;
	};
};

// Konstanta typu f32 nebo f64: bity IEEE 754 se do registru dostanou
// pomocí fconst.
fn float_constant(
	bld: *builder,
	t: *typesys::_type,
	bits: u64,
) (ir::temp | error | nomem) = {
	const dest = new_temp(bld);
	append(bld.insts, ir::fconst {
		dest = dest,
		class = class_of(t)?,
		bits = bits,
	})?;
	return dest;
};

fn is_float(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return typesys::is_float(b);
	case => void;
	};
	return false;
};

fn lower_binary(
	bld: *builder,
	t: *typesys::_type,
	b: check::binary,
) (ir::temp | error | nomem) = {
	const left = operand(bld, b.left)?;
	const right = operand(bld, b.right)?;
	const op = operation(b.op, !is_signed(t) && !is_float(t));
	return binary_inst(bld, t, op, left, right);
};

// Aritmetická instrukce. Výsledek u typů užších než 32 bitů hned ořízne
// a znovu rozšíří, takže hodnota v registru vždy odpovídá typu.
fn binary_inst(
	bld: *builder,
	t: *typesys::_type,
	op: ir::op,
	left: (u64 | ir::temp),
	right: (u64 | ir::temp),
) (ir::temp | error | nomem) = {
	const class = class_of(t)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = class,
		op = op,
		left = left,
		right = right,
	})?;
	return normalize(bld, t, dest);
};

// U typu užšího než 32 bitů doplní horní bity podle jeho znaménka.
fn normalize(
	bld: *builder,
	t: *typesys::_type,
	value: ir::temp,
) (ir::temp | error | nomem) = {
	const bytes = size_of(t);
	if (bytes >= 4) {
		return value;
	};
	return extend(bld, ir::class::W, bytes, is_signed(t), value)?;
};

fn extend(
	bld: *builder,
	class: ir::class,
	bytes: size,
	signed: bool,
	value: (u64 | ir::temp),
) (ir::temp | nomem) = {
	const dest = new_temp(bld);
	append(bld.insts, ir::extend {
		dest = dest,
		class = class,
		bytes = bytes,
		signed = signed,
		value = value,
	})?;
	return dest;
};

// Přetypování mezi celými čísly. Mezi typy se stejnou šířkou 4 nebo
// 8 bajtů se bity nemění a nevzniká žádná instrukce.
// "p as *T": pro null program skončí přes abort().
fn lower_non_null(
	bld: *builder,
	n: check::non_null,
) (ir::temp | error | nomem) = {
	const value = pointer_operand(bld, n.operand)?;
	const is_null = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = is_null,
		operands = ir::class::L,
		rel = ir::relation::EQ,
		left = value,
		right = 0u64,
	})?;
	const fail_label = new_label(bld)?;
	const ok_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = is_null,
		if_true = fail_label,
		if_false = ok_label,
	})?;
	bld.label = fail_label;
	append(bld.insts, ir::call {
		symbol = "abort",
		args = [],
		result = void,
		fixed = void,
	})?;
	close_block(bld, ir::jmp { target = ok_label })?;
	bld.label = ok_label;
	return value;
};

// "alloc(x)": malloc() pro hodnotu, výsledek je "(*T | nomem)". Když malloc()
// vrátí null, ve výsledku je nomem.
fn lower_alloc(
	bld: *builder,
	t: *typesys::_type,
	a: check::alloc_expr,
) (ir::temp | error | nomem) = {
	const value = operand(bld, a.value)?;
	const result = reserve(bld, t.layout)?;
	let args: []ir::arg = [];
	append(args, ir::arg {
		class = ir::class::L,
		value = size_of(a.value.result): u64,
	})?;
	const memory = new_temp(bld);
	append(bld.insts, ir::call {
		symbol = "malloc",
		args = args,
		result = ir::call_result { dest = memory, class = ir::class::L },
		fixed = void,
	})?;
	const is_null = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = is_null,
		operands = ir::class::L,
		rel = ir::relation::EQ,
		left = memory,
		right = 0u64,
	})?;
	const fail_label = new_label(bld)?;
	const ok_label = new_label(bld)?;
	const done_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = is_null,
		if_true = fail_label,
		if_false = ok_label,
	})?;
	bld.label = fail_label;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = a.nomem_tag: u64,
		addr = result,
	})?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = ok_label;
	store_value(bld, a.value.result, value, memory)?;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = a.pointer_tag: u64,
		addr = result,
	})?;
	const payload = add_offset(bld, result, typesys::UNION_PAYLOAD)?;
	append(bld.insts, ir::store {
		class = ir::class::L,
		bytes = 8,
		value = memory,
		addr = payload,
	})?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = done_label;
	return result;
};

// "free(p)": free() z knihovny C; u slicu a řetězce se uvolní data, na
// která ukazuje hlavička.
fn lower_free(
	bld: *builder,
	f: check::free_expr,
) (void | error | nomem) = {
	let target = pointer_operand(bld, f.operand)?;
	if (f.is_header) {
		const word = new_temp(bld);
		append(bld.insts, ir::load {
			dest = word,
			class = ir::class::L,
			bytes = 8,
			signed = false,
			addr = target,
		})?;
		target = word;
	};
	let args: []ir::arg = [];
	append(args, ir::arg { class = ir::class::L, value = target })?;
	append(bld.insts, ir::call {
		symbol = "free",
		args = args,
		result = void,
		fixed = void,
	})?;
};

fn arith(
	bld: *builder,
	op: ir::op,
	left: (u64 | ir::temp),
	right: (u64 | ir::temp),
) (ir::temp | nomem) = {
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = ir::class::L,
		op = op,
		left = left,
		right = right,
	})?;
	return dest;
};

fn compare_words(
	bld: *builder,
	rel: ir::relation,
	left: (u64 | ir::temp),
	right: (u64 | ir::temp),
) (ir::temp | nomem) = {
	const dest = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = dest,
		operands = ir::class::L,
		rel = rel,
		left = left,
		right = right,
	})?;
	return dest;
};

fn call_libc(
	bld: *builder,
	symbol: str,
	args: []ir::arg,
	result: (ir::temp | void),
) (void | nomem) = {
	append(bld.insts, ir::call {
		symbol = symbol,
		args = args,
		result = match (result) {
		case let t: ir::temp =>
			yield ir::call_result { dest = t, class = ir::class::L };
		case void =>
			yield void;
		},
		fixed = void,
	})?;
};

fn move_bytes(
	bld: *builder,
	to: (u64 | ir::temp),
	from: (u64 | ir::temp),
	bytes: (u64 | ir::temp),
) (void | nomem) = {
	let args: []ir::arg = [];
	append(args, ir::arg { class = ir::class::L, value = to })?;
	append(args, ir::arg { class = ir::class::L, value = from })?;
	append(args, ir::arg { class = ir::class::L, value = bytes })?;
	call_libc(bld, "memmove", args, void)?;
};

fn store_tag(
	bld: *builder,
	addr: ir::temp,
	tag: u32,
) (void | nomem) = {
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = tag: u64,
		addr = addr,
	})?;
};

// Zvětší slice na délku alespoň newlen. Při nezdaru skočí na fail_label,
// jinak pokračuje v novém bloku. Kapacita se rovná dvojnásobku nové délky.
fn grow_slice(
	bld: *builder,
	header: ir::temp,
	newlen: ir::temp,
	elem_size: size,
	fail_label: str,
	is_static: bool,
) (void | error | nomem) = {
	const cap = load_word(bld, header, typesys::SLICE_CAPACITY)?;
	const too_small = compare_words(bld, ir::relation::UGT, newlen, cap)?;
	const grow_label = new_label(bld)?;
	const keep_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = too_small,
		if_true = grow_label,
		if_false = keep_label,
	})?;
	bld.label = grow_label;
	if (is_static) {
		// statický slice se nezvětšuje; nestačí-li kapacita, je to nomem
		close_block(bld, ir::jmp { target = fail_label })?;
		bld.label = keep_label;
		return;
	};
	const newcap = arith(bld, ir::op::MUL, newlen, 2u64)?;
	const bytes = arith(bld, ir::op::MUL, newcap, elem_size: u64)?;
	const data = load_word(bld, header, 0)?;
	let args: []ir::arg = [];
	append(args, ir::arg { class = ir::class::L, value = data })?;
	append(args, ir::arg { class = ir::class::L, value = bytes })?;
	const moved = new_temp(bld);
	call_libc(bld, "realloc", args, moved)?;
	const failed = compare_words(bld, ir::relation::EQ, moved, 0u64)?;
	const store_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = failed,
		if_true = fail_label,
		if_false = store_label,
	})?;
	bld.label = store_label;
	store_word(bld, header, 0, moved)?;
	store_word(bld, header, typesys::SLICE_CAPACITY, newcap)?;
	close_block(bld, ir::jmp { target = keep_label })?;
	bld.label = keep_label;
};

// Přečte hodnotu prvku (u agregátu jeho kopii, aby pozdější realloc
// nezneplatnil adresu).
fn stable_value(
	bld: *builder,
	e: *check::expr,
) (u64 | ir::temp | error | nomem) = {
	const v = operand(bld, e)?;
	if (is_aggregate(e.result)) {
		const copy = reserve(bld, typesys::dealias(e.result).layout)?;
		copy_aggregate(bld, e.result, v as ir::temp, copy)?;
		return copy;
	};
	return v;
};

// "append(s, x)" a "append(s, items...)": výsledek je "(void | nomem)".
fn lower_append(
	bld: *builder,
	t: *typesys::_type,
	a: check::append_expr,
) (ir::temp | error | nomem) = {
	const header = pointer_operand(bld, a.target)?;
	let single: (u64 | ir::temp) = 0u64;
	let source: (u64 | ir::temp) = 0u64;
	let count: (u64 | ir::temp) = 1u64;
	if (!a.spread) {
		single = stable_value(bld, a.value)?;
	} else if (a.is_array) {
		source = pointer_operand(bld, a.value)?;
		count = a.length: u64;
	} else {
		const other = pointer_operand(bld, a.value)?;
		source = load_word(bld, other, 0)?;
		count = load_word(bld, other, typesys::SLICE_LENGTH)?;
	};
	const result = reserve(bld, t.layout)?;
	const length = load_word(bld, header, typesys::SLICE_LENGTH)?;
	const newlen = arith(bld, ir::op::ADD, length, count)?;
	const fail_label = new_label(bld)?;
	const done_label = new_label(bld)?;
	grow_slice(bld, header, newlen, a.elem_size, fail_label, a.is_static)?;
	const data = load_word(bld, header, 0)?;
	const shift = arith(bld, ir::op::MUL, length, a.elem_size: u64)?;
	const dest = arith(bld, ir::op::ADD, data, shift)?;
	if (a.spread) {
		const bytes = arith(bld, ir::op::MUL, count, a.elem_size: u64)?;
		move_bytes(bld, dest, source, bytes)?;
	} else {
		store_value(bld, a.value.result, single, dest)?;
	};
	store_word(bld, header, typesys::SLICE_LENGTH, newlen)?;
	store_tag(bld, result, a.void_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = fail_label;
	store_tag(bld, result, a.nomem_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = done_label;
	return result;
};

// "insert(s[i], x)"
fn lower_insert(
	bld: *builder,
	t: *typesys::_type,
	a: check::insert_expr,
) (ir::temp | error | nomem) = {
	const header = pointer_operand(bld, a.target)?;
	const index = wide_operand(bld, a.index)?;
	const value = stable_value(bld, a.value)?;
	const result = reserve(bld, t.layout)?;
	const length = load_word(bld, header, typesys::SLICE_LENGTH)?;
	check_bounds(bld, index, ir::relation::ULE, length)?;
	const newlen = arith(bld, ir::op::ADD, length, 1u64)?;
	const fail_label = new_label(bld)?;
	const done_label = new_label(bld)?;
	grow_slice(bld, header, newlen, a.elem_size, fail_label, a.is_static)?;
	const data = load_word(bld, header, 0)?;
	const shift = arith(bld, ir::op::MUL, index, a.elem_size: u64)?;
	const slot = arith(bld, ir::op::ADD, data, shift)?;
	const next = arith(bld, ir::op::ADD, slot, a.elem_size: u64)?;
	const rest = arith(bld, ir::op::SUB, length, index)?;
	const bytes = arith(bld, ir::op::MUL, rest, a.elem_size: u64)?;
	move_bytes(bld, next, slot, bytes)?;
	store_value(bld, a.value.result, value, slot)?;
	store_word(bld, header, typesys::SLICE_LENGTH, newlen)?;
	store_tag(bld, result, a.void_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = fail_label;
	store_tag(bld, result, a.nomem_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = done_label;
	return result;
};

// "delete(s[i])" a "delete(s[a..b])": prvky za smazanými se posunou.
fn lower_delete(
	bld: *builder,
	d: check::delete_expr,
) (void | error | nomem) = {
	const header = pointer_operand(bld, d.target)?;
	const first = wide_operand(bld, d.start)?;
	let last: (u64 | ir::temp) = 0u64;
	match (d.end) {
	case let e: *check::expr =>
		last = wide_operand(bld, e)?;
	case null => void;
	};
	const length = load_word(bld, header, typesys::SLICE_LENGTH)?;
	let stop: (u64 | ir::temp) = length;
	if (d.end is null && !d.to_end) {
		check_bounds(bld, first, ir::relation::ULT, length)?;
		stop = arith(bld, ir::op::ADD, first, 1u64)?;
	} else {
		if (d.end is *check::expr) {
			stop = last;
		};
		check_bounds(bld, stop, ir::relation::ULE, length)?;
		check_bounds(bld, first, ir::relation::ULE, stop)?;
	};
	const data = load_word(bld, header, 0)?;
	const from = arith(bld, ir::op::MUL, stop, d.elem_size: u64)?;
	const to = arith(bld, ir::op::MUL, first, d.elem_size: u64)?;
	const rest = arith(bld, ir::op::SUB, length, stop)?;
	const bytes = arith(bld, ir::op::MUL, rest, d.elem_size: u64)?;
	const dest = arith(bld, ir::op::ADD, data, to)?;
	const source = arith(bld, ir::op::ADD, data, from)?;
	move_bytes(bld, dest, source, bytes)?;
	const removed = arith(bld, ir::op::SUB, stop, first)?;
	const newlen = arith(bld, ir::op::SUB, length, removed)?;
	store_word(bld, header, typesys::SLICE_LENGTH, newlen)?;
};

// "alloc([a, b], n)", "alloc(items...)": nový slice s kopií prvků.
fn lower_alloc_slice(
	bld: *builder,
	t: *typesys::_type,
	a: check::alloc_slice,
) (ir::temp | error | nomem) = {
	let source: (u64 | ir::temp) = 0u64;
	let count: (u64 | ir::temp) = 0u64;
	const base = pointer_operand(bld, a.source)?;
	if (a.is_array) {
		source = base;
		count = a.length: u64;
	} else {
		source = load_word(bld, base, 0)?;
		count = load_word(bld, base, typesys::SLICE_LENGTH)?;
	};
	let capacity = count;
	match (a.capacity) {
	case let e: *check::expr =>
		capacity = wide_operand(bld, e)?;
		check_bounds(bld, count, ir::relation::ULE, capacity)?;
	case null => void;
	};
	const result = reserve(bld, t.layout)?;
	// malloc(0) smí vrátit null, proto se vždy žádá aspoň jeden bajt
	const bytes_needed = arith(bld, ir::op::MUL, capacity, a.elem_size: u64)?;
	const empty = compare_words(bld, ir::relation::EQ, bytes_needed, 0u64)?;
	const extra = extend(bld, ir::class::L, 4, false, empty)?;
	const request = arith(bld, ir::op::ADD, bytes_needed, extra)?;
	let args: []ir::arg = [];
	append(args, ir::arg { class = ir::class::L, value = request })?;
	const memory = new_temp(bld);
	call_libc(bld, "malloc", args, memory)?;
	const failed = compare_words(bld, ir::relation::EQ, memory, 0u64)?;
	const fail_label = new_label(bld)?;
	const ok_label = new_label(bld)?;
	const done_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = failed,
		if_true = fail_label,
		if_false = ok_label,
	})?;
	bld.label = fail_label;
	store_tag(bld, result, a.nomem_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = ok_label;
	const bytes = arith(bld, ir::op::MUL, count, a.elem_size: u64)?;
	move_bytes(bld, memory, source, bytes)?;
	store_tag(bld, result, a.slice_tag)?;
	const header = add_offset(bld, result, typesys::UNION_PAYLOAD)?;
	store_word(bld, header, 0, memory)?;
	store_word(bld, header, typesys::SLICE_LENGTH, count)?;
	store_word(bld, header, typesys::SLICE_CAPACITY, capacity)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = done_label;
	return result;
};

// "alloc([x...], n)": slice délky i kapacity n, prvky se naplní hodnotou x.
fn lower_alloc_fill(
	bld: *builder,
	t: *typesys::_type,
	a: check::alloc_fill,
) (ir::temp | error | nomem) = {
	const value = stable_value(bld, a.value)?;
	const count = wide_operand(bld, a.count)?;
	const result = reserve(bld, t.layout)?;
	const total = arith(bld, ir::op::MUL, count, a.elem_size: u64)?;
	const empty = compare_words(bld, ir::relation::EQ, total, 0u64)?;
	const extra = extend(bld, ir::class::L, 4, false, empty)?;
	const request = arith(bld, ir::op::ADD, total, extra)?;
	let args: []ir::arg = [];
	append(args, ir::arg { class = ir::class::L, value = request })?;
	const memory = new_temp(bld);
	call_libc(bld, "malloc", args, memory)?;
	const failed = compare_words(bld, ir::relation::EQ, memory, 0u64)?;
	const fail_label = new_label(bld)?;
	const ok_label = new_label(bld)?;
	const done_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = failed,
		if_true = fail_label,
		if_false = ok_label,
	})?;
	bld.label = fail_label;
	store_tag(bld, result, a.nomem_tag)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = ok_label;
	// čítač cyklu leží ve slotu, protože IR nemá phi
	const counter = reserve(bld, typesys::layout { bytes = 8, alignment = 8 })?;
	store_word(bld, counter, 0, 0u64)?;
	const test_label = new_label(bld)?;
	const body_label = new_label(bld)?;
	const end_label = new_label(bld)?;
	close_block(bld, ir::jmp { target = test_label })?;
	bld.label = test_label;
	const i = load_word(bld, counter, 0)?;
	const more = compare_words(bld, ir::relation::ULT, i, count)?;
	close_block(bld, ir::jnz {
		cond = more,
		if_true = body_label,
		if_false = end_label,
	})?;
	bld.label = body_label;
	const at = arith(bld, ir::op::MUL, i, a.elem_size: u64)?;
	const slot = arith(bld, ir::op::ADD, memory, at)?;
	store_value(bld, a.value.result, value, slot)?;
	const next = arith(bld, ir::op::ADD, i, 1u64)?;
	store_word(bld, counter, 0, next)?;
	close_block(bld, ir::jmp { target = test_label })?;
	bld.label = end_label;
	store_tag(bld, result, a.slice_tag)?;
	const header = add_offset(bld, result, typesys::UNION_PAYLOAD)?;
	store_word(bld, header, 0, memory)?;
	store_word(bld, header, typesys::SLICE_LENGTH, count)?;
	store_word(bld, header, typesys::SLICE_CAPACITY, count)?;
	close_block(bld, ir::jmp { target = done_label })?;
	bld.label = done_label;
	return result;
};

// Hodnota člena unie: číslo členu a od posunu UNION_PAYLOAD hodnota.
fn lower_tagged(
	bld: *builder,
	t: *typesys::_type,
	v: check::tagged,
) (ir::temp | error | nomem) = {
	const addr = reserve(bld, t.layout)?;
	let value: (u64 | ir::temp) = 0u64;
	if (size_of(v.value.result) == 0) {
		lower_expr(bld, v.value)?;
	} else {
		value = operand(bld, v.value)?;
	};
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = v.tag: u64,
		addr = addr,
	})?;
	if (size_of(v.value.result) != 0) {
		const target = add_offset(bld, addr, typesys::UNION_PAYLOAD)?;
		store_value(bld, v.value.result, value, target)?;
	};
	return addr;
};

// Menší unie do větší (nebo větší do menší, u for-each): čísla členů jsou
// společná, stačí zkopírovat bajty.
fn lower_widen(
	bld: *builder,
	t: *typesys::_type,
	w: check::widen_union,
) (ir::temp | error | nomem) = {
	const source = pointer_operand(bld, w.operand)?;
	const addr = reserve(bld, t.layout)?;
	let bytes = size_of(w.operand.result);
	if (size_of(t) < bytes) {
		bytes = size_of(t);
	};
	for (let off = 0z; off < bytes; off += 8) {
		const from = add_offset(bld, source, off)?;
		const word = new_temp(bld);
		append(bld.insts, ir::load {
			dest = word,
			class = ir::class::L,
			bytes = 8,
			signed = false,
			addr = from,
		})?;
		const to = add_offset(bld, addr, off)?;
		append(bld.insts, ir::store {
			class = ir::class::L,
			bytes = 8,
			value = word,
			addr = to,
		})?;
	};
	return addr;
};

fn load_tag(bld: *builder, u: *check::expr) (ir::temp | error | nomem) = {
	const addr = pointer_operand(bld, u)?;
	const tag = new_temp(bld);
	append(bld.insts, ir::load {
		dest = tag,
		class = ir::class::W,
		bytes = 4,
		signed = false,
		addr = addr,
	})?;
	return tag;
};

fn lower_tag_test(
	bld: *builder,
	t: check::tag_test,
) (ir::temp | error | nomem) = {
	const tag = load_tag(bld, t.operand)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = dest,
		operands = ir::class::W,
		rel = ir::relation::EQ,
		left = tag,
		right = t.tag: u64,
	})?;
	return dest;
};

// "u as T": jiný člen ukončí program voláním abort().
fn lower_tag_assert(
	bld: *builder,
	result: *typesys::_type,
	t: check::tag_assert,
) (u64 | ir::temp | void | error | nomem) = {
	const addr = pointer_operand(bld, t.operand)?;
	const tag = new_temp(bld);
	append(bld.insts, ir::load {
		dest = tag,
		class = ir::class::W,
		bytes = 4,
		signed = false,
		addr = addr,
	})?;
	const differs = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = differs,
		operands = ir::class::W,
		rel = ir::relation::NE,
		left = tag,
		right = t.tag: u64,
	})?;
	const fail_label = new_label(bld)?;
	const ok_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = differs,
		if_true = fail_label,
		if_false = ok_label,
	})?;
	bld.label = fail_label;
	append(bld.insts, ir::call {
		symbol = "abort",
		args = [],
		result = void,
		fixed = void,
	})?;
	close_block(bld, ir::jmp { target = ok_label })?;
	bld.label = ok_label;
	if (size_of(result) == 0) {
		return void;
	};
	const payload = add_offset(bld, addr, typesys::UNION_PAYLOAD)?;
	return load_value(bld, result, payload)?;
};

fn lower_cast(
	bld: *builder,
	t: *typesys::_type,
	c: check::cast,
) (u64 | ir::temp | error | nomem) = {
	const value = operand(bld, c.operand)?;
	if (!is_aggregate(t) && typesys::dealias(c.operand.result).repr
			is typesys::slice_type) {
		// slice na "*[*]T": ukazatel na data
		match (value) {
		case let h: ir::temp =>
			return load_word(bld, h, 0)?;
		case u64 =>
			return "adresa nesmí být konstanta": error;
		};
	};
	if (is_aggregate(t)) {
		// strukturu a pole lze přetypovat jen na tentýž typ
		return value;
	};
	const from = c.operand.result;
	const from_class = class_of(from)?;
	const to_class = class_of(t)?;
	if (is_float(from) || is_float(t)) {
		return float_cast(bld, from, t, value);
	};
	if (to_class == ir::class::L && from_class == ir::class::W) {
		// rozšíření se řídí znaménkem zdrojového typu
		return extend(bld, to_class, 4, is_signed(from), value)?;
	};
	const bytes = size_of(t);
	if (bytes < 4) {
		return extend(bld, to_class, bytes, is_signed(t), value)?;
	};
	if (to_class == ir::class::W && from_class == ir::class::L) {
		const dest = new_temp(bld);
		append(bld.insts, ir::truncate { dest = dest, value = value })?;
		return dest;
	};
	return value;
};

// Přetypování, na kterém se podílí f32 nebo f64.
fn float_cast(
	bld: *builder,
	from: *typesys::_type,
	to: *typesys::_type,
	value: (u64 | ir::temp),
) (ir::temp | error | nomem) = {
	const from_class = class_of(from)?;
	const to_class = class_of(to)?;
	const dest = new_temp(bld);
	let op: ir::convop = ir::convop::EXTS;
	let source = value;
	if (is_float(from) && is_float(to)) {
		if (from_class == to_class) {
			return value: ir::temp;
		};
		op = if (to_class == ir::class::D) ir::convop::EXTS
			else ir::convop::TRUNCD;
	} else if (is_float(to)) {
		// celé číslo na float; užší než 32 bitů už je v registru
		// rozšířené podle znaménka
		const signed = is_signed(from);
		op = if (from_class == ir::class::W)
			(if (signed) ir::convop::SWTOF else ir::convop::UWTOF)
			else (if (signed) ir::convop::SLTOF else ir::convop::ULTOF);
	} else {
		const signed = is_signed(to);
		op = if (from_class == ir::class::S)
			(if (signed) ir::convop::STOSI else ir::convop::STOUI)
			else (if (signed) ir::convop::DTOSI else ir::convop::DTOUI);
	};
	append(bld.insts, ir::convert {
		dest = dest,
		to = to_class,
		op = op,
		value = source,
	})?;
	if (!is_float(to)) {
		return normalize(bld, to, dest);
	};
	return dest;
};

// "-x" je "0 - x", "!x" je porovnání s nulou. "&" a "*" mají v typovaném
// stromu vlastní uzly.
fn lower_unary(
	bld: *builder,
	t: *typesys::_type,
	u: check::unary,
) (ir::temp | error | nomem) = {
	const value = operand(bld, u.operand)?;
	switch (u.op) {
	case ast::unop::NEG =>
		if (is_float(t)) {
			const dest = new_temp(bld);
			append(bld.insts, ir::negate {
				dest = dest,
				class = class_of(t)?,
				value = value: ir::temp,
			})?;
			return dest;
		};
		return binary_inst(bld, t, ir::op::SUB, 0u64, value);
	case ast::unop::NOT =>
		const class = class_of(t)?;
		const dest = new_temp(bld);
		append(bld.insts, ir::compare {
			dest = dest,
			operands = class,
			rel = ir::relation::EQ,
			left = value,
			right = 0u64,
		})?;
		return dest;
	case ast::unop::BNOT =>
		const ones = if (size_of(t) == 8) ~0u64 else 0xffffffffu64;
		return binary_inst(bld, t, ir::op::XOR, value, ones);
	case ast::unop::ADDR, ast::unop::DEREF =>
		abort("očekáván unární operátor \"-\", \"!\" nebo \"~\"");
	};
};

// Zkrácené vyhodnocení: pravá strana se počítá, jen když o výsledku
// nerozhodne levá. Výsledek se do bloku za operací předává přes pomocný
// slot.
fn lower_logical(
	bld: *builder,
	b: check::binary,
) (ir::temp | error | nomem) = {
	const addr = new_temp(bld);
	append(bld.allocs, ir::alloc_slot {
		dest = addr,
		bytes = 4,
		alignment = 4,
	})?;
	const left = operand(bld, b.left)?;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = left,
		addr = addr,
	})?;

	const right_label = new_label(bld)?;
	const end_label = new_label(bld)?;
	const is_or = b.op == ast::binop::LOR;
	close_block(bld, ir::jnz {
		cond = left,
		if_true = if (is_or) end_label else right_label,
		if_false = if (is_or) right_label else end_label,
	})?;

	bld.label = right_label;
	const right = operand(bld, b.right)?;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = right,
		addr = addr,
	})?;
	close_block(bld, ir::jmp { target = end_label })?;

	bld.label = end_label;
	const dest = new_temp(bld);
	append(bld.insts, ir::load {
		dest = dest,
		class = ir::class::W,
		bytes = 4,
		signed = false,
		addr = addr,
	})?;
	return dest;
};

fn lower_access(
	bld: *builder,
	a: check::access,
) (ir::temp | error | nomem) = {
	const addr = address_of(bld, a.target)?;
	return load_value(bld, a.target._type, addr);
};

fn lower_deref(
	bld: *builder,
	t: *typesys::_type,
	d: check::deref,
) (ir::temp | error | nomem) = {
	const addr = pointer_operand(bld, d.operand)?;
	return load_value(bld, t, addr);
};

fn lower_field_address(
	bld: *builder,
	f: check::field_address,
) (ir::temp | error | nomem) = {
	const base = pointer_operand(bld, f.base)?;
	return add_offset(bld, base, f.off)?;
};

// Literál se sestaví v pomocném slotu. Teprve potom se zkopíruje tam,
// kam patří, takže smí číst proměnnou, do které se přiřazuje.
fn lower_literal(
	bld: *builder,
	t: *typesys::_type,
	s: check::struct_literal,
) (ir::temp | error | nomem) = {
	const addr = reserve(bld, t.layout)?;
	for (let field .. s.fields) {
		const value = operand(bld, field.value)?;
		for (let i = 0z; i < field.copies; i += 1) {
			const off = field.off + i * size_of(field.value.result);
			const target = add_offset(bld, addr, off)?;
			store_value(bld, field.value.result, value, target)?;
		};
	};
	return addr;
};

// Uloží bajty řetězce mezi data programu a vrátí hlavičku, která na ně
// ukazuje. Jméno s tečkou se s jménem ze zdroje nesrazí.
fn add_text(
	out: *ir::program,
	s: str,
) (ir::string_header | nomem) = {
	if (len(s) == 0) {
		return ir::string_header { symbol = "", length = 0 };
	};
	const symbol = fmt::asprintf("strdata.{}", len(out.data))?;
	append(out.data, ir::data {
		symbol = symbol,
		exported = false,
		bytes = 1,
		value = s: ir::text,
	})?;
	return ir::string_header { symbol = symbol, length = len(s) };
};

// Řetězec se sestaví v pomocném slotu: adresa bajtů, délka a kapacita.
// Rozložení má stejné jako slice.
fn lower_string(
	bld: *builder,
	t: *typesys::_type,
	s: check::string_constant,
) (ir::temp | nomem) = {
	const header = add_text(bld.out, s.data)?;
	let data: (u64 | ir::temp) = 0u64;
	if (header.length != 0) {
		const dest = new_temp(bld);
		append(bld.insts, ir::symbol_addr {
			dest = dest,
			symbol = header.symbol,
		})?;
		data = dest;
	};
	const addr = reserve(bld, t.layout)?;
	const length = header.length: u64;
	store_word(bld, addr, 0, data)?;
	store_word(bld, addr, typesys::SLICE_LENGTH, length)?;
	store_word(bld, addr, typesys::SLICE_CAPACITY, length)?;
	return addr;
};

// "==" a "!=" řetězců: stejná délka a stejné bajty. memcmp() se volá, jen
// když se délky rovnají.
fn lower_string_compare(
	bld: *builder,
	b: check::binary,
) (ir::temp | error | nomem) = {
	const left = pointer_operand(bld, b.left)?;
	const right = pointer_operand(bld, b.right)?;
	const result = string_equal(bld, left, right)?;
	if (b.op == ast::binop::EQ) {
		return result;
	};
	const negated = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = negated,
		operands = ir::class::W,
		rel = ir::relation::EQ,
		left = result,
		right = 0u64,
	})?;
	return negated;
};

// Rovnají se řetězce na adresách left a right? Výsledek je 0 nebo 1.
fn string_equal(
	bld: *builder,
	left: ir::temp,
	right: ir::temp,
) (ir::temp | error | nomem) = {
	// oba řetězce se čtou až po vyhodnocení obou stran
	const length = load_word(bld, left, typesys::SLICE_LENGTH)?;
	const other = load_word(bld, right, typesys::SLICE_LENGTH)?;
	const equal = reserve(bld, typesys::layout {
		bytes = 4,
		alignment = 4,
	})?;
	const same_length = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = same_length,
		operands = ir::class::L,
		rel = ir::relation::EQ,
		left = length,
		right = other,
	})?;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = same_length,
		addr = equal,
	})?;
	const bytes_label = new_label(bld)?;
	const end_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = same_length,
		if_true = bytes_label,
		if_false = end_label,
	})?;

	bld.label = bytes_label;
	let args: []ir::arg = [];
	const first = load_word(bld, left, 0)?;
	append(args, ir::arg { class = ir::class::L, value = first })?;
	const second = load_word(bld, right, 0)?;
	append(args, ir::arg { class = ir::class::L, value = second })?;
	append(args, ir::arg { class = ir::class::L, value = length })?;
	const difference = new_temp(bld);
	append(bld.insts, ir::call {
		symbol = "memcmp",
		args = args,
		result = ir::call_result {
			dest = difference,
			class = ir::class::W,
		},
		fixed = void,
	})?;
	const same_bytes = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = same_bytes,
		operands = ir::class::W,
		rel = ir::relation::EQ,
		left = difference,
		right = 0u64,
	})?;
	append(bld.insts, ir::store {
		class = ir::class::W,
		bytes = 4,
		value = same_bytes,
		addr = equal,
	})?;
	close_block(bld, ir::jmp { target = end_label })?;

	bld.label = end_label;
	const result = new_temp(bld);
	append(bld.insts, ir::load {
		dest = result,
		class = ir::class::W,
		bytes = 4,
		signed = false,
		addr = equal,
	})?;
	return result;
};

// Adresa posunutá o off bajtů.
fn add_offset(
	bld: *builder,
	base: ir::temp,
	off: size,
) (ir::temp | nomem) = {
	if (off == 0) {
		return base;
	};
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = ir::class::L,
		op = ir::op::ADD,
		left = base,
		right = off: u64,
	})?;
	return dest;
};

// Adresa prvku pole. Index mimo meze ukončí program voláním abort().
// Konstantní číslo už zkontroloval check/.
fn lower_element_address(
	bld: *builder,
	a: check::element_address,
) (ir::temp | error | nomem) = {
	const base = pointer_operand(bld, a.base)?;
	const index = wide_operand(bld, a.index)?;
	match (index) {
	case let t: ir::temp =>
		if ((a.count: size) != typesys::UNBOUNDED) {
			check_bounds(bld, t, ir::relation::ULT, a.count)?;
		};
	case u64 => void;
	};
	return element_offset(bld, base, index, a.stride)?;
};

// Adresa prvku slicu. Délka je známá až za běhu, kontroluje se vždy.
fn lower_slice_element(
	bld: *builder,
	a: check::slice_element,
) (ir::temp | error | nomem) = {
	const addr = pointer_operand(bld, a.slice)?;
	// slice se čte až po indexu, který ho může změnit
	const index = wide_operand(bld, a.index)?;
	const data = load_word(bld, addr, 0)?;
	const length = load_word(bld, addr, typesys::SLICE_LENGTH)?;
	check_bounds(bld, index, ir::relation::ULT, length)?;
	return element_offset(bld, data, index, a.stride)?;
};

// Nový slice se sestaví v pomocném slotu. Meze se kontrolují za běhu,
// pokud obě porovnávané hodnoty nejsou konstanty.
fn lower_subslice(
	bld: *builder,
	t: *typesys::_type,
	s: check::subslice,
) (ir::temp | error | nomem) = {
	const base = pointer_operand(bld, s.base)?;
	let first: (u64 | ir::temp) = 0u64;
	match (s.start) {
	case let e: *check::expr =>
		first = wide_operand(bld, e)?;
	case null => void;
	};
	let stop: ((u64 | ir::temp) | void) = void;
	match (s.end) {
	case let e: *check::expr =>
		stop = wide_operand(bld, e)?;
	case null => void;
	};

	// slice se čte až po mezích, které ho můžou změnit
	let data = base;
	let length: (u64 | ir::temp) = 0u64;
	let capacity: (u64 | ir::temp) = 0u64;
	match (s.count) {
	case let n: u64 =>
		length = n;
		capacity = n;
		if ((n: size) == typesys::UNBOUNDED) {
			// konec zadal programátor, kapacita sahá právě k němu
			match (stop) {
			case let v: (u64 | ir::temp) =>
				length = v;
				capacity = v;
			case void => void;
			};
		};
	case void =>
		data = load_word(bld, base, 0)?;
		length = load_word(bld, base, typesys::SLICE_LENGTH)?;
		capacity = load_word(bld, base, typesys::SLICE_CAPACITY)?;
	};

	let last = length;
	match (stop) {
	case let v: (u64 | ir::temp) =>
		last = v;
		check_limit(bld, last, length)?;
	case void => void;
	};
	if (s.start != null) {
		check_limit(bld, first, last)?;
	};

	const count = difference(bld, last, first)?;
	const rest = difference(bld, capacity, first)?;
	const start = element_offset(bld, data, first, s.stride)?;
	const result = reserve(bld, t.layout)?;
	store_word(bld, result, 0, start)?;
	store_word(bld, result, typesys::SLICE_LENGTH, count)?;
	store_word(bld, result, typesys::SLICE_CAPACITY, rest)?;
	return result;
};

// Hodnota indexu rozšířená na 64 bitů, index je bez znaménka.
fn wide_operand(
	bld: *builder,
	e: *check::expr,
) (u64 | ir::temp | error | nomem) = {
	const value = operand(bld, e)?;
	match (value) {
	case let n: u64 =>
		return n;
	case let t: ir::temp =>
		if (class_of(e.result)? == ir::class::W) {
			return extend(bld, ir::class::L, 4, false, t)?;
		};
		return t;
	};
};

// base + index * stride
fn element_offset(
	bld: *builder,
	base: ir::temp,
	index: (u64 | ir::temp),
	stride: size,
) (ir::temp | nomem) = {
	const t = match (index) {
	case let n: u64 =>
		return add_offset(bld, base, (n: size) * stride)?;
	case let t: ir::temp =>
		yield t;
	};
	let scaled = t;
	if (stride != 1) {
		scaled = new_temp(bld);
		append(bld.insts, ir::binary {
			dest = scaled,
			class = ir::class::L,
			op = ir::op::MUL,
			left = t,
			right = stride: u64,
		})?;
	};
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = ir::class::L,
		op = ir::op::ADD,
		left = base,
		right = scaled,
	})?;
	return dest;
};

// Pokračuje, jen když value <= limit. Dvě konstanty už zkontroloval
// check/ a nula vyhovuje vždy.
fn check_limit(
	bld: *builder,
	value: (u64 | ir::temp),
	limit: (u64 | ir::temp),
) (void | nomem) = {
	match (value) {
	case let n: u64 =>
		if (n == 0 || limit is u64) {
			return;
		};
	case ir::temp => void;
	};
	check_bounds(bld, value, ir::relation::ULE, limit)?;
};

// a - b ve 64 bitech.
fn difference(
	bld: *builder,
	a: (u64 | ir::temp),
	b: (u64 | ir::temp),
) ((u64 | ir::temp) | nomem) = {
	match (b) {
	case let n: u64 =>
		if (n == 0) {
			return a;
		};
		match (a) {
		case let m: u64 =>
			return m - n;
		case ir::temp => void;
		};
	case ir::temp => void;
	};
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = ir::class::L,
		op = ir::op::SUB,
		left = a,
		right = b,
	})?;
	return dest;
};

// Přečte 64bitovou hodnotu na adrese addr + off.
fn load_word(
	bld: *builder,
	addr: ir::temp,
	off: size,
) (ir::temp | nomem) = {
	const source = add_offset(bld, addr, off)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::load {
		dest = dest,
		class = ir::class::L,
		bytes = 8,
		signed = false,
		addr = source,
	})?;
	return dest;
};

// Zapíše 64bitovou hodnotu na adresu addr + off.
fn store_word(
	bld: *builder,
	addr: ir::temp,
	off: size,
	value: (u64 | ir::temp),
) (void | nomem) = {
	const target = add_offset(bld, addr, off)?;
	append(bld.insts, ir::store {
		class = ir::class::L,
		bytes = 8,
		value = value,
		addr = target,
	})?;
};

// Pokračuje, jen když platí "index rel limit".
fn check_bounds(
	bld: *builder,
	index: (u64 | ir::temp),
	rel: ir::relation,
	limit: (u64 | ir::temp),
) (void | nomem) = {
	const inside = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = inside,
		operands = ir::class::L,
		rel = rel,
		left = index,
		right = limit,
	})?;
	const ok_label = new_label(bld)?;
	const fail_label = new_label(bld)?;
	close_block(bld, ir::jnz {
		cond = inside,
		if_true = ok_label,
		if_false = fail_label,
	})?;

	bld.label = fail_label;
	append(bld.insts, ir::call {
		symbol = "abort",
		args = [],
		result = void,
		fixed = void,
	})?;
	// abort() se nevrací, skok jen formálně ukončuje blok
	close_block(bld, ir::jmp { target = ok_label })?;

	bld.label = ok_label;
};

// Zkopíruje strukturu nebo pole. Malé hodnoty po kusech velkých jako
// jejich zarovnání, včetně případné výplně mezi poli.
fn copy_aggregate(
	bld: *builder,
	t: *typesys::_type,
	from: ir::temp,
	to: ir::temp,
) (void | error | nomem) = {
	const shape = typesys::dealias(t).layout;
	if (shape.bytes > INLINE_COPY) {
		// zdroj a cíl mohou být tatáž proměnná, proto memmove
		let args: []ir::arg = [];
		append(args, ir::arg { class = ir::class::L, value = to })?;
		append(args, ir::arg { class = ir::class::L, value = from })?;
		append(args, ir::arg {
			class = ir::class::L,
			value = shape.bytes: u64,
		})?;
		append(bld.insts, ir::call {
			symbol = "memmove",
			args = args,
			result = void,
			fixed = void,
		})?;
		return;
	};
	const class = if (shape.alignment == 8) ir::class::L else ir::class::W;
	for (let off = 0z; off < shape.bytes; off += shape.alignment) {
		const source = add_offset(bld, from, off)?;
		const value = new_temp(bld);
		append(bld.insts, ir::load {
			dest = value,
			class = class,
			bytes = shape.alignment,
			signed = false,
			addr = source,
		})?;
		const target = add_offset(bld, to, off)?;
		append(bld.insts, ir::store {
			class = class,
			bytes = shape.alignment,
			value = value,
			addr = target,
		})?;
	};
};

// "*p = v" a "*p op= v". Adresa se vyhodnotí jen jednou. U složeného
// přiřazení se stará hodnota čte před pravou stranou, stejně jako
// u proměnné.
fn lower_indirect_assign(
	bld: *builder,
	a: check::indirect_assign,
) (void | error | nomem) = {
	const addr = pointer_operand(bld, a.addr)?;
	const t = a.value.result; // typ odkazované hodnoty
	const value: (u64 | ir::temp) = match (a.op) {
	case let op: ast::binop =>
		const old = load_value(bld, t, addr)?;
		const right = operand(bld, a.value)?;
		yield binary_inst(bld, t, operation(op, !is_signed(t)),
			old, right)?;
	case void =>
		yield operand(bld, a.value)?;
	};
	store_value(bld, t, value, addr)?;
};

// Hodnota ukazatele je vždy v dočasné hodnotě, ukazatelové konstanty
// zatím nejsou.
fn pointer_operand(
	bld: *builder,
	e: *check::expr,
) (ir::temp | error | nomem) = {
	return match (operand(bld, e)?) {
	case let t: ir::temp =>
		yield t;
	case u64 =>
		yield "adresa nesmí být konstanta": error;
	};
};

// Přečte z paměti hodnotu typu t.
fn load_value(
	bld: *builder,
	t: *typesys::_type,
	addr: ir::temp,
) (ir::temp | error | nomem) = {
	if (is_aggregate(t)) {
		return addr; // strukturu a pole zastupuje jejich adresa
	};
	const class = class_of(t)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::load {
		dest = dest,
		class = class,
		bytes = size_of(t),
		signed = is_signed(t),
		addr = addr,
	})?;
	return dest;
};

// Zapíše do paměti hodnotu typu t.
fn store_value(
	bld: *builder,
	t: *typesys::_type,
	value: (u64 | ir::temp),
	addr: ir::temp,
) (void | error | nomem) = {
	if (is_aggregate(t)) {
		return copy_aggregate(bld, t, value as ir::temp, addr);
	};
	const class = class_of(t)?;
	append(bld.insts, ir::store {
		class = class,
		bytes = size_of(t),
		value = value,
		addr = addr,
	})?;
};

fn lower_binding(
	bld: *builder,
	b: check::binding,
) (void | error | nomem) = {
	add_slot(bld, b.target)?;
	lower_store(bld, b.target, b.init)?;
};

// Vyhradí proměnné místo na zásobníku a vrátí jeho adresu.
fn add_slot(
	bld: *builder,
	target: *check::variable,
) (ir::temp | nomem) = {
	const addr = reserve(bld, target._type.layout)?;
	append(bld.slots, slot { target = target, addr = addr })?;
	return addr;
};

// Vyhradí slot daného rozložení.
fn reserve(bld: *builder, shape: typesys::layout) (ir::temp | nomem) = {
	const addr = new_temp(bld);
	append(bld.allocs, ir::alloc_slot {
		dest = addr,
		bytes = shape.bytes,
		alignment = shape.alignment,
	})?;
	return addr;
};

// Argumenty se vyhodnocují zleva doprava.
fn lower_call(
	bld: *builder,
	t: *typesys::_type,
	c: check::call,
) (ir::temp | void | error | nomem) = {
	let callee: (ir::temp | void) = void;
	match (c.target) {
	case let x: *check::expr =>
		callee = pointer_operand(bld, x)?;
	case null => void;
	};
	let args: []ir::arg = [];
	for (let i = 0z; i < len(c.args); i += 1) {
		const item = c.args[i];
		let value = operand(bld, item)?;
		// QBE kopíruje strukturu až při volání, pozdější argument
		// by ji do té doby mohl změnit
		if (is_aggregate(item.result) && i + 1 < len(c.args)) {
			const copy = reserve(bld, item.result.layout)?;
			copy_aggregate(bld, item.result, value as ir::temp,
				copy)?;
			value = copy;
		};
		const class = abi_of(item.result)?;
		append(args, ir::arg { class = class, value = value })?;
	};
	let result: (ir::call_result | void) = void;
	let normalized: (ir::class | void) = void;
	match (result_abi(t)?) {
	case let class: ir::class =>
		result = ir::call_result { dest = new_temp(bld), class = class };
		normalized = class;
	case let shape: ir::aggregate =>
		// QBE vyhradí pro výsledek místo a dest dostane jeho adresu
		result = ir::call_result { dest = new_temp(bld), class = shape };
	case void => void;
	};
	const inst = ir::call {
		symbol = c.symbol,
		args = args,
		result = result,
		fixed = c.fixed,
	};
	match (callee) {
	case let target: ir::temp =>
		append(bld.insts, ir::call_indirect {
			target = target,
			call = inst,
		})?;
	case void =>
		append(bld.insts, inst)?;
	};
	match (result) {
	case let r: ir::call_result =>
		if (normalized is ir::class) {
			// funkce v C nemusí horní bity úzkého výsledku vyplnit
			return normalize(bld, t, r.dest);
		};
		return r.dest;
	case void =>
		return;
	};
};

fn lower_store(
	bld: *builder,
	target: *check::variable,
	e: *check::expr,
) (void | error | nomem) = {
	if (e.terminates) {
		// "let x: int = { return 1; };": hodnota nikdy nevznikne
		lower_expr(bld, e)?;
		bld.label = new_label(bld)?; // nedosažitelné pokračování
		return;
	};
	const value = operand(bld, e)?;
	const addr = address_of(bld, target)?;
	store_value(bld, target._type, value, addr)?;
};

fn lower_return(
	bld: *builder,
	r: check::return_expr,
) (void | error | nomem) = {
	const value: (u64 | ir::temp | void) = match (r.value) {
	case let e: *check::expr =>
		yield lower_expr(bld, e)?;
	case null =>
		yield void;
	};
	run_defers(bld, 0)?;
	close_return(bld, value)?;
};

// Ukončí blok návratem z funkce. "main" vždy skončí s kódem 0.
fn close_return(
	bld: *builder,
	value: (u64 | ir::temp | void),
) (void | nomem) = {
	let result = value;
	if (bld.is_main) {
		result = 0u64;
	};
	close_block(bld, ir::ret { value = result })?;
};

fn lower_compare(
	bld: *builder,
	b: check::binary,
) (ir::temp | error | nomem) = {
	if (is_string(b.left.result)) {
		return lower_string_compare(bld, b);
	};
	const left = operand(bld, b.left)?;
	const right = operand(bld, b.right)?;
	const class = class_of(b.left.result)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::compare {
		dest = dest,
		operands = class,
		rel = if (is_float(b.left.result)) float_relation(b.op)
			else relation(b.op, !is_signed(b.left.result)),
		left = left,
		right = right,
	})?;
	return dest;
};

// Blok za podmínkou ("join") vznikne, i když do něj nic nevede. V tom
// případě zůstane neuzavřený a do výsledku se nedostane.
fn lower_if(
	bld: *builder,
	t: *typesys::_type,
	c: check::if_expr,
) (u64 | ir::temp | void | error | nomem) = {
	const cond = operand(bld, c.cond)?;
	const then_label = new_label(bld)?;
	const join_label = new_label(bld)?;
	const slot = result_slot(bld, t)?;
	match (c.otherwise) {
	case null =>
		close_block(bld, ir::jnz {
			cond = cond,
			if_true = then_label,
			if_false = join_label,
		})?;
		lower_valued_branch(bld, then_label, c.then, join_label, slot,
			t)?;
	case let other: *check::expr =>
		const else_label = new_label(bld)?;
		close_block(bld, ir::jnz {
			cond = cond,
			if_true = then_label,
			if_false = else_label,
		})?;
		lower_valued_branch(bld, then_label, c.then, join_label, slot,
			t)?;
		lower_valued_branch(bld, else_label, other, join_label, slot,
			t)?;
	};
	bld.label = join_label;
	return load_result(bld, t, slot)?;
};

// Slot pro hodnotu "if", "switch" nebo bloku; void, když hodnota není.
fn result_slot(
	bld: *builder,
	t: *typesys::_type,
) (ir::temp | void | nomem) = {
	if (size_of(t) == 0) {
		return;
	};
	return reserve(bld, typesys::dealias(t).layout)?;
};

fn load_result(
	bld: *builder,
	t: *typesys::_type,
	slot: (ir::temp | void),
) (u64 | ir::temp | void | error | nomem) = {
	match (slot) {
	case let addr: ir::temp =>
		return load_value(bld, t, addr)?;
	case void =>
		return;
	};
};

// Větev s hodnotou: uloží ji do slotu a skočí za konstrukci.
fn lower_valued_branch(
	bld: *builder,
	label: str,
	body: *check::expr,
	join_label: str,
	slot: (ir::temp | void),
	t: *typesys::_type,
) (void | error | nomem) = {
	bld.label = label;
	const value = lower_expr(bld, body)?;
	if (body.terminates) {
		return;
	};
	match (slot) {
	case let addr: ir::temp =>
		store_value(bld, t, value as (u64 | ir::temp), addr)?;
	case void => void;
	};
	close_block(bld, ir::jmp { target = join_label })?;
};

fn lower_branch(
	bld: *builder,
	label: str,
	body: *check::expr,
	join_label: str,
) (void | error | nomem) = {
	bld.label = label;
	lower_expr(bld, body)?;
	if (!body.terminates) {
		close_block(bld, ir::jmp { target = join_label })?;
	};
};

// Blok, na který míří "yield", má vlastní cíl skoku a slot pro hodnotu.
fn lower_block(
	bld: *builder,
	e: *check::expr,
	b: check::block,
) (u64 | ir::temp | void | error | nomem) = {
	if (!b.has_yield) {
		lower_scope(bld, b.exprs)?;
		return;
	};
	const end_label = new_label(bld)?;
	const slot = result_slot(bld, e.result)?;
	append(bld.yields, yield_target {
		id = b.id,
		label = end_label,
		slot = slot,
		scopes = len(bld.scopes),
	})?;
	const reaches_end = lower_scope(bld, b.exprs)?;
	delete(bld.yields[len(bld.yields) - 1]);
	if (reaches_end) {
		close_block(bld, ir::jmp { target = end_label })?;
	};
	bld.label = end_label;
	return load_result(bld, e.result, slot)?;
};

fn lower_yield(
	bld: *builder,
	y: check::yield_expr,
) (void | error | nomem) = {
	let target = bld.yields[len(bld.yields) - 1];
	for (let i = len(bld.yields); i > 0; i -= 1) {
		if (bld.yields[i - 1].id == y.target) {
			target = bld.yields[i - 1];
			break;
		};
	};
	match (y.value) {
	case let v: *check::expr =>
		const value = lower_expr(bld, v)?;
		match (target.slot) {
		case let addr: ir::temp =>
			store_value(bld, v.result,
				value as (u64 | ir::temp), addr)?;
		case void => void;
		};
	case null => void;
	};
	run_defers(bld, target.scopes)?;
	close_block(bld, ir::jmp { target = target.label })?;
};

// Cíl "yield": id bloku, jeho koncové návěští, slot pro hodnotu a počet
// rozsahů, které platily před blokem.
type yield_target = struct {
	id: size,
	label: str,
	slot: (ir::temp | void),
	scopes: size,
};

// Odložené výrazy jednoho bloku; patří jim rozsah, dokud blok neskončí.
type scope = struct {
	items: []*check::expr,
};

// Cíle skoků jedné smyčky a počet rozsahů, které platily před jejím tělem.
type loop_target = struct {
	break_label: str,
	continue_label: str,
	scopes: size,
};

// Přeloží příkazy bloku. Vrací, zda se řízení dostane za poslední z nich;
// jen v tom případě se na konci provedou odložené výrazy bloku (ostatní
// východy je provedly samy).
fn lower_scope(
	bld: *builder,
	items: []*check::expr,
) (bool | error | nomem) = {
	append(bld.scopes, scope { items = [] })?;
	const depth = len(bld.scopes) - 1;
	let reaches_end = true;
	for (let item .. items) {
		lower_expr(bld, item)?;
		reaches_end = !item.terminates;
	};
	if (reaches_end) {
		run_defers(bld, depth)?;
	};
	free(bld.scopes[depth].items);
	delete(bld.scopes[depth]);
	return reaches_end;
};

// Provede odložené výrazy rozsahů od indexu from výše, nejvnitřnější první
// a v každém z nich od posledního odloženého. Rozsahy zůstávají; skok pak
// opustí všechny, které se právě provedly.
fn run_defers(bld: *builder, from: size) (void | error | nomem) = {
	const saved = bld.scopes;
	// odložený výraz nemůže skočit ven, vlastní bloky si založí rozsahy
	bld.scopes = [];
	let i = len(saved);
	for (i > from) {
		i -= 1;
		let j = len(saved[i].items);
		for (j > 0) {
			j -= 1;
			lower_expr(bld, saved[i].items[j])?;
		};
	};
	free(bld.scopes);
	bld.scopes = saved;
};

// Porovnání hodnoty s každou možností po řadě. Případ "case =>" přijde na
// řadu, když žádná možnost nesedí; bez něj je to chyba a program skončí.
fn lower_switch(
	bld: *builder,
	t: *typesys::_type,
	s: check::switch_expr,
) (u64 | ir::temp | void | error | nomem) = {
	const value = operand(bld, s.value)?;
	const text = is_string(s.value.result);
	const class = if (text) ir::class::L else class_of(s.value.result)?;
	const slot = result_slot(bld, t)?;
	const join_label = new_label(bld)?;
	let labels: []str = [];
	defer free(labels);
	let default_label = "";
	for (let c .. s.cases) {
		const label = new_label(bld)?;
		append(labels, label)?;
		if (c.is_default) {
			default_label = label;
		};
	};
	let fail_label = "";
	if (default_label == "") {
		fail_label = new_label(bld)?;
		default_label = fail_label;
	};
	for (let i = 0z; i < len(s.cases); i += 1) {
		for (let option .. s.cases[i].texts) {
			const matches = string_equal(bld, value as ir::temp,
				pointer_operand(bld, option)?)?;
			const next = new_label(bld)?;
			close_block(bld, ir::jnz {
				cond = matches,
				if_true = labels[i],
				if_false = next,
			})?;
			bld.label = next;
		};
		for (let option .. s.cases[i].options) {
			const matches = new_temp(bld);
			const wanted = if (class == ir::class::W)
				option & 0xffffffffu64 else option;
			append(bld.insts, ir::compare {
				dest = matches,
				operands = class,
				rel = ir::relation::EQ,
				left = value,
				right = wanted,
			})?;
			const next = new_label(bld)?;
			close_block(bld, ir::jnz {
				cond = matches,
				if_true = labels[i],
				if_false = next,
			})?;
			bld.label = next;
		};
	};
	close_block(bld, ir::jmp { target = default_label })?;
	for (let i = 0z; i < len(s.cases); i += 1) {
		lower_valued_branch(bld, labels[i], s.cases[i].body,
			join_label, slot, t)?;
	};
	if (fail_label != "") {
		bld.label = fail_label;
		append(bld.insts, ir::call {
			symbol = "abort",
			args = [],
			result = void,
			fixed = void,
		})?;
		close_block(bld, ir::jmp { target = join_label })?;
	};
	bld.label = join_label;
	return load_result(bld, t, slot)?;
};

// Bloky: podmínka, tělo, případný krok a pokračování za smyčkou.
// Do bloku za nekonečnou smyčkou nic nevede a zůstane neuzavřený.
fn lower_for(
	bld: *builder,
	l: check::for_loop,
) (void | error | nomem) = {
	match (l.init) {
	case let e: *check::expr =>
		lower_expr(bld, e)?;
	case null => void;
	};
	const cond_label = new_label(bld)?;
	const body_label = new_label(bld)?;
	const end_label = new_label(bld)?;
	// "continue" skáče na krok, bez kroku rovnou na podmínku
	let next_label = cond_label;
	if (l.after != null) {
		next_label = new_label(bld)?;
	};
	close_block(bld, ir::jmp { target = cond_label })?;

	bld.label = cond_label;
	// u "for (true)" nesmí vzniknout skok za smyčku
	let always = false;
	match (l.cond.value) {
	case let v: bool =>
		always = v;
	case => void;
	};
	if (always) {
		close_block(bld, ir::jmp { target = body_label })?;
	} else {
		const cond = operand(bld, l.cond)?;
		close_block(bld, ir::jnz {
			cond = cond,
			if_true = body_label,
			if_false = end_label,
		})?;
	};

	append(bld.loops, loop_target {
		break_label = end_label,
		continue_label = next_label,
		scopes = len(bld.scopes),
	})?;
	lower_branch(bld, body_label, l.body, next_label)?;
	delete(bld.loops[len(bld.loops) - 1]);

	match (l.after) {
	case let e: *check::expr =>
		lower_branch(bld, next_label, e, cond_label)?;
	case null => void;
	};
	bld.label = end_label;
};

// Ukončí rozpracovaný blok skokem.
fn close_block(bld: *builder, jump: ir::jump) (void | nomem) = {
	append(bld.blocks, ir::block {
		label = bld.label,
		insts = bld.insts,
		jump = jump,
	})?;
	bld.insts = [];
};

// QBE považuje alokaci mimo první blok za dynamickou, ve smyčce by tak
// zásobník rostl. Všechny sloty proto přesune na začátek funkce.
fn hoist_slots(bld: *builder) (void | nomem) = {
	let entry: []ir::inst = [];
	append(entry, bld.allocs...)?;
	append(entry, bld.blocks[0].insts...)?;
	free(bld.blocks[0].insts);
	free(bld.allocs);
	bld.blocks[0].insts = entry;
};

fn new_label(bld: *builder) (str | nomem) = {
	bld.labels += 1;
	return fmt::asprintf("b{}", bld.labels);
};

fn new_temp(bld: *builder) ir::temp = {
	const t = ir::temp { id = bld.temps };
	bld.temps += 1;
	return t;
};

// Adresa proměnné: slot na zásobníku, nebo globální symbol.
fn address_of(
	bld: *builder,
	target: *check::variable,
) (ir::temp | error | nomem) = {
	if (!target.is_global) {
		return slot_of(bld, target)?;
	};
	const dest = new_temp(bld);
	append(bld.insts, ir::symbol_addr {
		dest = dest,
		symbol = if (target.symbol != "") target.symbol else target.name,
	})?;
	return dest;
};

fn slot_of(
	bld: *builder,
	target: *check::variable,
) (ir::temp | error) = {
	for (let s .. bld.slots) {
		if (s.target == target) {
			return s.addr;
		};
	};
	return "proměnná nemá místo na zásobníku": error;
};

fn class_of(t: *typesys::_type) (ir::class | error) = {
	return match (result_class(t)?) {
	case let c: ir::class =>
		yield c;
	case void =>
		yield "typ bez hodnoty": error;
	};
};

fn operand(
	bld: *builder,
	e: *check::expr,
) (u64 | ir::temp | error | nomem) = {
	return match (lower_expr(bld, e)?) {
	case let n: u64 =>
		yield n;
	case let t: ir::temp =>
		yield t;
	case void =>
		yield "operand bez hodnoty": error;
	};
};

fn operation(op: ast::binop, unsigned: bool) ir::op = {
	return switch (op) {
	case ast::binop::ADD =>
		yield ir::op::ADD;
	case ast::binop::SUB =>
		yield ir::op::SUB;
	case ast::binop::MUL =>
		yield ir::op::MUL;
	case ast::binop::DIV =>
		yield if (unsigned) ir::op::UDIV else ir::op::DIV;
	case ast::binop::MOD =>
		yield if (unsigned) ir::op::UREM else ir::op::REM;
	case ast::binop::BAND =>
		yield ir::op::AND;
	case ast::binop::BOR =>
		yield ir::op::OR;
	case ast::binop::BXOR, ast::binop::LXOR =>
		yield ir::op::XOR;
	case ast::binop::SHL =>
		yield ir::op::SHL;
	case ast::binop::SHR =>
		yield if (unsigned) ir::op::SHR else ir::op::SAR;
	case =>
		abort("porovnání není aritmetická operace");
	};
};

fn float_relation(op: ast::binop) ir::relation = {
	return switch (op) {
	case ast::binop::EQ =>
		yield ir::relation::EQ;
	case ast::binop::NE =>
		yield ir::relation::NE;
	case ast::binop::LT =>
		yield ir::relation::FLT;
	case ast::binop::LE =>
		yield ir::relation::FLE;
	case ast::binop::GT =>
		yield ir::relation::FGT;
	case ast::binop::GE =>
		yield ir::relation::FGE;
	case =>
		abort("není porovnání");
	};
};

fn relation(op: ast::binop, unsigned: bool) ir::relation = {
	return switch (op) {
	case ast::binop::EQ =>
		yield ir::relation::EQ;
	case ast::binop::NE =>
		yield ir::relation::NE;
	case ast::binop::LT =>
		yield if (unsigned) ir::relation::ULT else ir::relation::SLT;
	case ast::binop::LE =>
		yield if (unsigned) ir::relation::ULE else ir::relation::SLE;
	case ast::binop::GT =>
		yield if (unsigned) ir::relation::UGT else ir::relation::SGT;
	case ast::binop::GE =>
		yield if (unsigned) ir::relation::UGE else ir::relation::SGE;
	case =>
		abort("očekáváno porovnání");
	};
};

// Velikost hodnoty v paměti v bajtech.
fn size_of(t: *typesys::_type) size = typesys::dealias(t).layout.bytes;

// Struktura, pole, slice nebo str, tedy hodnota, která se nevejde do
// registru.
fn is_aggregate(t: *typesys::_type) bool = {
	const r = typesys::dealias(t).repr;
	return r is typesys::struct_type || r is typesys::array_type
		|| r is typesys::slice_type || r is typesys::union_type
		|| is_string(t);
};

fn is_string(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::STR;
	case => void;
	};
	return false;
};

// Celočíselný typ se znaménkem.
fn is_signed(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return typesys::is_signed(b);
	case => void;
	};
	return false;
};

// Jak se hodnota typu t předává funkci: skalár podle třídy, ostatní jako
// agregát.
fn abi_of(t: *typesys::_type) (ir::class | ir::aggregate | error) = {
	if (is_aggregate(t)) {
		return aggregate_of(t);
	};
	return class_of(t);
};

// Totéž pro výsledek funkce, void znamená bez výsledku.
fn result_abi(
	t: *typesys::_type,
) (ir::class | ir::aggregate | void | error) = {
	if (is_aggregate(t)) {
		return aggregate_of(t);
	};
	return result_class(t);
};

fn aggregate_of(t: *typesys::_type) ir::aggregate = {
	const shape = typesys::dealias(t).layout;
	return ir::aggregate {
		bytes = shape.bytes,
		alignment = shape.alignment,
	};
};

fn result_class(t: *typesys::_type) (ir::class | void | error) = {
	match (typesys::dealias(t).repr) {
	case typesys::pointer_type =>
		return ir::class::L;
	case let b: ast::builtin =>
		if (b == ast::builtin::VOID || b == ast::builtin::NEVER) {
			return;
		};
		if (b == ast::builtin::F32) {
			return ir::class::S;
		};
		if (b == ast::builtin::F64) {
			return ir::class::D;
		};
		if (b != ast::builtin::STR) {
			return if (typesys::builtin(b).bytes == 8) ir::class::L
				else ir::class::W;
		};
		// str se do registru nevejde
	case => void;
	};
	return "tento návratový typ zatím neumím přeložit": error;
};
