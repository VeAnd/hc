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
		const letter: str = switch (c) {
		case ir::class::W =>
			yield "w";
		case ir::class::L =>
			yield "l";
		};
		fmt::fprintf(out, "{} ", letter)?;
	case void => void;
	};
	fmt::fprintfln(out, "${}() {}", f.symbol, "{")?;
	for (let b .. f.blocks) {
		fmt::fprintfln(out, "@{}", b.label)?;
		match (b.jump.value) {
		case let n: u64 =>
			fmt::fprintfln(out, "\tret {}", n)?;
		case void =>
			fmt::fprintln(out, "\tret")?;
		};
	};
	fmt::fprintln(out, "}")?;
};
