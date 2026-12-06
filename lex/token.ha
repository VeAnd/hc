use source;

export type kind = enum {
	// klíčová slova
	BREAK,
	CASE,
	CONST,
	CONTINUE,
	DEF,
	ELSE,
	EXPORT,
	FALSE,
	FN,
	FOR,
	IF,
	LEN,
	LET,
	RETURN,
	STRUCT,
	ENUM,
	SWITCH,
	TRUE,
	TYPE,
	USE,
	YIELD,
	DEFER,
	NULL,
	NULLABLE,
	IS,
	AS,
	MATCH,
	// atributy
	ATTR_SYMBOL, // @symbol
	ATTR_TEST, // @test
	ATTR_UNDEFINED, // @undefined
	ATTR_PACKED, // @packed
	ATTR_INIT, // @init
	ATTR_FINI, // @fini
	// interpunkce
	AMPERSAND, // &
	AMPERSAND_EQUAL, // &=
	AND_AND, // &&
	AND_AND_EQUAL, // &&=
	CARET, // ^
	CARET_CARET, // ^^
	CARET_CARET_EQUAL, // ^^=
	CARET_EQUAL, // ^=
	COLON, // :
	COMMA, // ,
	DOT, // .
	DOUBLE_COLON, // ::
	DOUBLE_DOT, // ..
	ELLIPSIS, // ...
	EQUAL, // =
	EQUAL_EQUAL, // ==
	FAT_ARROW, // =>
	EXCLAMATION, // !
	QUESTION, // ?
	GREATER, // >
	GREATER_EQUAL, // >=
	GREATER_GREATER, // >>
	GREATER_GREATER_EQUAL, // >>=
	LBRACE, // {
	LBRACKET, // [
	LESS, // <
	LESS_EQUAL, // <=
	LESS_LESS, // <<
	LESS_LESS_EQUAL, // <<=
	LPAREN, // (
	MINUS, // -
	MINUS_EQUAL, // -=
	NOT_EQUAL, // !=
	OR_OR, // ||
	OR_OR_EQUAL, // ||=
	PERCENT, // %
	PERCENT_EQUAL, // %=
	PIPE, // |
	PIPE_EQUAL, // |=
	PLUS, // +
	PLUS_EQUAL, // +=
	RBRACE, // }
	RBRACKET, // ]
	RPAREN, // )
	SEMICOLON, // ;
	SLASH, // /
	SLASH_EQUAL, // /=
	STAR, // *
	STAR_EQUAL, // *=
	TILDE, // ~
	// ostatní
	IDENT,
	NUMBER, // text i s příponou, hodnotu určí parse_number()
	RUNE, // text i s apostrofy, hodnotu určí rune_value()
	STRING, // text i s oddělovači, hodnotu složí unquote()
	EOF,
};

export type token = struct {
	kind: kind,
	pos: source::pos,
	text: str, // ukazuje do zdrojových dat, neuvolňovat
};
