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
	COLON, // :
	COMMA, // ,
	DOUBLE_COLON, // ::
	EQUAL, // =
	EQUAL_EQUAL, // ==
	GREATER, // >
	GREATER_EQUAL, // >=
	LBRACE, // {
	LESS, // <
	LESS_EQUAL, // <=
	LPAREN, // (
	MINUS, // -
	NOT_EQUAL, // !=
	PERCENT, // %
	PLUS, // +
	RBRACE, // }
	RPAREN, // )
	SEMICOLON, // ;
	SLASH, // /
	STAR, // *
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
