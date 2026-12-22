// A game as text: version, seed, random state, where Dude is, wounds, misled steps, the stacks, then a digit for
// every door (1 open), item (1 taken) and rat (1 dead, 2 dead and its tail taken). The rest comes from the seed.
// Raise SAVE_VERSION if the world is made differently or the fields change.
package game

import "core:fmt"
import "core:strconv"
import "core:strings"

SAVE_VERSION :: 1
SAVE_BYTES :: 1200

// "" when no game is being played.
save_game :: proc(g: ^Game, buf: []u8) -> string {
	if !g.playing do return ""
	w := &g.world
	b := strings.builder_from_bytes(buf)
	fmt.sbprintf(&b, "%d %d %d %d %d %d %d %d %d", SAVE_VERSION, w.seed, w.rng, g.at.room, g.at.column, g.at.row, g.wounds, g.misled, g.kinds)
	for s in g.stacks[:g.kinds] do fmt.sbprintf(&b, " %d %d", int(s.type), s.count)
	strings.write_byte(&b, ' ')
	for f in w.features[5:w.feature_count] do strings.write_byte(&b, f.open ? '1' : '0')
	strings.write_byte(&b, ' ')
	for item in w.items[:w.item_count] do strings.write_byte(&b, item.taken ? '1' : '0')
	strings.write_byte(&b, ' ')
	for rat, i in w.rats do strings.write_byte(&b, !rat.dead ? '0' : !w.items[TAILS + i].taken ? '1' : '2')
	return strings.to_string(b)
}

// False, and no game, if anything about the save is wrong.
load_game :: proc(g: ^Game, text: string) -> bool {
	g.playing = false
	if !parse_game(g, text) do return false
	g.playing = true
	return true
}

@(private)
parse_game :: proc(g: ^Game, text: string) -> bool {
	rest := text
	number :: proc(rest: ^string, limit: u64) -> (value: u64, ok: bool) {
		word := strings.split_iterator(rest, " ") or_return
		value = strconv.parse_u64(word, 10) or_return
		return value, value <= limit
	}
	w := &g.world
	version := number(&rest, 1000) or_return
	if version != SAVE_VERSION do return false
	seed := number(&rest, max(u64)) or_return
	rng := number(&rest, max(u64)) or_return
	g.at.room = int(number(&rest, TOWN_ROOM) or_return)
	size := u64(room_size(g.at.room))
	g.at.column = int(number(&rest, size - 1) or_return)
	g.at.row = int(number(&rest, size - 1) or_return)
	g.wounds = int(number(&rest, HIT_POINTS - 1) or_return)
	g.misled = int(number(&rest, HERRINGS * MISLED_FOR) or_return)
	g.kinds = int(number(&rest, len(Item_Type)) or_return)
	seen: bit_set[Item_Type]
	for &s in g.stacks[:g.kinds] {
		s.type = Item_Type(number(&rest, len(Item_Type) - 1) or_return)
		s.count = int(number(&rest, MAXIMUM_ITEMS) or_return)
		if s.type in seen do return false
		seen += {s.type}
	}
	doors := strings.split_iterator(&rest, " ") or_return
	items := strings.split_iterator(&rest, " ") or_return
	rats := strings.split_iterator(&rest, " ") or_return
	if rest != "" || len(rats) != RATS do return false
	generate(w, seed)
	w.rng = rng
	if len(doors) != w.feature_count - 5 || len(items) != w.item_count do return false
	for i in 0 ..< len(doors) {
		if doors[i] != '0' && doors[i] != '1' do return false
		if doors[i] == '0' do continue
		w.features[5 + i].open = true
		cell_at(w, w.features[5 + i].at).feature = 0
	}
	for i in 0 ..< len(items) {
		if items[i] != '0' && items[i] != '1' do return false
		if items[i] == '0' do continue
		w.items[i].taken = true
		cell_at(w, w.items[i].at).item = 0
	}
	for i in 0 ..< len(rats) {
		if rats[i] < '0' || rats[i] > '2' do return false
		if rats[i] == '0' do continue
		w.rats[i].dead = true
		c := cell_at(w, w.rats[i].at)
		c.rat = 0
		drop_tail(w, i)
		if rats[i] == '2' {
			w.items[TAILS + i].taken = true
			c.item = 0
		}
	}
	here := cell_at(w, g.at)
	stairs := here.feature == u16(Feature_Type.Stairs_Down) + 1 || here.feature == u16(Feature_Type.Stairs_Up) + 1
	return here.terrain in WALKABLE && here.rat == 0 && here.item == 0 && (here.feature == 0 || stairs)
}
