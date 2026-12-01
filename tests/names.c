/* Protistrana names.hc: symboly s tečkou vidí C přes __asm__. */
extern int counter __asm__("mod.counter");
int add(int x) __asm__("mod.sub.add");

int check(void) __asm__("c.check");

int check(void)
{
	if (add(40) != 42) return 5;
	counter++;
	return 0;
}
