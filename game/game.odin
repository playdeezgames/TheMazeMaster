// The Maze Master: walking, fighting, trading and the menus. No JS in this package.
// `move` and `choose` run one step and leave what the page should show in `view`.
package game

import "core:fmt"

HIT_POINTS :: 3
MISLED_FOR :: 10

Screen :: enum u8 {Title, Play, Fight, Pick_Up, Menu, Abandon, Inventory, Status, Shoppe, Read}

Action :: enum u8 {
	Start, To_Title, To_Play, To_Menu, To_Inventory, To_Status, To_Abandon, Abandon,
	Attack, To_Fight, To_Use, Use, To_Shoppe, To_Trade, Trade, Pick_Up,
}
Choice :: struct {text: string, action: Action, item: Item_Type}
Style :: enum u8 {Text, Heading} // the page's CSS classes, in this order
Line :: struct {style: Style, text: string}

View :: struct {
	clear:   bool, // forget the lines so far
	map_on:  bool, // the map stays up during a fight
	lines:   [16]Line,
	count:   int,
	title:   string,
	choices: [8]Choice,
	options: int,
	tunes:   [3]string, // played one after another
	played:  int,
}

Stack :: struct {type: Item_Type, count: int}
Game :: struct {
	playing: bool,
	world:   World,
	at:      Position,
	wounds:  int,
	misled:  int, // steps left that go the wrong way
	stacks:  [len(Item_Type)]Stack, // in the order first picked up
	kinds:   int,
	target:  u16, // the rat being fought or the item offered, as an index plus one
	bistro:  bool, // which of the two shoppes
	screen:  Screen,
	view:    View,
}

@(rodata)
ITEM_NAMES := [Item_Type]string {
	.Rat_Tail = "Rat Tail", .Meatball = "Köttbulle", .Penny = "Penny",
	.MacGuffin = "MacGuffin", .Red_Herring = "Red Herring", .Key = "Key",
}

// The 2023 tunes, in the notation of BASIC's PLAY: Lnnn is milliseconds, then notes.
TITLE_TUNE :: "L500;C5;G4;E4;C4;E4;G4;C5"
PLAYER_HIT_TUNE :: "L500;B4"
PLAYER_MISS_TUNE :: "L500;B2"
RAT_HIT_TUNE :: "L500;G4"
RAT_MISS_TUNE :: "L500;G2"
KILL_TUNE :: "L250;C4;C4;C4;L500;G4"
DEATH_TUNE :: "L600;A3;A3;A3;L450;F3;C4;L600;A3;L450;F3;C4;L600;A3"
WIN_TUNE :: "L250;A4;A4;A4;A4;L500;F#4;L250;A4;B4;A4;G#4;L500;A4;F#4"

NEVER_MIND :: "Never Mind"

// After `load_game`, or for a new visit.
start :: proc(g: ^Game) {
	g.view = {}
	if g.playing {
		play(g)
	} else {
		title(g)
	}
}

new_game :: proc(g: ^Game, seed: u64) {
	generate(&g.world, seed)
	g.playing = true
	g.at = g.world.features[Feature_Type.Stairs_Up].at
	g.wounds = 0
	g.misled = 0
	g.stacks = {}
	g.kinds = 0
	play(g)
}

// An arrow key or the pad. Ignored when there is a menu up.
move :: proc(g: ^Game, way: Direction) {
	if g.screen != .Play do return
	free_all(context.temp_allocator)
	g.view = {}
	d := way
	if g.misled > 0 {
		d = opposite(d)
		g.misled -= 1
	}
	play(g)
	size := room_size(g.at.room)
	to := Position{g.at.room, g.at.column + STEP_X[d], g.at.row + STEP_Y[d]}
	if to.column < 0 || to.row < 0 || to.column >= size || to.row >= size {
		next, ok := neighbor(g.at.room, d)
		if g.at.room == TOWN_ROOM || !ok do return // there is always a wall in the way
		g.at = {next, (to.column + ROOM) % ROOM, (to.row + ROOM) % ROOM}
		return
	}
	c := cell_at(&g.world, to)
	if c.terrain not_in WALKABLE do return
	switch {
	case c.rat != 0:
		g.target = c.rat
		g.view.clear = false
		add_line(g, "FIGHTING Rat")
		add_health(g)
		fight_menu(g)
	case c.item != 0:
		g.target = c.item
		g.view.clear = false
		ask(g, .Pick_Up, fmt.tprintf("[olive]Pick up %s?[/]", ITEM_NAMES[g.world.items[c.item - 1].type]))
		offer(g, {text = "Yes", action = .Pick_Up})
		offer(g, {text = "No", action = .To_Play})
	case c.feature != 0:
		meet(g, c)
	case:
		g.at = to
	}
}

// Walking into something that does not move.
@(private)
meet :: proc(g: ^Game, c: ^Cell) {
	f := &g.world.features[c.feature - 1]
	switch f.type {
	case .Stairs_Down: g.at = g.world.features[Feature_Type.Stairs_Up].at
	case .Stairs_Up: g.at = g.world.features[Feature_Type.Stairs_Down].at
	case .Knacker, .Chef:
		g.bistro = f.type == .Chef
		shoppe(g)
	case .NS_Door, .EW_Door:
		if count_of(g, .Key) > 0 { // the door is gone; walking through it is the next step
			add_items(g, .Key, -1)
			f.open = true
			c.feature = 0
		}
	case .Quest_Giver:
		g.view = {}
		if count_of(g, .MacGuffin) > 0 {
			g.playing = false
			add_tune(g, WIN_TUNE)
			read(g, "You win!", .To_Title)
		} else {
			read(g, "Please get the MacGuffin from the dungeon!", .To_Play)
		}
		g.view.clear = true
	}
}

// `seed` is only used to start a new game. Strings in the view live in the temporary allocator until the next step.
choose :: proc(g: ^Game, index: int, seed: u64) {
	if index < 0 || index >= g.view.options do return
	c := g.view.choices[index]
	in_fight := g.screen == .Fight
	free_all(context.temp_allocator)
	g.view = {}
	switch c.action {
	case .Start: new_game(g, seed)
	case .To_Title: title(g)
	case .To_Play: play(g)
	case .To_Menu: menu(g)
	case .To_Inventory: inventory(g)
	case .To_Status:
		g.view.clear = true
		add_line(g, "Status:")
		read(g, fmt.tprintf("HP %d/%d", HIT_POINTS - g.wounds, HIT_POINTS), .To_Menu)
	case .To_Abandon:
		g.view.clear = true
		ask(g, .Abandon, "[red]Are you sure you want to abandon the game?[/]")
		offer(g, {text = "No", action = .To_Menu})
		offer(g, {text = "Yes", action = .Abandon})
	case .Abandon:
		g.playing = false
		title(g)
	case .Attack: attack(g)
	case .To_Fight: fight_menu(g)
	case .To_Use:
		g.view.map_on = in_fight
		ask(g, in_fight ? .Fight : .Inventory, "[olive]Use What?[/]")
		offer(g, {text = NEVER_MIND, action = in_fight ? .To_Fight : .To_Inventory})
		for s in g.stacks[:g.kinds] {
			if s.type == .Meatball || s.type == .Red_Herring && !in_fight do offer(g, {text = ITEM_NAMES[s.type], action = .Use, item = s.type})
		}
	case .Use:
		g.view.map_on = in_fight
		use(g, c.item)
		read(g, "", in_fight ? .To_Fight : .To_Inventory)
		if in_fight do g.screen = .Fight
	case .To_Shoppe: shoppe(g)
	case .To_Trade:
		ask(g, .Shoppe, "[olive]What would you like to trade?[/]")
		offer(g, {text = NEVER_MIND, action = .To_Shoppe})
		give, price, get := trade_of(g)
		if count_of(g, give) >= price {
			offer(g, {text = fmt.tprintf("%sx%d -> %sx1", ITEM_NAMES[give], price, ITEM_NAMES[get]), action = .Trade})
		}
	case .Trade:
		give, price, get := trade_of(g)
		add_items(g, give, -price)
		add_items(g, get, 1)
		shoppe(g)
	case .Pick_Up:
		item := &g.world.items[g.target - 1]
		item.taken = true
		cell_at(&g.world, item.at).item = 0
		add_items(g, item.type, 1)
		play(g)
	}
}

@(private)
attack :: proc(g: ^Game) {
	g.view.map_on = true
	add_line(g, "Dude attacks Rat")
	hit := swing(g, "Dude", "Rat")
	if hit {
		add_tune(g, PLAYER_HIT_TUNE)
		add_line(g, "Dude kills Rat")
		rat := &g.world.rats[g.target - 1]
		rat.dead = true
		cell_at(&g.world, rat.at).rat = 0
		drop_tail(&g.world, int(g.target - 1))
		add_tune(g, KILL_TUNE)
		ask(g, .Fight, "")
		offer(g, {text = "Victory!", action = .To_Play})
		return
	}
	add_tune(g, PLAYER_MISS_TUNE)
	add_line(g, "Rat attacks Dude")
	if swing(g, "Rat", "Dude") {
		add_tune(g, RAT_HIT_TUNE)
		g.wounds += 1
		if g.wounds == HIT_POINTS {
			add_line(g, "Rat kills Dude")
			add_tune(g, DEATH_TUNE)
			g.playing = false
			ask(g, .Fight, "")
			offer(g, {text = "Yer Dead!", action = .To_Title})
			return
		}
	} else {
		add_tune(g, RAT_MISS_TUNE)
	}
	add_health(g)
	fight_menu(g)
}

// Fists and teeth both hit on a six; nobody has any armor.
@(private)
swing :: proc(g: ^Game, attacker, defender: string) -> bool {
	hit := roll(&g.world, 1, 6) == 6
	add_line(g, fmt.tprintf("%s rolls %d", attacker, int(hit)))
	add_line(g, fmt.tprintf("%s rolls 0", defender))
	add_line(g, hit ? fmt.tprintf("%s hits for 1", attacker) : fmt.tprintf("%s misses", attacker))
	return hit
}

// A tail is one more item, after the ones the world was made with.
@(private)
drop_tail :: proc(w: ^World, rat: int) {
	w.items[TAILS + rat] = {type = .Rat_Tail, at = w.rats[rat].at}
	cell_at(w, w.rats[rat].at).item = u16(TAILS + rat + 1)
}

@(private)
use :: proc(g: ^Game, type: Item_Type) {
	if count_of(g, type) < 1 {
		add_line(g, fmt.tprintf("Dude doesn't have any %s.", ITEM_NAMES[type]))
		return
	}
	for &s in g.stacks[:g.kinds] do if s.type == type do s.count -= 1 // stays listed at 0
	if type == .Meatball {
		g.wounds = max(0, g.wounds - 1)
		add_line(g, fmt.tprintf("Dude eats %s.", ITEM_NAMES[type]))
		add_line(g, fmt.tprintf("Dude now has %d HP.", HIT_POINTS - g.wounds))
	} else {
		g.misled += MISLED_FOR
		add_line(g, "Dude feels like they are being mislead.")
	}
}

count_of :: proc(g: ^Game, type: Item_Type) -> int {
	for s in g.stacks[:g.kinds] do if s.type == type do return s.count
	return 0
}

@(private)
add_items :: proc(g: ^Game, type: Item_Type, change: int) {
	for &s, i in g.stacks[:g.kinds] {
		if s.type != type do continue
		s.count += change
		if s.count <= 0 {
			copy(g.stacks[i:], g.stacks[i + 1:g.kinds])
			g.kinds -= 1
		}
		return
	}
	g.stacks[g.kinds] = {type, change}
	g.kinds += 1
}

@(private)
trade_of :: proc(g: ^Game) -> (give: Item_Type, price: int, get: Item_Type) {
	if g.bistro do return .Penny, 2, .Meatball
	return .Rat_Tail, 5, .Penny
}

@(private)
play :: proc(g: ^Game) {
	g.view.clear = true
	g.view.map_on = true
	g.screen = .Play
	offer(g, {text = "Menu", action = .To_Menu})
}

@(private)
title :: proc(g: ^Game) {
	g.view.clear = true
	append_line(g, .Heading, "The Maze Master")
	add_line(g, "By TheGrumpyGameDev\nWith Music by Graham Weldon\nFor: Jam for All BASIC Dialects (#4)")
	add_tune(g, TITLE_TUNE)
	ask(g, .Title, "")
	offer(g, {text = "Start", action = .Start})
}

@(private)
menu :: proc(g: ^Game) {
	g.view.clear = true
	ask(g, .Menu, "[olive]Now What?[/]")
	offer(g, {text = "Back To Game", action = .To_Play})
	offer(g, {text = "Inventory", action = .To_Inventory})
	offer(g, {text = "Status", action = .To_Status})
	offer(g, {text = "Abandon Game", action = .To_Abandon})
}

@(private)
inventory :: proc(g: ^Game) {
	g.view.clear = true
	add_line(g, "Inventory:")
	nothing := true
	for s in g.stacks[:g.kinds] {
		if s.count < 1 do continue
		add_line(g, fmt.tprintf("%s x%d", ITEM_NAMES[s.type], s.count))
		nothing = false
	}
	if nothing do add_line(g, "You have nothing!")
	ask(g, .Inventory, "")
	offer(g, {text = "Back To Game", action = .To_Menu})
	offer(g, {text = "Use...", action = .To_Use})
}

@(private)
shoppe :: proc(g: ^Game) {
	g.view = {clear = true}
	add_line(g, g.bistro ? "Yer in the Bork Bork Bork Bistro." : "Yer in the Knacker's hovel.")
	ask(g, .Shoppe, "[olive]Now What[/]")
	offer(g, {text = "Leave", action = .To_Play})
	offer(g, {text = "Trade", action = .To_Trade})
}

@(private)
fight_menu :: proc(g: ^Game) {
	g.view.map_on = true
	ask(g, .Fight, "[olive]Now What?[/]")
	offer(g, {text = "Attack", action = .Attack})
	offer(g, {text = "Run", action = .To_Play})
	offer(g, {text = "Use...", action = .To_Use})
}

@(private)
add_health :: proc(g: ^Game) {
	add_line(g, fmt.tprintf("Dude has %d HP", HIT_POINTS - g.wounds))
	add_line(g, "Rat has 1 HP")
}

@(private)
read :: proc(g: ^Game, text: string, next: Action) {
	if text != "" do add_line(g, text)
	ask(g, .Read, "")
	offer(g, {text = "Ok", action = next})
}

@(private)
ask :: proc(g: ^Game, screen: Screen, title_text: string) {
	g.screen = screen
	g.view.title = title_text
	g.view.options = 0
}

@(private)
offer :: proc(g: ^Game, c: Choice) {
	g.view.choices[g.view.options] = c
	g.view.options += 1
}

@(private)
add_line :: proc(g: ^Game, text: string) {append_line(g, .Text, text)}

@(private)
append_line :: proc(g: ^Game, style: Style, text: string) {
	g.view.lines[g.view.count] = {style, text}
	g.view.count += 1
}

@(private)
add_tune :: proc(g: ^Game, tune: string) {
	g.view.tunes[g.view.played] = tune
	g.view.played += 1
}
