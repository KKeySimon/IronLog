# IronLog — Setgraph-Inspired iOS Weightlifting Ledger

A minimalist, offline-first SwiftUI iPhone app inspired by **Setgraph**, built around your `weight × sets` logging shorthand and pre-loaded with all **460 workouts** from **May 19, 2023 – Nov 17, 2026** (with outliers scrubbed).

## Workflow

- **Single-Screen Session Builder (`Session` tab)**
  - Add your entire workout in one view using clean `EXERCISE | WT | SETS` rows (or toggle to `Notes` mode to type/paste freeform lines).
  - Shows live inline autocomplete pills and your **previous weight, sets, and reminder note** (`Last (Oct 19): 65×2 · try 70`) right under each row as you type.
  - Drafts auto-save continuously so nothing is lost if you lock your phone between sets.
  - **Smart Autocorrect & Confirmation**: When you tap **Save Session**, any typos (`"Chest flu machine"`, `"Lat pulldwn"`), generic names (`"Shoulder press"` — ranked automatically using your weight scale!), or brand-new exercises open a quick **Confirm Names** sheet and remember your shorthands for next time.
- **Exercise Progress & Sparklines (`Exercises` tab)**
  - Sort by **Last Done**, **Most Logged**, **Muscle Group**, **Name (A–Z)**, **Heaviest**, or **Custom Drag Order**; swipe right to **Pin** or swipe left to **Delete**.
  - Tap any exercise to view its monochrome trend chart (`Weight` or `Weight × Sets`) and full monospace ledger.
- **Typeset Training Notebook (`Journal` tab)**
  - 18-week monochrome consistency grid + chronological day blocks.
- **Offline Storage & Backup (`Data` tab)**
  - Switch between **Paper** (`#FAF9F6`), **Ink** (`#111110`), or **System** appearance; export/import JSON backups, export CSV, or re-run outlier cleanup.

## Installing onto Your iPhone via Xcode

1. Open `IronLog.xcodeproj`:
   ```bash
   open IronLog.xcodeproj
   ```
2. Select **IronLog** → **Signing & Capabilities** → choose your Apple ID under **Team**.
3. Select your iPhone in Xcode's toolbar and press **Cmd + R**.
