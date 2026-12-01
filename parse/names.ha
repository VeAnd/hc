// Jména, která program zavádí, a vyhrazená slova.
use ast;
use lex;
use source;

// Slova vyhrazená jazykem Hare, která lex/ předává jako obyčejná jména:
// jména typů a konstrukce, které zatím neumíme. Ostatní klíčová slova
// mají vlastní druh tokenu.
fn is_reserved(word: str) bool = {
	switch (word) {
	case "abort", "align", "alloc", "append", "as", "assert", "bool",
			"case", "defer", "delete", "done", "enum", "f32", "f64",
			"free", "i16", "i32", "i64", "i8", "insert", "int", "is",
			"match", "never", "nomem", "null", "nullable", "offset",
			"opaque", "rune", "size", "static", "str", "switch",
			"u16", "u32", "u64", "u8", "uint", "uintptr", "union",
			"vaarg", "vaend", "valist", "vastart", "void", "yield" =>
		return true;
	case =>
		return false;
	};
};

def RESERVED: str = "vyhrazené slovo nelze použít jako jméno";

// Jednoduché jméno parametru, pole nebo proměnné; msg je hlášení, když
// na jeho místě jméno není.
fn simple_name(p: *parser, msg: str) (lex::token | lex::error) = {
	if (p.tok.kind == lex::kind::IDENT && is_reserved(p.tok.text)) {
		return fail(p, RESERVED);
	};
	return want(p, lex::kind::IDENT, msg);
};

// Jméno deklarace, smí obsahovat "::".
fn declared_ident(p: *parser) (ast::ident | lex::error | nomem) = {
	const pos = p.tok.pos;
	const id = ident(p)?;
	for (let part .. id) {
		if (is_reserved(part)) {
			return source::diag {
				at = pos,
				msg = RESERVED,
			}: lex::error;
		};
	};
	return id;
};
