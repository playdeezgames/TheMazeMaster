// The dungeon: an 8 by 8 maze of rooms, the town, and what is lying, standing and locked in them. Everything
// is made from the seed, in the order the original made it, so a save only holds the seed and what changed.
package game

Direction :: enum u8 {North, East, South, West}
@(rodata)
STEP_X := [Direction]int{.North = 0, .East = 1, .South = 0, .West = -1}
@(rodata)
STEP_Y := [Direction]int{.North = -1, .East = 0, .South = 1, .West = 0}
opposite :: proc(d: Direction) -> Direction {return Direction((u8(d) + 2) % 4)}

MAZE :: 8 // rooms across and down
ROOM :: 15 // cells across and down
TOWN :: 21
TOWN_ROOM :: MAZE * MAZE // the index after the last maze room
RATS :: 192
MEATBALLS :: 128
PENNIES :: 256
HERRINGS :: 15
MAXIMUM_DOORS :: MAZE * MAZE
MAXIMUM_ITEMS :: MEATBALLS + PENNIES + 1 + HERRINGS + MAXIMUM_DOORS // one key a door
TAILS :: MAXIMUM_ITEMS // where in `items` the tails of dead rats start, in the order of `rats`

Terrain :: enum u8 {
	Empty,
	Wall_North, Wall_East, Wall_South, Wall_West,
	Inside_Northeast, Inside_Southeast, Inside_Southwest, Inside_Northwest,
	Outside_Northeast, Outside_Southeast, Outside_Southwest, Outside_Northwest,
	Door_North, Door_East, Door_South, Door_West,
	Solid, Floor, Blood,
	Grass,
	Fence_North, Fence_East, Fence_South, Fence_West,
	Fence_Northeast, Fence_Southeast, Fence_Southwest, Fence_Northwest,
}
WALKABLE :: bit_set[Terrain]{.Door_North, .Door_East, .Door_South, .Door_West, .Floor, .Blood, .Grass}

Item_Type :: enum u8 {Rat_Tail, Meatball, Penny, MacGuffin, Red_Herring, Key}
Feature_Type :: enum u8 {Stairs_Down, Quest_Giver, Knacker, Chef, Stairs_Up, NS_Door, EW_Door} // the order they are made in

Position :: struct {room, column, row: int}
Item :: struct {type: Item_Type, at: Position, taken: bool}
Rat :: struct {at: Position, dead: bool}
Feature :: struct {type: Feature_Type, at: Position, open: bool} // `open` for doors

// What is on a cell, as an index plus one; 0 is nothing.
Cell :: struct {terrain: Terrain, item, rat, feature: u16}

World :: struct {
	seed:          u64,
	rng:           u64,
	exits:         [MAZE * MAZE]bit_set[Direction],
	chamber:       [MAZE * MAZE]bool,
	cells:         [MAZE * MAZE + 1][TOWN * TOWN]Cell,
	features:      [5 + MAXIMUM_DOORS]Feature, // the first five are in the order of `Feature_Type`
	feature_count: int,
	items:         [MAXIMUM_ITEMS + RATS]Item,
	item_count:    int, // without the tails
	rats:          [RATS]Rat,
}

room_size :: proc(room: int) -> int {return room == TOWN_ROOM ? TOWN : ROOM}

cell_at :: proc(w: ^World, p: Position) -> ^Cell {return &w.cells[p.room][p.column + p.row * room_size(p.room)]}

// low to high, both included.
roll :: proc(w: ^World, low, high: int) -> int {
	w.rng += 0x9E3779B97F4A7C15 // splitmix64
	z := w.rng
	z = (z ~ (z >> 30)) * 0xBF58476D1CE4E5B9
	z = (z ~ (z >> 27)) * 0x94D049BB133111EB
	z ~= z >> 31
	return low + int((z >> 32) % u64(high - low + 1))
}

generate :: proc(w: ^World, seed: u64) {
	w^ = {seed = seed, rng = seed}
	for { // the stairs up need a passageway; nearly every maze has one
		make_maze(w)
		make_rooms(w)
		passageway := false
		for c in w.chamber do passageway |= !c
		if passageway do break
	}
	make_town(w)
	place_in_room(w, .Stairs_Down, TOWN_ROOM)
	place_in_room(w, .Quest_Giver, TOWN_ROOM)
	place_in_room(w, .Knacker, TOWN_ROOM)
	place_in_room(w, .Chef, TOWN_ROOM)
	passageways: [MAZE * MAZE]int
	count := 0
	for c, room in w.chamber do if !c {
		passageways[count] = room
		count += 1
	}
	place_in_room(w, .Stairs_Up, passageways[roll(w, 0, count - 1)])
	doors := make_doors(w)
	for _ in 0 ..< MEATBALLS do place_item(w, .Meatball, 1, 4)
	for _ in 0 ..< PENNIES do place_item(w, .Penny, 1, 4)
	place_item(w, .MacGuffin, 1, 1)
	for _ in 0 ..< HERRINGS do place_item(w, .Red_Herring, 1, 1)
	for _ in 0 ..< doors do place_item(w, .Key, 2, 4)
	for &rat, i in w.rats {
		rat.at.room = roll(w, 0, MAZE * MAZE - 1)
		for {
			rat.at.column = roll(w, 1, ROOM - 2)
			rat.at.row = roll(w, 1, ROOM - 2)
			if can_spawn(cell_at(w, rat.at)) do break
		}
		cell_at(w, rat.at).rat = u16(i + 1)
	}
}

@(private)
can_spawn :: proc(c: ^Cell) -> bool {
	return c.item == 0 && c.rat == 0 && c.feature == 0 && c.terrain in WALKABLE
}

@(private)
neighbor :: proc(room: int, d: Direction) -> (next: int, ok: bool) {
	column := room % MAZE + STEP_X[d]
	row := room / MAZE + STEP_Y[d]
	return column + row * MAZE, column >= 0 && row >= 0 && column < MAZE && row < MAZE
}

@(private)
make_maze :: proc(w: ^World) {
	State :: enum u8 {Outside, Frontier, Inside}
	state: [MAZE * MAZE]State
	w.exits = {}
	first := roll(w, 0, MAZE * MAZE - 1)
	state[first] = .Inside
	for d in Direction do if next, ok := neighbor(first, d); ok do state[next] = .Frontier
	for _ in 1 ..< MAZE * MAZE {
		room := roll(w, 0, MAZE * MAZE - 1)
		for state[room] != .Frontier do room = roll(w, 0, MAZE * MAZE - 1)
		for {
			d := Direction(roll(w, 0, 3))
			next, ok := neighbor(room, d)
			if !ok || state[next] != .Inside do continue
			w.exits[room] += {d}
			w.exits[next] += {opposite(d)}
			break
		}
		state[room] = .Inside
		for d in Direction do if next, ok := neighbor(room, d); ok && state[next] == .Outside do state[next] = .Frontier
	}
}

@(private)
make_rooms :: proc(w: ^World) {
	@(static, rodata) chamber_chance := [5]int{0, 100, 50, 75, 25} // by the number of exits
	for exits, room in w.exits {
		w.chamber[room] = roll(w, 0, 99) < chamber_chance[card(exits)]
		index := transmute(u8)exits
		lay(w, room, w.chamber[room] ? CHAMBERS[index] : PASSAGEWAYS[index])
	}
	// A dead end gets a doorway one cell wide, on both sides.
	for exits, room in w.exits {
		if card(exits) != 1 do continue
		for d in exits {
			next, _ := neighbor(room, d)
			lay(w, room, door_piece(w, room, d))
			lay(w, next, door_piece(w, next, opposite(d)))
		}
	}
	door_piece :: proc(w: ^World, room: int, d: Direction) -> string {
		return w.chamber[room] ? CHAMBER_DOORS[int(d)] : PASSAGEWAY_DOORS[int(d)]
	}
}

@(private)
lay :: proc(w: ^World, room: int, piece: string) {
	for i in 0 ..< len(piece) do if t := terrain_from(piece[i]); t != .Empty do w.cells[room][i].terrain = t
}

@(private)
terrain_from :: proc(c: u8) -> Terrain {
	letters := " nesw12345678NESW#.,"
	for i in 0 ..< len(letters) do if letters[i] == c do return Terrain(i)
	return .Empty
}

@(private)
make_town :: proc(w: ^World) {
	last := TOWN - 1
	for &c, i in w.cells[TOWN_ROOM] {
		column := i % TOWN
		row := i / TOWN
		switch {
		case column == 0 && row == 0: c.terrain = .Fence_Northwest
		case column == last && row == 0: c.terrain = .Fence_Northeast
		case column == 0 && row == last: c.terrain = .Fence_Southwest
		case column == last && row == last: c.terrain = .Fence_Southeast
		case row == 0: c.terrain = .Fence_North
		case row == last: c.terrain = .Fence_South
		case column == 0: c.terrain = .Fence_West
		case column == last: c.terrain = .Fence_East
		case: c.terrain = .Grass
		}
	}
}

@(private)
place_in_room :: proc(w: ^World, type: Feature_Type, room: int) {
	size := room_size(room)
	for {
		p := Position{room, roll(w, 0, size - 1), roll(w, 0, size - 1)}
		c := cell_at(w, p)
		if !can_spawn(c) || (c.terrain != .Grass && c.terrain != .Floor) do continue
		add_feature(w, type, p)
		return
	}
}

@(private)
add_feature :: proc(w: ^World, type: Feature_Type, p: Position) {
	w.features[w.feature_count] = {type = type, at = p}
	w.feature_count += 1
	cell_at(w, p).feature = u16(w.feature_count)
}

// Every dead end is locked, from the outside.
@(private)
make_doors :: proc(w: ^World) -> (count: int) {
	@(static, rodata) columns := [Direction]int{.North = ROOM / 2, .East = ROOM - 1, .South = ROOM / 2, .West = 0}
	@(static, rodata) rows := [Direction]int{.North = 0, .East = ROOM / 2, .South = ROOM - 1, .West = ROOM / 2}
	for exits, room in w.exits {
		if card(exits) != 1 do continue
		for d in exits {
			next, _ := neighbor(room, d)
			side := opposite(d)
			add_feature(w, side == .North || side == .South ? .NS_Door : .EW_Door, {next, columns[side], rows[side]})
			count += 1
		}
	}
	return
}

@(private)
place_item :: proc(w: ^World, type: Item_Type, minimum_exits, maximum_exits: int) {
	for {
		p := Position{roll(w, 0, MAZE * MAZE - 1), roll(w, 1, ROOM - 2), roll(w, 1, ROOM - 2)}
		exits := card(w.exits[p.room])
		if exits < minimum_exits || exits > maximum_exits || !can_spawn(cell_at(w, p)) do continue
		w.items[w.item_count] = {type = type, at = p}
		w.item_count += 1
		cell_at(w, p).item = u16(w.item_count)
		return
	}
}
