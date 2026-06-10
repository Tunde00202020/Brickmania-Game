# Breakout 🧱

A classic Breakout / Brick Breaker built with **Solar2D** (formerly Corona SDK).

## How to Run

### Step 1 — Download Solar2D
Go to **https://solar2d.com** and download the installer for your OS. Install it normally.

### Step 2 — Open the Project
1. Launch the **Solar2D Simulator** from your Start Menu
2. Click **"Open Project"**
3. Navigate to this `solar2d_breakout` folder
4. Select the `main.lua` file

The game launches instantly in the simulator window.

## Controls
| Key / Input | Action |
|-------------|--------|
| A / ← | Move paddle left |
| D / → | Move paddle right |
| Touch / Click | Move paddle to finger/cursor position |
| Space / Enter | Start / Next level |
| R | Restart |
| ESC | Menu |

## Features
- 7 rows × 8 columns of colorful bricks
- Top rows require 2 hits — darken on first hit
- Ball angle changes based on where it hits the paddle
- Level system — ball speeds up each level
- 3 lives — respawn after losing a ball
- Power-ups drop from bricks (25% chance):
  - ♥ Extra Life
  - ◀▶ Wide Paddle (6 seconds)
  - ! Fast Ball (5 seconds)
  - ●● Multi Ball — duplicates all active balls
- Score and Best saved to disk between sessions
- Touch support — tap/drag to move paddle

## Built With
- [Solar2D](https://solar2d.com/) — free, open-source mobile game engine (formerly Corona SDK)
- Lua scripting language
