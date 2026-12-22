// Browser layer: hands each view and the map to the page, takes moves and choices, keeps the game in progress.
#+build js
package main

import "base:runtime"
import "maze:game"

foreign import page "page"
@(default_calling_convention = "contextless")
foreign page {
	begin :: proc(clear, playing: bool) ---
	add_line :: proc(style: i32, text: string) ---
	set_title :: proc(text: string) ---
	add_choice :: proc(text: string) ---
	draw_map :: proc(size: i32, characters, colors: [^]u8) --- // size 0 hides it
	play_tune :: proc(tune: string) ---
	finish :: proc() ---
	fetch_save :: proc(buf: [^]u8, cap: i32) -> i32 ---
	store_save :: proc(text: string) --- // "" forgets it
	random_seed :: proc() -> f64 --- // a whole number below 2^53
}

ctx: runtime.Context
state: game.Game
buf: [game.SAVE_BYTES]u8
characters, colors: [game.TOWN * game.TOWN]u8

main :: proc() {
	ctx = context
	n := clamp(int(fetch_save(raw_data(buf[:]), i32(len(buf)))), 0, len(buf))
	game.load_game(&state, string(buf[:n]))
	game.start(&state)
	show()
}

@(export)
move :: proc "c" (way: i32) {
	context = ctx
	if state.screen != .Play || way < 0 || way > 3 do return
	game.move(&state, game.Direction(way))
	show()
}

@(export)
choose :: proc "c" (index: i32) {
	context = ctx
	game.choose(&state, int(index), u64(random_seed()))
	show()
}

show :: proc() {
	store_save(game.save_game(&state, buf[:]))
	v := &state.view
	begin(v.clear, state.screen == .Play)
	for line in v.lines[:v.count] do add_line(i32(line.style), line.text)
	set_title(v.title)
	for choice in v.choices[:v.options] do add_choice(choice.text)
	size := 0
	if v.map_on {
		size = game.room_size(state.at.room)
		for i in 0 ..< size * size {
			glyph := game.glyph_at(&state, i % size, i / size)
			characters[i] = glyph.character
			colors[i] = u8(glyph.color)
		}
	}
	draw_map(i32(size), raw_data(characters[:]), raw_data(colors[:]))
	for tune in v.tunes[:v.played] do play_tune(tune)
	finish()
}
