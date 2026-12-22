// The map as characters of the font (code page 437) and colours.
package game

Color :: enum u8 {Blue, Silver, Grey, Red, Green, Fuchsia, White, Olive, Aqua, Purple, Yellow} // the page's order
Glyph :: struct {character: u8, color: Color}

@(rodata)
TERRAIN_GLYPHS := [Terrain]Glyph {
	.Empty = {' ', .Grey},
	.Wall_North = {205, .Blue}, .Wall_East = {186, .Blue}, .Wall_South = {205, .Blue}, .Wall_West = {186, .Blue},
	.Inside_Northeast = {187, .Blue}, .Inside_Southeast = {188, .Blue}, .Inside_Southwest = {200, .Blue}, .Inside_Northwest = {201, .Blue},
	.Outside_Northeast = {187, .Blue}, .Outside_Southeast = {188, .Blue}, .Outside_Southwest = {200, .Blue}, .Outside_Northwest = {201, .Blue},
	.Door_North = {'.', .Grey}, .Door_East = {'.', .Grey}, .Door_South = {'.', .Grey}, .Door_West = {'.', .Grey},
	.Solid = {219, .Grey}, .Floor = {'.', .Grey}, .Blood = {',', .Red},
	.Grass = {'.', .Green},
	.Fence_North = {196, .Silver}, .Fence_East = {179, .Silver}, .Fence_South = {196, .Silver}, .Fence_West = {179, .Silver},
	.Fence_Northeast = {191, .Silver}, .Fence_Southeast = {217, .Silver}, .Fence_Southwest = {192, .Silver}, .Fence_Northwest = {218, .Silver},
}

// The herring looks like the MacGuffin on purpose.
@(rodata)
ITEM_GLYPHS := [Item_Type]Glyph {
	.Rat_Tail = {')', .Fuchsia}, .Meatball = {249, .Olive}, .Penny = {155, .Olive},
	.MacGuffin = {251, .Aqua}, .Red_Herring = {251, .Aqua}, .Key = {'&', .Olive},
}

@(rodata)
FEATURE_GLYPHS := [Feature_Type]Glyph {
	.Stairs_Down = {25, .Purple}, .Stairs_Up = {24, .Purple}, .Quest_Giver = {'Q', .Yellow},
	.Knacker = {'K', .Yellow}, .Chef = {'C', .Yellow}, .NS_Door = {196, .Olive}, .EW_Door = {179, .Olive},
}

glyph_at :: proc(g: ^Game, column, row: int) -> Glyph {
	p := Position{g.at.room, column, row}
	c := cell_at(&g.world, p)
	switch {
	case p == g.at && g.wounds < HIT_POINTS: return {2, .White}
	case c.rat != 0: return {'r', .Fuchsia}
	case c.feature != 0: return FEATURE_GLYPHS[g.world.features[c.feature - 1].type]
	case c.item != 0: return ITEM_GLYPHS[g.world.items[c.item - 1].type]
	}
	return TERRAIN_GLYPHS[c.terrain]
}
