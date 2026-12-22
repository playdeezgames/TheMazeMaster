#+build !js
package game

import "core:math/rand"
import "core:testing"

pick :: proc(t: ^testing.T, g: ^Game, text: string, loc := #caller_location) -> bool {
	for c, i in g.view.choices[:g.view.options] {
		if c.text == text {
			choose(g, i, 7)
			return true
		}
	}
	testing.expectf(t, false, "%q not offered", text, loc = loc)
	return false
}

begin :: proc(seed: u64) -> ^Game {
	g := new(Game)
	start(g)
	new_game(g, seed)
	return g
}

round_trip :: proc(t: ^testing.T, g, copy_to: ^Game, loc := #caller_location) {
	buf: [SAVE_BYTES]u8
	text := save_game(g, buf[:])
	if text == "" do return
	testing.expect(t, load_game(copy_to, text), loc = loc)
	copy_to.view = g.view
	copy_to.screen = g.screen
	copy_to.target = g.target
	copy_to.bistro = g.bistro
	for i in g.kinds ..< len(g.stacks) do copy_to.stacks[i] = g.stacks[i] // what is past `kinds` is not kept
	testing.expect(t, g^ == copy_to^, loc = loc)
}

@(test)
worlds :: proc(t: ^testing.T) {
	w := new(World)
	defer free(w)
	for seed in 0 ..< 200 {
		generate(w, u64(seed))
		links, dead_ends := 0, 0
		for exits, room in w.exits {
			links += card(exits)
			if card(exits) == 1 do dead_ends += 1
			for d in exits {
				next, ok := neighbor(room, d)
				testing.expect(t, ok && opposite(d) in w.exits[next])
			}
			for c in w.cells[room][:ROOM * ROOM] do testing.expect(t, c.terrain != .Empty)
		}
		testing.expect_value(t, links, 2 * (MAZE * MAZE - 1)) // no loops
		testing.expect_value(t, w.feature_count, 5 + dead_ends)
		counts: [Item_Type]int
		for item in w.items[:w.item_count] {
			counts[item.type] += 1
			exits := card(w.exits[item.at.room])
			if item.type == .MacGuffin || item.type == .Red_Herring do testing.expect_value(t, exits, 1)
			if item.type == .Key do testing.expect(t, exits > 1)
		}
		testing.expect_value(t, counts, [Item_Type]int{.Rat_Tail = 0, .Meatball = 128, .Penny = 256, .MacGuffin = 1, .Red_Herring = 15, .Key = dead_ends})
		// Every cell on the edge that can be walked on leads to one that can be, on the other side.
		for exits, room in w.exits {
			for i in 0 ..< ROOM * ROOM {
				p := Position{room, i % ROOM, i / ROOM}
				if cell_at(w, p).terrain not_in WALKABLE do continue
				for d in Direction {
					x := p.column + STEP_X[d]
					y := p.row + STEP_Y[d]
					if x >= 0 && y >= 0 && x < ROOM && y < ROOM do continue
					testing.expect(t, d in exits)
					next, _ := neighbor(room, d)
					testing.expect(t, cell_at(w, {next, (x + ROOM) % ROOM, (y + ROOM) % ROOM}).terrain in WALKABLE)
				}
			}
		}
	}
}

SPOTS :: (MAZE * MAZE + 1) * TOWN * TOWN
spot :: proc(p: Position) -> int {return (p.room * TOWN + p.row) * TOWN + p.column}

Goal :: enum {Key, Door, Prize, Down, Up, Quest, Meatball}

// The shortest way to the goal, around rats if there is a way around. The steps are last first.
way_to :: proc(g: ^Game, goal: Goal, past_rats: bool, path: ^[dynamic]Direction) -> bool {
	w := &g.world
	@(static) from: [SPOTS]i8 // the way that led here
	@(static) before: [SPOTS]i32 // the place in the queue it led from
	@(static) queue: [SPOTS]Position
	from = -1
	head, tail := 0, 1
	queue[0] = g.at
	from[spot(g.at)] = 4
	for head < tail {
		p := queue[head]
		head += 1
		for d in Direction {
			q := Position{p.room, p.column + STEP_X[d], p.row + STEP_Y[d]}
			size := room_size(p.room)
			if q.column < 0 || q.row < 0 || q.column >= size || q.row >= size {
				next, _ := neighbor(p.room, d)
				q = {next, (q.column + ROOM) % ROOM, (q.row + ROOM) % ROOM}
			}
			c := cell_at(w, q)
			if c.terrain not_in WALKABLE || from[spot(q)] >= 0 || c.rat != 0 && !past_rats do continue
			hit := false
			if c.feature != 0 {
				type := w.features[c.feature - 1].type
				hit = goal == .Door && (type == .NS_Door || type == .EW_Door) || goal == .Down && type == .Stairs_Down || goal == .Up && type == .Stairs_Up || goal == .Quest && type == .Quest_Giver
				if !hit do continue
			} else if c.item != 0 {
				type := w.items[c.item - 1].type
				hit = goal == .Key && type == .Key || goal == .Meatball && type == .Meatball || goal == .Prize && (type == .MacGuffin || type == .Red_Herring)
			}
			if hit {
				append(path, d)
				for at := head - 1; at != 0; at = int(before[spot(queue[at])]) do append(path, Direction(from[spot(queue[at])]))
				return true
			}
			from[spot(q)] = i8(d)
			before[spot(q)] = i32(head - 1)
			queue[tail] = q
			tail += 1
		}
	}
	return false
}

// Plays through the same moves and menus as anyone would: a key, a door, whatever is behind it, until it is the
// MacGuffin, then to town.
bot :: proc(t: ^testing.T, g, spare: ^Game) -> (won: bool, steps: int) {
	path: [dynamic]Direction
	defer delete(path)
	for ; steps < 30000 && g.playing; steps += 1 {
		if steps % 499 == 0 do round_trip(t, g, spare)
		#partial switch g.screen {
		case .Pick_Up:
			clear(&path)
			pick(t, g, "Yes")
		case .Fight:
			clear(&path)
			if g.view.choices[0].text == "Attack" && g.wounds > 0 && count_of(g, .Meatball) > 0 {
				pick(t, g, "Use...")
				pick(t, g, "Köttbulle")
				pick(t, g, "Ok")
			} else {
				choose(g, 0, 0)
			}
		case .Play:
			if len(path) > 0 {
				move(g, g.misled > 0 ? opposite(pop(&path)) : pop(&path))
				continue
			}
			goals: []Goal
			switch {
			case count_of(g, .MacGuffin) > 0: goals = g.at.room == TOWN_ROOM ? {.Quest} : {.Up}
			case g.wounds > 0 || count_of(g, .Meatball) < 6: goals = {.Meatball, .Prize, .Key, .Door}
			case: goals = {.Prize, count_of(g, .Key) > 0 ? .Door : .Key, .Meatball}
			}
			found := false
			search: for past in ([]bool{false, true}) {
				for goal in goals {
					if goal == .Door && count_of(g, .Key) == 0 do continue
					found = way_to(g, goal, past, &path)
					if found do break search
				}
			}
			if !found {
				testing.expect(t, false, "nowhere to go")
				return
			}
		case: return
		}
	}
	return !g.playing && g.view.count > 0 && g.view.lines[g.view.count - 1].text == "You win!", steps
}

@(test)
can_be_won :: proc(t: ^testing.T) {
	spare := new(Game)
	defer free(spare)
	wins := 0
	for seed in 0 ..< 12 {
		g := begin(u64(seed) * 7919)
		defer free(g)
		won, _ := bot(t, g, spare)
		if won do wins += 1
	}
	testing.expectf(t, wins >= 8, "%d of 12", wins)
}

@(test)
town :: proc(t: ^testing.T) {
	g := begin(5)
	defer free(g)
	w := &g.world
	beside :: proc(g: ^Game, type: Feature_Type) -> Direction { // stands next to it, on open ground
		f := g.world.features[type].at
		for d in Direction {
			p := Position{f.room, f.column + STEP_X[d], f.row + STEP_Y[d]}
			c := cell_at(&g.world, p)
			if c.terrain not_in WALKABLE || c.feature != 0 || c.item != 0 || c.rat != 0 do continue
			g.at = p
			return opposite(d)
		}
		return .North
	}
	testing.expect_value(t, g.at, w.features[Feature_Type.Stairs_Up].at)
	move(g, beside(g, .Stairs_Up))
	testing.expect_value(t, g.at, w.features[Feature_Type.Stairs_Down].at)
	move(g, beside(g, .Quest_Giver))
	testing.expect_value(t, g.view.lines[0].text, "Please get the MacGuffin from the dungeon!")
	pick(t, g, "Ok")
	add_items(g, .Rat_Tail, 9)
	add_items(g, .Penny, 1)
	move(g, beside(g, .Knacker))
	pick(t, g, "Trade")
	pick(t, g, "Rat Tailx5 -> Pennyx1")
	pick(t, g, "Trade")
	testing.expect_value(t, g.view.options, 1) // four tails are not enough
	pick(t, g, "Never Mind")
	pick(t, g, "Leave")
	move(g, beside(g, .Chef))
	testing.expect_value(t, g.view.lines[0].text, "Yer in the Bork Bork Bork Bistro.")
	pick(t, g, "Trade")
	pick(t, g, "Pennyx2 -> Köttbullex1")
	pick(t, g, "Leave")
	testing.expect(t, count_of(g, .Rat_Tail) == 4 && count_of(g, .Penny) == 0 && count_of(g, .Meatball) == 1)
	add_items(g, .Red_Herring, 1)
	g.wounds = 1
	pick(t, g, "Menu")
	pick(t, g, "Inventory")
	testing.expect_value(t, g.view.count, 4)
	pick(t, g, "Use...")
	pick(t, g, "Köttbulle")
	testing.expect_value(t, g.view.lines[1].text, "Dude now has 3 HP.")
	pick(t, g, "Ok")
	pick(t, g, "Use...")
	pick(t, g, "Red Herring")
	pick(t, g, "Ok")
	pick(t, g, "Use...")
	pick(t, g, "Red Herring") // still listed, as in 2023
	testing.expect_value(t, g.view.lines[0].text, "Dude doesn't have any Red Herring.")
	pick(t, g, "Ok")
	pick(t, g, "Back To Game")
	pick(t, g, "Status")
	testing.expect_value(t, g.view.lines[1].text, "HP 3/3")
	pick(t, g, "Ok")
	pick(t, g, "Back To Game")
	d := beside(g, .Quest_Giver)
	at := g.at
	move(g, opposite(d)) // misled: walks into the quest giver
	testing.expect(t, g.at == at && g.screen == .Read && g.misled == 9)
	pick(t, g, "Ok")
	add_items(g, .MacGuffin, 1)
	move(g, opposite(d))
	testing.expect(t, !g.playing && g.view.lines[0].text == "You win!")
	pick(t, g, "Ok")
	testing.expect_value(t, g.screen, Screen.Title)
}

@(test)
bad_saves :: proc(t: ^testing.T) {
	g := begin(11)
	defer free(g)
	spare := new(Game)
	defer free(spare)
	buf: [SAVE_BYTES]u8
	good := save_game(g, buf[:])
	testing.expect(t, load_game(spare, good))
	for n in 0 ..< len(good) do testing.expectf(t, !load_game(spare, good[:n]), "%d", n)
	state := rand.create(3)
	context.random_generator = rand.default_random_generator(&state)
	letters := " 0123456789x-"
	for _ in 0 ..< 500 { // a changed character is refused or still a game that can be saved
		bad: [SAVE_BYTES]u8
		copy(bad[:], good)
		bad[rand.int_max(len(good))] = letters[rand.int_max(len(letters))]
		if load_game(spare, string(bad[:len(good)])) {
			again: [SAVE_BYTES]u8
			testing.expect(t, load_game(spare, save_game(spare, again[:])))
		}
	}
}
