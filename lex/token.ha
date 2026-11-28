use source;

export type kind = enum {
	// klíčová slova
	BREAK,
	CONST,
	CONTINUE,
	DEF,
	ELSE,
	EXPORT,
	FALSE,
	FN,
	FOR,
	IF,
	LET,
	RETURN,
	STRUCT,
	TRUE,
	TYPE,
	USE,
	// interpunkce
	AMPERSAND, // &
	AND_AND, // &&
	COLON, // :
	COMMA, // ,
	DOT, // .
	DOUBLE_COLON, // ::
	EQUAL, // =
	EQUAL_EQUAL, // ==
	EXCLAMATION, // !
	GREATER, // >
	GREATER_EQUAL, // >=
	LBRACE, // {
	LESS, // <
	LESS_EQUAL, // <=
	LPAREN, // (
	MINUS, // -
	MINUS_EQUAL, // -=
	NOT_EQUAL, // !=
	OR_OR, // ||
	PERCENT, // %
	PERCENT_EQUAL, // %=
	PLUS, // +
	PLUS_EQUAL, // +=
	RBRACE, // }
	RPAREN, // )
	SEMICOLON, // ;
	SLASH, // /
	SLASH_EQUAL, // /=
	STAR, // *
	STAR_EQUAL, // *=
	// ostatní
	IDENT,
	NUMBER,
	EOF,
};

export type token = struct {
	kind: kind,
	pos: source::pos,
	text: str, // ukazuje do zdrojových dat, neuvolňovat
};
