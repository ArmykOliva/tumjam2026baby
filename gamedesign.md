# Honeypot Killer

## 1. Overview

| Field | Description |
| :- | :- |
| Game name | Honeypot Killer |
| Genre | Top-down 2D shooter |
| Format | Single-player 2D top-down shooter in Godot |
| Target length | 5-10 minutes for a run, including the ending and replay |
| Game elements | Runs, shoots, punches, dashes, holds and throws the honeypot |
| Players | 1 |
| Reference | Hotline Miami (fast fights, top-down) |

## 2. Gameplay

The player enters a monochrome hospital. At first, the security guards and police ignore him, and he walks through the rooms looking for the honeypot. When he finds it and picks it up, they aim their weapons at him and wait. Once he fires the first shot, everyone in the building turns hostile. He raises the pot, and the guards stop shooting and close in around him, blocking the way out. He throws it before they can jump on him, and every guard caught in the splash goes down, but the pot loses honey. He fights his way back through the rooms toward the exit. Sometimes the pot briefly flickers and looks like something else, and colour flashes back into the room for a moment. If his health runs out, the enemies catch him and kill him with a brutal finisher, and he restarts at the last checkpoint.

### Gameplay outline

- **Story synopsis:** The player sneaks into a hospital to steal a honeypot. The hospital is drained of colour, so the whole world looks monochrome. Once he grabs the pot, the security guards and police turn on him, and he has to fight his way out. As he escapes, the world starts glitching: the pot flickers and colour briefly flashes back. When he reaches the exit, the illusion falls away. The hospital was a maternity home, and the honeypot was a baby he stole.
- **Game elements:** holding and throwing the honeypot, running, dashing, shooting, melee
- **Player's controls:** Move (WASD), Aim (mouse), Shoot (left click), Reload (R), Dash (Space), Raise the pot (hold right click or Shift), Throw the pot (left click while holding), Lower the pot (release right click or Shift), Melee (E)
- **Losing:** The Chasers kill you, or capture you: while you hold the pot up they close in, and the first one to touch you catches you

## 3. Basic run

**Choose whether to shoot.** The first actual revolver shot activates combat for the rest of the game and triggers the Honeypot hold-and-throw hint. The Runner can also walk past the Chasers and leave without firing (and see what happens).

## 4. Gameplay loop

**Player (Runner):** Find an escape door -> aim and shoot enemies from range -> reposition to move toward the exit. Hold the honeypot to make the Chasers gather around you, then throw it to take out the group.

**Enemy AI (Chasers):** Track the player -> coordinate to block escape routes -> shoot from a distance or use a melee attack if the player approaches. When the player raises the honeypot, stop shooting, surround him (blocking the escape route) and close in. The first one to touch him captures him. After a throw, the Chasers outside the AoE go back to shooting right away.

## 5. Rules and player controls

**Primary combat:** Runner and Chasers use ranged weapons as primary weapons. Melee attacks (the player’s melee attack is a punch) are also possible but aren’t the main combat style.

**Special weapon (The Honeypot):** The main player objective is to carry the honeypot to the exit and leave the building. However, the player can use the honeypot as a weapon. Holding right-click (or Shift, for touchpad players) raises the pot: the Chasers stop shooting and start surrounding the player, blocking the escape route, and close in. If one of them touches him, they capture him, ending the run. While it is raised, left-click throws the pot and one-shots every Chaser in the AoE. Releasing it lowers the pot without throwing. The player then has to pick the pot up again.

### Controls

| Control | Inputs | Additional information |
| :- | :- | :- |
| **Movement** | WASD | Independent of aiming |
| **Aim** | Mouse | Aim the attacks |
| **Fire** | Left click (LMB) | - |
| **Reload** | R | 1 second duration |
| **Dash** | Space | In the movement direction or aim if standing still. The player is invulnerable during the dash. 5s cooldown |
| **Raise / throw the Honeypot** | Hold right-click (RMB) or Shift to raise, left-click (LMB) to throw, release to lower | While held, the Chasers stop shooting, surround the player and close in. When one touches him, he's captured (game over). Left-click throws the pot toward the cursor (aim). Releasing RMB lowers it without throwing. |
| **Melee** | E | - |
| **Pick up the Honeypot** | Walk over it (magnet) | - |

### Starting balance values

| Parameter | Value |
| :- | :- |
| **Revolver shot/Melee** | 1 damage |
| **Enemy HP** | Shield Chaser: 4 HP shield, 2 HP unit itself<br>Rifle Chaser: 3 HP<br>Sniper Chaser: 2 HP |
| **Honeypot Throw** | Kills every Chaser in AoE in one hit |
| **Honeypot Hold** | Chasers hold fire and come at the player right away, from all sides. If any of them touches him (a Shield Chaser's shield counts), he's captured: game over. No time limit |
| **Dash** | 0.25s dash at 3x base movement speed.<br>0.3s invulnerability |
| **Damage Recovery** | 0.4s recovery after taking damage |

## 6. Player definition

### Player definitions

| Aspect | Description |
| :- | :- |
| Health | 3 HP, shown on the HUD. Each shot or melee hit costs 1 HP. At 0 the Runner dies. |
| Actions | Move, aim, fire, reload, dash, melee. Pick up, hold and throw the pot. |

### Player properties

| Property | How it changes | Feedback to the player |
| :- | :- | :- |
| HP | Starts at 3. −1 per shot or melee hit, 0.4 s recovery | HP icons on the HUD, hit flash, screen shake |
| Honeypot HP | Starts at 10. −1 per throw. Decides the ending | Hidden. The pot flickers more as it drops |
| Dash | 0.25 s at 3x speed, invulnerable. 5 s cooldown | Cooldown indicator, dash trail |
| Ammo | Spent per shot, R reloads in 1 s | Ammo counter, reload sound |

### Player rewards

| Reward | Effect | How the player uses it |
| :- | :- | :- |
| Medkit | Heals you for 1 HP | Comes close to it |

## 7. Chasers

| Chaser | Behavior |
| :- | :- |
| **Shield Chaser** | Tries to come closer to the player to shoot at closer range. The raised shield blocks frontal (90 degrees) fire and melee attacks. |
| **Rifle Chaser** | Aims and shoots from medium range. Moves to see the player when it takes cover. |
| **Sniper Chaser** | Finds a position for a long-range shot, fires once and retreats to cover to reload. |

When the Runner raises the honeypot, all Chasers stop shooting and move to surround him, blocking the route to the exit. They see he isn't holding a gun, so they close in, and the first one to touch him captures him (in the real world, to save the baby). This ends the run. After a throw, the Chasers outside the AoE go back to shooting right away.

## 8. Endings

To escape, the Runner must get to the exit alive and carrying the honeypot.

| Ending | Condition | Result |
| :- | :- | :- |
| **Secret** | Nobody died | The Player leaves with the Honeypot without firing a single shot. |
| **“Good”** | At least one shot fired and Honeypot HP ≥ 1 | The illusion falls away, and the baby is alive. |
| **“Bad”** | At least one shot fired and Honeypot HP ≤ 0 | The reveal shows the consequences of the player’s action. |

**Real-world replay.** After the ending, replay 1-3 of the run’s “best” moments as they happened in the real world beyond the main hero’s delusion. These can be short clips around combat events, kills or fast multi-kill combos. Present the chosen clips in chronological order. Save all the positions and timings so the player recognises what they did, then change the scene to how it actually looked in the real world.

## 9. Art, audio, style

**Combat feedback:** Make incoming and outgoing shots, hits and melee attacks easy to spot. Show clearly when the Honeypot is raised and thrown, and warn the player before the Chasers jump in to capture him. Give the Sniper a readable warning before firing. Show the throw's impact area (AoE) while the pot is held, and which enemies are affected.
