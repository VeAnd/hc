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
	fmt::fprintf(out, "${}(", f.symbol)?;
	for (let i = 0z; i < len(f.params); i += 1) {
		const sep: str = if (i > 0) ", " else "";
		fmt::fprintf(out, "{}{} %t{}", sep,
			letter(f.params[i].class), f.params[i].temp.id)?;
	};
	fmt::fprintfln(out, ") {}", "{")?;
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
	match (i) {
	case let b: ir::binary =>
		fmt::fprintf(out, "\t%t{} ={} {} ",
			b.dest.id, letter(b.class), mnemonic(b.op))?;
		emit_value(out, b.left)?;
		fmt::fprint(out, ", ")?;
		emit_value(out, b.right)?;
		fmt::fprintln(out)?;
	case let a: ir::alloc_slot =>
		// QBE zná alloc4, alloc8 a alloc16
		const alignment: uint = if (a.alignment > 4) 8 else 4;
		fmt::fprintfln(out, "\t%t{} =l alloc{} {}",
			a.dest.id, alignment, a.bytes)?;
	case let l: ir::load =>
		fmt::fprintfln(out, "\t%t{} ={} load{} %t{}",
			l.dest.id, letter(l.class), letter(l.class), l.addr.id)?;
	case let s: ir::store =>
		fmt::fprintf(out, "\tstore{} ", letter(s.class))?;
		emit_value(out, s.value)?;
		fmt::fprintfln(out, ", %t{}", s.addr.id)?;
	case let c: ir::call =>
		fmt::fprint(out, "\t")?;
		match (c.result) {
		case let r: ir::call_result =>
			fmt::fprintf(out, "%t{} ={} ",
				r.dest.id, letter(r.class))?;
		case void => void;
		};
		fmt::fprintf(out, "call ${}(", c.symbol)?;
		for (let i = 0z; i < len(c.args); i += 1) {
			const sep: str = if (i > 0) ", " else "";
			fmt::fprintf(out, "{}{} ", sep, letter(c.args[i].class))?;
			emit_value(out, c.args[i].value)?;
		};
		fmt::fprintln(out, ")")?;
	};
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
