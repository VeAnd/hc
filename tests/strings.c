/* Protistrana strings.hc: str je adresa bajtů, délka a kapacita. */
#include <stdbool.h>
#include <stddef.h>
#include <string.h>

typedef struct {
	const char *data;
	size_t length, capacity;
} str;

extern str c_visible;

static str from(const char *text, size_t length)
{
	str s = {text, length, length};
	return s;
}

bool c_same(str s, int id)
{
	static const struct { const char *text; size_t length; } cases[] = {
#define CASE(t) {t, sizeof(t) - 1}
		CASE("žluťoučký kůň"),
		CASE(""),
		CASE("a\0b"),
		CASE("\"uvozovky\" a \\ \t\001\177"),
	};
	const char *shared = "sdílený";
	if (c_visible.length != strlen(shared)
			|| memcmp(c_visible.data, shared, c_visible.length) != 0)
		return false;
	if (s.length != cases[id - 1].length || s.capacity != s.length)
		return false;
	/* prázdný řetězec nemá žádné bajty */
	if (s.length == 0)
		return s.data == NULL;
	return memcmp(s.data, cases[id - 1].text, s.length) == 0;
}

str c_greeting(void)
{
	return from("ahoj z C", 8);
}

void c_reset(str *s)
{
	*s = from("z C", 3);
}
