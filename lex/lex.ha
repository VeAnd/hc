use ascii;
use source;
use strings;

export type lexer = struct {
	data: []u8,
	off: size,
	pos: source::pos, // pozice znaku na offsetu off; col se počítá v bajtech
};

export type error = !source::diag;

// Lexer si data jen půjčuje, musí žít déle než jeho tokeny.
export fn init(data: []u8, file: source::file_id) lexer = {
	return lexer {
		data = data,
		off = 0,
		pos = source::pos { file = file, line = 1, col = 1 },
	};
};

// Vrátí další token. Na konci vstupu vrací opakovaně EOF.
export fn next(l: *lexer) (token | error) = {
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
		for (ascii::isdigit(peek(l))) {
			advance(l);
		};
		if (is_name(peek(l))) {
			return source::diag {
				at = pos,
				msg = "neplatné číslo",
			}: error;
		};
		const number = text(l, start);
		if (len(number) > 1 && strings::hasprefix(number, "0")) {
			return source::diag {
				at = pos,
				msg = "číslo nesmí začínat nulou",
			}: error;
		};
		return token {
			kind = kind::NUMBER,
			pos = pos,
			text = number,
		};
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
		yield follow(l, '=', kind::EQUAL_EQUAL, kind::EQUAL);
	case '<' =>
		yield follow(l, '=', kind::LESS_EQUAL, kind::LESS);
	case '>' =>
		yield follow(l, '=', kind::GREATER_EQUAL, kind::GREATER);
	case '!' =>
		yield follow(l, '=', kind::NOT_EQUAL, kind::EXCLAMATION);
	case '&' =>
		yield follow(l, '&', kind::AND_AND, kind::AMPERSAND);
	case '|' =>
		// samotné "|" zatím neumíme
		if (peek(l) != '|') {
			return source::diag {
				at = pos,
				msg = "neočekávaný znak",
			}: error;
		};
		advance(l);
		yield kind::OR_OR;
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
	if (word != "@symbol") {
		return source::diag {
			at = pos,
			msg = "neznámý atribut",
		}: error;
	};
	return token { kind = kind::ATTR_SYMBOL, pos = pos, text = word };
};

// Dvouznakový token, pokud následuje second, jinak jednoznakový.
fn follow(l: *lexer, second: rune, pair: kind, single: kind) kind = {
	if (peek(l) != second) {
		return single;
	};
	advance(l);
	return pair;
};

fn is_name(r: rune) bool = ascii::isalnum(r) || r == '_';

fn text(l: *lexer, start: size) str =
	strings::fromutf8_unsafe(l.data[start..l.off]);

fn keyword(word: str) kind = {
	return switch (word) {
	case "break" =>
		yield kind::BREAK;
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
	case "true" =>
		yield kind::TRUE;
	case "type" =>
		yield kind::TYPE;
	case "use" =>
		yield kind::USE;
	case =>
		yield kind::IDENT;
	};
};
