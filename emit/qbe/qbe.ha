// IL → textový QBE IL.
use fmt;
use io;
use ir;

export fn emit(out: io::handle, p: *ir::program) (void | io::error) = {
	for (let f &.. p.funcs) {
		emit_func(out, f)?;
	};
};

fn emit_func(out: io::handle, f: *ir::func) (void | io::error) = {
	if (f.exported) {
		fmt::fprint(out, "export ")?;
	};
	fmt::fprint(out, "function ")?;
	match (f.result) {
	case let c: ir::class =>
		fmt::fprintf(out, "{} ", letter(c))?;
	case void => void;
	};
	fmt::fprintfln(out, "${}() {}", f.symbol, "{")?;
	for (let b .. f.blocks) {
		fmt::fprintfln(out, "@{}", b.label)?;
		for (let i .. b.insts) {
			emit_inst(out, i)?;
		};
		match (b.jump.value) {
		case void =>
			fmt::fprintln(out, "\tret")?;
		case let n: u64 =>
			fmt::fprintfln(out, "\tret {}", n)?;
		case let t: ir::temp =>
			fmt::fprintfln(out, "\tret %t{}", t.id)?;
		};
	};
	fmt::fprintln(out, "}")?;
};

fn emit_inst(out: io::handle, i: ir::inst) (void | io::error) = {
	fmt::fprintf(out, "\t%t{} ={} {} ",
		i.dest.id, letter(i.class), mnemonic(i.op))?;
	emit_value(out, i.left)?;
	fmt::fprint(out, ", ")?;
	emit_value(out, i.right)?;
	fmt::fprintln(out)?;
};

fn emit_value(out: io::handle, v: (u64 | ir::temp)) (void | io::error) = {
	match (v) {
	case let n: u64 =>
		fmt::fprintf(out, "{}", n)?;
	case let t: ir::temp =>
		fmt::fprintf(out, "%t{}", t.id)?;
	};
};

fn letter(c: ir::class) str = {
	return switch (c) {
	case ir::class::W =>
		yield "w";
	case ir::class::L =>
		yield "l";
	};
};

fn mnemonic(op: ir::op) str = {
	return switch (op) {
	case ir::op::ADD =>
		yield "add";
	case ir::op::SUB =>
		yield "sub";
	case ir::op::MUL =>
		yield "mul";
	case ir::op::DIV =>
		yield "div";
	case ir::op::REM =>
		yield "rem";
	case ir::op::UDIV =>
		yield "udiv";
	case ir::op::UREM =>
		yield "urem";
	};
};
