Game Design Document 
Fill in each section below; italic lines are guidance and can be deleted once answered. The structure follows Unity's GDD template.
Overview
Field
Your answer
Game name
Honeypot Miami
Genre
Top-down 2D shooter
Game elements (core activities the player does for fun)
Runs, shoots, punches
Players (how many can play at once)
1

Game play
The player enters a yellow beehive. At first the bees, wasps and bears ignore him, and he walks through the rooms looking for the honeypot. When he finds it and picks it up, an alarm goes off and every NPC in the hive turns hostile. He raises the pot to block the bullets, which protects his own health but damages the pot. He throws honey at the wasps to damage them and takes one down, getting hit on the way. He fights his way back through the rooms toward the exit. Sometimes the pot briefly flickers and looks like something else, and the wasps for a moment look like security guards. If either health bar runs out, the enemies catch him and kill him with a brutal finisher, and he restarts at the last checkpoint.
Game play outline

Opening the game application: Menu with Start, Options and Exit buttons, with blurred game map on the background.
Game options: Volume, screen shake on/off
Story synopsis: The player sneaks into a yellow beehive full of bees, wasps and bears to steal a honeypot. Once he grabs it, the whole hive turns on him and he has to fight his way out. As he escapes, the world starts glitching: the pot flickers and the enemies briefly look like people. When he reaches the exit, the illusion falls away. The hive was a maternity home, the bees and wasps were security guards, the bears were police, and the honeypot was a baby he stole.
Modes: Story mode, 5 minutes long
Game elements: shielding with the honeypot, throwing the honeypot, running, shooting
Game levels: one single level consisting of a few rooms (hospital)
Player's controls: Move (WASD), Aim (mouse), Shoot (left click), Shield (right click), Throw a pot (F button)
Winning: Reach the exit with honey left in a pot
Losing: The pot runs empty, or the chasers kill you
End: The illusion wears off: colour floods back, and the true scene is shown. Your playthrough is replayed with real-world visuals.
Why is all this fun? It mixes fast, tense escape action with a growing sense that something is wrong.
Key features
List the game elements that will attract players.
A monochrome world where only the player and the honeypot are highlighted
Horror twist
Juicy Hotline Miami-like gameplay and animations
Design document
Game flowchart
Menu: Start → 2. Options → volume, screen shake, back to the menu. Exit closes the game.
Synopsis: The Runner starts in a quiet room with the honeypot. The story comes through glitches and the ending. Goes to 3.
Game play: Pick up the pot → leave the room, Chasers wait → the first shot starts combat → fight through 4–5 rooms to the exit → 5.
Player control: Move, aim, fire, reload, dash, melee (1 damage). Throw the pot: 3 AoE damage and a slow, pot HP −1. Deflect: bullets go back, pot HP −1. Getting hit: HP −1.
Game over (winning and losing): HP 0 → death, restart from the last checkpoint. Reaching the exit with the pot picks the ending from shots fired and pot HP (Secret / Good / Bad), then the real-world replay, then back to 1.
Player definition
Player definitions
Aspect
Description
Health
3 HP, shown on the HUD. Each shot or melee hit costs 1 HP. At 0 the Runner dies.
Actions
Move, aim, fire, reload, dash, melee. Pick up, throw and deflect.

Player properties
Properties change through the player's actions and interactions. Give each one the feedback the player sees when it changes.
Property
How it changes
Feedback to the player
HP
Starts at 3. −1 per shot or melee hit, 0.4 s recovery
HP icons on the HUD, hit flash, screen shake
Honeypot HP
Starts at 10. −1 per throw or deflect. Decides the ending
Hidden. The pot flickers more as it drops
Deflect meter
Max 100. Drains 33.3/s while held, refills 20/s after 1 s
Meter bar near the player
Dash
0.25 s at 3x speed, invulnerable. 5 s cooldown
Cooldown indicator, dash trail
Ammo
Spent per shot, R reloads in 1 s
Ammo counter, reload sound

Player rewards (power-ups and pick-ups)
Every object that helps the player (for example, restores health): its effect and how the player uses it.
Reward
Effect
How the player uses it
Medkit
Heals you for 1 HP
Comes close to it



Honeypot Killer
1. Concept
One-sentence pitch: The player gets placed in a monochrome world and tries to escape with a honeypot, shooting enemies, dodging bullets and using special properties of the honeypot to carve the way out.


Format: Single-player 2D top-down shooter in Godot
Target length: 5-10 minutes for a run, including the ending and replay 
Reference: Hotline Miami (fast fights, top-down)


2. Basic run
Pick up the honeypot. The Runner starts in a quiet room without enemies. Walk over to the pot to pick it up.
 Leave the pickup room. The first Chasers aim their weapons at the Runner and wait for him to fire. Show movement, aim, fire, reload, dash, and melee attack controls here. 
Choose whether to shoot. The first actual revolver shot activates combat for the rest of the game and triggers the throw and deflect Honeypot hints. The Runner can also walk past the Chasers and leave without firing (and see what happens).
 Reach the exit. Shoot, reload, dash, move and use the Honeypot. Start with one empty room and four or five encounter-rooms. Adjust the room count after timing playtests. Extra waves and a final boss are optional if they fit the time target. 
See the ending and replay. Crossing the exit alive and carrying the Honeypot defines the ending. A short replay then shows key moments from a real-world perspective. 
3. Gameplay loop
Player (Runner): Find an escape door -> aim and shoot enemies from range -> reposition to move toward the exit. Use the honeypot as a throwable or to deflect bullets back.
Enemy AI (Chasers): Track the player -> coordinate to block escape routes -> shoot from a distance or use a melee attack if the player approaches
Final Replay: One short playthrough of the player’s escape and highlights.

4. Rules and player controls 
Primary combat: Runner and Chasers use ranged weapons as primary weapons. Melee attacks (the player’s melee attack is a big bee sting) are also possible but aren’t the main combat style.
Special weapon (The Honeypot): The main player objective is to carry the honeypot to the exit and leave the building. However, the player can use the honeypot’s special abilities. The player can throw it to instantly deal a large amount of AoE damage and slow down (movement speed, reload speed, firing rate) the enemies. 
HP (visible): Player’s hit points. When the player gets shot or stabbed, he loses HP. Base player HP: 3. Each incoming shot/melee deals 1 damage.
Honeypot’s HP (hidden from the player): The honeypot’s HP, hidden from the player. Base HP: 10. Each use of its special abilities reduces the HP by 1. Can be less than 1. 
Dash: Player uses a dash to cut the distance or dodge the bullets, being invulnerable while dashing. Base dash cooldown: 5s. 
Win condition: Player has to leave the building alive. The HP of the Honeypot influences the ending (choosing 1 of 2 endings).
Controls: Move, dash, aim, fire, throw the Honeypot, deflect bullets with the Honeypot. 


Control
Inputs
Additional information
Movement
WASD
Independent of aiming
Aim
Mouse
Aim the attacks
Fire
Left click (LMB)
-
Reload
R
1 second duration
Dash
Space
In the movement direction or aim if standing still. The player is invulnerable during the dash. 5s cooldown
Honeypot throw
Q
Throw the Honeypot while carrying it. 
Deflect
Hold right-click (RMB)
Raise the pot toward the cursor (aim) for up to 3 seconds. 
(90 degrees angle deflect)

(Resource, Max=100, Drain=33.3/1s, Generation after 1s not using=20/1s)
Melee
E
-
Pick up the Honeypot
Walk over it (magnet)
-




Starting balance values 
Parameter
Value
Revolver shot/Melee/Reflected bullet
1 damage
Enemy HP
Shield Chaser: 4 HP shield, 2 HP unit itself

Rifle Chaser: 3 HP

Sniper Chaser: 2 HP
Honeypot Throw
3 Damage to each Chaser in AoE

2 seconds at 60% movement speed, enemies take 1.5x longer to reload and wait 1.5x longer between shots
Honeypot Deflect
90-degree angle, 
aim-centered
Dash
0.25s dash at 3x base movement speed.

0.3s vulnerability
Damage Recovery
0.4s recovery after taking damage


Chasers
Chaser
Behavior
Shield Chaser
Tries to come closer to the player to shoot at closer range. The raised shield blocks frontal (90 degrees) fire and melee attacks. 
Rifle Chaser
Aims and shoots from medium range. Moves to see the player when it takes cover. 
Sniper Chaser
Finds a position for a long-range shot, fires once and retreats to cover to reload.



4. Endings
To escape, the Runner must get to the exit alive and carrying the honeypot.


Ending
Condition
Result
Secret
Nobody died
The Player leaves with the Honeypot without firing a single shot.
“Good”
At least one shot fired and Honeypot HP ≥ 1 
The illusion falls away, and the baby is alive.
“Bad”
At least one shot fired and Honeypot HP ≤ 0 
The reveal shows the consequences of the player’s action.


Real-world replay. After the ending, replay 1-3 of the run’s “best” moments as they happened in the real world beyond the main hero’s delusion. These can be short clips around combat events, kills or fast multi-kill combos. Present the chosen clips in chronological order. Save all the positions and timings so the player recognises what they did, then change the scene to how it actually looked in the real world.
5. Art, audio, style
Look: Monochrome scene, the player, honeypot and the enemies stand out at a glance.
Combat feedback: Make incoming and outgoing shots, hits, melee attacks and deflections easy to spot. Show clearly when the Honeypot is used. Give the Sniper a readable warning before firing. Show the throw’s impact area (AoE) and which enemies are affected.
Final reveal: Use the change in props and sounds to tell the Player what they were carrying and what they actually did.

QUESTION / CLARIFICATIONS / DECISION TO BE MADE
Q1
Q2
Q3





































Scene 1: Intro Dialog 
The Intro is a screen with dialog boxes. Left the protagonist and right “the other”
