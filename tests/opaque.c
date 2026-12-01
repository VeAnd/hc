/* Protistrana opaque.hc. */
extern int count __asm__("opaque.count");
int twice(int *p) __asm__("opaque.twice");
int total __asm__("opaque.total") = 40;

int c_check(void)
{
	int value = 21;
	if (twice(&value) != 42) return 9;
	if (count != 2) return 10;
	return 0;
}
