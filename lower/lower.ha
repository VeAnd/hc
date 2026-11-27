// Typovaný strom → IL.
use ast;
use check;
use ir;
use typesys;

export type error = !str;

// Kde na zásobníku leží lokální proměnná.
type slot = struct {
	target: *check::local,
	addr: ir::temp,
};

// Stav při překladu jedné funkce.
type builder = struct {
	insts: []ir::inst,
	temps: uint, // počet použitých dočasných hodnot
	slots: []slot,
	jump: ir::ret, // vyplní "return"
};

export fn program(funcs: []check::func) (ir::program | error | nomem) = {
	let result = ir::program { funcs = [] };
	for (let f &.. funcs) {
		const body = match (f.body) {
		case let e: *check::expr =>
			yield e;
		case null =>
			continue; // jen prototyp
		};
		const signature = typesys::dealias(f._type).repr
			as typesys::func_type;
		const class = result_class(signature.result)?;
		let bld = builder {
			insts = [],
			temps = 0,
			slots = [],
			jump = ir::ret { value = void },
		};
		const params = lower_params(&bld, f.params)?;
		const value = lower_expr(&bld, body)?;
		const jump = if (body.terminates) bld.jump
			else ir::ret { value = value };
		let blocks: []ir::block = [];
		append(blocks, ir::block {
			label = "start",
			insts = bld.insts,
			jump = jump,
		})?;
		append(result.funcs, ir::func {
			symbol = f.symbol, // TODO: mangling jmen s "::"
			exported = f.exported,
			params = params,
			result = class,
			blocks = blocks,
		})?;
	};
	return result;
};

// Parametry dostanou sloty jako lokální proměnné, aby do nich šlo
// přiřazovat.
fn lower_params(
	bld: *builder,
	targets: []*check::local,
) ([]ir::param | error | nomem) = {
	let params: []ir::param = [];
	for (let target .. targets) {
		const class = class_of(target._type)?;
		const value = new_temp(bld);
		append(params, ir::param { temp = value, class = class })?;
	};
	for (let i = 0z; i < len(targets); i += 1) {
		const addr = add_slot(bld, targets[i])?;
		append(bld.insts, ir::store {
			class = params[i].class,
			value = params[i].temp,
			addr = addr,
		})?;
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
		yield n;
	case void =>
		yield void;
	case let b: check::binary =>
		yield lower_binary(bld, e.result, b)?;
	case let a: check::access =>
		yield lower_access(bld, a)?;
	case let c: check::call =>
		yield lower_call(bld, e.result, c)?;
	case let b: check::block =>
		for (let item .. b.exprs) {
			lower_expr(bld, item)?;
		};
		yield void;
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

fn lower_binary(
	bld: *builder,
	t: *typesys::_type,
	b: check::binary,
) (ir::temp | error | nomem) = {
	const left = operand(bld, b.left)?;
	const right = operand(bld, b.right)?;
	const class = class_of(t)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::binary {
		dest = dest,
		class = class,
		op = operation(b.op, is_unsigned(t)),
		left = left,
		right = right,
	})?;
	return dest;
};

fn lower_access(
	bld: *builder,
	a: check::access,
) (ir::temp | error | nomem) = {
	const addr = slot_of(bld, a.target)?;
	const class = class_of(a.target._type)?;
	const dest = new_temp(bld);
	append(bld.insts, ir::load {
		dest = dest,
		class = class,
		addr = addr,
	})?;
	return dest;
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
	target: *check::local,
) (ir::temp | nomem) = {
	const addr = new_temp(bld);
	const shape = target._type.layout;
	append(bld.insts, ir::alloc_slot {
		dest = addr,
		bytes = shape.bytes,
		alignment = shape.alignment,
	})?;
	append(bld.slots, slot { target = target, addr = addr })?;
	return addr;
};

// Argumenty se vyhodnocují zleva doprava.
fn lower_call(
	bld: *builder,
	t: *typesys::_type,
	c: check::call,
) (ir::temp | void | error | nomem) = {
	let args: []ir::arg = [];
	for (let item .. c.args) {
		const value = operand(bld, item)?;
		const class = class_of(item.result)?;
		append(args, ir::arg { class = class, value = value })?;
	};
	match (result_class(t)?) {
	case let class: ir::class =>
		const dest = new_temp(bld);
		append(bld.insts, ir::call {
			symbol = c.symbol, // TODO: mangling jmen s "::"
			args = args,
			result = ir::call_result { dest = dest, class = class },
		})?;
		return dest;
	case void =>
		append(bld.insts, ir::call {
			symbol = c.symbol,
			args = args,
			result = void,
		})?;
	};
};

fn lower_store(
	bld: *builder,
	target: *check::local,
	e: *check::expr,
) (void | error | nomem) = {
	const value = operand(bld, e)?;
	const addr = slot_of(bld, target)?;
	const class = class_of(target._type)?;
	append(bld.insts, ir::store {
		class = class,
		value = value,
		addr = addr,
	})?;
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
	bld.jump = ir::ret { value = value };
};

fn new_temp(bld: *builder) ir::temp = {
	const t = ir::temp { id = bld.temps };
	bld.temps += 1;
	return t;
};

fn slot_of(
	bld: *builder,
	target: *check::local,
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
	};
};

fn is_unsigned(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::SIZE;
	case => void;
	};
	return false;
};

fn result_class(t: *typesys::_type) (ir::class | void | error) = {
	match (typesys::dealias(t).repr) {
	case typesys::pointer_type =>
		return ir::class::L;
	case let b: ast::builtin =>
		switch (b) {
		case ast::builtin::BOOL, ast::builtin::INT =>
			return ir::class::W;
		case ast::builtin::SIZE =>
			return ir::class::L;
		case ast::builtin::VOID =>
			return;
		case ast::builtin::STR => void;
		};
	case => void;
	};
	return "tento návratový typ zatím neumím přeložit": error;
};
