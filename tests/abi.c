/* Protistrana abi.hc: ověřuje, že hc předává struktury stejně jako C. */
#include <stdint.h>

typedef struct { int x, y; } point;
typedef struct { int a, b, c; } triple;
typedef struct { uint8_t tag; int64_t big; } mixed;
typedef struct { int64_t v[4]; } large;
typedef struct { uint8_t c[3]; } pixel;

point hc_swap(point p);
large hc_reverse(large l);
int64_t hc_pick(triple t, mixed m, pixel p);

int c_point(point p)
{
	return p.x - p.y;
}

triple c_triple(triple t, int k)
{
	t.a += k;
	t.b += k;
	t.c += k;
	return t;
}

mixed c_mixed(mixed m)
{
	m.tag++;
	m.big *= 2;
	return m;
}

large c_large(large l)
{
	for (int i = 0; i < 4; i++)
		l.v[i] *= 2;
	return l;
}

pixel c_pixel(pixel p)
{
	pixel r = {{p.c[2], p.c[1], p.c[0]}};
	return r;
}

int c_many(point a, point b, point c, point d, point e, point f, point g,
	int h)
{
	return a.x == 1 && a.y == 2 && b.x == 3 && b.y == 4 && c.x == 5
		&& c.y == 6 && d.x == 7 && d.y == 8 && e.x == 9 && e.y == 10
		&& f.x == 11 && f.y == 12 && g.x == 13 && g.y == 14 && h == 15;
}

/* C volá funkce přeložené hc. */
int c_callback(void)
{
	point p = {1, 2};
	point s = hc_swap(p);
	if (s.x != 2 || s.y != 1 || p.x != 1)
		return 7;
	large l = {{1, 2, 3, 4}};
	large r = hc_reverse(l);
	if (r.v[0] != 4 || r.v[1] != 3 || r.v[2] != 2 || r.v[3] != 1)
		return 8;
	triple t = {1, 2, 3};
	mixed m = {9, 1000};
	pixel q = {{4, 5, 6}};
	if (hc_pick(t, m, q) != 1009)
		return 9;
	return 42;
}
