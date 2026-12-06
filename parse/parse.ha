// Rekurzivní sestup. AST si jména půjčuje ze zdrojových dat.
use ascii;
use ast;
use lex;
use source;
use strconv;
use strings;

export type parser = struct {
	lexer: lex::lexer,
	tok: lex::token, // jeden token dopředu
	static_next: bool, // "static" už je přečtené, patří k příštímu volání
};

export fn init(data: []u8, file: source::file_id) (parser | lex::error) = {
	let lexer = lex::init(data, file);
	const tok = lex::next(&lexer)?;
	return parser { lexer = lexer, tok = tok, static_next = false };
};

// Zpracuje celý soubor.
export fn subunit(p: *parser) (ast::subunit | lex::error | nomem) = {
	let u = ast::subunit { imports = [], decls = [] };
	for (p.tok.kind == lex::kind::USE) {
		const imp = use_decl(p)?;
		append(u.imports, imp)?;
	};
	for (p.tok.kind != lex::kind::EOF) {
		decl_stmt(p, &u)?;
	};
	return u;
};

// Spotřebuje aktuální token a vrátí ho.
fn advance(p: *parser) (lex::token | lex::error) = {
	const prev = p.tok;
	p.tok = lex::next(&p.lexer)?;
	return prev;
};

// Spotřebuje token daného druhu, pokud je na řadě.
fn accept(p: *parser, k: lex::kind) (bool | lex::error) = {
	if (p.tok.kind != k) {
		return false;
	};
	advance(p)?;
	return true;
};

// Vyžaduje token daného druhu.
fn want(p: *parser, k: lex::kind, msg: str) (lex::token | lex::error) = {
	if (p.tok.kind != k) {
		return fail(p, msg);
	};
	return advance(p);
};

fn fail(p: *parser, msg: str) lex::error =
	source::diag { at = p.tok.pos, msg = msg }: lex::error;

fn ident(p: *parser) (ast::ident | lex::error | nomem) = {
	let parts: ast::ident = [];
	for (true) {
		const part = want(p, lex::kind::IDENT,
			"očekáván identifikátor")?;
		append(parts, part.text)?;
		if (!accept(p, lex::kind::DOUBLE_COLON)?) {
			break;
		};
	};
	return parts;
};

// "use a::b;", "use c = a::b;", "use a::b::{x, y};" nebo "use a::b::*;"
fn use_decl(p: *parser) (ast::import | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::USE, "očekáváno 'use'")?;
	let path: ast::ident = [];
	let bindings: (void | ast::import_alias | ast::import_members
		| ast::import_wildcard) = void;
	const first = want(p, lex::kind::IDENT, "očekáván identifikátor")?;
	if (accept(p, lex::kind::EQUAL)?) {
		if (is_reserved(first.text)) {
			return fail(p, RESERVED);
		};
		bindings = first.text: ast::import_alias;
		path = ident(p)?;
	} else {
		append(path, first.text)?;
		for (accept(p, lex::kind::DOUBLE_COLON)?) {
			if (accept(p, lex::kind::STAR)?) {
				bindings = void: ast::import_wildcard;
				break;
			};
			if (accept(p, lex::kind::LBRACE)?) {
				bindings = import_members(p)?;
				break;
			};
			const part = want(p, lex::kind::IDENT,
				"očekáván identifikátor, '{' nebo '*'")?;
			append(path, part.text)?;
		};
	};
	want(p, lex::kind::SEMICOLON, "očekáván středník")?;
	return ast::import { pos = pos, ident = path, bindings = bindings };
};

// Jména ve složených závorkách včetně "}", poslední smí končit čárkou.
fn import_members(p: *parser) (ast::import_members | lex::error | nomem) = {
	let members: []str = [];
	for (true) {
		const name = simple_name(p, "očekáváno jméno")?;
		append(members, name.text)?;
		const more = accept(p, lex::kind::COMMA)?;
		if (accept(p, lex::kind::RBRACE)?) {
			break;
		};
		if (!more) {
			return fail(p, "očekáváno ',' nebo '}'");
		};
	};
	return members: ast::import_members;
};

// Jméno modulu zadané mimo zdrojový soubor, např. "geom::vec".
export fn module_name(s: str) (ast::ident | lex::error | nomem) = {
	let p = init(strings::toutf8(s), 0)?;
	const id = ident(&p)?;
	if (p.tok.kind != lex::kind::EOF) {
		return fail(&p, "očekáváno jméno modulu");
	};
	return id;
};

// Jeden příkaz může deklarovat více jmen: "def a = 1, b = 2;"
fn decl_stmt(
	p: *parser,
	u: *ast::subunit,
) (void | lex::error | nomem) = {
	// "@test fn ..." je součástí testů knihovny; při běžném překladu se
	// přečte a zahodí
	if (accept(p, lex::kind::ATTR_TEST)?) {
		let discard = ast::subunit { imports = [], decls = [] };
		func_decl(p, &discard, false, "", ast::hook::NONE)?;
		return;
	};
	if (p.tok.kind == lex::kind::IDENT && p.tok.text == "static") {
		return static_assert_decl(p, u);
	};
	let hook = ast::hook::NONE;
	if (accept(p, lex::kind::ATTR_INIT)?) {
		hook = ast::hook::INIT;
	} else if (accept(p, lex::kind::ATTR_FINI)?) {
		hook = ast::hook::FINI;
	};
	if (hook != ast::hook::NONE) {
		if (p.tok.kind != lex::kind::FN) {
			return fail(p, "'@init' a '@fini' patří jen k fn");
		};
		return func_decl(p, u, false, "", hook);
	};
	const exported = accept(p, lex::kind::EXPORT)?;
	let symbol = "";
	if (accept(p, lex::kind::ATTR_SYMBOL)?) {
		symbol = symbol_name(p)?;
	};
	if (p.tok.kind == lex::kind::FN) {
		return func_decl(p, u, exported, symbol, ast::hook::NONE);
	};
	if (symbol != "" && (p.tok.kind == lex::kind::DEF
			|| p.tok.kind == lex::kind::TYPE)) {
		return fail(p, "'@symbol' patří jen k fn, let a const");
	};
	const keyword = switch (p.tok.kind) {
	case lex::kind::DEF, lex::kind::TYPE, lex::kind::LET,
			lex::kind::CONST =>
		yield advance(p)?.kind;
	case =>
		return fail(p, "očekávána deklarace (def, type, let, const, fn)");
	};

	for (true) {
		const pos = p.tok.pos;
		const id = declared_ident(p)?;
		const d = ast::decl {
			pos = pos,
			exported = exported,
			symbol = symbol,
			decl = switch (keyword) {
			case lex::kind::DEF =>
				yield def_decl(p, id)?;
			case lex::kind::TYPE =>
				yield type_decl(p, id, u, exported, pos)?;
			case =>
				yield global_decl(p, id,
					keyword == lex::kind::CONST)?;
			},
		};
		append(u.decls, d)?;
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
		if (p.tok.kind == lex::kind::SEMICOLON) {
			break;
		};
		if (symbol != "") {
			return fail(p, "'@symbol' platí jen pro jedno jméno");
		};
	};
	want(p, lex::kind::SEMICOLON, "očekáván středník")?;
};

// "static assert(podmínka[, zpráva]);" mimo funkci
fn static_assert_decl(
	p: *parser,
	u: *ast::subunit,
) (void | lex::error | nomem) = {
	const pos = p.tok.pos;
	const call = expr(p)?;
	want(p, lex::kind::SEMICOLON, "očekáván středník")?;
	const wrapped = match (call.repr) {
	case let s: ast::static_expr =>
		yield s;
	case =>
		return fail(p, "očekáváno 'static assert'");
	};
	const c = (wrapped.call.repr as ast::call);
	const named = match (c.callee.repr) {
	case let n: ast::name =>
		yield len(n.ident) == 1 && n.ident[0] == "assert";
	case =>
		yield false;
	};
	if (!named || len(c.args) < 1 || len(c.args) > 2 || c.spread) {
		return source::diag {
			at = pos,
			msg = "očekáváno 'static assert(podmínka[, zpráva])'",
		}: lex::error;
	};
	const f = strings::dup(strconv::utos(pos.file))?;
	const l = strings::dup(strconv::utos(pos.line))?;
	const k = strings::dup(strconv::utos(pos.col))?;
	const unique = strings::join(".", "static-assert", f, l, k)?;
	let ident: ast::ident = [];
	append(ident, unique)?;
	append(u.decls, ast::decl {
		pos = pos,
		exported = false,
		symbol = "",
		decl = ast::decl_assert {
			ident = ident,
			cond = c.args[0],
			message = if (len(c.args) == 2) c.args[1] else null,
		},
	})?;
};

// "(\"jméno\")" za "@symbol". Jméno se použije ve výstupu beze změny, proto
// v něm smějí být jen znaky, které přijme QBE i assembler.
fn symbol_name(p: *parser) (str | lex::error | nomem) = {
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	if (p.tok.kind != lex::kind::STRING) {
		return fail(p, "očekáván řetězec se jménem symbolu");
	};
	const literal = string_literal(p)?;
	const name = (literal.repr as ast::string_literal).value;
	if (!is_symbol(name)) {
		return source::diag {
			at = literal.pos,
			msg = "neplatné jméno symbolu",
		}: lex::error;
	};
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	return name;
};

// Písmena, číslice, "_", "$" a "."; na začátku nesmí být číslice ani "$".
fn is_symbol(name: str) bool = {
	const bytes = strings::toutf8(name);
	if (len(bytes) == 0 || ascii::isdigit(bytes[0]: u32: rune)
			|| bytes[0] == '$') {
		return false;
	};
	for (let b .. bytes) {
		const r = b: u32: rune;
		if (!ascii::isalnum(r) && r != '_' && r != '$' && r != '.') {
			return false;
		};
	};
	return true;
};

// "fn add(a: int, b: int) int = a + b;"
fn func_decl(
	p: *parser,
	u: *ast::subunit,
	exported: bool,
	symbol: str,
	hook: ast::hook,
) (void | lex::error | nomem) = {
	const start = p.tok.pos;
	want(p, lex::kind::FN, "očekáváno 'fn'")?;
	const pos = p.tok.pos;
	const id = declared_ident(p)?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	const (params, variadism) = parameters(p)?;
	const result = type_ref(p)?;
	let body: nullable *ast::expr = null;
	if (accept(p, lex::kind::EQUAL)?) {
		body = alloc(expr(p)?)?;
	};
	want(p, lex::kind::SEMICOLON, "očekáván středník")?;
	const prototype = alloc(ast::_type {
		pos = start,
		repr = ast::func_type {
			params = params,
			result = result,
			variadism = variadism,
		},
	})?;
	append(u.decls, ast::decl {
		pos = pos,
		exported = exported,
		symbol = symbol,
		decl = ast::decl_func {
			hook = hook,
			ident = id,
			prototype = prototype,
			body = body,
		},
	})?;
};

// Parametry včetně koncové ")". Za posledním smí být čárka, ale ne za "..."
// a "a: T...".
fn parameters(
	p: *parser,
) (([]ast::param, ast::variadism) | lex::error | nomem) = {
	let params: []ast::param = [];
	let variadism = ast::variadism::NONE;
	for (p.tok.kind != lex::kind::RPAREN) {
		if (accept(p, lex::kind::ELLIPSIS)?) {
			variadism = ast::variadism::C;
			break;
		};
		const param = simple_name(p, "očekáváno jméno parametru")?;
		want(p, lex::kind::COLON, "očekávána ':'")?;
		// "a: const []u8" je konstantní vazba "a"
		const is_const = p.tok.kind == lex::kind::CONST;
		const t = type_ref(p)?;
		let default: nullable *ast::expr = null;
		if (accept(p, lex::kind::EQUAL)?) {
			default = alloc(expr(p)?)?;
		};
		append(params, ast::param {
			pos = param.pos,
			name = param.text,
			_type = t,
			is_const = is_const,
			default = default,
		})?;
		if (accept(p, lex::kind::ELLIPSIS)?) {
			variadism = ast::variadism::HARE;
			break;
		};
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
	};
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	return (params, variadism);
};

fn def_decl(
	p: *parser,
	name: ast::ident,
) (ast::decl_const | lex::error | nomem) = {
	const t = opt_type(p)?;
	want(p, lex::kind::EQUAL, "očekáváno '='")?;
	const value = alloc(expr(p)?)?;
	return ast::decl_const { ident = name, _type = t, init = value };
};

fn type_decl(
	p: *parser,
	name: ast::ident,
	u: *ast::subunit,
	exported: bool,
	pos: source::pos,
) (ast::decl_type | lex::error | nomem) = {
	want(p, lex::kind::EQUAL, "očekáváno '='")?;
	if (p.tok.kind == lex::kind::ENUM) {
		return enum_decl(p, name, u, exported, pos)?;
	};
	const is_error = accept(p, lex::kind::EXCLAMATION)?;
	const t = type_ref(p)?;
	return ast::decl_type {
		ident = name,
		_type = t,
		is_error = is_error,
		is_enum = false,
	};
};

// "type e = enum u8 { A, B = 5, C };" Hodnoty se rozloží na konstanty
// "def e::A: e = 0;" atd. Jméno hodnoty uvnitř výrazu hodnoty označuje dříve
// zapsanou hodnotu téhož výčtu, proto se zde dopíše jméno výčtu.
fn enum_decl(
	p: *parser,
	name: ast::ident,
	u: *ast::subunit,
	exported: bool,
	pos: source::pos,
) (ast::decl_type | lex::error | nomem) = {
	want(p, lex::kind::ENUM, "očekáváno 'enum'")?;
	let storage: *ast::_type = if (p.tok.kind == lex::kind::LBRACE) {
		yield alloc(ast::_type {
			pos = pos,
			repr = ast::builtin::INT,
		})?;
	} else {
		yield type_ref(p)?;
	};
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	let seen: []str = [];
	defer free(seen);
	let previous: ast::ident = [];
	for (p.tok.kind != lex::kind::RBRACE) {
		const member = simple_name(p, "očekáváno jméno hodnoty")?;
		const full = extend_ident(name, member.text)?;
		let value = alloc(ast::expr {
			pos = member.pos,
			repr = 0u64,
		})?;
		if (accept(p, lex::kind::EQUAL)?) {
			value = alloc(expr(p)?)?;
			enum_qualify(value, name, seen)?;
		} else if (len(previous) > 0) {
			value.repr = ast::binary {
				op = ast::binop::ADD,
				left = alloc(ast::expr {
					pos = member.pos,
					repr = ast::name { ident = previous },
				})?,
				right = alloc(ast::expr {
					pos = member.pos,
					repr = 1u64,
				})?,
			};
		};
		append(u.decls, ast::decl {
			pos = member.pos,
			exported = exported,
			symbol = "",
			decl = ast::decl_const {
				ident = full,
				_type = alloc(ast::_type {
					pos = member.pos,
					repr = ast::name { ident = name },
				})?,
				init = value,
			},
		})?;
		append(seen, member.text)?;
		previous = full;
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
	};
	want(p, lex::kind::RBRACE, "očekávána '}'")?;
	if (len(seen) == 0) {
		return fail(p, "výčet musí mít aspoň jednu hodnotu");
	};
	return ast::decl_type {
		ident = name,
		_type = storage,
		is_error = false,
		is_enum = true,
	};
};

// Identifikátor s jedním dalším jménem na konci.
fn extend_ident(id: ast::ident, last: str) (ast::ident | nomem) = {
	let out: ast::ident = alloc(id...)?;
	append(out, last)?;
	return out;
};

// Jména dříve zapsaných hodnot výčtu uvnitř výrazu se zapíšou celá.
fn enum_qualify(
	e: *ast::expr,
	name: ast::ident,
	seen: []str,
) (void | nomem) = {
	match (e.repr) {
	case let n: ast::name =>
		if (len(n.ident) == 1) {
			for (let s .. seen) {
				if (s == n.ident[0]) {
					e.repr = ast::name {
						ident = extend_ident(name, s)?,
					};
					break;
				};
			};
		};
	case let b: ast::binary =>
		enum_qualify(b.left, name, seen)?;
		enum_qualify(b.right, name, seen)?;
	case let u: ast::unary =>
		enum_qualify(u.operand, name, seen)?;
	case let c: ast::cast =>
		enum_qualify(c.operand, name, seen)?;
	case => void;
	};
};

fn global_decl(
	p: *parser,
	name: ast::ident,
	is_const: bool,
) (ast::decl_global | lex::error | nomem) = {
	const t = opt_type(p)?;
	let value: nullable *ast::expr = null;
	if (accept(p, lex::kind::EQUAL)?) {
		value = alloc(initializer(p)?)?;
	};
	if (t == null && value == null) {
		return fail(p, "chybí typ nebo hodnota");
	};
	return ast::decl_global {
		is_const = is_const,
		ident = name,
		_type = t,
		init = value,
	};
};

// Volitelná anotace ": typ"
fn opt_type(p: *parser) (nullable *ast::_type | lex::error | nomem) = {
	let t: nullable *ast::_type = null;
	if (accept(p, lex::kind::COLON)?) {
		t = type_ref(p)?;
	};
	return t;
};

fn type_ref(p: *parser) (*ast::_type | lex::error | nomem) = {
	// Příznak "const" typu zatím jen přijmeme: typy const se přiřazují jako
	// typy bez const. U parametru ho přečte parameters().
	accept(p, lex::kind::CONST)?;
	const pos = p.tok.pos;
	if (accept(p, lex::kind::FN)?) {
		// "fn(a: int, b: int) int": typ funkce; jména parametrů se
		// píšou stejně jako v deklaraci
		want(p, lex::kind::LPAREN, "očekávána '('")?;
		const (params, variadism) = parameters(p)?;
		const result = type_ref(p)?;
		return alloc(ast::_type {
			pos = pos,
			repr = ast::func_type {
				params = params,
				result = result,
				variadism = variadism,
			},
		})?;
	};
	if (p.tok.kind == lex::kind::STRUCT || is_union_word(p)) {
		return struct_type(p);
	};

	if (p.tok.kind == lex::kind::LBRACKET) {
		return array_type(p);
	};
	if (accept(p, lex::kind::LPAREN)?) {
		let items: []*ast::_type = [];
		// "...T" rozvine členy unie T; hc rozvíjí vnořené unie vždy, takže
		// se "..." jen přijme
		accept(p, lex::kind::ELLIPSIS)?;
		const first = type_ref(p)?;
		append(items, first)?;
		if (p.tok.kind == lex::kind::PIPE) {
			// "(T1 | T2 | ...)": tagovaná unie
			for (accept(p, lex::kind::PIPE)?) {
				accept(p, lex::kind::ELLIPSIS)?;
				append(items, type_ref(p)?)?;
			};
			want(p, lex::kind::RPAREN, "očekávána ')'")?;
			return alloc(ast::_type {
				pos = pos,
				repr = ast::union_type { members = items },
			})?;
		};
		if (accept(p, lex::kind::COMMA)?) {
			if (p.tok.kind != lex::kind::RPAREN) {
				append(items, type_ref(p)?)?;
			};
		};
		for (accept(p, lex::kind::COMMA)?) {
			if (p.tok.kind == lex::kind::RPAREN) {
				break;
			};
			append(items, type_ref(p)?)?;
		};
		want(p, lex::kind::RPAREN, "očekávána ')'")?;
		if (len(items) < 2) {
			return fail(p, "n-tice má aspoň dva prvky");
		};
		return alloc(ast::_type {
			pos = pos,
			repr = ast::tuple_type { items = items },
		})?;
	};
	const maybe_null = accept(p, lex::kind::NULLABLE)?;
	if (maybe_null) {
		want(p, lex::kind::STAR, "očekávána '*' za 'nullable'")?;
	};
	if (maybe_null || accept(p, lex::kind::STAR)?) {
		const referent = type_ref(p)?;
		return alloc(ast::_type {
			pos = pos,
			repr = ast::pointer { referent = referent, maybe_null = maybe_null },
		})?;
	};
	const id = ident(p)?;
	return alloc(ast::_type { pos = pos, repr = named(id) })?;
};

// "[4]int" a "[]int"
fn array_type(p: *parser) (*ast::_type | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::LBRACKET, "očekávána '['")?;
	if (accept(p, lex::kind::RBRACKET)?) {
		const elem = type_ref(p)?;
		return alloc(ast::_type {
			pos = pos,
			repr = ast::slice_type { elem = elem },
		})?;
	};
	if (accept(p, lex::kind::STAR)?) {
		want(p, lex::kind::RBRACKET, "očekávána ']'")?;
		const elem = type_ref(p)?;
		return alloc(ast::_type {
			pos = pos,
			repr = ast::array_type {
				unbounded = true, length = null, elem = elem,
			},
		})?;
	};
	if (p.tok.kind == lex::kind::IDENT && p.tok.text == "_") {
		advance(p)?;
		want(p, lex::kind::RBRACKET, "očekávána ']'")?;
		const elem = type_ref(p)?;
		return alloc(ast::_type {
			pos = pos,
			repr = ast::array_type {
				unbounded = false, length = null, elem = elem,
			},
		})?;
	};
	const length = alloc(expr(p)?)?;
	want(p, lex::kind::RBRACKET, "očekávána ']'")?;
	const elem = type_ref(p)?;
	return alloc(ast::_type {
		pos = pos,
		repr = ast::array_type {
		unbounded = false, length = length, elem = elem,
	},
	})?;
};

fn is_union_word(p: *parser) bool =
	p.tok.kind == lex::kind::IDENT && p.tok.text == "union";

// "struct { a: int, b: *s }", "union { a: int, b: i64 }". Člen bez jména
// ("struct { ... }", "union { ... }" nebo jen typ "hash::hash") předá svá
// pole rodiči.
fn struct_type(p: *parser) (*ast::_type | lex::error | nomem) = {
	const pos = p.tok.pos;
	const overlay = is_union_word(p);
	if (overlay) {
		advance(p)?;
	} else {
		want(p, lex::kind::STRUCT, "očekáváno 'struct'")?;
	};
	const packed = accept(p, lex::kind::ATTR_PACKED)?;
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	let fields: []ast::field = [];
	for (true) {
		const fpos = p.tok.pos;
		let name = "";
		let t: nullable *ast::_type = null;
		if (p.tok.kind == lex::kind::STRUCT || is_union_word(p)) {
			t = type_ref(p)?;
		} else {
			if (p.tok.kind == lex::kind::IDENT && is_reserved(p.tok.text)) {
				return fail(p, RESERVED);
			};
			const first = want(p, lex::kind::IDENT,
				"očekáváno jméno pole")?;
			if (accept(p, lex::kind::COLON)?) {
				name = first.text;
				t = type_ref(p)?;
			} else {
				// vložená struktura: samotný název typu
				let id: ast::ident = [];
				append(id, first.text)?;
				for (accept(p, lex::kind::DOUBLE_COLON)?) {
					const part = want(p, lex::kind::IDENT,
						"očekáván identifikátor")?;
					append(id, part.text)?;
				};
				t = alloc(ast::_type { pos = fpos, repr = named(id) })?;
			};
		};
		append(fields, ast::field {
			pos = fpos, name = name, _type = t as *ast::_type,
		})?;
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
		if (p.tok.kind == lex::kind::RBRACE) {
			break;
		};
	};
	want(p, lex::kind::RBRACE, "očekávána '}'")?;
	return alloc(ast::_type {
		pos = pos,
		repr = ast::struct_type {
			fields = fields, packed = packed, overlay = overlay,
		},
	})?;
};

fn named(id: ast::ident) (ast::builtin | ast::name) = {
	if (len(id) == 1) {
		switch (id[0]) {
		case "bool" =>
			return ast::builtin::BOOL;
		case "int" =>
			return ast::builtin::INT;
		case "size" =>
			return ast::builtin::SIZE;
		case "str" =>
			return ast::builtin::STR;
		case "void" =>
			return ast::builtin::VOID;
		case "opaque" =>
			return ast::builtin::OPAQUE;
		case "rune" =>
			return ast::builtin::RUNE;
		case "uint" =>
			return ast::builtin::UINT;
		case "uintptr" =>
			return ast::builtin::UINTPTR;
		case "never" =>
			return ast::builtin::NEVER;
		case "i8" =>
			return ast::builtin::I8;
		case "i16" =>
			return ast::builtin::I16;
		case "i32" =>
			return ast::builtin::I32;
		case "i64" =>
			return ast::builtin::I64;
		case "u8" =>
			return ast::builtin::U8;
		case "u16" =>
			return ast::builtin::U16;
		case "u32" =>
			return ast::builtin::U32;
		case "u64" =>
			return ast::builtin::U64;
		case "f32" =>
			return ast::builtin::F32;
		case "f64" =>
			return ast::builtin::F64;
		case => void;
		};
	};
	return ast::name { ident = id };
};

// Priority od nejslabší: "||", "^^", "&&", "==" "!=", potom "<" "<=" ">" ">=",
// potom "|", "^", "&", "<<" ">>", "+" "-", "*" "/" "%", přetypování ":"
// a nakonec unární "-" "!" "~" "&" "*".
// Všechny binární operátory jsou levě asociativní.
fn expr(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = exclusive(p)?;
	for (p.tok.kind == lex::kind::OR_OR) {
		const pos = advance(p)?.pos;
		const right = exclusive(p)?;
		left = combine(ast::binop::LOR, pos, left, right)?;
	};
	return left;
};

fn exclusive(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = conjunction(p)?;
	for (p.tok.kind == lex::kind::CARET_CARET) {
		const pos = advance(p)?.pos;
		const right = conjunction(p)?;
		left = combine(ast::binop::LXOR, pos, left, right)?;
	};
	return left;
};

fn conjunction(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = equality(p)?;
	for (p.tok.kind == lex::kind::AND_AND) {
		const pos = advance(p)?.pos;
		const right = equality(p)?;
		left = combine(ast::binop::LAND, pos, left, right)?;
	};
	return left;
};

fn equality(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = relation(p)?;
	for (true) {
		const op = switch (p.tok.kind) {
		case lex::kind::EQUAL_EQUAL =>
			yield ast::binop::EQ;
		case lex::kind::NOT_EQUAL =>
			yield ast::binop::NE;
		case =>
			break;
		};
		const pos = advance(p)?.pos;
		const right = relation(p)?;
		left = combine(op, pos, left, right)?;
	};
	return left;
};

fn relation(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = bit_or(p)?;
	for (true) {
		const op = switch (p.tok.kind) {
		case lex::kind::LESS =>
			yield ast::binop::LT;
		case lex::kind::LESS_EQUAL =>
			yield ast::binop::LE;
		case lex::kind::GREATER =>
			yield ast::binop::GT;
		case lex::kind::GREATER_EQUAL =>
			yield ast::binop::GE;
		case =>
			break;
		};
		const pos = advance(p)?.pos;
		const right = bit_or(p)?;
		left = combine(op, pos, left, right)?;
	};
	return left;
};

fn bit_or(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = bit_xor(p)?;
	for (p.tok.kind == lex::kind::PIPE) {
		const pos = advance(p)?.pos;
		const right = bit_xor(p)?;
		left = combine(ast::binop::BOR, pos, left, right)?;
	};
	return left;
};

fn bit_xor(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = bit_and(p)?;
	for (p.tok.kind == lex::kind::CARET) {
		const pos = advance(p)?.pos;
		const right = bit_and(p)?;
		left = combine(ast::binop::BXOR, pos, left, right)?;
	};
	return left;
};

fn bit_and(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = shift(p)?;
	for (p.tok.kind == lex::kind::AMPERSAND) {
		const pos = advance(p)?.pos;
		const right = shift(p)?;
		left = combine(ast::binop::BAND, pos, left, right)?;
	};
	return left;
};

fn shift(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = additive(p)?;
	for (true) {
		const op = switch (p.tok.kind) {
		case lex::kind::LESS_LESS =>
			yield ast::binop::SHL;
		case lex::kind::GREATER_GREATER =>
			yield ast::binop::SHR;
		case =>
			break;
		};
		const pos = advance(p)?.pos;
		const right = additive(p)?;
		left = combine(op, pos, left, right)?;
	};
	return left;
};

fn additive(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = term(p)?;
	for (true) {
		const op = switch (p.tok.kind) {
		case lex::kind::PLUS =>
			yield ast::binop::ADD;
		case lex::kind::MINUS =>
			yield ast::binop::SUB;
		case =>
			break;
		};
		const pos = advance(p)?.pos;
		const right = term(p)?;
		left = combine(op, pos, left, right)?;
	};
	return left;
};

fn term(p: *parser) (ast::expr | lex::error | nomem) = {
	let left = cast(p)?;
	for (true) {
		const op = switch (p.tok.kind) {
		case lex::kind::STAR =>
			yield ast::binop::MUL;
		case lex::kind::SLASH =>
			yield ast::binop::DIV;
		case lex::kind::PERCENT =>
			yield ast::binop::MOD;
		case =>
			break;
		};
		const pos = advance(p)?.pos;
		const right = cast(p)?;
		left = combine(op, pos, left, right)?;
	};
	return left;
};

fn combine(
	op: ast::binop,
	pos: source::pos,
	left: ast::expr,
	right: ast::expr,
) (ast::expr | nomem) = {
	const l = alloc(left)?;
	const r = alloc(right)?;
	return ast::expr {
		pos = pos,
		repr = ast::binary { op = op, left = l, right = r },
	};
};

// "x: typ" váže silněji než binární operátory, slaběji než unární.
fn cast(p: *parser) (ast::expr | lex::error | nomem) = {
	let result = unary(p)?;
	for (p.tok.kind == lex::kind::COLON || p.tok.kind == lex::kind::IS
			|| p.tok.kind == lex::kind::AS) {
		const kind = p.tok.kind;
		const pos = advance(p)?.pos;
		const operand = alloc(result)?;
		if (kind == lex::kind::IS && accept(p, lex::kind::NULL)?) {
			result = ast::expr {
				pos = pos,
				repr = ast::type_test { operand = operand, _type = null },
			};
			continue;
		};
		const t = type_ref(p)?;
		result = ast::expr {
			pos = pos,
			repr = if (kind == lex::kind::COLON)
				ast::cast { operand = operand, _type = t }
			else if (kind == lex::kind::IS)
				ast::type_test { operand = operand, _type = t }
			else ast::type_assert { operand = operand, _type = t },
		};
	};
	return result;
};

// Unární operátory váží silněji než binární a přetypování.
fn unary(p: *parser) (ast::expr | lex::error | nomem) = {
	const op = switch (p.tok.kind) {
	case lex::kind::MINUS =>
		yield ast::unop::NEG;
	case lex::kind::EXCLAMATION =>
		yield ast::unop::NOT;
	case lex::kind::TILDE =>
		yield ast::unop::BNOT;
	case lex::kind::AMPERSAND =>
		yield ast::unop::ADDR;
	case lex::kind::STAR =>
		yield ast::unop::DEREF;
	case =>
		return postfix(p);
	};
	const pos = advance(p)?.pos;
	const operand = alloc(unary(p)?)?;
	return ast::expr {
		pos = pos,
		repr = ast::unary { op = op, operand = operand },
	};
};

// Volání, index a přístup k poli váží silněji než všechny operátory.
fn postfix(p: *parser) (ast::expr | lex::error | nomem) = {
	let is_static = p.static_next;
	p.static_next = false;
	if (p.tok.kind == lex::kind::IDENT && p.tok.text == "static") {
		advance(p)?;
		is_static = true;
	};
	let result = primary(p)?;
	for (true) {
		switch (p.tok.kind) {
		case lex::kind::LPAREN =>
			const pos = advance(p)?.pos;
			const (args, spread) = arguments(p)?;
			const callee = alloc(result)?;
			result = ast::expr {
				pos = pos,
				repr = ast::call {
					callee = callee,
					args = args,
					spread = spread,
				},
			};
			if (is_static) {
				is_static = false;
				result = ast::expr {
					pos = pos,
					repr = ast::static_expr {
						call = alloc(result)?,
					},
				};
			};
		case lex::kind::LBRACKET =>
			const pos = advance(p)?.pos;
			result = subscript(p, pos, result)?;
		case lex::kind::DOT =>
			const pos = advance(p)?.pos;
			const field = if (p.tok.kind == lex::kind::NUMBER)
				advance(p)?
			else simple_name(p, "očekáváno jméno pole")?;
			const object = alloc(result)?;
			result = ast::expr {
				pos = pos,
				repr = ast::member {
					object = object,
					name = field.text,
				},
			};
		case lex::kind::QUESTION, lex::kind::EXCLAMATION =>
			const pos = p.tok.pos;
			const propagate = advance(p)?.kind == lex::kind::QUESTION;
			result = ast::expr {
				pos = pos,
				repr = ast::error_check {
					operand = alloc(result)?,
					propagate = propagate,
				},
			};
		case =>
			break;
		};
	};
	return result;
};

// Za "[": index "i]", nebo řez "..]", "i..]", "..j]" či "i..j]".
fn subscript(
	p: *parser,
	pos: source::pos,
	target: ast::expr,
) (ast::expr | lex::error | nomem) = {
	const object = alloc(target)?;
	let start: nullable *ast::expr = null;
	if (p.tok.kind != lex::kind::DOUBLE_DOT) {
		const first = alloc(expr(p)?)?;
		if (p.tok.kind != lex::kind::DOUBLE_DOT) {
			want(p, lex::kind::RBRACKET, "očekávána ']'")?;
			return ast::expr {
				pos = pos,
				repr = ast::indexing {
					object = object,
					index = first,
				},
			};
		};
		start = first;
	};
	advance(p)?;
	let end: nullable *ast::expr = null;
	if (p.tok.kind != lex::kind::RBRACKET) {
		end = alloc(expr(p)?)?;
	};
	want(p, lex::kind::RBRACKET, "očekávána ']'")?;
	return ast::expr {
		pos = pos,
		repr = ast::slicing {
			object = object,
			start = start,
			end = end,
		},
	};
};

// Argumenty včetně koncové ")". Za posledním smí být čárka, ale ne za
// "x...". Druhá část výsledku říká, zda tam "..." je.
fn arguments(
	p: *parser,
) (([]*ast::expr, bool) | lex::error | nomem) = {
	let args: []*ast::expr = [];
	let spread = false;
	for (p.tok.kind != lex::kind::RPAREN) {
		const arg = expr(p)?;
		append(args, alloc(arg)?)?;
		if (accept(p, lex::kind::ELLIPSIS)?) {
			spread = true;
			break;
		};
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
	};
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	return (args, spread);
};

// Řetězcový literál. Sousední literály se spojí v jeden.
fn string_literal(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	let data: []u8 = [];
	for (p.tok.kind == lex::kind::STRING) {
		const part = advance(p)?;
		lex::unquote(part.text, &data)?;
	};
	// "\x" může zapsat libovolný bajt, kontroluje se až celek
	const value = match (strings::fromutf8(data)) {
	case let s: str =>
		yield s;
	case =>
		return source::diag {
			at = pos,
			msg = "řetězec není platné UTF-8",
		}: lex::error;
	};
	return ast::expr {
		pos = pos,
		repr = ast::string_literal { value = value },
	};
};

// Číslo, řetězec, true, false, void, jméno, literál struktury nebo pole,
// len, if, for, blok nebo výraz v závorkách.
// Hodnota vazby nebo pole struktury: smí to být "@undefined".
fn initializer(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	if (accept(p, lex::kind::ATTR_UNDEFINED)?) {
		return ast::expr { pos = pos, repr = ast::undefined_literal };
	};
	return expr(p);
};

fn primary(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	if (p.tok.kind == lex::kind::LBRACE) {
		return block(p);
	};
	if (p.tok.kind == lex::kind::COLON) {
		// ":návěští { ... }"
		const label = optional_label(p)?;
		return block_labeled(p, label);
	};
	if (p.tok.kind == lex::kind::IF) {
		return conditional(p);
	};
	if (p.tok.kind == lex::kind::FOR) {
		return loop_expr(p);
	};
	if (p.tok.kind == lex::kind::SWITCH) {
		return switch_expr(p);
	};
	if (p.tok.kind == lex::kind::MATCH) {
		return match_expr(p);
	};
	if (p.tok.kind == lex::kind::LBRACKET) {
		return array_literal(p);
	};
	if (p.tok.kind == lex::kind::LEN) {
		return len_expr(p);
	};
	if (p.tok.kind == lex::kind::IDENT && p.tok.text == "size") {
		return size_expr(p);
	};
	if (p.tok.kind == lex::kind::STRING) {
		return string_literal(p);
	};
	if (p.tok.kind == lex::kind::NULL) {
		advance(p)?;
		return ast::expr { pos = pos, repr = ast::null_literal };
	};
	if (p.tok.kind == lex::kind::TRUE
			|| p.tok.kind == lex::kind::FALSE) {
		const value = advance(p)?.kind == lex::kind::TRUE;
		return ast::expr { pos = pos, repr = value };
	};
	if (accept(p, lex::kind::LPAREN)?) {
		const inner = expr(p)?;
		if (p.tok.kind == lex::kind::COMMA) {
			// "(a, b, ...)": n-tice
			let items: []*ast::expr = alloc([alloc(inner)?])?;
			for (accept(p, lex::kind::COMMA)?) {
				if (p.tok.kind == lex::kind::RPAREN) {
					break;
				};
				append(items, alloc(expr(p)?)?)?;
			};
			want(p, lex::kind::RPAREN, "očekávána ')'")?;
			if (len(items) < 2) {
				return fail(p, "n-tice má aspoň dvě hodnoty");
			};
			return ast::expr {
				pos = pos,
				repr = ast::tuple_literal { items = items },
			};
		};
		want(p, lex::kind::RPAREN, "očekávána ')'")?;
		return inner;
	};
	if (p.tok.kind == lex::kind::NUMBER) {
		return number_literal(p);
	};
	if (p.tok.kind == lex::kind::RUNE) {
		const value = lex::rune_value(advance(p)?.text);
		return ast::expr { pos = pos, repr = value: ast::rune_literal };
	};
	if (p.tok.kind != lex::kind::IDENT) {
		return fail(p, "očekáván výraz");
	};
	const id = ident(p)?;
	if (len(id) == 1 && id[0] == "void") {
		return ast::expr { pos = pos, repr = ast::void_literal };
	};
	// jméno následované "{" může být jen literál struktury
	if (p.tok.kind == lex::kind::LBRACE) {
		return struct_literal(p, pos, id);
	};
	return ast::expr { pos = pos, repr = ast::name { ident = id } };
};

// Číslo bez přípony má jen hodnotu, s příponou i typ.
fn number_literal(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	if (lex::is_float_literal(p.tok.text)) {
		const f = match (lex::parse_float(advance(p)?.text)) {
		case let f: lex::float_number =>
			yield f;
		case =>
			return fail(p, "neplatné číslo");
		};
		return ast::expr {
			pos = pos,
			repr = ast::float_literal {
				value = f.value,
				kind = switch (f.suffix) {
				case "f32" =>
					yield ast::builtin::F32;
				case "f64" =>
					yield ast::builtin::F64;
				case =>
					yield void;
				},
			},
		};
	};
	const n = match (lex::parse_number(advance(p)?.text)) {
	case let n: lex::number =>
		yield n;
	case =>
		return fail(p, "neplatné číslo"); // lexer to už vyloučil
	};
	if (n.suffix == "") {
		return ast::expr { pos = pos, repr = n.value };
	};
	const kind = switch (n.suffix) {
	case "i" =>
		yield ast::builtin::INT;
	case "u" =>
		yield ast::builtin::UINT;
	case "z" =>
		yield ast::builtin::SIZE;
	case "i8" =>
		yield ast::builtin::I8;
	case "i16" =>
		yield ast::builtin::I16;
	case "i32" =>
		yield ast::builtin::I32;
	case "i64" =>
		yield ast::builtin::I64;
	case "u8" =>
		yield ast::builtin::U8;
	case "u16" =>
		yield ast::builtin::U16;
	case "u32" =>
		yield ast::builtin::U32;
	case "u64" =>
		yield ast::builtin::U64;
	case =>
		abort("neznámá přípona");
	};
	return ast::expr {
		pos = pos,
		repr = ast::typed_literal { value = n.value, kind = kind },
	};
};

// "{ x = 1, y = 2 }" za jménem typu. Za posledním polem smí být čárka.
fn struct_literal(
	p: *parser,
	pos: source::pos,
	id: ast::ident,
) (ast::expr | lex::error | nomem) = {
	const t = alloc(ast::_type { pos = pos, repr = named(id) })?;
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	let fields: []ast::field_value = [];
	let autofill = false;
	let undefined = false;
	for (true) {
		if (p.tok.kind == lex::kind::ATTR_UNDEFINED
				|| p.tok.kind == lex::kind::ELLIPSIS) {
			undefined = accept(p, lex::kind::ATTR_UNDEFINED)?;
			want(p, lex::kind::ELLIPSIS, "očekáváno '...'")?;
			autofill = true;
			break;
		};
		const field = simple_name(p, "očekáváno jméno pole")?;
		want(p, lex::kind::EQUAL, "očekáváno '='")?;
		const value = alloc(initializer(p)?)?;
		append(fields, ast::field_value {
			pos = field.pos,
			name = field.text,
			value = value,
		})?;
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
		if (p.tok.kind == lex::kind::RBRACE) {
			break;
		};
	};
	want(p, lex::kind::RBRACE, "očekávána '}'")?;
	return ast::expr {
		pos = pos,
		repr = ast::struct_literal {
			_type = t,
			fields = fields,
			autofill = autofill,
			undefined = undefined,
		},
	};
};

// "[1, 2, 3]" nebo "[]". Za posledním prvkem smí být čárka.
fn array_literal(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::LBRACKET, "očekávána '['")?;
	let items: []*ast::expr = [];
	let expand = false;
	for (p.tok.kind != lex::kind::RBRACKET) {
		const item = expr(p)?;
		append(items, alloc(item)?)?;
		if (accept(p, lex::kind::ELLIPSIS)?) {
			expand = true;
			break;
		};
		if (!accept(p, lex::kind::COMMA)?) {
			break;
		};
	};
	want(p, lex::kind::RBRACKET, "očekávána ']'")?;
	return ast::expr {
		pos = pos,
		repr = ast::array_literal { items = items, expand = expand },
	};
};

// "size(typ)"
fn size_expr(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	advance(p)?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	const t = type_ref(p)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	return ast::expr {
		pos = pos,
		repr = ast::size_expr { _type = t },
	};
};

// "len(x)"
fn len_expr(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::LEN, "očekáváno 'len'")?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	const operand = alloc(expr(p)?)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	return ast::expr {
		pos = pos,
		repr = ast::len_expr { operand = operand },
	};
};

// "{ příkaz; příkaz; }"
fn block(p: *parser) (ast::expr | lex::error | nomem) = block_labeled(p, "");

fn block_labeled(
	p: *parser,
	label: str,
) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	let exprs: []*ast::expr = [];
	for (true) {
		let is_static = false;
		if (p.tok.kind == lex::kind::IDENT && p.tok.text == "static") {
			advance(p)?;
			is_static = true;
			p.static_next = p.tok.kind != lex::kind::LET
				&& p.tok.kind != lex::kind::CONST;
		};
		if (p.tok.kind == lex::kind::LET || p.tok.kind == lex::kind::CONST) {
			// "let a = 1, b = 2;": každá vazba je samostatný výraz
			const h = parse_head(p)?;
			if (is_static && h.tuple) {
				return fail(p, "'static' s rozbalením n-tice zatím neumím");
			};
			append(exprs, alloc(static_wrap(binding_tail(p, h)?, is_static))?)?;
			for (accept(p, lex::kind::COMMA)?) {
				const next = parse_names(p, h.pos, h.is_const)?;
				append(exprs, alloc(static_wrap(
					binding_tail(p, next)?, is_static))?)?;
			};
		} else {
			const item = statement(p)?;
			append(exprs, alloc(item)?)?;
		};
		want(p, lex::kind::SEMICOLON, "očekáván středník")?;
		if (accept(p, lex::kind::RBRACE)?) {
			break;
		};
	};
	return ast::expr { pos = pos, repr = ast::block { label = label, exprs = exprs } };
};

// "if (podmínka) větev" s volitelným "else větev"
fn conditional(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::IF, "očekáváno 'if'")?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	if (p.tok.kind == lex::kind::LET || p.tok.kind == lex::kind::CONST) {
		return conditional_binding(p, pos);
	};
	const cond = alloc(expr(p)?)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	const then = alloc(branch(p)?)?;
	let otherwise: nullable *ast::expr = null;
	// "else" patří k nejbližšímu "if"
	if (accept(p, lex::kind::ELSE)?) {
		otherwise = alloc(branch(p)?)?;
	};
	return ast::expr {
		pos = pos,
		repr = ast::if_expr {
			cond = cond,
			then = then,
			otherwise = otherwise,
		},
	};
};

// "if (let x: T = výraz) větev [else větev]": větev true se vybere, má-li
// výraz typ T; je to totéž co "match (výraz) { case let x: T => větev; case =>
// else }".
fn conditional_binding(
	p: *parser,
	pos: source::pos,
) (ast::expr | lex::error | nomem) = {
	const is_const = advance(p)?.kind == lex::kind::CONST;
	const n = want(p, lex::kind::IDENT, "očekáváno jméno")?;
	const bound = strings::dup(n.text)?;
	want(p, lex::kind::COLON, "očekávána ':'")?;
	const t = type_ref(p)?;
	want(p, lex::kind::EQUAL, "očekáváno '='")?;
	const value = alloc(expr(p)?)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	const then = alloc(branch(p)?)?;
	let otherwise: nullable *ast::expr = null;
	if (accept(p, lex::kind::ELSE)?) {
		otherwise = alloc(branch(p)?)?;
	};
	match_count += 1;
	const subject = strings::concat("$match",
		strconv::u64tos(match_count))?;
	let items: []*ast::expr = [];
	append(items, alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = bound,
			is_const = is_const,
			_type = null,
			init = alloc(ast::expr {
				pos = pos,
				repr = ast::type_assert {
					operand = name_expr(pos, subject)?,
					_type = t,
				},
			})?,
		},
	})?)?;
	append(items, then)?;
	let conds: []nullable *ast::expr = [];
	let bodies: []*ast::expr = [];
	let kinds: []nullable *ast::_type = [];
	append(kinds, t)?;
	append(conds, alloc(ast::expr {
		pos = pos,
		repr = ast::type_test {
			operand = name_expr(pos, subject)?,
			_type = t,
		},
	})?)?;
	append(bodies, alloc(ast::expr {
		pos = pos,
		repr = ast::block { label = "", exprs = items },
	})?)?;
	append(conds, null)?;
	append(bodies, match (otherwise) {
	case let e: *ast::expr =>
		yield e;
	case null =>
		yield alloc(ast::expr {
			pos = pos,
			repr = ast::block { label = "", exprs = [] },
		})?;
	})?;
	return match_chain(pos, value, subject, conds, bodies, kinds, true)?;
};

// "for ([vazba;] podmínka[; krok]) tělo"
fn loop_expr(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::FOR, "očekáváno 'for'")?;
	const label = optional_label(p)?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	let init: nullable *ast::expr = null;
	if (p.tok.kind == lex::kind::LET || p.tok.kind == lex::kind::CONST) {
		const h = parse_head(p)?;
		// "for (let x .. pole)" a "for (let p &.. pole)"
		// a "for (let x => výraz)"
		if (p.tok.kind == lex::kind::DOUBLE_DOT
				|| p.tok.kind == lex::kind::AMPERSAND
				|| p.tok.kind == lex::kind::FAT_ARROW) {
			let kind = ast::each_kind::VALUE;
			if (accept(p, lex::kind::FAT_ARROW)?) {
				kind = ast::each_kind::ITERATOR;
			} else {
				if (accept(p, lex::kind::AMPERSAND)?) {
					kind = ast::each_kind::POINTER;
				};
				want(p, lex::kind::DOUBLE_DOT, "očekáváno '..'")?;
			};
			const source = alloc(expr(p)?)?;
			want(p, lex::kind::RPAREN, "očekávána ')'")?;
			const body = alloc(branch(p)?)?;
			return ast::expr {
				pos = pos,
				repr = ast::for_each {
					label = label,
					kind = kind,
					names = h.names,
					tuple = h.tuple,
					is_const = h.is_const,
					_type = h._type,
					source = source,
					body = body,
				},
			};
		};
		const first = binding_tail(p, h)?;
		if (p.tok.kind == lex::kind::COMMA) {
			let items: []*ast::expr = [];
			append(items, alloc(first)?)?;
			for (accept(p, lex::kind::COMMA)?) {
				const next = parse_names(p, h.pos, h.is_const)?;
				append(items, alloc(binding_tail(p, next)?)?)?;
			};
			init = alloc(ast::expr {
				pos = first.pos,
				repr = ast::binding_group { items = items },
			})?;
		} else {
			init = alloc(first)?;
		};
		want(p, lex::kind::SEMICOLON, "očekáván středník")?;
	};
	const cond = alloc(expr(p)?)?;
	let after: nullable *ast::expr = null;
	if (accept(p, lex::kind::SEMICOLON)?) {
		after = alloc(branch(p)?)?;
	};
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	const body = alloc(branch(p)?)?;
	return ast::expr {
		pos = pos,
		repr = ast::for_loop {
			label = label,
			init = init,
			cond = cond,
			after = after,
			body = body,
		},
	};
};

// "switch (hodnota) { case možnosti => příkazy; ... }"
fn switch_expr(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::SWITCH, "očekáváno 'switch'")?;
	const label = optional_label(p)?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	const value = alloc(expr(p)?)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	let cases: []ast::switch_case = [];
	for (p.tok.kind == lex::kind::CASE) {
		advance(p)?;
		let options: []*ast::expr = [];
		for (p.tok.kind != lex::kind::FAT_ARROW) {
			append(options, alloc(expr(p)?)?)?;
			if (!accept(p, lex::kind::COMMA)?) {
				break;
			};
		};
		want(p, lex::kind::FAT_ARROW, "očekáváno '=>'")?;
		let body: []*ast::expr = [];
		for (p.tok.kind != lex::kind::CASE
				&& p.tok.kind != lex::kind::RBRACE) {
			append(body, alloc(statement(p)?)?)?;
			want(p, lex::kind::SEMICOLON, "očekáván středník")?;
		};
		append(cases, ast::switch_case {
			options = options,
			body = body,
		})?;
	};
	want(p, lex::kind::RBRACE, "očekávána '}' nebo 'case'")?;
	return ast::expr {
		pos = pos,
		repr = ast::switch_expr {
			label = label,
			value = value,
			cases = cases,
		},
	};
};

let match_count = 0z;

fn name_expr(pos: source::pos, name: str) (*ast::expr | nomem) = {
	return alloc(ast::expr {
		pos = pos,
		repr = ast::name { ident = alloc([name])? },
	})?;
};

// "match (hodnota) { case let x: T => ...; case T => ...; case null => ...;
// case => ...; }" se rozepíše na
// "{ const $m = hodnota; <kontrola úplnosti>; yield if ($m is T) {
// const x = $m as T; ... } else ...; }". Poslední případ je beze zkoušky,
// protože kontrola úplnosti zaručuje, že platí.
fn match_expr(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::MATCH, "očekáváno 'match'")?;
	want(p, lex::kind::LPAREN, "očekávána '('")?;
	const value = alloc(expr(p)?)?;
	want(p, lex::kind::RPAREN, "očekávána ')'")?;
	want(p, lex::kind::LBRACE, "očekávána '{'")?;
	match_count += 1;
	const subject = strings::concat("$match",
		strconv::u64tos(match_count))?;
	let conds: []nullable *ast::expr = [];
	let bodies: []*ast::expr = [];
	let kinds: []nullable *ast::_type = [];
	let has_default = false;
	for (p.tok.kind == lex::kind::CASE) {
		const case_pos = p.tok.pos;
		advance(p)?;
		if (has_default) {
			return fail(p, "za 'case =>' už další případ být nemůže");
		};
		let items: []*ast::expr = [];
		let cond: nullable *ast::expr = null;
		if (p.tok.kind == lex::kind::FAT_ARROW) {
			has_default = true;
		} else if (accept(p, lex::kind::NULL)?) {
			append(kinds, null)?;
			cond = alloc(ast::expr {
				pos = case_pos,
				repr = ast::type_test {
					operand = name_expr(case_pos, subject)?,
					_type = null,
				},
			})?;
		} else {
			let bound = "";
			if (accept(p, lex::kind::LET)?) {
				const n = want(p, lex::kind::IDENT,
					"očekáváno jméno")?;
				bound = strings::dup(n.text)?;
				want(p, lex::kind::COLON, "očekávána ':'")?;
			};
			const t = type_ref(p)?;
			append(kinds, t)?;
			cond = alloc(ast::expr {
				pos = case_pos,
				repr = ast::type_test {
					operand = name_expr(case_pos, subject)?,
					_type = t,
				},
			})?;
			if (bound != "") {
				append(items, alloc(ast::expr {
					pos = case_pos,
					repr = ast::binding {
						name = bound,
						is_const = false,
						_type = null,
						init = alloc(ast::expr {
							pos = case_pos,
							repr = ast::type_assert {
								operand = name_expr(case_pos,
									subject)?,
								_type = t,
							},
						})?,
					},
				})?)?;
			};
		};
		want(p, lex::kind::FAT_ARROW, "očekáváno '=>'")?;
		for (p.tok.kind != lex::kind::CASE
				&& p.tok.kind != lex::kind::RBRACE) {
			append(items, alloc(statement(p)?)?)?;
			want(p, lex::kind::SEMICOLON, "očekáván středník")?;
		};
		append(conds, cond)?;
		append(bodies, alloc(ast::expr {
			pos = case_pos,
			repr = ast::block { label = "", exprs = items },
		})?)?;
	};
	want(p, lex::kind::RBRACE, "očekávána '}' nebo 'case'")?;
	if (len(bodies) == 0) {
		return fail(p, "'match' potřebuje aspoň jeden případ");
	};
	return match_chain(pos, value, subject, conds, bodies, kinds,
		has_default);
};

// Složí případy "match" do řetězu "if" nad pomocnou proměnnou. Společné pro
// "match" a "if (let x: T = ...)".
fn match_chain(
	pos: source::pos,
	value: *ast::expr,
	subject: str,
	conds: []nullable *ast::expr,
	bodies: []*ast::expr,
	kinds: []nullable *ast::_type,
	has_default: bool,
) (ast::expr | nomem) = {
	let chain = bodies[len(bodies) - 1];
	for (let i = len(bodies) - 1; i > 0; i -= 1) {
		chain = alloc(ast::expr {
			pos = bodies[i - 1].pos,
			repr = ast::if_expr {
				cond = conds[i - 1] as *ast::expr,
				then = bodies[i - 1],
				otherwise = chain,
			},
		})?;
	};
	let outer: []*ast::expr = [];
	append(outer, alloc(ast::expr {
		pos = pos,
		repr = ast::binding {
			name = subject,
			is_const = true,
			_type = null,
			init = value,
		},
	})?)?;
	append(outer, alloc(ast::expr {
		pos = pos,
		repr = ast::match_guard {
			subject = subject,
			cases = kinds,
			has_default = has_default,
		},
	})?)?;
	append(outer, alloc(ast::expr {
		pos = pos,
		repr = ast::yield_expr { label = "", value = chain },
	})?)?;
	return ast::expr {
		pos = pos,
		repr = ast::block { label = "", exprs = outer },
	};
};

// Větev "if" nebo část "for": příkaz, ale ne deklarace.
fn branch(p: *parser) (ast::expr | lex::error | nomem) = {
	if (p.tok.kind == lex::kind::LET || p.tok.kind == lex::kind::CONST) {
		return fail(p, "deklarace musí být uvnitř bloku");
	};
	return statement(p);
};

// ":jméno" nebo nic; prázdný řetězec značí chybějící návěští.
fn optional_label(p: *parser) (str | lex::error | nomem) = {
	if (!accept(p, lex::kind::COLON)?) {
		return "";
	};
	const name = want(p, lex::kind::IDENT, "očekáváno jméno návěští")?;
	return strings::dup(name.text)?;
};

fn statement(p: *parser) (ast::expr | lex::error | nomem) = {
	switch (p.tok.kind) {
	case lex::kind::LET, lex::kind::CONST =>
		return local_binding(p);
	case lex::kind::RETURN =>
		return return_stmt(p);
	case lex::kind::BREAK =>
		const pos = advance(p)?.pos;
		const label = optional_label(p)?;
		return ast::expr {
			pos = pos,
			repr = ast::break_stmt { label = label },
		};
	case lex::kind::CONTINUE =>
		const pos = advance(p)?.pos;
		const label = optional_label(p)?;
		return ast::expr {
			pos = pos,
			repr = ast::continue_stmt { label = label },
		};
	case lex::kind::DEFER =>
		const pos = advance(p)?.pos;
		const value = alloc(branch(p)?)?;
		return ast::expr {
			pos = pos,
			repr = ast::defer_expr { value = value },
		};
	case lex::kind::YIELD =>
		const pos = advance(p)?.pos;
		const label = optional_label(p)?;
		let value: nullable *ast::expr = null;
		if (label != "") {
			// "yield :návěští, hodnota" nebo "yield :návěští"
			if (accept(p, lex::kind::COMMA)?) {
				value = alloc(expr(p)?)?;
			};
		} else if (p.tok.kind != lex::kind::SEMICOLON
				&& p.tok.kind != lex::kind::RBRACE
				&& p.tok.kind != lex::kind::CASE) {
			value = alloc(expr(p)?)?;
		};
		return ast::expr {
			pos = pos,
			repr = ast::yield_expr { label = label, value = value },
		};
	case => void;
	};
	const left = expr(p)?;
	const op: (void | ast::binop) = switch (p.tok.kind) {
	case lex::kind::EQUAL =>
		yield void;
	case lex::kind::PLUS_EQUAL =>
		yield ast::binop::ADD;
	case lex::kind::MINUS_EQUAL =>
		yield ast::binop::SUB;
	case lex::kind::STAR_EQUAL =>
		yield ast::binop::MUL;
	case lex::kind::SLASH_EQUAL =>
		yield ast::binop::DIV;
	case lex::kind::PERCENT_EQUAL =>
		yield ast::binop::MOD;
	case lex::kind::AMPERSAND_EQUAL =>
		yield ast::binop::BAND;
	case lex::kind::PIPE_EQUAL =>
		yield ast::binop::BOR;
	case lex::kind::CARET_EQUAL =>
		yield ast::binop::BXOR;
	case lex::kind::LESS_LESS_EQUAL =>
		yield ast::binop::SHL;
	case lex::kind::GREATER_GREATER_EQUAL =>
		yield ast::binop::SHR;
	case lex::kind::AND_AND_EQUAL =>
		yield ast::binop::LAND;
	case lex::kind::OR_OR_EQUAL =>
		yield ast::binop::LOR;
	case lex::kind::CARET_CARET_EQUAL =>
		yield ast::binop::LXOR;
	case =>
		return left;
	};
	const pos = advance(p)?.pos;
	const right = expr(p)?;
	const target = alloc(left)?;
	const value = alloc(right)?;
	return ast::expr {
		pos = pos,
		repr = ast::assign {
			op = op,
			target = target,
			value = value,
		},
	};
};

// Začátek vazby po "let" nebo "const": jméno nebo n-tice jmen a volitelný typ.
type binding_head = struct {
	pos: source::pos,
	is_const: bool,
	names: []str,
	tuple: bool,
	_type: nullable *ast::_type,
};

fn parse_head(p: *parser) (binding_head | lex::error | nomem) = {
	const pos = p.tok.pos;
	const is_const = advance(p)?.kind == lex::kind::CONST;
	return parse_names(p, pos, is_const);
};

// Jméno nebo n-tice jmen a volitelný typ; "let"/"const" už je přečtené.
fn parse_names(
	p: *parser,
	pos: source::pos,
	is_const: bool,
) (binding_head | lex::error | nomem) = {
	let names: []str = [];
	if (accept(p, lex::kind::LPAREN)?) {
		for (true) {
			append(names, simple_name(p, "očekáváno jméno proměnné")?.text)?;
			if (!accept(p, lex::kind::COMMA)?) {
				break;
			};
			if (p.tok.kind == lex::kind::RPAREN) {
				break;
			};
		};
		want(p, lex::kind::RPAREN, "očekávána ')'")?;
		if (len(names) < 2) {
			return fail(p, "rozbalení n-tice vyžaduje aspoň dvě jména");
		};
		return binding_head {
			pos = pos,
			is_const = is_const,
			names = names,
			tuple = true,
			_type = opt_type(p)?,
		};
	};
	append(names, simple_name(p, "očekáváno jméno proměnné")?.text)?;
	return binding_head {
		pos = pos,
		is_const = is_const,
		names = names,
		tuple = false,
		_type = opt_type(p)?,
	};
};

// Zbytek vazby: "= inicializátor".
fn binding_tail(
	p: *parser,
	h: binding_head,
) (ast::expr | lex::error | nomem) = {
	want(p, lex::kind::EQUAL, "očekáváno '='")?;
	const value = alloc(initializer(p)?)?;
	if (h.tuple) {
		return ast::expr {
			pos = h.pos,
			repr = ast::unpack_binding {
				names = h.names,
				is_const = h.is_const,
				_type = h._type,
				init = value,
			},
		};
	};
	return ast::expr {
		pos = h.pos,
		repr = ast::binding {
			name = h.names[0],
			is_const = h.is_const,
			_type = h._type,
			init = value,
		},
	};
};

// Vazba za "static" dostane obal; n-tice se ukládat do statické paměti neumí.
fn static_wrap(e: ast::expr, is_static: bool) ast::expr = {
	if (!is_static) {
		return e;
	};
	match (e.repr) {
	case let b: ast::binding =>
		return ast::expr {
			pos = e.pos,
			repr = ast::static_binding { binding = b },
		};
	case =>
		return e; // rozbalení n-tice: checker ohlásí chybu
	};
};

fn local_binding(p: *parser) (ast::expr | lex::error | nomem) = {
	const h = parse_head(p)?;
	return binding_tail(p, h);
};

fn return_stmt(p: *parser) (ast::expr | lex::error | nomem) = {
	const pos = p.tok.pos;
	want(p, lex::kind::RETURN, "očekáváno 'return'")?;
	let value: nullable *ast::expr = null;
	if (p.tok.kind != lex::kind::SEMICOLON
			&& p.tok.kind != lex::kind::ELSE
			&& p.tok.kind != lex::kind::RPAREN) {
		value = alloc(expr(p)?)?;
	};
	return ast::expr {
		pos = pos,
		repr = ast::return_expr { value = value },
	};
};
