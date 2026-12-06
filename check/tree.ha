// Typovaný strom: výstup sémantické analýzy a vstup pro lower/.
use ast;
use eval;
use source;
use strings;
use typesys;

export type binary = struct {
	op: ast::binop,
	left: *expr,
	right: *expr,
};

// Proměnná, na kterou odkazuje typovaný strom: lokální, nebo globální.
export type variable = struct {
	name: str,
	_type: *typesys::_type,
	is_const: bool,
	is_global: bool,
	symbol: str, // u globální proměnné jméno symbolu
};

// Globální proměnná definovaná v tomto modulu.
export type global = struct {
	symbol: str,
	exported: bool,
	_type: *typesys::_type,
	value: u64, // počáteční hodnota čísla, bool a ukazatele
	text: (string_constant | void), // počáteční hodnota "str"
	aggregate: bool, // struktura nebo pole: hodnota je v parts
	parts: []data_part, // počáteční bajty podle posunu
};

// Jedna počáteční hodnota uvnitř globální struktury nebo pole.
export type data_part = struct {
	off: size,
	width: size, // 1, 2, 4 nebo 8; u řetězce 24
	value: u64,
	text: (string_constant | void), // řetězec: hlavička se tvoří z textu
};

export type unary = struct {
	op: ast::unop,
	operand: *expr,
};

// "operand: typ", cílový typ je typ celého výrazu
export type cast = struct {
	operand: *expr,
};

// Řetězcová konstanta: literál nebo hodnota "def".
// "p as *T": ukazatel, který se ověří proti null (null ukončí program).
export type non_null = struct {
	operand: *expr,
};

// "&f": adresa funkce
export type func_address = struct {
	symbol: str,
};

export type string_constant = struct {
	data: str,
};

// "&x"
export type address = struct {
	target: *variable,
};

// "*p" jako hodnota
export type deref = struct {
	operand: *expr,
};

// "*p = v" nebo "*p op= v"; adresa se vyhodnotí jen jednou
export type indirect_assign = struct {
	addr: *expr,
	op: (void | ast::binop),
	value: *expr,
};

// Adresa pole: adresa struktury posunutá o off bajtů.
export type field_address = struct {
	base: *expr,
	off: size,
};

export type field_init = struct {
	off: size,
	value: *expr,
	copies: size, // kolikrát se hodnota uloží za sebou (jinak 1)
};

// Adresa prvku pole: base + index * stride. Index je celé číslo bez
// znaménka a musí být menší než count.
export type element_address = struct {
	base: *expr, // adresa pole
	index: *expr,
	stride: size, // velikost prvku
	count: u64,
};

// Adresa prvku slicu. Index musí být menší než délka slicu.
export type slice_element = struct {
	slice: *expr, // adresa slicu
	index: *expr,
	stride: size, // velikost prvku
};

// "x[start..end]": nový slice nad prvky pole nebo slicu.
// Platí start <= end <= délka x.
export type subslice = struct {
	base: *expr, // adresa pole nebo slicu
	count: (u64 | void), // počet prvků pole, void: base je slice
	start: nullable *expr, // null: od začátku
	end: nullable *expr, // null: do konce
	stride: size,
};

// "len(pole)": počet prvků. Adresa se vyhodnotí kvůli vedlejším účinkům.
export type length_of = struct {
	addr: *expr,
	count: u64,
};

// Adresa dočasné hodnoty: výsledku volání nebo řezu.
export type temporary_address = struct {
	value: *expr,
};

// Literál struktury nebo pole, položky v pořadí vyhodnocení
export type struct_literal = struct {
	fields: []field_init,
};

export type block = struct {
	exprs: []*expr,
	has_yield: bool, // nějaký "yield" míří na tento blok
	id: size, // číslo, kterým na blok míří yield_expr
};

// "yield hodnota": ukončí nejvnitřnější blok nebo případ a dá mu hodnotu.
export type yield_expr = struct {
	target: size, // id bloku, ze kterého se vychází
	value: nullable *expr,
};

// Případ "switch". Bez možností (is_default) platí pro všechny hodnoty,
// které nevybral jiný případ. Tělo je blok.
export type switch_case = struct {
	options: []u64,
	texts: []*expr, // možnosti ve 'switch' nad řetězcem (string_constant)
	is_default: bool,
	body: *expr,
};

export type switch_expr = struct {
	value: *expr,
	cases: []switch_case,
};

export type return_expr = struct {
	value: nullable *expr,
};

export type binding = struct {
	target: *variable,
	init: *expr,
};

export type assign = struct {
	target: *variable,
	value: *expr,
};

// Čtení proměnné.
export type access = struct {
	target: *variable,
};

export type call = struct {
	symbol: str, // u volání přes ukazatel prázdný
	target: nullable *expr, // ukazatel na volanou funkci
	args: []*expr,
	// u "..." jako v C počet pevných argumentů, ostatní jsou navíc
	fixed: (size | void),
};

export type if_expr = struct {
	cond: *expr,
	then: *expr,
	otherwise: nullable *expr,
};

export type for_loop = struct {
	init: nullable *expr,
	cond: *expr,
	after: nullable *expr,
	body: *expr,
};

// Skok ven ze smyčky; depth je počet smyček, které se přeskočí (0 je
// nejvnitřnější).
export type break_stmt = struct {
	depth: size,
};

export type continue_stmt = struct {
	depth: size,
};

// Výraz, který se provede při opuštění bloku, ve kterém stojí.
export type defer_expr = struct {
	value: *expr,
};

export type expr = struct {
	pos: source::pos,
	result: *typesys::_type,
	terminates: bool, // řízení se za tento výraz nedostane
	value: (u64 | bool | void | binary | block | return_expr | binding
		| yield_expr | switch_expr | defer_expr
		| assign | access | call | if_expr | for_loop | break_stmt
		| continue_stmt | unary | address | deref | indirect_assign
		| cast | field_address | struct_literal | element_address
		| length_of | temporary_address | slice_element | subslice
		| string_constant | non_null | func_address | alloc_expr | free_expr
		| alloc_slice | alloc_fill | append_expr | insert_expr | delete_expr
		| tagged | widen_union | tag_test
		| tag_assert),
};

export type func = struct {
	hook: ast::hook,
	symbol: str,
	exported: bool,
	_type: *typesys::_type,
	params: []*variable, // v pořadí deklarace
	body: nullable *expr, // null: jen prototyp nebo chyba v těle
};

fn check_func(
	ctx: *context,
	obj: *object,
	f: ast::decl_func,
) (void | nomem) = {
	const signature = match (obj._type.repr) {
	case let ft: typesys::func_type =>
		yield ft;
	case =>
		return;
	};
	const result = signature.result;
	// pravidlo se týká symbolu "main", tedy funkce volané při spuštění
	if (obj.symbol == "main") {
		if (!obj.decl.exported || len(signature.params) != 0
				|| !fits(void, result)) {
			report(ctx, obj.decl.pos,
				"očekáváno 'export fn main() void'")?;
		};
	};

	// parametry jsou viditelné v celém těle
	const mark = len(ctx.scope);
	defer delete(ctx.scope[mark..]);

	if (!fits(void, result) && !is_storable(result) && !is_never(result)) {
		report(ctx, obj.decl.pos,
			"výsledek tohoto typu zatím neumím")?;
	};

	const prototype = f.prototype.repr as ast::func_type;
	let params: []*variable = [];
	for (let i = 0z; i < len(prototype.params); i += 1) {
		const p = &prototype.params[i];
		const t = signature.params[i];
		if (!is_storable(t)) {
			report(ctx, p.pos,
				"parametr tohoto typu zatím neumím")?;
		};
		const target = alloc(variable {
			symbol = "",
			name = p.name,
			_type = t,
			is_const = p.is_const,
			is_global = false,
		})?;
		append(params, target)?;
		append(ctx.scope, target)?;
	};

	let body: nullable *expr = null;
	ctx.ret = result;
	defer ctx.ret = null;
	match (f.body) {
	case let e: *ast::expr =>
		const expected = if (is_never(result)) void_type(ctx)? else result;
		match (check_body(ctx, e, expected)?) {
		case let checked: *expr =>
			if (is_never(result) && !checked.terminates) {
				report(ctx, e.pos,
					"funkce s typem 'never' se nesmí vrátit")?;
			};
			body = checked;
		case void => void;
		};
	case null => void;
	};
	append(ctx.funcs, func {
		hook = f.hook,
		symbol = obj.symbol,
		exported = obj.decl.exported,
		_type = obj._type,
		params = params,
		body = body,
	})?;
};

// Bloky a větvení předávají očekávaný typ svým hodnotám, převod na unii se
// tedy dělá až u nich.
fn passes_expected_down(e: *ast::expr) bool = {
	return e.repr is ast::block || e.repr is ast::if_expr
		|| e.repr is ast::switch_expr || e.repr is ast::error_check;
};

// Zkontroluje výraz proti očekávanému typu. Po chybě vrací void.
fn check_expr(
	ctx: *context,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (typesys::dealias(expected).repr is typesys::invalid) {
		return; // chyba už byla ohlášena
	};
	if (is_union(expected) && !passes_expected_down(e)) {
		match (check_to_union(ctx, e, expected)?) {
		case let x: *expr =>
			return x;
		case bool => void; // typ už je přesně ta unie
		case void =>
			return;
		};
	};
	if (is_opaque_pointer(expected)) {
		// "*opaque" přijme bez přetypování každý ukazatel
		match (infer(ctx, e)?) {
		case let t: *typesys::_type =>
			if (t != expected && is_pointer(t)) {
				let result = match (check_expr(ctx, e, t)?) {
				case let x: *expr =>
					yield x;
				case void =>
					return;
				};
				result.result = expected;
				return result;
			};
		case void => void;
		};
	};
	if (is_unbounded_pointer(expected)) {
		// "*[N]T" se bez přetypování změní na "*[*]T"
		match (infer(ctx, e)?) {
		case let t: *typesys::_type =>
			if (t != expected && decays_to_unbounded(t, expected)) {
				let inner = match (check_expr(ctx, e, t)?) {
				case let x: *expr =>
					yield x;
				case void =>
					return;
				};
				return alloc(expr {
					pos = e.pos,
					result = expected,
					terminates = false,
					value = cast { operand = inner },
				})?;
			};
		case void => void;
		};
	};
	if (is_nullable(expected)) {
		// "*T" se bez přetypování povýší na "nullable *T"
		match (infer(ctx, e)?) {
		case let t: *typesys::_type =>
			if (t != expected && is_pointer(t)
					&& promotes_to_nullable(t, expected)) {
				const inner = match (check_expr(ctx, e, t)?) {
				case let x: *expr =>
					yield x;
				case void =>
					return;
				};
				return alloc(expr {
					pos = e.pos,
					result = expected,
					terminates = false,
					value = cast { operand = inner },
				})?;
			};
		case void => void;
		};
	};
	if (is_integer(expected)) {
		// užší celé číslo téhož znaménka se povýší na širší (i hodnota výčtu)
		match (infer(ctx, e)?) {
		case let t: *typesys::_type =>
			if (t != expected && promotable(t, expected)) {
				const inner = match (check_expr(ctx, e, t)?) {
				case let x: *expr =>
					yield x;
				case void =>
					return;
				};
				return alloc(expr {
					pos = e.pos,
					result = expected,
					terminates = false,
					value = cast { operand = inner },
				})?;
			};
		case void => void;
		};
	};
	return match (e.repr) {
	case let n: u64 =>
		yield check_constant(ctx, e.pos, n, expected)?;
	case let l: ast::typed_literal =>
		yield check_typed_literal(ctx, e.pos, l, expected)?;
	case let f: ast::float_literal =>
		yield check_float_literal(ctx, e.pos, f, expected)?;
	case let r: ast::rune_literal =>
		yield check_rune(ctx, e.pos, r, expected)?;
	case let v: bool =>
		yield check_constant(ctx, e.pos, v, expected)?;
	case ast::void_literal =>
		yield check_constant(ctx, e.pos, void, expected)?;
	case ast::undefined_literal =>
		yield undefined_value(ctx, e.pos, expected)?;
	case let s: ast::string_literal =>
		yield check_string(ctx, e.pos, s, expected)?;
	case let n: ast::name =>
		yield check_access(ctx, e.pos, n.ident, expected)?;
	case let b: ast::binary =>
		yield if (ast::is_comparison(b.op))
			check_comparison(ctx, e.pos, b, expected)?
		else if (ast::is_logical(b.op))
			check_logical(ctx, e.pos, b, expected)?
		else check_binary(ctx, e.pos, b, expected)?;
	case let u: ast::unary =>
		yield check_unary(ctx, e.pos, u, expected)?;
	case let c: ast::cast =>
		yield check_cast(ctx, e.pos, c, expected)?;
	case let t: ast::tuple_literal =>
		yield check_tuple_literal(ctx, e.pos, t, expected)?;
	case ast::null_literal =>
		yield check_null(ctx, e.pos, expected)?;
	case let t: ast::type_test =>
		yield check_type_test(ctx, e.pos, t, expected)?;
	case let a: ast::type_assert =>
		yield check_type_assert(ctx, e.pos, a, expected)?;
	case let c: ast::error_check =>
		yield check_error_check(ctx, e.pos, c, expected)?;
	case let b: ast::block =>
		yield check_block(ctx, e.pos, b, current_return(ctx)?, expected)?;
	case let c: ast::if_expr =>
		yield check_if(ctx, e.pos, c, current_return(ctx)?, expected)?;
	case let s: ast::switch_expr =>
		yield check_switch(ctx, e.pos, s, current_return(ctx)?, expected)?;
	case let c: ast::call =>
		yield check_call_value(ctx, e.pos, c, expected)?;
	case let m: ast::member =>
		yield check_member(ctx, e.pos, m, expected)?;
	case let l: ast::struct_literal =>
		yield check_literal(ctx, e.pos, l, expected)?;
	case let l: ast::array_literal =>
		yield check_array_literal(ctx, e.pos, l, expected)?;
	case let i: ast::indexing =>
		yield check_index(ctx, e.pos, i, expected)?;
	case let s: ast::slicing =>
		yield check_slicing_value(ctx, e.pos, s, expected)?;
	case let l: ast::len_expr =>
		yield check_len(ctx, e.pos, l.operand, expected)?;
	case let s: ast::size_expr =>
		yield check_size(ctx, e.pos, s, expected)?;
	case let s: ast::static_expr =>
		yield check_static_call(ctx, e.pos, s, expected)?;
	case =>
		report(ctx, e.pos, "tento výraz jako hodnotu zatím neumím")?;
		yield void;
	};
};

fn check_constant(
	ctx: *context,
	pos: source::pos,
	value: (u64 | bool | void),
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!fits(value, expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = value,
	})?;
};

// Celé číslo s příponou: typ je dán příponou, příliš velká hodnota se
// zkrátí.
fn check_typed_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::typed_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (kind_of(expected) != l.kind || !is_integer(expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = eval::truncate(l.kind, l.value),
	})?;
};

// Číslo s plovoucí řádovou čárkou: hodnota se uloží jako bity IEEE 754.
fn check_float_literal(
	ctx: *context,
	pos: source::pos,
	l: ast::float_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_float(expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	match (l.kind) {
	case let k: ast::builtin =>
		if (k != kind_of(expected)) {
			report(ctx, pos, "hodnota neodpovídá typu")?;
			return;
		};
	case void => void;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = eval::float_bits(kind_of(expected), l.value),
	})?;
};

fn check_rune(
	ctx: *context,
	pos: source::pos,
	r: rune,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_rune(expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = r: u32: u64,
	})?;
};

fn check_string(
	ctx: *context,
	pos: source::pos,
	s: ast::string_literal,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_string(expected)) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = string_constant { data = s.value },
	})?;
};

// Aritmetika, bitové operace a posuny: oba operandy i výsledek mají stejný
// celočíselný typ.
fn check_binary(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (is_float(expected)) {
		if (b.op != ast::binop::ADD && b.op != ast::binop::SUB
				&& b.op != ast::binop::MUL
				&& b.op != ast::binop::DIV) {
			report(ctx, pos, "tuto operaci float nepodporuje")?;
			return;
		};
	} else if (!is_integer(expected)) {
		report(ctx, pos, "aritmetika vyžaduje číselný typ")?;
		return;
	};
	if (unrelated_operands(ctx, b)?) {
		report(ctx, pos, "typy operandů nelze povýšit")?;
		return;
	};
	const left = match (check_expr(ctx, b.left, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const right = match (check_expr(ctx, b.right, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (is_zero_division(b.op, right)) {
		report(ctx, pos, "dělení nulou")?;
		return;
	};
	if (is_bad_shift(b.op, right, expected)) {
		report(ctx, pos,
			"posun o záporný nebo příliš velký počet bitů")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

// Posun o konstantní počet bitů, který je záporný nebo není menší než
// šířka typu. Takový výsledek spec nechává na implementaci.
fn is_bad_shift(op: ast::binop, right: *expr, t: *typesys::_type) bool = {
	if (!ast::is_shift(op)) {
		return false;
	};
	return match (constant_value(right)) {
	case let n: u64 =>
		yield (is_signed(t) && (n: i64) < 0)
			|| n >= (t.layout.bytes * 8): u64;
	case void =>
		yield false;
	};
};

// Dělení konstantní nulou, i když vznikne až výpočtem.
fn is_zero_division(op: ast::binop, right: *expr) bool = {
	if (op != ast::binop::DIV && op != ast::binop::MOD) {
		return false;
	};
	if (is_float(right.result)) {
		return false;
	};
	return match (constant_value(right)) {
	case let n: u64 =>
		yield n == 0;
	case void =>
		yield false;
	};
};

// "&&" a "||": oba operandy i výsledek jsou bool.
fn check_logical(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_bool(expected)) {
		report(ctx, pos, "výsledkem logické operace je bool")?;
		return;
	};
	const left = match (check_expr(ctx, b.left, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const right = match (check_expr(ctx, b.right, expected)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

// "!x" pro bool, "-x" pro celočíselný typ (u bezznaménkového se přetéká jako v harecu), "&x" a "*p".
fn check_unary(
	ctx: *context,
	pos: source::pos,
	u: ast::unary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	switch (u.op) {
	case ast::unop::ADDR =>
		return check_address(ctx, pos, u.operand, expected);
	case ast::unop::DEREF =>
		return check_deref(ctx, pos, u.operand, expected);
	case ast::unop::NOT =>
		if (!is_bool(expected)) {
			report(ctx, pos, "výsledkem logické operace je bool")?;
			return;
		};
	case ast::unop::NEG =>
		if (!is_integer(expected) && !is_float(expected)) {
			report(ctx, pos,
				"unární minus vyžaduje číselný typ")?;
			return;
		};
	case ast::unop::BNOT =>
		if (!is_integer(expected)) {
			report(ctx, pos,
				"'~' vyžaduje celočíselný typ")?;
			return;
		};
	};

	let operand: nullable *expr = null;
	match (u.operand.repr) {
	case let n: u64 =>
		// nejmenší hodnota: 128 se do i8 nevejde, ale -128 ano
		if (u.op == ast::unop::NEG
				&& n == typesys::largest(kind_of(expected)) + 1) {
			operand = alloc(expr {
				pos = u.operand.pos,
				result = expected,
				terminates = false,
				value = n,
			})?;
		};
	case => void;
	};
	if (operand == null) {
		match (check_expr(ctx, u.operand, expected)?) {
		case let x: *expr =>
			operand = x;
		case void =>
			return;
		};
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = unary { op = u.op, operand = operand as *expr },
	})?;
};

// "x: t": mezi celočíselnými typy, mezi libovolnými ukazateli, nebo mezi
// typem a jeho aliasem.
fn check_cast(
	ctx: *context,
	pos: source::pos,
	c: ast::cast,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const target = walk_type(ctx, c._type, false)?;
	if (typesys::dealias(target).repr is typesys::invalid) {
		return;
	};
	if (is_union(target)) {
		// "x: (A | B)" je totéž co přiřazení do unie
		if (target != expected) {
			report(ctx, pos, "typ přetypování neodpovídá")?;
			return;
		};
		return match (check_to_union(ctx, c.operand, target)?) {
		case let x: *expr =>
			yield x;
		case bool =>
			yield check_expr(ctx, c.operand, target)?;
		case void =>
			yield void;
		};
	};
	const from = match (infer(ctx, c.operand)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		// samotné konstanty a literály pole dostanou rovnou cílový typ
		yield if (is_float(target) && flexible_float(c.operand)) target
			else if (flexible_float(c.operand))
				typesys::lookup_builtin(&ctx.store, ast::builtin::F64)?
			else if (is_integer(target)
				|| c.operand.repr is ast::array_literal) target
			else typesys::lookup_builtin(&ctx.store,
				ast::builtin::INT)?;
	};
	if (typesys::dealias(from).repr is typesys::invalid) {
		return;
	};
	if (!(is_integer_like(from) && is_integer_like(target))
			&& !((is_float(from) || is_integer(from))
				&& (is_float(target) || is_integer(target)))
			&& !(is_pointer(from) && is_pointer(target))
			&& !(is_unbounded_pointer(target) && is_slice_of(from, target))
			&& !((is_pointer(from) || is_nullable(from)) && is_uintptr(target))
			&& !(is_uintptr(from) && (is_pointer(target) || is_nullable(target)))
			&& typesys::dealias(from) != typesys::dealias(target)) {
		report(ctx, pos, "takto přetypovat nelze")?;
		return;
	};
	const operand = match (check_expr(ctx, c.operand, from)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (target != expected) {
		report(ctx, pos, "typ přetypování neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = cast { operand = operand },
	})?;
};

def ADDRESS_OPERAND: str =
	"adresu lze vzít jen od proměnné, pole struktury nebo prvku pole";

// "&x", "&s.x" a "&a[i]": adresa proměnné, pole struktury nebo prvku.
fn check_address(
	ctx: *context,
	pos: source::pos,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	let found: (place | void) = void;
	match (e.repr) {
	case let n: ast::name =>
		match (find_variable(ctx, n.ident)?) {
		case let v: *variable =>
			found = variable_place(ctx, pos, v)?;
		case null =>
			match (function_named(ctx, n.ident)?) {
			case let f: *object =>
				return check_func_address(ctx, pos, f, expected)?;
			case null =>
				report(ctx, pos, ADDRESS_OPERAND)?;
			};
		};
	case let m: ast::member =>
		found = field_place(ctx, e.pos, m)?;
	case let i: ast::indexing =>
		found = index_place(ctx, e.pos, i)?;
	case =>
		report(ctx, pos, ADDRESS_OPERAND)?;
	};
	const location = match (found) {
	case let l: place =>
		yield l;
	case void =>
		return;
	};
	if (location.temporary) {
		report(ctx, pos, "adresu výsledku volání vzít nelze")?;
		return;
	};
	// bez typů "const" by šla konstanta přes ukazatel změnit
	if (location.is_const) {
		report(ctx, pos, "adresu konstanty zatím vzít nelze")?;
		return;
	};
	const referent = referent_of(location.addr.result) as *typesys::_type;
	if (typesys::dealias(referent).repr is typesys::invalid) {
		return;
	};
	if (typesys::dealias(expected) != location.addr.result) {
		report(ctx, pos, "typ ukazatele neodpovídá")?;
		return;
	};
	let result = location.addr;
	result.pos = pos;
	result.result = expected;
	return result;
};

// "*p" jako hodnota.
fn check_deref(
	ctx: *context,
	pos: source::pos,
	e: *ast::expr,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	const addr = match (check_pointer(ctx, pos, e)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	if (referent_of(addr.result) as *typesys::_type != expected) {
		report(ctx, pos, "typ odkazované hodnoty neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = deref { operand = addr },
	})?;
};

// Operand "*": ukazatel na hodnotu, kterou umíme číst a zapisovat.
// pos je pozice operátoru "*".
fn check_pointer(
	ctx: *context,
	pos: source::pos,
	e: *ast::expr,
) (*expr | void | nomem) = {
	const t = match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		// kontrola proti libovolnému ukazateli ohlásí příčinu,
		// např. neznámou proměnnou
		const int_type = typesys::lookup_builtin(&ctx.store,
			ast::builtin::INT)?;
		const guess = typesys::lookup_pointer(&ctx.store, int_type)?;
		if (check_expr(ctx, e, guess)? is *expr) {
			report(ctx, pos, "dereferencovat lze jen ukazatel")?;
		};
		return;
	};
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	const referent = match (referent_of(t)) {
	case let r: *typesys::_type =>
		yield r;
	case void =>
		report(ctx, pos, "dereferencovat lze jen ukazatel")?;
		return;
	};
	if (typesys::dealias(referent).repr is typesys::invalid) {
		return;
	};
	if (is_opaque(referent)) {
		report(ctx, pos,
			"'*opaque' nelze dereferencovat, nejdřív ho přetypujte")?;
		return;
	};
	if (!is_storable(referent)) {
		report(ctx, pos,
			"přes ukazatel zatím jen čísla, bool, řetězce, ukazatele, struktury, pole a slicy")?;
		return;
	};
	return check_expr(ctx, e, t);
};

// Porovnání: operandy mají stejný typ, výsledek je bool.
fn check_comparison(
	ctx: *context,
	pos: source::pos,
	b: ast::binary,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_bool(expected)) {
		report(ctx, pos, "výsledkem porovnání je bool")?;
		return;
	};
	// typ operandů určí ten z nich, který ho má; jinak int (u čísel
	// s tečkou f64)
	let hint = infer(ctx, b.left)?;
	match (hint) {
	case void =>
		hint = infer(ctx, b.right)?;
	case let left: *typesys::_type =>
		// "*T" se s "*opaque" porovná na kterékoli straně
		if (is_pointer(left) && !is_opaque_pointer(left)) {
			match (infer(ctx, b.right)?) {
			case let right: *typesys::_type =>
				if (is_opaque_pointer(right)) {
					hint = right;
				};
			case void => void;
			};
		};
		// užší celé číslo se povýší na typ druhého operandu
		match (infer(ctx, b.right)?) {
		case let right: *typesys::_type =>
			if (wider(left, right)) {
				hint = right;
			};
			// "*T" a "nullable *T" se porovnají jako "nullable *T"
			if (is_nullable(right) && is_pointer(left)
					&& promotes_to_nullable(left, right)) {
				hint = right;
			};
		case void => void;
		};
	};
	const t = match (hint) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		yield typesys::lookup_builtin(&ctx.store,
			if (flexible_float(b.left) || flexible_float(b.right))
				ast::builtin::F64 else ast::builtin::INT)?;
	};
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	if (unrelated_operands(ctx, b)?) {
		report(ctx, pos, "typy operandů nelze povýšit")?;
		return;
	};
	const equality = b.op == ast::binop::EQ || b.op == ast::binop::NE;
	if (!is_integer(t) && !is_float(t) && !(equality && (is_bool(t) || is_rune(t)
			|| is_pointer(t) || is_nullable(t) || is_string(t)))) {
		report(ctx, pos, "tyto hodnoty nelze porovnat")?;
		return;
	};
	const left = match (check_expr(ctx, b.left, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const right = match (check_expr(ctx, b.right, t)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = b.op, left = left, right = right },
	})?;
};

// Typ výrazu, pokud ho lze poznat bez očekávaného typu. Nic nehlásí.
// Číselná konstanta vlastní typ nemá.
fn infer(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (e.repr) {
	case bool =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::BOOL)?;
	case let l: ast::typed_literal =>
		return typesys::lookup_builtin(&ctx.store, l.kind)?;
	case let f: ast::float_literal =>
		match (f.kind) {
		case let k: ast::builtin =>
			return typesys::lookup_builtin(&ctx.store, k)?;
		case void =>
			return; // typ dá okolí, jinak f64
		};
	case ast::rune_literal =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::RUNE)?;
	case ast::void_literal =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?;
	case ast::string_literal =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::STR)?;
	case let n: ast::name =>
		match (find_variable(ctx, n.ident)?) {
		case let v: *variable =>
			return v._type;
		case null =>
			return infer_constant(ctx, n.ident);
		};
	case let c: ast::call =>
		return infer_call(ctx, c);
	case let c: ast::cast =>
		return infer_type(ctx, c._type);
	case let t: ast::tuple_literal =>
		return infer_tuple(ctx, t);
	case ast::type_test =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::BOOL)?;
	case let a: ast::type_assert =>
		return infer_type(ctx, a._type);
	case let c: ast::error_check =>
		return infer_error_check(ctx, c);
	case let l: ast::struct_literal =>
		return infer_type(ctx, l._type);
	case let m: ast::member =>
		return infer_member(ctx, m);
	case let i: ast::indexing =>
		return infer_index(ctx, i);
	case let s: ast::slicing =>
		return infer_slicing(ctx, s);
	case ast::len_expr =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE)?;
	case ast::size_expr =>
		return typesys::lookup_builtin(&ctx.store, ast::builtin::SIZE)?;
	case let s: ast::static_expr =>
		return infer_static_call(ctx, s);
	case let u: ast::unary =>
		switch (u.op) {
		case ast::unop::NEG, ast::unop::NOT, ast::unop::BNOT =>
			return infer(ctx, u.operand);
		case ast::unop::ADDR =>
			return infer_address(ctx, u.operand);
		case ast::unop::DEREF =>
			match (infer(ctx, u.operand)?) {
			case let t: *typesys::_type =>
				return referent_of(t);
			case void =>
				return;
			};
		};
	case let b: ast::binary =>
		if (ast::is_comparison(b.op)) {
			return typesys::lookup_builtin(&ctx.store,
				ast::builtin::BOOL)?;
		};
		match (infer(ctx, b.left)?) {
		case let l: *typesys::_type =>
			match (infer(ctx, b.right)?) {
			case let r: *typesys::_type =>
				if (wider(l, r)) {
					return r;
				};
			case void => void;
			};
			return l;
		case void =>
			return infer(ctx, b.right);
		};
	case =>
		return;
	};
};

// Typ zapsaný ve výrazu (přetypování, literál). Chyby v něm ohlásí až
// kontrola celého výrazu.
fn infer_type(
	ctx: *context,
	written: *ast::_type,
) (*typesys::_type | void | nomem) = {
	const mark = len(ctx.diags);
	defer delete(ctx.diags[mark..]);
	const t = walk_type(ctx, written, false)?;
	if (typesys::dealias(t).repr is typesys::invalid) {
		return;
	};
	return t;
};

fn infer_address(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (e.repr) {
	case let n: ast::name =>
		match (find_variable(ctx, n.ident)?) {
		case let v: *variable =>
			return typesys::lookup_pointer(&ctx.store, v._type)?;
		case null =>
			match (function_named(ctx, n.ident)?) {
			case let f: *object =>
				return typesys::lookup_pointer(&ctx.store, f._type)?;
			case null =>
				return;
			};
		};
	case ast::member =>
		return infer_pointer_to(ctx, e);
	case ast::indexing =>
		return infer_pointer_to(ctx, e);
	case =>
		return;
	};
};

fn infer_pointer_to(
	ctx: *context,
	e: *ast::expr,
) (*typesys::_type | void | nomem) = {
	match (infer(ctx, e)?) {
	case let t: *typesys::_type =>
		return typesys::lookup_pointer(&ctx.store, t)?;
	case void =>
		return;
	};
};

fn infer_call(
	ctx: *context,
	c: ast::call,
) (*typesys::_type | void | nomem) = {
	if (is_builtin_call(ctx, c, "alloc")?) {
		return infer_alloc(ctx, c)?;
	};
	if (is_builtin_call(ctx, c, "free")?) {
		return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?;
	};
	if (is_builtin_call(ctx, c, "delete")?) {
		return typesys::lookup_builtin(&ctx.store, ast::builtin::VOID)?;
	};
	if (is_builtin_call(ctx, c, "append")?
			|| is_builtin_call(ctx, c, "insert")?) {
		return status_type(ctx)?;
	};
	if (!calls_function_by_name(ctx, c)?) {
		match (infer_callee_signature(ctx, c.callee)?) {
		case let ft: typesys::func_type =>
			return ft.result;
		case void =>
			return;
		};
	};
	const id = (c.callee.repr as ast::name).ident;
	match (find_object(ctx, id)?) {
	case let obj: *object =>
		match (obj._type.repr) {
		case let ft: typesys::func_type =>
			return ft.result;
		case =>
			return;
		};
	case null =>
		return;
	};
};

fn is_bool(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::BOOL;
	case => void;
	};
	return false;
};

fn is_string(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::STR;
	case => void;
	};
	return false;
};

fn is_signed(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return typesys::is_signed(b);
	case => void;
	};
	return false;
};

// Dvě různá celočíselná jména téhož znaménka a šířky (int a i32) se dají
// přiřadit, ale operandy jednoho výrazu se na společný typ nepovýší.
fn unrelated_operands(
	ctx: *context,
	b: ast::binary,
) (bool | nomem) = {
	const l = match (infer(ctx, b.left)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return false;
	};
	const r = match (infer(ctx, b.right)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return false;
	};
	return l != r && is_integer(l) && is_integer(r)
		&& is_signed(l) == is_signed(r) && !wider(l, r) && !wider(r, l);
};

// Lze celé číslo typu from povýšit na to? Smí být jen stejně široké nebo
// užší a musí mít stejné znaménko (int a i32 se tak zaměňují); alias (kromě výčtu) nelze povýšit, na alias (kromě výčtu) ano.
fn promotable(from: *typesys::_type, to: *typesys::_type) bool = {
	// výčet se povýší jako jeho úložný typ, ale na výčet se povýšit nedá
	const base = typesys::dealias(from);
	return (from.repr is ast::builtin || typesys::is_enum(from))
		&& base.repr is ast::builtin && is_integer(from)
		&& is_integer(to) && !typesys::is_enum(to)
		&& is_signed(from) == is_signed(to)
		&& from.layout.bytes <= to.layout.bytes;
};

// Je to širší než from (a povýšit se na to dá)?
fn wider(from: *typesys::_type, to: *typesys::_type) bool =
	promotable(from, to) && from.layout.bytes < to.layout.bytes;

fn is_pointer(t: *typesys::_type) bool = referent_of(t) is *typesys::_type;

// "nullable *T"; takový ukazatel se nedá dereferencovat, dokud se neověří.
fn is_nullable(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let p: typesys::pointer_type =>
		return p.maybe_null;
	case =>
		return false;
	};
};

// Je plain obyčejný ukazatel téhož typu jako nullable ukazatel maybe?
fn promotes_to_nullable(
	plain: *typesys::_type,
	maybe: *typesys::_type,
) bool = {
	match (referent_of(plain)) {
	case let a: *typesys::_type =>
		match (nullable_referent(maybe)) {
		case let b: *typesys::_type =>
			return a == b;
		case void => void;
		};
	case void => void;
	};
	return false;
};

fn nullable_referent(t: *typesys::_type) (*typesys::_type | void) = {
	match (typesys::dealias(t).repr) {
	case let p: typesys::pointer_type =>
		if (p.maybe_null) {
			return p.referent;
		};
		return;
	case =>
		return;
	};
};

// "null": hodnota nullable ukazatele.
fn check_null(
	ctx: *context,
	pos: source::pos,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_nullable(expected)) {
		report(ctx, pos, "'null' lze použít jen jako 'nullable' ukazatel")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = 0u64,
	})?;
};

// Typ operandu pro "is" a "as": musí to být nullable ukazatel.
fn nullable_operand(
	ctx: *context,
	pos: source::pos,
	operand: *ast::expr,
) (*expr | void | nomem) = {
	const t = match (infer(ctx, operand)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		report(ctx, pos, "typ výrazu nelze odvodit")?;
		return;
	};
	if (!is_nullable(t)) {
		report(ctx, pos, "'is' a 'as' zatím jen u 'nullable' ukazatelů")?;
		return;
	};
	return check_expr(ctx, operand, t)?;
};

// "p is null" a "p is *T" jsou porovnání s nulou.
fn check_type_test(
	ctx: *context,
	pos: source::pos,
	t: ast::type_test,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!is_bool(expected)) {
		report(ctx, pos, "'is' dává bool")?;
		return;
	};
	if (is_union_operand(ctx, t.operand)?) {
		return check_union_test(ctx, pos, t, expected)?;
	};
	const operand = match (nullable_operand(ctx, pos, t.operand)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	let op = ast::binop::EQ;
	match (t._type) {
	case let written: *ast::_type =>
		const target = walk_type(ctx, written, false)?;
		const plain = typesys::lookup_pointer(&ctx.store,
			nullable_referent(operand.result) as *typesys::_type)?;
		if (target != plain) {
			report(ctx, pos,
				"'is' zkouší jen 'null' nebo ukazatel stejného typu")?;
			return;
		};
		op = ast::binop::NE;
	case null => void;
	};
	const zero = alloc(expr {
		pos = pos,
		result = operand.result,
		terminates = false,
		value = 0u64,
	})?;
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = binary { op = op, left = operand, right = zero },
	})?;
};

// "p as *T": ověří, že p není null.
fn check_type_assert(
	ctx: *context,
	pos: source::pos,
	a: ast::type_assert,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (is_union_operand(ctx, a.operand)?) {
		return check_union_assert(ctx, pos, a, expected)?;
	};
	const operand = match (nullable_operand(ctx, pos, a.operand)?) {
	case let x: *expr =>
		yield x;
	case void =>
		return;
	};
	const target = walk_type(ctx, a._type, false)?;
	const plain = typesys::lookup_pointer(&ctx.store,
		nullable_referent(operand.result) as *typesys::_type)?;
	if (target != plain) {
		report(ctx, pos, "'as' zde smí dát jen ukazatel stejného typu")?;
		return;
	};
	if (target != expected) {
		report(ctx, pos, "hodnota neodpovídá typu")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = target,
		terminates = false,
		value = non_null { operand = operand },
	})?;
};

// Na co ukazatel ukazuje. Pro jiné typy než ukazatele vrací void.
fn referent_of(t: *typesys::_type) (*typesys::_type | void) = {
	match (typesys::dealias(t).repr) {
	case let p: typesys::pointer_type =>
		// přes nullable ukazatel nejde číst ani zapisovat
		if (p.maybe_null) {
			return;
		};
		return p.referent;
	case =>
		return;
	};
};

fn is_opaque(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::OPAQUE;
	case => void;
	};
	return false;
};

// Ukazatel zapsaný jako "*opaque". Ukazatel na pojmenovaný typ, který je
// opaque, se za něj nepovažuje.
fn is_opaque_pointer(t: *typesys::_type) bool = {
	match (referent_of(t)) {
	case let r: *typesys::_type =>
		match (r.repr) {
		case let b: ast::builtin =>
			return b == ast::builtin::OPAQUE;
		case => void;
		};
	case void => void;
	};
	return false;
};

// Typy, které se vejdou do jednoho registru a umíme je uložit.
fn is_scalar(t: *typesys::_type) bool =
	is_integer(t) || is_float(t) || is_bool(t) || is_rune(t) || is_pointer(t)
		|| is_nullable(t);

// Ukazatel na neomezené pole "*[*]T"?
fn is_unbounded_pointer(t: *typesys::_type) bool = {
	match (referent_of(t)) {
	case let r: *typesys::_type =>
		match (typesys::dealias(r).repr) {
		case let a: typesys::array_type =>
			return a.length == typesys::UNBOUNDED;
		case => void;
		};
	case => void;
	};
	return false;
};

// Je from ukazatel na pole (nebo slice a is_cast) se stejným prvkem?
fn decays_to_unbounded(from: *typesys::_type, to: *typesys::_type) bool = {
	if (!is_pointer(from)) {
		return false;
	};
	const a = match (referent_of(from)) {
	case let r: *typesys::_type =>
		yield typesys::dealias(r);
	case => return false;
	};
	const b = match (referent_of(to)) {
	case let r: *typesys::_type =>
		yield typesys::dealias(r);
	case => return false;
	};
	match (a.repr) {
	case let x: typesys::array_type =>
		match (b.repr) {
		case let y: typesys::array_type =>
			return x.elem == y.elem;
		case => void;
		};
	case => void;
	};
	return false;
};

// Slice stejných prvků, jaké má neomezené pole za ukazatelem target.
fn is_slice_of(from: *typesys::_type, target: *typesys::_type) bool = {
	const s = match (typesys::dealias(from).repr) {
	case let s: typesys::slice_type =>
		yield s;
	case => return false;
	};
	match (referent_of(target)) {
	case let r: *typesys::_type =>
		match (typesys::dealias(r).repr) {
		case let a: typesys::array_type =>
			return a.elem == s.elem;
		case => void;
		};
	case => void;
	};
	return false;
};

fn is_uintptr(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::UINTPTR;
	case => void;
	};
	return false;
};

fn is_rune(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return b == ast::builtin::RUNE;
	case => void;
	};
	return false;
};

// Typy, mezi kterými se smí přetypovat jako mezi čísly.
fn is_integer_like(t: *typesys::_type) bool = is_integer(t) || is_rune(t);

fn is_float(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return typesys::is_float(b);
	case => void;
	};
	return false;
};

// Číslo s plovoucí řádovou čárkou bez zapsaného typu: "1.5", "-2.0" nebo
// výpočet z nich. Typ dostane z okolí, jinak je to f64.
fn flexible_float(e: *ast::expr) bool = {
	match (e.repr) {
	case let f: ast::float_literal =>
		return f.kind is void;
	case let u: ast::unary =>
		return u.op == ast::unop::NEG && flexible_float(u.operand);
	case let b: ast::binary =>
		return (b.op == ast::binop::ADD || b.op == ast::binop::SUB
			|| b.op == ast::binop::MUL || b.op == ast::binop::DIV)
			&& flexible_float(b.left) && flexible_float(b.right);
	case => void;
	};
	return false;
};

fn is_integer(t: *typesys::_type) bool = {
	match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		return typesys::is_integer(b);
	case => void;
	};
	return false;
};

// Lze konstantu použít tam, kde se čeká typ t?
fn fits(value: (u64 | bool | void), t: *typesys::_type) bool = {
	const b = match (typesys::dealias(t).repr) {
	case let b: ast::builtin =>
		yield b;
	case =>
		return false;
	};
	return match (value) {
	case let n: u64 =>
		yield typesys::is_integer(b) && n <= typesys::largest(b);
	case bool =>
		yield b == ast::builtin::BOOL;
	case void =>
		yield b == ast::builtin::VOID;
	};
};

// Funkce deklarovaná pod tímto jménem, pokud ho nezastiňuje proměnná.
fn function_named(
	ctx: *context,
	id: ast::ident,
) (nullable *object | nomem) = {
	if (find_local(ctx, id) != null) {
		return null;
	};
	match (find_object(ctx, id)?) {
	case let obj: *object =>
		if (obj.decl.decl is ast::decl_func) {
			return obj;
		};
	case null => void;
	};
	return null;
};

// "&f": ukazatel na funkci.
fn check_func_address(
	ctx: *context,
	pos: source::pos,
	f: *object,
	expected: *typesys::_type,
) (*expr | void | nomem) = {
	if (!(typesys::dealias(f._type).repr is typesys::func_type)) {
		return; // chyba v signatuře už byla ohlášena
	};
	const pointer = typesys::lookup_pointer(&ctx.store, f._type)?;
	if (typesys::dealias(expected) != pointer) {
		report(ctx, pos, "typ ukazatele na funkci neodpovídá")?;
		return;
	};
	return alloc(expr {
		pos = pos,
		result = expected,
		terminates = false,
		value = func_address { symbol = f.symbol },
	})?;
};

// Volá se funkce podle jména (a ne přes ukazatel v proměnné nebo výrazu)?
fn calls_function_by_name(
	ctx: *context,
	c: ast::call,
) (bool | nomem) = {
	match (c.callee.repr) {
	case let n: ast::name =>
		if (find_local(ctx, n.ident) != null) {
			return false;
		};
		return find_object(ctx, n.ident)? is *object;
	case =>
		return false;
	};
};

// Signatura funkce, na kterou ukazuje hodnota callee.
fn infer_callee_signature(
	ctx: *context,
	callee: *ast::expr,
) (typesys::func_type | void | nomem) = {
	const t = match (infer(ctx, callee)?) {
	case let t: *typesys::_type =>
		yield t;
	case void =>
		return;
	};
	match (referent_of(t)) {
	case let r: *typesys::_type =>
		match (typesys::dealias(r).repr) {
		case let ft: typesys::func_type =>
			return ft;
		case => void;
		};
	case void => void;
	};
	return;
};
