// Modul ze dvou souborů. Soubor s platformou se vybírá podle značky.
use geom::util;

def SIZE: size = 3;

export type point = struct { x: int, y: int };
export type points = [SIZE]point;
export let calls: int = 0;
export const name: str = "vec";

export fn add(a: point, b: point) point = {
	calls += 1;
	return point { x = a.x + b.x, y = a.y + b.y };
};

// Neexportované jméno se v jiném modulu neobjeví.
fn hidden() int = 1;

export fn doubled(p: point) point =
	point { x = util::twice(p.x), y = util::twice(p.y) };

export fn total(p: *point) int = p.x + p.y + hidden() - 1;
