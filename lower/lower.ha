// Typovaný strom → IL.
use ast;
use check;
use ir;
use typesys;

export type error = !str;

// Stav při překladu jedné funkce.
type builder = struct {
	insts: []ir::inst,
	temps: uint, // počet použitých dočasných hodnot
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
		let bld = builder { insts = [], temps = 0 };
		const value = lower_expr(&bld, body)?;
		let blocks: []ir::block = [];
		append(blocks, ir::block {
			label = "start",
			insts = bld.insts,
			jump = ir::ret { value = value },
		})?;
		append(result.funcs, ir::func {
			symbol = f.symbol, // TODO: mangling jmen s "::"
			exported = f.exported,
			result = class,
			blocks = blocks,
		})?;
	};
	return result;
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
	};
};

fn lower_binary(
	bld: *builder,
	t: *typesys::_type,
	b: check::binary,
) (ir::temp | error | nomem) = {
	const left = operand(bld, b.left)?;
	const right = operand(bld, b.right)?;
	const class = match (result_class(t)?) {
	case let c: ir::class =>
		yield c;
	case void =>
		return "aritmetika bez hodnoty": error;
	};
	const dest = ir::temp { id = bld.temps };
	bld.temps += 1;
	append(bld.insts, ir::inst {
		dest = dest,
		class = class,
		op = operation(b.op, is_unsigned(t)),
		left = left,
		right = right,
	})?;
	return dest;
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
