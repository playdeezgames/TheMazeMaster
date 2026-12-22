# The 2023 build, and what the port did with it

The reference is the Visual Basic source at commit `3bec263` (March 21, 2023; "in theory, you can win"), in this repo's history. There was no way to run it here, so the port was written from reading all of it. The room maps were converted by script.

## Kept

- **The dungeon**: an 8 by 8 maze of 15 by 15 rooms, chambers and passageways with the same chances, a locked door on every dead end and a key for each somewhere else, 192 rats, 128 Köttbullar, 256 pennies, one MacGuffin and 15 Red Herrings behind the doors.
- **A Red Herring looks just like the MacGuffin** until you pick it up. Using one turns yer next ten steps around.
- **The town**: the stairs, the quest giver, the Knacker's hovel (5 rat tails for a penny) and the Bork Bork Bork Bistro (2 pennies for a Köttbulle).
- **Fights**: one die each, a six hits for 1. Dude has 3 HP, a rat 1.
- **The words, the colors, the characters on the map and the tunes.** "Yer Dead!" goes to the title, and so does winning.
- An item used up in the inventory stays in the "Use What?" list ("Dude doesn't have any ...").

## Changed

- **Only the arrow keys walk.** As the source reads, any other key, Escape included, also took a step north.
- **Walking misled into a shoppe, a rat or an item** meets what is actually there. The original looked on the other side of Dude for it, and would have stopped with an error.
- **Tunes no longer hold up the game**; they play while you go on. The original's sound only worked on Windows. "HealthUp", "RunAway" and "BumpWall" existed but were never played, and are not here.
- **The game is kept** in the browser. "Abandon Game" is new, since a new dungeon used to mean starting the program again.
- **Backspace** opens the menu too, because Escape leaves fullscreen.
- **Choices can be clicked or tapped**, and there are arrows on the screen for touch.
- **The map stays up during a fight and a pick up question**; the console kept it there too, until it scrolled away.
- The map is drawn with DINOBYTE instead of the console's font; the lines of the walls are drawn by the page.
- A maze with no passageway at all (it would have had nowhere for the stairs) is made again.
- XP was counted but never shown or used, and is left out.
