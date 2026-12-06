// IL → textový QBE IL.
use fmt;
use io;
use ir;
use strings;

export fn emit(
	out: io::handle,
	p: *ir::program,
) (void | io::error | nomem) = {
	// QBE musí typ znát dřív, než ho něco použije
	emit_types(out, p)?;
	for (let d &.. p.data) {
		emit_data(out, d)?;
	};
	for (let f &.. p.funcs) {
		emit_func(out, f)?;
	};
};

// Definuje typy pro všechny struktury a pole, které se předávají hodnotou.
// Prvky mají šířku zarovnání, např. "type :agg.4.12 = align 4 { w 3 }".
fn emit_types(
	out: io::handle,
	p: *ir::program,
) (void | io::error | nomem) = {
	let used: []ir::aggregate = [];
	defer free(used);
	for (let f &.. p.funcs) {
		match (f.result) {
		case let a: ir::aggregate =>
			add_type(&used, a)?;
		case => void;
		};
		for (let param .. f.params) {
			add_type(&used, param.class)?;
		};
		for (let b .. f.blocks) {
			for (let i .. b.insts) {
				add_call_types(&used, i)?;
			};
		};
	};
	for (let a .. used) {
		const unit: str = switch (a.alignment) {
		case 1 =>
			yield "b";
		case 2 =>
			yield "h";
		case 4 =>
			yield "w";
		case =>
			yield "l";
		};
		fmt::fprint(out, "type ")?;
		emit_abi(out, a)?;
		fmt::fprintfln(out, " = align {} {} {} {} {}", a.alignment,
			"{", unit, a.bytes / a.alignment, "}")?;
	};
};

fn add_call_types(used: *[]ir::aggregate, i: ir::inst) (void | nomem) = {
	const c = match (i) {
	case let c: ir::call =>
		yield c;
	case let ci: ir::call_indirect =>
		yield ci.call;
	case =>
		return;
	};
	for (let a .. c.args) {
		add_type(used, a.class)?;
	};
	match (c.result) {
	case let r: ir::call_result =>
		add_type(used, r.class)?;
	case void => void;
	};
};

// Zapamatuje si agregát, pokud ho ještě nezná.
fn add_type(
	used: *[]ir::aggregate,
	t: (ir::class | ir::aggregate),
) (void | nomem) = {
	const a = match (t) {
	case let a: ir::aggregate =>
		yield a;
	case ir::class =>
		return;
	};
	for (let other .. *used) {
		if (other.bytes == a.bytes && other.alignment == a.alignment) {
			return;
		};
	};
	append(used, a)?;
};

// Třída skaláru, nebo jméno typu agregátu.
fn emit_abi(
	out: io::handle,
	t: (ir::class | ir::aggregate),
) (void | io::error) = {
	match (t) {
	case let c: ir::class =>
		fmt::fprint(out, letter(c))?;
	case let a: ir::aggregate =>
		fmt::fprintf(out, ":agg.{}.{}", a.alignment, a.bytes)?;
	};
};

// např. "data $x = align 4 { w 42 }". Číslo se vypisuje se znaménkem, bity
// zůstávají stejné.
fn emit_data(out: io::handle, d: *ir::data) (void | io::error) = {
	if (d.exported) {
		fmt::fprint(out, "export ")?;
	};
	match (d.value) {
	case let h: ir::hook =>
		fmt::fprintfln(out, "section \"{}\" data ${} = align 8 {{ l ${} }}",
			h.section, d.symbol, h.target)?;
		return;
	case => void;
	};
	fmt::fprintf(out, "data ${} = align {} {} ", d.symbol, d.bytes, "{")?;
	match (d.value) {
	case let n: u64 =>
		const width: str = switch (d.bytes) {
		case 1 =>
			yield "b";
		case 2 =>
			yield "h";
		case 4 =>
			yield "w";
		case =>
			yield "l";
		};
		fmt::fprintf(out, "{} {}", width, n: i64)?;
	case let h: ir::string_header =>
		if (h.length == 0) {
			fmt::fprint(out, "l 0, l 0, l 0")?;
		} else {
			fmt::fprintf(out, "l ${}, l {}, l {}",
				h.symbol, h.length, h.length)?;
		};
	case let t: ir::text =>
		emit_text(out, t)?;
	case ir::hook => void;
	case let parts: []ir::part =>
		for (let i = 0z; i < len(parts); i += 1) {
			if (i > 0) {
				fmt::fprint(out, ", ")?;
			};
			match (parts[i].value) {
			case let n: u64 =>
				const width: str = switch (parts[i].width) {
				case 1 =>
					yield "b";
				case 2 =>
					yield "h";
				case 4 =>
					yield "w";
				case =>
					yield "l";
				};
				fmt::fprintf(out, "{} {}", width, n: i64)?;
			case let h: ir::string_header =>
				if (h.length == 0) {
					fmt::fprint(out, "l 0, l 0, l 0")?;
				} else {
					fmt::fprintf(out, "l ${}, l {}, l {}",
						h.symbol, h.length, h.length)?;
				};
			case void =>
				fmt::fprintf(out, "z {}", parts[i].width)?;
			};
		};
	};
	fmt::fprintfln(out, " {}", "}")?;
};

// Tisknutelné znaky ASCII jako řetězec, ostatní bajty čísly, např.
// 'b "ahoj", b 10'. Řetězec QBE předává assembleru beze změny, proto se
// čísly zapisují i '"' a "\".
fn emit_text(out: io::handle, t: str) (void | io::error) = {
	const bytes = strings::toutf8(t);
	let quoted = false;
	for (let i = 0z; i < len(bytes); i += 1) {
		const c = bytes[i];
		const plain = c >= 0x20 && c < 0x7f && c != '"' && c != '\\';
		if (quoted && !plain) {
			fmt::fprint(out, "\"")?;
			quoted = false;
		};
		if (!quoted) {
			const sep: str = if (i > 0) ", " else "";
			fmt::fprint(out, sep)?;
		};
		if (!plain) {
			fmt::fprintf(out, "b {}", c)?;
			continue;
		};
		if (!quoted) {
			fmt::fprint(out, "b \"")?;
			quoted = true;
		};
		fmt::fprint(out, c: u32: rune)?;
	};
	if (quoted) {
		fmt::fprint(out, "\"")?;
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
	case let a: ir::aggregate =>
		emit_abi(out, a)?;
		fmt::fprint(out, " ")?;
	case void => void;
	};
	fmt::fprintf(out, "${}(", f.symbol)?;
	for (let i = 0z; i < len(f.params); i += 1) {
		const sep: str = if (i > 0) ", " else "";
		fmt::fprint(out, sep)?;
		emit_abi(out, f.params[i].class)?;
		fmt::fprintf(out, " %t{}", f.params[i].temp.id)?;
	};
	if (f.variadic) {
		const sep: str = if (len(f.params) > 0) ", " else "";
		fmt::fprintf(out, "{}...", sep)?;
	};
	fmt::fprintfln(out, ") {}", "{")?;
	for (let b .. f.blocks) {
		fmt::fprintfln(out, "@{}", b.label)?;
		for (let i .. b.insts) {
			emit_inst(out, i)?;
		};
		emit_jump(out, b.jump)?;
	};
	fmt::fprintln(out, "}")?;
};

fn emit_jump(out: io::handle, j: ir::jump) (void | io::error) = {
	match (j) {
	case let r: ir::ret =>
		match (r.value) {
		case void =>
			fmt::fprintln(out, "\tret")?;
		case let n: u64 =>
			fmt::fprintfln(out, "\tret {}", n)?;
		case let t: ir::temp =>
			fmt::fprintfln(out, "\tret %t{}", t.id)?;
		};
	case ir::hlt =>
		fmt::fprintln(out, "\thlt")?;
	case let u: ir::jmp =>
		fmt::fprintfln(out, "\tjmp @{}", u.target)?;
	case let c: ir::jnz =>
		fmt::fprint(out, "\tjnz ")?;
		emit_value(out, c.cond)?;
		fmt::fprintfln(out, ", @{}, @{}", c.if_true, c.if_false)?;
	};
};

fn emit_inst(out: io::handle, i: ir::inst) (void | io::error) = {
	match (i) {
	case let a: ir::symbol_addr =>
		fmt::fprintfln(out, "\t%t{} =l copy ${}", a.dest.id, a.symbol)?;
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
		const width: str = switch (l.bytes) {
		case 1 =>
			yield if (l.signed) "sb" else "ub";
		case 2 =>
			yield if (l.signed) "sh" else "uh";
		case =>
			yield letter(l.class);
		};
		fmt::fprintfln(out, "\t%t{} ={} load{} %t{}",
			l.dest.id, letter(l.class), width, l.addr.id)?;
	case let x: ir::extend =>
		// např. "extsb", "extuw"
		const sign: str = if (x.signed) "s" else "u";
		const width: str = switch (x.bytes) {
		case 1 =>
			yield "b";
		case 2 =>
			yield "h";
		case =>
			yield "w";
		};
		fmt::fprintf(out, "\t%t{} ={} ext{}{} ",
			x.dest.id, letter(x.class), sign, width)?;
		emit_value(out, x.value)?;
		fmt::fprintln(out)?;
	case let t: ir::truncate =>
		fmt::fprintf(out, "\t%t{} =w copy ", t.dest.id)?;
		emit_value(out, t.value)?;
		fmt::fprintln(out)?;
	case let s: ir::store =>
		const width: str = switch (s.bytes) {
		case 1 =>
			yield "b";
		case 2 =>
			yield "h";
		case =>
			yield letter(s.class);
		};
		fmt::fprintf(out, "\tstore{} ", width)?;
		emit_value(out, s.value)?;
		fmt::fprintfln(out, ", %t{}", s.addr.id)?;
	case let c: ir::compare =>
		// např. "csltw": se znaménkem, menší, operandy třídy w
		fmt::fprintf(out, "\t%t{} =w c{}{} ",
			c.dest.id, condition(c.rel), letter(c.operands))?;
		emit_value(out, c.left)?;
		fmt::fprint(out, ", ")?;
		emit_value(out, c.right)?;
		fmt::fprintln(out)?;
	case let f: ir::fconst =>
		// bity se zapíšou jako celé číslo a přepíšou na float
		const (int_class, cast_class): (str, str) =
			if (f.class == ir::class::S) ("w", "s") else ("l", "d");
		fmt::fprintfln(out, "\t%t{}.bits ={} copy {}",
			f.dest.id, int_class, f.bits: i64)?;
		fmt::fprintfln(out, "\t%t{} ={} cast %t{}.bits",
			f.dest.id, cast_class, f.dest.id)?;
	case let n: ir::negate =>
		fmt::fprintfln(out, "\t%t{} ={} neg %t{}",
			n.dest.id, letter(n.class), n.value.id)?;
	case let c: ir::convert =>
		fmt::fprintf(out, "\t%t{} ={} {} ",
			c.dest.id, letter(c.to), convop_name(c.op))?;
		emit_value(out, c.value)?;
		fmt::fprintln(out)?;
	case let c: ir::call =>
		fmt::fprint(out, "\t")?;
		match (c.result) {
		case let r: ir::call_result =>
			fmt::fprintf(out, "%t{} =", r.dest.id)?;
			emit_abi(out, r.class)?;
			fmt::fprint(out, " ")?;
		case void => void;
		};
		fmt::fprintf(out, "call ${}(", c.symbol)?;
		emit_args(out, c)?;
		fmt::fprintln(out, ")")?;
	case let ci: ir::call_indirect =>
		fmt::fprint(out, "\t")?;
		match (ci.call.result) {
		case let r: ir::call_result =>
			fmt::fprintf(out, "%t{} =", r.dest.id)?;
			emit_abi(out, r.class)?;
			fmt::fprint(out, " ")?;
		case void => void;
		};
		fmt::fprintf(out, "call %t{}(", ci.target.id)?;
		emit_args(out, ci.call)?;
		fmt::fprintln(out, ")")?;
	};
};

// Argumenty volání. U funkce s "..." jako v C stojí "..." za pevnými, i když
// už žádný další nenásleduje.
fn emit_args(out: io::handle, c: ir::call) (void | io::error) = {
	let sep: str = "";
	for (let i = 0z; i <= len(c.args); i += 1) {
		match (c.fixed) {
		case let n: size =>
			if (i == n) {
				fmt::fprintf(out, "{}...", sep)?;
				sep = ", ";
			};
		case void => void;
		};
		if (i < len(c.args)) {
			fmt::fprint(out, sep)?;
			emit_abi(out, c.args[i].class)?;
			fmt::fprint(out, " ")?;
			emit_value(out, c.args[i].value)?;
			sep = ", ";
		};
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

fn condition(r: ir::relation) str = {
	return switch (r) {
	case ir::relation::EQ =>
		yield "eq";
	case ir::relation::NE =>
		yield "ne";
	case ir::relation::SLT =>
		yield "slt";
	case ir::relation::SLE =>
		yield "sle";
	case ir::relation::SGT =>
		yield "sgt";
	case ir::relation::SGE =>
		yield "sge";
	case ir::relation::ULT =>
		yield "ult";
	case ir::relation::ULE =>
		yield "ule";
	case ir::relation::UGT =>
		yield "ugt";
	case ir::relation::UGE =>
		yield "uge";
	case ir::relation::FLT =>
		yield "lt";
	case ir::relation::FLE =>
		yield "le";
	case ir::relation::FGT =>
		yield "gt";
	case ir::relation::FGE =>
		yield "ge";
	};
};

fn convop_name(op: ir::convop) str = {
	return switch (op) {
	case ir::convop::SWTOF =>
		yield "swtof";
	case ir::convop::UWTOF =>
		yield "uwtof";
	case ir::convop::SLTOF =>
		yield "sltof";
	case ir::convop::ULTOF =>
		yield "ultof";
	case ir::convop::STOSI =>
		yield "stosi";
	case ir::convop::STOUI =>
		yield "stoui";
	case ir::convop::DTOSI =>
		yield "dtosi";
	case ir::convop::DTOUI =>
		yield "dtoui";
	case ir::convop::EXTS =>
		yield "exts";
	case ir::convop::TRUNCD =>
		yield "truncd";
	};
};

fn letter(c: ir::class) str = {
	return switch (c) {
	case ir::class::W =>
		yield "w";
	case ir::class::L =>
		yield "l";
	case ir::class::S =>
		yield "s";
	case ir::class::D =>
		yield "d";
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
	case ir::op::AND =>
		yield "and";
	case ir::op::OR =>
		yield "or";
	case ir::op::XOR =>
		yield "xor";
	case ir::op::SHL =>
		yield "shl";
	case ir::op::SAR =>
		yield "sar";
	case ir::op::SHR =>
		yield "shr";
	};
};
