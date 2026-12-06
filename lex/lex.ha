use ascii;
use source;
use strings;

export type lexer = struct {
	data: []u8,
	off: size,
	pos: source::pos, // pozice znaku na offsetu off; col se počítá v bajtech
	after_dot: bool, // předchozí token byla ".": "t.0.1" není desetinné číslo
};

export type error = !source::diag;

// Lexer si data jen půjčuje, musí žít déle než jeho tokeny.
export fn init(data: []u8, file: source::file_id) lexer = {
	return lexer {
		data = data,
		off = 0,
		pos = source::pos { file = file, line = 1, col = 1 },
		after_dot = false,
	};
};

// Vrátí další token. Na konci vstupu vrací opakovaně EOF.
export fn next(l: *lexer) (token | error) = {
	const tok = next_token(l)?;
	l.after_dot = tok.kind == kind::DOT;
	return tok;
};

fn next_token(l: *lexer) (token | error) = {
	skip(l);
	const pos = l.pos;
	const start = l.off;
	if (l.off >= len(l.data)) {
		return token { kind = kind::EOF, pos = pos, text = "" };
	};

	const r = advance(l);
	if (ascii::isalpha(r) || r == '_') {
		for (is_name(peek(l))) {
			advance(l);
		};
		const word = text(l, start);
		return token { kind = keyword(word), pos = pos, text = word };
	};
	if (ascii::isdigit(r)) {
		return number_token(l, pos, start);
	};
	if (r == '\'') {
		return rune_token(l, pos, start);
	};

	if (r == '"' || r == '`') {
		return string_token(l, pos, start);
	};
	if (r == '@') {
		return attribute(l, pos, start);
	};

	const k = switch (r) {
	case ':' =>
		yield colon(l);
	case ',' =>
		yield kind::COMMA;
	case '.' =>
		yield dots(l);
	case '=' =>
		yield if (peek(l) == '>') {
			advance(l);
			yield kind::FAT_ARROW;
		} else follow(l, '=', kind::EQUAL_EQUAL, kind::EQUAL);
	case '<' =>
		yield angle(l, '<', kind::LESS_LESS, kind::LESS_LESS_EQUAL,
			kind::LESS, kind::LESS_EQUAL);
	case '>' =>
		yield angle(l, '>', kind::GREATER_GREATER,
			kind::GREATER_GREATER_EQUAL, kind::GREATER,
			kind::GREATER_EQUAL);
	case '?' =>
		yield kind::QUESTION;
	case '!' =>
		yield follow(l, '=', kind::NOT_EQUAL, kind::EXCLAMATION);
	case '&' =>
		yield doubled(l, '&', kind::AND_AND, kind::AND_AND_EQUAL,
			kind::AMPERSAND, kind::AMPERSAND_EQUAL);
	case '|' =>
		yield doubled(l, '|', kind::OR_OR, kind::OR_OR_EQUAL,
			kind::PIPE, kind::PIPE_EQUAL);
	case '^' =>
		yield doubled(l, '^', kind::CARET_CARET,
			kind::CARET_CARET_EQUAL, kind::CARET,
			kind::CARET_EQUAL);
	case '~' =>
		yield kind::TILDE;
	case '{' =>
		yield kind::LBRACE;
	case '[' =>
		yield kind::LBRACKET;
	case ']' =>
		yield kind::RBRACKET;
	case '(' =>
		yield kind::LPAREN;
	case ')' =>
		yield kind::RPAREN;
	case '}' =>
		yield kind::RBRACE;
	case ';' =>
		yield kind::SEMICOLON;
	case '+' =>
		yield follow(l, '=', kind::PLUS_EQUAL, kind::PLUS);
	case '-' =>
		yield follow(l, '=', kind::MINUS_EQUAL, kind::MINUS);
	case '/' =>
		yield follow(l, '=', kind::SLASH_EQUAL, kind::SLASH);
	case '%' =>
		yield follow(l, '=', kind::PERCENT_EQUAL, kind::PERCENT);
	case '*' =>
		yield follow(l, '=', kind::STAR_EQUAL, kind::STAR);
	case =>
		return source::diag { at = pos, msg = "neočekávaný znak" }: error;
	};
	return token { kind = k, pos = pos, text = text(l, start) };
};

// Aktuální znak, na konci vstupu '\0'.
fn peek(l: *lexer) rune = {
	if (l.off >= len(l.data)) {
		return '\0';
	};
	return l.data[l.off]: u32: rune;
};

// Spotřebuje a vrátí aktuální znak. Nevolat na konci vstupu.
fn advance(l: *lexer) rune = {
	const r = peek(l);
	l.off += 1;
	if (r == '\n') {
		l.pos.line += 1;
		l.pos.col = 1;
	} else {
		l.pos.col += 1;
	};
	return r;
};

// Přeskočí bílé znaky a komentáře.
fn skip(l: *lexer) void = {
	for (l.off < len(l.data)) {
		switch (peek(l)) {
		case ' ', '\t', '\r', '\n' =>
			advance(l);
		case '/' =>
			if (!at_comment(l)) {
				return;
			};
			for (l.off < len(l.data) && peek(l) != '\n') {
				advance(l);
			};
		case =>
			return;
		};
	};
};

fn at_comment(l: *lexer) bool = {
	return l.off + 1 < len(l.data)
		&& l.data[l.off + 1]: u32: rune == '/';
};

fn colon(l: *lexer) kind = {
	if (peek(l) != ':') {
		return kind::COLON;
	};
	advance(l);
	return kind::DOUBLE_COLON;
};

// ".", ".." nebo "..."
fn dots(l: *lexer) kind = {
	if (follow(l, '.', kind::DOUBLE_DOT, kind::DOT) == kind::DOT) {
		return kind::DOT;
	};
	return follow(l, '.', kind::ELLIPSIS, kind::DOUBLE_DOT);
};

// Atribut tvoří "@" a jméno hned za ním.
fn attribute(l: *lexer, pos: source::pos, start: size) (token | error) = {
	for (is_name(peek(l))) {
		advance(l);
	};
	const word = text(l, start);
	if (word == "@test") {
		return token { kind = kind::ATTR_TEST, pos = pos, text = word };
	};
	if (word == "@undefined") {
		return token { kind = kind::ATTR_UNDEFINED, pos = pos, text = word };
	};
	if (word == "@init") {
		return token { kind = kind::ATTR_INIT, pos = pos, text = word };
	};
	if (word == "@fini") {
		return token { kind = kind::ATTR_FINI, pos = pos, text = word };
	};
	if (word == "@packed") {
		return token { kind = kind::ATTR_PACKED, pos = pos, text = word };
	};
	if (word != "@symbol") {
		return source::diag {
			at = pos,
			msg = "neznámý atribut",
		}: error;
	};
	return token { kind = kind::ATTR_SYMBOL, pos = pos, text = word };
};

// Číselný literál: číslice, písmena a "_", u desítkového čísla i znaménko
// kladného exponentu. Obsah se ověří až tady.
fn number_token(l: *lexer, pos: source::pos, start: size) (token | error) = {
	const prefixed = l.data[start] == '0' && l.off < len(l.data)
		&& (peek(l) == 'x' || peek(l) == 'o' || peek(l) == 'b');
	let fraction = false;
	for (true) {
		const c = peek(l);
		if (is_name(c)) {
			advance(l);
		} else if ((c == '+' || c == '-') && !prefixed
				&& l.off + 1 < len(l.data)
				&& (l.data[l.off - 1] == 'e'
					|| l.data[l.off - 1] == 'E')
				&& ascii::isdigit(l.data[l.off + 1]: u32: rune)) {
			advance(l);
		} else if (c == '.' && !prefixed && !fraction && !l.after_dot
				&& l.off + 1 < len(l.data)
				&& ascii::isdigit(l.data[l.off + 1]: u32: rune)
				&& only_digits(text(l, start))) {
			fraction = true;
			advance(l);
		} else {
			break;
		};
	};
	const literal = text(l, start);
	if (is_float_literal(literal)) {
		match (parse_float(literal)) {
		case float_number =>
			return token { kind = kind::NUMBER, pos = pos,
				text = literal };
		case bad_number =>
			return source::diag { at = pos, msg = "neplatné číslo" }: error;
		};
	};
	match (parse_number(literal)) {
	case number => void;
	case bad_number =>
		const leading_zero = l.data[start] == '0'
			&& l.off - start > 1
			&& ascii::isdigit(l.data[start + 1]: u32: rune);
		return source::diag {
			at = pos,
			msg = if (leading_zero) "číslo nesmí začínat nulou"
				else "neplatné číslo",
		}: error;
	case out_of_range =>
		return source::diag {
			at = pos,
			msg = "číslo je mimo rozsah",
		}: error;
	};
	return token { kind = kind::NUMBER, pos = pos, text = literal };
};

// "&", "&&", "&=" a "&&=" (podobně "|" a "^")
fn doubled(
	l: *lexer,
	second: rune,
	pair: kind,
	pair_assign: kind,
	single: kind,
	single_assign: kind,
) kind = {
	if (peek(l) == second) {
		advance(l);
		return follow(l, '=', pair_assign, pair);
	};
	return follow(l, '=', single_assign, single);
};

// "<", "<<", "<=" a "<<=" (podobně ">")
fn angle(
	l: *lexer,
	second: rune,
	shift: kind,
	shift_assign: kind,
	single: kind,
	single_assign: kind,
) kind = {
	if (peek(l) == second) {
		advance(l);
		return follow(l, '=', shift_assign, shift);
	};
	return follow(l, '=', single_assign, single);
};

// Dvouznakový token, pokud následuje second, jinak jednoznakový.
fn follow(l: *lexer, second: rune, pair: kind, single: kind) kind = {
	if (peek(l) != second) {
		return single;
	};
	advance(l);
	return pair;
};

fn only_digits(s: str) bool = {
	for (let c .. strings::toutf8(s)) {
		if (!ascii::isdigit(c: u32: rune) && c != '_') {
			return false;
		};
	};
	return true;
};

fn is_name(r: rune) bool = ascii::isalnum(r) || r == '_';

fn text(l: *lexer, start: size) str =
	strings::fromutf8_unsafe(l.data[start..l.off]);

fn keyword(word: str) kind = {
	return switch (word) {
	case "break" =>
		yield kind::BREAK;
	case "case" =>
		yield kind::CASE;
	case "const" =>
		yield kind::CONST;
	case "continue" =>
		yield kind::CONTINUE;
	case "def" =>
		yield kind::DEF;
	case "else" =>
		yield kind::ELSE;
	case "export" =>
		yield kind::EXPORT;
	case "false" =>
		yield kind::FALSE;
	case "fn" =>
		yield kind::FN;
	case "for" =>
		yield kind::FOR;
	case "if" =>
		yield kind::IF;
	case "len" =>
		yield kind::LEN;
	case "let" =>
		yield kind::LET;
	case "return" =>
		yield kind::RETURN;
	case "struct" =>
		yield kind::STRUCT;
	case "enum" =>
		yield kind::ENUM;
	case "switch" =>
		yield kind::SWITCH;
	case "true" =>
		yield kind::TRUE;
	case "type" =>
		yield kind::TYPE;
	case "use" =>
		yield kind::USE;
	case "yield" =>
		yield kind::YIELD;
	case "defer" =>
		yield kind::DEFER;
	case "null" =>
		yield kind::NULL;
	case "nullable" =>
		yield kind::NULLABLE;
	case "is" =>
		yield kind::IS;
	case "as" =>
		yield kind::AS;
	case "match" =>
		yield kind::MATCH;
	case =>
		yield kind::IDENT;
	};
};
