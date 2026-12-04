// Chybná práce s pamětí, hc musí program odmítnout: alloc() může selhat,
// výsledek se proto nedá použít jako ukazatel bez ? nebo !.

export fn answer() int = {
	const p: *int = alloc(5);
	return *p;
};
