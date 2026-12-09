# Overlay

A macOS menu bar app that lets you select any region of your screen and get an instant AI-powered answer from Claude. Useful for solving quizzes, coding problems, or any on-screen questions without leaving your current window.

## How it works

1. Press **Cmd + Shift** (or click the menu bar icon and choose Capture)
2. Drag to select the area of your screen containing the question
3. Claude analyzes the screenshot and returns a concise answer in an overlay window

## Requirements

- macOS 13 (Ventura) or later
- Xcode Command Line Tools or Xcode
- An [Anthropic API key](https://console.anthropic.com/)

## Setup

1. Clone the repo:
   ```sh
   git clone <repo-url>
   cd overlay
   ```

2. Copy the environment file and add your API key:
   ```sh
   cp .env.example .env
   # Edit .env and replace the placeholder with your real Anthropic API key
   ```

3. Build and run:
   ```sh
   swift run
   ```

The app runs as a menu bar item (no Dock icon). You'll be prompted by macOS to grant **Screen Recording** permission on first launch — this is required for the screen capture feature.

## Permissions

macOS will request the following permissions:

- **Screen Recording** — needed to capture the selected screen region

Grant these in **System Settings → Privacy & Security**.

## Hotkey

| Action | Shortcut |
|--------|----------|
| Screenshot mode: start selection | Cmd + Shift |
| Live Area mode: analyze saved area | Cmd + Shift |

The hotkey is registered globally and works while the app is running in the background.

## Capture modes

- **Screenshot** — draw a new region and analyze it immediately.
- **Live Area** — select a region once, then use **Analyze Live Area** in the
  menu bar or press **Cmd + Shift** to capture and analyze the latest contents
  of that same region. Use **Set Live Area…** to choose a different region.
