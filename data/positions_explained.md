# positions_explained.md

Additional human-readable explanations for `data/positions.json`.

This file is **not read by the game** — it exists only for documentation.

Each object is positioned on the worldmap by
- the tile
- the x and y positon on this tile
- the objects topleft corner is placed at this position

Example 1: turret (tile=3,x=1977,y=1071)
- the turrets topleft (0,0) is placed at 1977,1071 on tile 3

Example 2: garage (tile=3,x=115,y=603)
- the garage way is placed at 115,603 on tile 3
- not the garage body

Example 3: garage (tile=4,x=1514,y=2705,transition=true)
- the garage is placed at 1514,2705 on tile 4
- transition means, it exceeds the tile height of 2800
- so it spans over to the next tile below tile 4
- in the worldmap logic, this is tile 3

The garages consist of 
- a garage body
- a garage way in various lengths 1 to 5
- a garage roof that slides back at some time
- a tank that reveals when the roof is down
- the tanks starts moving upwards to the end of the way

The tracker is a kind of hybrid
- it is placed like a fixed object
- but it shoots at the player
- and moves like an enemy, although on a fixed path
- the path can only be straight vertical or horizontal
- but it can stop during its way
- or even return to its start position

The enterhere portal is a fixed worldmap object
- it is placed like a fixed object (no movement)
- it does not shoot, does not damage the player, cannot be destroyed
- it blinks asymmetrically between enterhere1.png and enterhere2.png (0.6s / 0.3s)
- when the player touches its center hitbox, it shows "ENTERING LEVEL..." via InfoLabel and plays level_leave.wav
- it serves as a portal marker to another level (level loading itself is a future feature)

