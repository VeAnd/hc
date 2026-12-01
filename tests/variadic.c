/* Protistrana variadic.hc. */
#include <stdarg.h>

int leading(int a, ...);

/* Sečte count argumentů typu int, užší typy se na int rozšiřují samy. */
long c_sum(int count, ...)
{
	va_list args;
	long total = 0;
	va_start(args, count);
	for (int i = 0; i < count; i++) {
		total += va_arg(args, int);
	}
	va_end(args);
	return total;
}

int c_pointers(int count, ...)
{
	va_list args;
	int total = 0;
	va_start(args, count);
	for (int i = 0; i < count; i++) {
		total += *va_arg(args, int *);
	}
	va_end(args);
	return total;
}

int c_check(void)
{
	return leading(30, 1.5, "x") == 30 ? 0 : 16;
}
