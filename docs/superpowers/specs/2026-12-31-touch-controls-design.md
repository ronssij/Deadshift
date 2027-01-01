# Touch controls: design

Date: 2026-12-31. Status: approved. Step 1 (the controls) is built; step 2 (a test build on a phone) has a build that runs in the Android simulator; it has not run on a real phone yet.

## Intent

Let people play Deadshift on a phone. Two people asked for Android under the Facebook post. The user chose Google Play as the likely first phone store and wants the controls designed before paying for anything.

## Decided

- **Rook aims by himself; the player holds Attack.** (User)
- Everything else here is my proposal.

## Goals

- The whole game can be played with two thumbs on a phone held sideways: move, fight, sneak, search, build, heal, menus and saving.
- Keyboard, mouse and controller keep working exactly as they do now.
- The same controls can serve an iPhone version later.

## Non-goals (for now)

- Holding the phone upright, moving or resizing the buttons, vibration, a tablet layout, publishing on Google Play.
- Changing zombies, damage or difficulty for phones. Play it first, then decide.

## Anti-goals

- **Hitting the wrong button in a fight.** Fewer, bigger buttons win.
- **A second copy of the game's rules.** Touch buttons press the same actions the keys and the controller do.

## Approaches considered

1. **Aim by itself (chosen).** Rook locks onto the nearest zombie, as he already does for controller players. Easy on a small screen and little to build, but it takes less skill.
2. **A second stick for aiming.** More control, harder with thumbs, and it leaves no room for the other buttons.
3. **Tap to walk and tap to attack.** It works today through the mouse controls, but fingers cover the fight and a stray tap sends Rook off.

## The buttons

| Where | Button | What it does |
|---|---|---|
| Left | Stick | Appears where the thumb lands in the left part of the screen. Pushed all the way, Rook runs |
| Left | Duck | Tap: crouch or stand. Hold: crawl |
| Right | Attack | Hold to use the weapon in hand. Drag off it and let go to pick the next zombie in that direction |
| Right | Bat | One quick swing |
| Right | Reload | Reloads |
| Right | Use | Only there when something can be used. Its label says what: Search, Enter, Ride, Talk, Help, Bury. Hold it where E is held today |
| Top | Bag, Build, Light, Pause | One tap each |
| Bottom | Pistol, shotgun, bat, meds | Tap to pick or heal |
| Clock | "Hold: nightfall" | Hold the clock in the day's last 5 minutes |

- **Building:** dragging a finger over the ground moves the outline, and the row above the weapons picks what to build. Attack, Bat, Reload and Use give way to Place, Turn and Done.
- **The camera** stays on Rook. Two fingers zoom.
- **Tapping the ground** does nothing outside build mode.
- **The minimap** can be hidden with a tap and brought back from the same corner.
- **Menus** are tapped. The bag gets a Drop button. Naming a slot uses the letter keyboard already made for controllers.

## Sizes

Nothing a player taps in a fight is smaller than 36 of the screen's 360 units, about 6.5 mm on a 6-inch phone; Attack is 64. The weapon row grows from 24 to 36 high. Buttons keep clear of notches and rounded corners (left for step 2, when a real phone can show it). Menu rows and small text are checked on a real phone and made bigger where needed.

## When the buttons show

On the first touch, and from the start on a phone. A key or a controller button hides them; the next touch brings them back. The hints change with them, so nobody is told to press E on a phone. Settings gets a Touch tab beside keyboard and controller.

## On a phone

- Switching to another app or locking the screen pauses and saves.
- Android's Back button closes the open menu, and pauses during play.
- The update alert is off, because the store updates the game.

## Two steps

1. **The controls,** built and tested on the Mac, with the mouse as a finger.
2. **A test build for the user's own Android phone:** speed, text size and comfort. It needs Android tools downloaded first, so I ask before that step.

Google Play comes after both, and only if it plays well.

## Testing

- **Automatic:** each button does what its key does; two thumbs at once; a thumb that slides off a button lets go of it; nothing stays pressed when a menu opens or the app is left; dragging to pick a zombie; building; the change between touch, keys and controller; every existing check still passes.
- **By eye:** pictures in the shapes of a narrow and a wide phone, in play, building, in the bag and in each menu.
- **By playing:** comfort, and whether nights are too easy or too hard. Only a person with a phone can judge that.

All sizes and places are first guesses, to be tuned after playing.

## Left to the builder

Icons or words on the buttons, how see-through they are, and exact spacing.
