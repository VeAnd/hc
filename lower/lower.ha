// Typovaný strom → IL.
use ast;
use check;
use ir;
use typesys;

export type error = !str;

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
		let blocks: []ir::block = [];
		append(blocks, ir::block {
			label = "start",
			jump = ir::ret { value = body.value },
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
