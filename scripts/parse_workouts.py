#!/usr/bin/env python3
"""
Parses data/raw_workout_log.txt (May 2023 – Nov 2026) into structured JSON
for seeding the iOS Weightlifting app.
"""
from __future__ import annotations

import json
import re
import statistics
import uuid
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW_PATH = ROOT / "data" / "raw_workout_log.txt"
OUT_PATH = ROOT / "data" / "seed_workouts.json"

MONTHS = {
    "jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "june": 6,
    "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12,
}

DATE_RE = re.compile(
    r"^(Jan|Feb|Mar|Apr|May|Jun|June|Jul|Aug|Sep|Oct|Nov|Dec)\s+(\d{1,2})(?:\s+(\d+))?\s*$",
    re.IGNORECASE,
)

IGNORE_LINES = {
    "workout",
    "stty -a -f",
    "news lifespan detector",
    "cyanide why not cyan",
}

# Canonical Exercise Catalog: (canonical_name, category, equipment, is_cardio)
EXERCISE_CATALOG = {
    # Chest
    "Barbell Bench Press": ("Chest", "Barbell", False),
    "Dumbbell Bench Press": ("Chest", "Dumbbell", False),
    "Incline Barbell Bench Press": ("Chest", "Barbell", False),
    "Incline Dumbbell Bench Press": ("Chest", "Dumbbell", False),
    "Smith Incline Bench Press": ("Chest", "Smith Machine", False),
    "Decline Barbell Bench Press": ("Chest", "Barbell", False),
    "Chest Press Machine": ("Chest", "Machine", False),
    "Decline Press Machine": ("Chest", "Machine", False),
    "Cable Chest Flies": ("Chest", "Cable", False),
    "Chest Fly Machine": ("Chest", "Machine", False),
    "Push-Ups": ("Chest", "Bodyweight", False),
    # Shoulders
    "Dumbbell Shoulder Press": ("Shoulders", "Dumbbell", False),
    "Barbell Shoulder Press": ("Shoulders", "Barbell", False),
    "Shoulder Press Machine": ("Shoulders", "Machine", False),
    "Smith Shoulder Press": ("Shoulders", "Smith Machine", False),
    "Cable Shoulder Press": ("Shoulders", "Cable", False),
    "Dumbbell Lateral Raises": ("Shoulders", "Dumbbell", False),
    "Cable Lateral Raises": ("Shoulders", "Cable", False),
    "Pressure Lateral Raises": ("Shoulders", "Cable / Pneumatic", False),
    "Lateral Raise Machine": ("Shoulders", "Machine", False),
    "Face Pulls": ("Shoulders", "Cable", False),
    "Rear Delt Machine": ("Shoulders", "Machine", False),
    "Salutes": ("Shoulders", "Cable", False),
    # Back
    "Lat Pulldown": ("Back", "Cable", False),
    "Lat Pushdown": ("Back", "Cable", False),
    "Pull-Ups": ("Back", "Bodyweight", False),
    "Assisted Pull-Ups": ("Back", "Machine", False),
    "Seated Cable Row": ("Back", "Cable", False),
    "One-Arm Cable Row": ("Back", "Cable", False),
    "Row Machine": ("Back", "Machine", False),
    "Dumbbell Row": ("Back", "Dumbbell", False),
    "Barbell Row": ("Back", "Barbell", False),
    "Back Extension": ("Back", "Machine / Bodyweight", False),
    # Arms - Biceps & Forearms
    "Dumbbell Bicep Curl": ("Biceps", "Dumbbell", False),
    "Barbell Bicep Curl": ("Biceps", "Barbell", False),
    "EZ-Bar Bicep Curl": ("Biceps", "EZ-Bar", False),
    "Cable Bicep Curl": ("Biceps", "Cable", False),
    "Pressure Bicep Curl": ("Biceps", "Cable / Pneumatic", False),
    "Bicep Curl Machine": ("Biceps", "Machine", False),
    "Preacher Curl": ("Biceps", "Barbell / Machine", False),
    "Cable Hammer Curl": ("Biceps", "Cable", False),
    "Dumbbell Hammer Curl": ("Biceps", "Dumbbell", False),
    "Reverse Curl": ("Biceps", "Cable / Barbell", False),
    "Forearm / Wrist Curl": ("Biceps", "Dumbbell / Barbell", False),
    # Arms - Triceps
    "Tricep Pushdown": ("Triceps", "Cable", False),
    "One-Arm Cable Tricep": ("Triceps", "Cable", False),
    "Wolverine Cable Extension": ("Triceps", "Cable", False),
    "Overhead Tricep Extension": ("Triceps", "Cable / Dumbbell", False),
    "Tricep Extension Machine": ("Triceps", "Machine", False),
    "Skull Crushers": ("Triceps", "Barbell", False),
    "Cable Skull Crushers": ("Triceps", "Cable", False),
    "Tricep Kickback": ("Triceps", "Dumbbell", False),
    "Dips": ("Triceps", "Bodyweight", False),
    "Assisted Dips": ("Triceps", "Machine", False),
    # Legs
    "Barbell Squat": ("Legs", "Barbell", False),
    "Smith Machine Squat": ("Legs", "Smith Machine", False),
    "Squat Machine": ("Legs", "Machine", False),
    "Pistol Squat": ("Legs", "Bodyweight", False),
    "Leg Press": ("Legs", "Machine", False),
    "Deadlift": ("Legs", "Barbell", False),
    "Deadlift Machine": ("Legs", "Machine", False),
    "Romanian Deadlift (RDL)": ("Legs", "Barbell", False),
    "Leg Extension": ("Legs", "Machine", False),
    "Single-Leg Extension": ("Legs", "Machine", False),
    "Leg Curl": ("Legs", "Machine", False),
    "Single-Leg Curl": ("Legs", "Machine", False),
    "Calf Raises": ("Legs", "Machine", False),
    "Single-Leg Calf Raise": ("Legs", "Dumbbell / Bodyweight", False),
    "Hip Thrust": ("Legs", "Barbell / Machine", False),
    "Tibialis Raise": ("Legs", "Bodyweight / Weight", False),
    "Sled Push": ("Legs", "Sled", False),
    "Leg Mobility / Rehab": ("Legs", "Cable / Band", False),
    # Core
    "Ab Crunch": ("Core", "Machine / Cable", False),
    "Hanging / Ab Leg Raises": ("Core", "Bodyweight", False),
    "Russian Twists": ("Core", "Weight / Bodyweight", False),
    "Sit-Ups": ("Core", "Bodyweight / Weight", False),
    "Plank": ("Core", "Bodyweight", False),
    # Cardio
    "Running": ("Cardio", "Cardio", True),
    "StairMaster": ("Cardio", "Cardio", True),
    "Cycling": ("Cardio", "Cardio", True),
    "Cardio": ("Cardio", "Cardio", True),
}


def map_canonical_exercise(raw_name: str, full_line: str) -> str:
    n = re.sub(r"\s+", " ", raw_name.lower().strip())
    fl = full_line.lower()

    # Cardio first
    if any(k in n for k in ["stair master", "stairmaster"]) or "floors" in fl:
        return "StairMaster"
    if n in ("run", "running", "jog", "mile", "mile run", "10 min run", "incline cardio") or n.startswith("mile run") or n.startswith("running") or n.startswith("run "):
        return "Running"
    if "biking" in n:
        return "Cycling"
    if n == "cardio" or n.startswith("cardio "):
        return "Cardio"

    # Wolverine
    if "wolverine" in n:
        return "Wolverine Cable Extension"

    # Salutes
    if "salute" in n:
        return "Salutes"

    # Chest
    if "smith" in n and "incline" in n:
        return "Smith Incline Bench Press"
    if "decline press machine" in n:
        return "Decline Press Machine"
    if "decline" in n and ("bench" in n or "bb" in n):
        return "Decline Barbell Bench Press"
    if any(k in n for k in ["chest press machine", "machine bench press", "iso lateral bench press", "vertical bench press"]):
        return "Chest Press Machine"
    if "incline" in n and "bicep" not in n and "squat" not in n and "cardio" not in n:
        if "db" in n or "dumbbell" in n:
            return "Incline Dumbbell Bench Press"
        if "cable" in n:
            return "Cable Chest Flies"
        return "Incline Barbell Bench Press"
    if "db bench" in n or "dumbbell bench" in n:
        return "Dumbbell Bench Press"
    if any(k in n for k in ["bb bench", "bench press", "bb press"]) or n == "bench":
        return "Barbell Bench Press"
    if any(k in n for k in ["chest fly machine", "chest flu machine", "fly machine", "pec fly"]):
        return "Chest Fly Machine"
    if "flies" in n or "crossover" in n or "chest fly" in n:
        if "machine" in n or any(x in fl for x in ["145", "175", "176", "90 x 2", "110 x 1"]) and "cable" not in n and "flies (" not in fl:
            # High-stack chest flies without cable notation are on pec deck machine
            return "Chest Fly Machine"
        return "Cable Chest Flies"
    if "pushup" in n or "push-up" in n:
        return "Push-Ups"

    # Shoulders
    if "smith" in n and "shoulder" in n:
        return "Smith Shoulder Press"
    if "overhead shoulder cable" in n:
        return "Cable Shoulder Press"
    if ("machine" in n and "shoulder" in n and "raise" not in n) or n == "machine shoulder":
        return "Shoulder Press Machine"
    if "shoulder press" in n or n == "shoulder presses":
        if "bb" in n or "barbell" in n:
            return "Barbell Shoulder Press"
        return "Dumbbell Shoulder Press"
    if "face pull" in n:
        return "Face Pulls"
    if "rear delt" in n:
        return "Rear Delt Machine"
    if "pressure" in n and ("raise" in n or "shoulder" in n):
        return "Pressure Lateral Raises"
    if "machine" in n and ("lateral" in n or "lat raise" in n or "shoulder raise" in n):
        return "Lateral Raise Machine"
    if "cable" in n and ("lateral" in n or "shoulder raise" in n or ("shoulder" in n and "raise" in n)):
        return "Cable Lateral Raises"
    if "raise" in n and any(k in n for k in ["shoulder", "lateral", "db"]):
        return "Dumbbell Lateral Raises"

    # Back
    if "lat push" in n or "back pushdown" in n:
        return "Lat Pushdown"
    if "pulldown" in n or "pull-down" in n or "pull down" in n or "pulldwon" in n:
        return "Lat Pulldown"
    if "assisted pull" in n or "pull up machine" in n:
        return "Assisted Pull-Ups"
    if "pull up" in n or "pull-up" in n:
        # Check if assisted weight was written like 'Pull ups -27.5' or 'Pull ups 26 x 2' or 'Pull ups 60 x 2' or 'Pull ups 9 x 1.5'
        if re.search(r"-\d+", fl) or re.search(r"pull[- ]?ups?\s+(9|26|33|40|60)\s*x", fl, re.I):
            return "Assisted Pull-Ups"
        return "Pull-Ups"
    if "sideway cable row" in n:
        return "One-Arm Cable Tricep"
    if ("one arm" in n or "1 arm" in n) and "row" in n:
        return "One-Arm Cable Row"
    if "row machine" in n:
        return "Row Machine"
    if "db" in n and "row" in n:
        return "Dumbbell Row"
    if "bent over row" in n:
        return "Barbell Row"
    if "row" in n:
        return "Seated Cable Row"
    if "lower back" in n:
        return "Back Extension"

    # Biceps & Forearms
    if "wrist curl" in n or "forearm curl" in n:
        return "Forearm / Wrist Curl"
    if "reverse" in n and "curl" in n:
        return "Reverse Curl"
    if "preacher" in n:
        return "Preacher Curl"
    if "hammer" in n:
        if "db" in n or n in ("hammer curl", "hammer curls"):
            # Note: check weight — >=32 is usually cable stack if unmarked in late 2024
            return "Dumbbell Hammer Curl"
        return "Cable Hammer Curl"
    if "ez bar" in n:
        return "EZ-Bar Bicep Curl"
    if "pressure" in n and "curl" in n:
        return "Pressure Bicep Curl"
    if "bicep curl machine" in n or ("bicep curl" in n and re.search(r"\b11[05]\b", fl)):
        return "Bicep Curl Machine"
    if "cable" in n and "curl" in n:
        return "Cable Bicep Curl"
    if "bb" in n and "curl" in n:
        return "Barbell Bicep Curl"
    if "curl" in n and "leg" not in n:
        return "Dumbbell Bicep Curl"

    # Triceps
    if "skull" in n:
        if "cable" in n:
            return "Cable Skull Crushers"
        return "Skull Crushers"
    if "kickback" in n:
        return "Tricep Kickback"
    if "assisted dip" in n:
        return "Assisted Dips"
    if "dip" in n:
        return "Dips"
    if "tricep extension machine" in n:
        return "Tricep Extension Machine"
    if "overhead" in n or "tricep extension" in n or "arm extension" in n:
        if "one arm" in n:
            return "One-Arm Cable Tricep"
        return "Overhead Tricep Extension"
    if any(k in n for k in ["one arm", "sideway", "1 arm"]) and ("tricep" in n or "cable" in n or n == "one arm sideways"):
        return "One-Arm Cable Tricep"
    if "pushdown" in n or "push down" in n or "push-down" in n or "pushdow" in n:
        return "Tricep Pushdown"

    # Legs & Core
    if "pistol squat" in n:
        return "Pistol Squat"
    if "smith" in n and "squat" in n:
        return "Smith Machine Squat"
    if "squat machine" in n or "seated squat" in n:
        return "Squat Machine"
    if "squat" in n:
        return "Barbell Squat"
    if "leg press" in n:
        return "Leg Press"
    if "rdl" in n or "romanian" in n:
        return "Romanian Deadlift (RDL)"
    if "deadlift machine" in n:
        return "Deadlift Machine"
    if "deadlift" in n:
        return "Deadlift"
    if ("one leg" in n or "one legged" in n or "single leg" in n) and "extension" in n:
        return "Single-Leg Extension"
    if "leg extension" in n or "leg raise machine" in n:
        return "Leg Extension"
    if ("one leg" in n or "single leg" in n) and "curl" in n:
        return "Single-Leg Curl"
    if "leg curl" in n:
        return "Leg Curl"
    if ("one leg" in n or "single leg" in n) and "calf" in n:
        return "Single-Leg Calf Raise"
    if "calf" in n:
        return "Calf Raises"
    if "hip thrust" in n or "glute raise" in n:
        return "Hip Thrust"
    if "tibia" in n:
        return "Tibialis Raise"
    if "sled push" in n:
        return "Sled Push"
    if any(k in n for k in ["forward step", "side step", "forward and side leg", "recovery"]):
        return "Leg Mobility / Rehab"

    # Core
    if "crunch" in n or "core bow" in n or "core pushdown" in n:
        return "Ab Crunch"
    if "russian twist" in n:
        return "Russian Twists"
    if "plank" in n:
        return "Plank"
    if "sit up" in n or "sit-up" in n:
        return "Sit-Ups"
    if "leg raise" in n:
        return "Hanging / Ab Leg Raises"

    return raw_name.strip().title()


def extract_target_note(line: str) -> str | None:
    # Look for parentheticals or trailing 'try X' / 'do X' / 'stay'
    notes = []
    for m in re.finditer(r"\(([^)]+)\)", line):
        val = m.group(1).strip()
        if val not in ("s", "m", "?", "real"):
            notes.append(val)
    # Also inline 'do 45' or 'try 60' outside parens
    no_paren = re.sub(r"\([^)]*\)", "", line)
    m_inline = re.search(r"\b((?:try|do|stay|don’t increase|don't increase|start w|focus on)[^,]*)$", no_paren, re.I)
    if m_inline:
        cand = m_inline.group(1).strip()
        if cand and cand not in notes:
            notes.append(cand)
    return "; ".join(notes) if notes else None


def parse_exercise_line(line: str) -> list[dict]:
    s = line.strip()
    # Special compound line: "Db bicep curl & overhead dumbbell 25 x 3 & 50 x 2"
    if "db bicep curl & overhead dumbbell" in s.lower():
        return [
            parse_single_exercise("Db bicep curl 25 x 3", s),
            parse_single_exercise("Db overhead tricep extension 50 x 2", s),
        ]
    if "preacher curl + hammer curl 20 x 3" in s.lower():
        return [
            parse_single_exercise("Preacher curl 20 x 3", s),
            parse_single_exercise("Db hammer curl 20 x 3", s),
        ]
    return [parse_single_exercise(s, s)]


def parse_single_exercise(s: str, original_raw: str) -> dict:
    note = extract_target_note(s)
    clean = re.sub(r"\((?!s\)|m\))[^)]*\)", " ", s)
    clean = clean.replace("?", " ")
    clean = re.sub(r"\s+", " ", clean).strip()

    # Check word numbers like 'eight'
    clean = re.sub(r"\bx\s*eight\b", "x 1", clean, flags=re.I)
    if "x eight" in s.lower() and not note:
        note = "8 reps"

    # Extract raw name candidate for mapping
    m_lead = re.match(r"^(\d+(?:\.\d+)?)\s*(?:kg\s*)?([A-Za-z].+)$", clean)
    if m_lead and not clean.lower().startswith(("1 arm", "10 min", "15 min")):
        lead_weight = float(m_lead.group(1))
        raw_name = m_lead.group(2)
        canonical = map_canonical_exercise(raw_name, s)
        cat, equip, is_cardio = EXERCISE_CATALOG.get(canonical, ("Other", "Other", False))
        return {
            "id": str(uuid.uuid4()),
            "exerciseName": canonical,
            "category": cat,
            "equipment": equip,
            "isCardio": is_cardio,
            "weight": lead_weight,
            "sets": 1.0,
            "reps": None,
            "durationMinutes": None,
            "notes": note,
            "rawText": original_raw,
        }

    # Normal pattern: extract leading text before numbers
    m_name = re.match(r"^([A-Za-z][A-Za-z\s\-\/&'\(\)]*?)(?=\s+[-+]?\d|\s+x\s*\d|$)", clean)
    if clean.lower().startswith("1 arm "):
        m_name = re.match(r"^(1 arm [A-Za-z\s\-]+?)(?=\s+[-+]?\d|\s+x\s*\d|$)", clean, re.I)
    raw_name = m_name.group(1).strip() if m_name else clean
    raw_name = re.sub(r"\s+(stay|fr|all set|no arm|no hands|body weight|one below|one above.*)$", "", raw_name, flags=re.I)

    canonical = map_canonical_exercise(raw_name, s)
    cat, equip, is_cardio = EXERCISE_CATALOG.get(canonical, ("Other", "Other", False))

    remainder = clean[len(m_name.group(0)):].strip() if m_name else ""

    if is_cardio:
        dur = None
        m_min = re.search(r"(\d+(?:\.\d+)?)\s*min", s, re.I)
        m_colon = re.search(r"\b(\d{1,2}):(\d{2})\b", s)
        if m_min:
            dur = round(float(m_min.group(1)), 1)
        elif m_colon:
            dur = round(int(m_colon.group(1)) + int(m_colon.group(2)) / 60.0, 2)
        floors_m = re.search(r"(\d+)\s*floors?", s, re.I)
        extra_note = s
        return {
            "id": str(uuid.uuid4()),
            "exerciseName": canonical,
            "category": cat,
            "equipment": equip,
            "isCardio": True,
            "weight": float(floors_m.group(1)) if floors_m else 0.0,
            "sets": 1.0,
            "reps": None,
            "durationMinutes": dur,
            "notes": extra_note,
            "rawText": original_raw,
        }

    weight = 0.0
    sets = 1.0
    reps = None

    # Remove inline trailing notes like 'do 45' and ordinals like '2nd' before number parsing
    rem_num = re.split(r"\b(?:do|try|don’t|don't|keep|again|increase|slow|make|get|reach|start)\b", remainder, flags=re.I)[0].strip()
    rem_num = re.sub(r"\b\d+(?:st|nd|rd|th)\b", "", rem_num, flags=re.I).strip()

    # Case 1: "W + add x S" e.g. "59 + 5 x 2" or "45 + 5 lb x 2" or "4.5 + 2.5 x 1"
    m_plus_x = re.search(r"(\d+(?:\.\d+)?)\s*\+\s*(\d+(?:\.\d+)?)\s*(?:lbs?|kg)?\s*x\s*(\d+(?:\.\d+)?)", rem_num, re.I)
    # Case 2: "W x S x S2" e.g. "75 x 0.5 x 2" or "10 x 15 x 4"
    m_triple = re.search(r"(\d+(?:\.\d+)?)\s*x\s*(\d+(?:\.\d+)?)\s*x\s*(\d+(?:\.\d+)?)", rem_num, re.I)
    # Case 3: Standard "W x S" e.g. "75 x 1.5", "-27.5 x 2", "45 lbs x 2", "20kg x 2"
    m_wx = re.search(r"([-]?\d+(?:\.\d+)?)\s*(?:lbs?|kg)?\s*x\s*(\d+(?:\.\d+)?)", rem_num, re.I)
    # Case 4: "x S" without weight e.g. "Hanging leg raises x 1.5"
    m_only_x = re.search(r"^x\s*(\d+(?:\.\d+)?)", rem_num, re.I)
    # Case 4b: "S set(s)" without weight e.g. "Face pulls 3 set", "Sit ups 2 set cramps"
    m_sets_only = re.match(r"^(\d+(?:\.\d+)?)\s*sets?\b", rem_num, re.I)
    # Case 5: "W S set(s)" e.g. "59 1.5 set", "50 3 set", "20 1 and a half set"
    m_w_sets = re.search(r"(\d+(?:\.\d+)?)\s*(?:lbs?|kg)?\s+(\d+(?:\.\d+)?)\s*sets?\b", rem_num, re.I)
    m_half_set = re.search(r"(\d+(?:\.\d+)?)\s+1\s+and\s+a\s+half\s+set", rem_num, re.I)
    # Case 6: "80 2 sets of 5"
    m_sets_of = re.search(r"(\d+(?:\.\d+)?)\s+(\d+)\s*sets?\s+of\s+(\d+)", rem_num, re.I)
    # Case 7: Bodyweight multi-set rep lists like "Pull up 6 4 3", "Dips 10 10 10 8", "Hanging leg raises 10 10 8 7"
    m_rep_list = re.match(r"^(\d+(?:\s+\d+){1,4})\s*$", rem_num)
    # Case 8: "W + B" without x e.g. "39+ 5lbs", "52 + 5 lb"
    m_plus_only = re.search(r"(\d+(?:\.\d+)?)\s*\+\s*(\d+(?:\.\d+)?)", rem_num)
    # Case 9: Single number weight e.g. "60", "57.25", "17.5 kg"
    m_single = re.search(r"([-]?\d+(?:\.\d+)?)", rem_num)

    if m_sets_of:
        weight = float(m_sets_of.group(1))
        sets = float(m_sets_of.group(2))
        reps = int(m_sets_of.group(3))
    elif m_plus_x:
        weight = float(m_plus_x.group(1)) + float(m_plus_x.group(2))
        sets = float(m_plus_x.group(3))
    elif m_triple:
        a, b, c = float(m_triple.group(1)), float(m_triple.group(2)), float(m_triple.group(3))
        if b >= 8:  # e.g. 10 x 15 x 4 (10 wt, 15 reps, 4 sets)
            weight, reps, sets = a, int(b), c
        else:  # e.g. 75 x 0.5 x 2 -> 75 wt, 1.0 total sets (2 half sets)
            weight, sets = a, round(b * c, 2)
    elif m_wx:
        w_val = abs(float(m_wx.group(1)))
        s_val = float(m_wx.group(2))
        # Check early high-rep notation like "15 x 20" or "15 x 15" (15 lbs x 15-20 reps)
        if s_val >= 10 and canonical in ("Dumbbell Lateral Raises", "Hanging / Ab Leg Raises"):
            weight = w_val
            reps = int(s_val)
            sets = 1.0
        else:
            weight = w_val
            sets = s_val
    elif m_only_x:
        weight = 0.0
        sets = float(m_only_x.group(1))
    elif m_sets_only:
        weight = 0.0
        sets = float(m_sets_only.group(1))
    elif m_half_set:
        weight = float(m_half_set.group(1))
        sets = 1.5
    elif m_w_sets:
        weight = float(m_w_sets.group(1))
        sets = float(m_w_sets.group(2))
    elif m_rep_list and canonical in ("Pull-Ups", "Dips", "Push-Ups", "Hanging / Ab Leg Raises", "Russian Twists"):
        rep_nums = [int(x) for x in m_rep_list.group(1).split()]
        weight = 0.0
        sets = float(len([r for r in rep_nums if r > 0]) or len(rep_nums))
        reps = max(rep_nums)
        rep_str = "Reps: " + "/".join(str(x) for x in rep_nums)
        note = f"{rep_str}; {note}" if note else rep_str
    elif m_plus_only:
        weight = float(m_plus_only.group(1)) + float(m_plus_only.group(2))
        sets = 1.0
    elif m_single:
        val = abs(float(m_single.group(1)))
        if canonical in ("Pull-Ups", "Dips", "Push-Ups", "Sit-Ups") and val <= 30 and "x" not in s:
            weight = 0.0
            reps = int(val)
            sets = 1.0
        elif canonical == "Plank":
            weight = 0.0
            sets = 1.0
        else:
            weight = val
            sets = 1.0

    return {
        "id": str(uuid.uuid4()),
        "exerciseName": canonical,
        "category": cat,
        "equipment": equip,
        "isCardio": False,
        "weight": round(weight, 2),
        "sets": round(sets, 2),
        "reps": reps,
        "durationMinutes": None,
        "notes": note,
        "rawText": original_raw,
    }


def parse_all() -> dict:
    text = RAW_PATH.read_text()
    raw_blocks = [b.strip() for b in re.split(r"\n\s*\n", text) if b.strip()]

    # Pre-merge block where date header had a blank line right after it (e.g. "Jul 19\n\nSquats...")
    merged_blocks: list[list[str]] = []
    i = 0
    while i < len(raw_blocks):
        lines = [l.strip() for l in raw_blocks[i].splitlines() if l.strip()]
        if len(lines) == 1 and DATE_RE.match(lines[0]) and i + 1 < len(raw_blocks):
            next_lines = [l.strip() for l in raw_blocks[i + 1].splitlines() if l.strip()]
            if not DATE_RE.match(next_lines[0]):
                merged_blocks.append(lines + next_lines)
                i += 2
                continue
        merged_blocks.append(lines)
        i += 1

    # Filter out pure noise blocks
    clean_blocks: list[list[str]] = []
    for lines in merged_blocks:
        if len(lines) == 1 and lines[0].lower() in IGNORE_LINES:
            continue
        if len(lines) == 1 and lines[0] == "8.2 target":
            if clean_blocks:
                clean_blocks[-1].append("(8.2 mile target)")
            continue
        clean_blocks.append(lines)

    # First pass: assign known dates and mark undated blocks as None
    year = 2023
    prev_month_day: tuple[int, int] | None = None
    parsed_sessions = []

    for idx, lines in enumerate(clean_blocks):
        first = lines[0]
        m = DATE_RE.match(first)
        if m:
            mon = MONTHS[m.group(1).lower()]
            day = int(m.group(2))
            extra_header_note = m.group(3)

            # Fix the two single-month typos verified in inspection:
            # 1) 2023: Jun 6 -> "Jan 7" -> Jun 9
            if year == 2023 and prev_month_day == (6, 6) and (mon, day) == (1, 7):
                mon = 6
            # 2) 2026: May 7 -> "Mar 9" -> May 10
            elif year == 2026 and prev_month_day == (5, 7) and (mon, day) == (3, 9):
                mon = 5
            elif prev_month_day is not None and (mon, day) < prev_month_day:
                year += 1

            prev_month_day = (mon, day)
            session_date = date(year, mon, day)
            body_lines = lines[1:]
            session_note = f"Log code: {extra_header_note}" if extra_header_note else None
            parsed_sessions.append({
                "date": session_date,
                "isEstimatedDate": False,
                "rawHeader": first,
                "sessionNote": session_note,
                "bodyLines": body_lines,
            })
        else:
            body_lines = lines
            session_note = None
            if body_lines and body_lines[0] == "122 137920":
                session_note = "122 137920"
                body_lines = body_lines[1:]
            parsed_sessions.append({
                "date": None,
                "isEstimatedDate": True,
                "rawHeader": None,
                "sessionNote": session_note,
                "bodyLines": body_lines,
            })

    # Second pass: interpolate dates for undated blocks between neighboring dated blocks
    n = len(parsed_sessions)
    i = 0
    while i < n:
        if parsed_sessions[i]["date"] is None:
            start_idx = i
            while i < n and parsed_sessions[i]["date"] is None:
                i += 1
            end_idx = i  # first dated after run
            count = end_idx - start_idx
            d_before = parsed_sessions[start_idx - 1]["date"] if start_idx > 0 else date(2023, 5, 18)
            d_after = parsed_sessions[end_idx]["date"] if end_idx < n else d_before + timedelta(days=count + 1)
            span_days = max((d_after - d_before).days, count + 1)
            for k in range(count):
                step = round(span_days * (k + 1) / (count + 1))
                step = max(1, step)
                est = d_before + timedelta(days=step)
                if est >= d_after and d_after > d_before + timedelta(days=1):
                    est = d_after - timedelta(days=1)
                parsed_sessions[start_idx + k]["date"] = est
        else:
            i += 1

    workouts = []
    all_exercises_seen = {}

    for sess in parsed_sessions:
        entries = []
        extra_notes = []
        if sess["sessionNote"]:
            extra_notes.append(sess["sessionNote"])

        for bl in sess["bodyLines"]:
            if bl.lower() in IGNORE_LINES:
                continue
            if bl == "(8.2 mile target)":
                extra_notes.append("8.2 mile target")
                continue
            for item in parse_exercise_line(bl):
                entries.append(item)
                ename = item["exerciseName"]
                if ename not in all_exercises_seen:
                    all_exercises_seen[ename] = {
                        "name": ename,
                        "category": item["category"],
                        "equipment": item["equipment"],
                        "isCardio": item["isCardio"],
                    }

        # Infer workout title from top categories
        cats = [e["category"] for e in entries if not e["isCardio"]]
        title = infer_workout_title(cats, entries)

        workouts.append({
            "id": str(uuid.uuid4()),
            "date": sess["date"].isoformat(),
            "isEstimatedDate": sess["isEstimatedDate"],
            "title": title,
            "notes": "; ".join(extra_notes) if extra_notes else None,
            "entries": entries,
        })

    workouts = infer_units_from_context(workouts)
    workouts, removed_log = scrub_obvious_outliers(workouts)

    # Rebuild active exercise catalog from surviving entries
    surviving_exercises = {}
    for w in workouts:
        for e in w["entries"]:
            ename = e["exerciseName"]
            if ename not in surviving_exercises:
                surviving_exercises[ename] = {
                    "name": ename,
                    "category": e["category"],
                    "equipment": e["equipment"],
                    "isCardio": e["isCardio"],
                }

    print(f"Removed/cleaned {len(removed_log)} obvious outlier entries:")
    for msg in removed_log:
        print(f"  - {msg}")

    return {
        "generatedAt": "2026-12-01T00:00:00Z",
        "workoutCount": len(workouts),
        "entryCount": sum(len(w["entries"]) for w in workouts),
        "exercises": sorted(surviving_exercises.values(), key=lambda x: (x["category"], x["name"])),
        "workouts": workouts,
    }


BODYWEIGHT_ALLOWED_ZERO = {
    "Pull-Ups",
    "Push-Ups",
    "Dips",
    "Plank",
    "Pistol Squat",
    "Hanging / Ab Leg Raises",
    "Sit-Ups",
    "Russian Twists",
    "Back Extension",
}

KG_TO_LB = 2.20462262


def to_lb(weight: float, unit: str) -> float:
    return weight * KG_TO_LB if unit == "kg" else weight


def infer_units_from_context(workouts: list[dict]) -> list[dict]:
    """
    Infers 'kg' vs 'lb' for every historical entry using:
    1. Explicit 'kg' or 'lb'/'lbs' text on the line (including mixed stack + lb add-on plates)
    2. Metric-decimal stack signatures (.2, .3, .7, .8, .9, .75, .25 on cables/machines)
    3. Gym eras verified across the 2023-2026 log:
       - 2023-05-19 .. 2023-07-14: Metric ('kg' / 'km') gym for dumbbells, cables, leg machines, deadlift
       - 2025-12-22 .. 2025-12-29: Holiday metric ('kg') gym visit (78.75, 70.75, 16.25, 28.75, 55/60 fly, 70 lat)
       - Dual-labeled Life Fitness cable stacks read in 'kg' prior to June 2025 (and Lat Pulldown / Leg Press / Assisted Pull-Ups / Shoulder Press Machine <= Apr 2026)
       - US 'lb' free weights & machines otherwise
    """
    metric_decimals = {0.2, 0.3, 0.7, 0.8, 0.9, 0.25, 0.75}

    for w in workouts:
        dt = w["date"]
        for e in w["entries"]:
            if e["isCardio"]:
                e["unit"] = "lb"
                continue

            raw = (e.get("rawText") or "").strip()
            raw_lower = raw.lower()
            name = e["exerciseName"]
            wt = float(e["weight"])

            # Mixed metric stack + rubber lb add-on weight e.g. '52 + 5 lb', '39+ 5lbs', '18 + 2.5 lbs', '45 + 5 lb'
            m_mixed_stack = re.search(r"(\d+(?:\.\d+)?)\s*\+\s*(\d+(?:\.\d+)?)\s*lbs?\b", raw_lower)
            if m_mixed_stack:
                base_kg = float(m_mixed_stack.group(1))
                addon_lb = float(m_mixed_stack.group(2))
                e["weight"] = round(base_kg + addon_lb / KG_TO_LB, 1)
                e["unit"] = "kg"
                continue

            # Explicit unit written on the line
            if re.search(r"\d+\s*kg\b|\bkg\b", raw_lower):
                e["unit"] = "kg"
                continue
            if re.search(r"\d+\s*lbs?\b|\blbs?\b", raw_lower):
                e["unit"] = "lb"
                continue

            # Holiday Dec 22-29, 2025 metric-stack gym visit
            if "2025-12-22" <= dt <= "2025-12-29" and e["equipment"] in ("Machine", "Cable"):
                e["unit"] = "kg"
                continue

            # Characteristic Life Fitness metric stack decimals (e.g. 6.8, 7.9, 10.2, 11.3, 13.5, 14.7, 15.8, 20.3, 54.5, 61.3)
            frac = round(wt - int(wt), 2)
            if frac in metric_decimals and e["equipment"] in ("Cable", "Machine", "Cable / Pneumatic"):
                e["unit"] = "kg"
                continue

            # Exercise- & era-specific context
            if name in ("Barbell Bench Press", "Incline Barbell Bench Press", "Decline Barbell Bench Press", "Barbell Squat", "Romanian Deadlift (RDL)", "Barbell Shoulder Press", "Smith Incline Bench Press", "Smith Machine Squat", "Smith Shoulder Press", "Back Extension"):
                # Consistently logged on the same plate scale across 2023-2026
                e["unit"] = "lb"
            elif name == "Deadlift":
                e["unit"] = "kg" if dt <= "2023-07-14" else "lb"
            elif e["equipment"] == "Dumbbell":
                if dt <= "2023-07-14" and wt <= 25:
                    e["unit"] = "kg"
                else:
                    e["unit"] = "lb"
            elif name in ("Lat Pulldown", "Leg Press"):
                e["unit"] = "kg"
            elif name == "One-Arm Cable Row":
                e["unit"] = "kg" if dt <= "2025-05-31" else "lb"
            elif name == "Seated Cable Row":
                e["unit"] = "kg" if wt <= 75 else "lb"
            elif name == "Row Machine":
                e["unit"] = "kg" if wt <= 92 else "lb"
            elif name == "Chest Press Machine":
                e["unit"] = "kg" if wt <= 90 else "lb"
            elif name == "Assisted Pull-Ups":
                e["unit"] = "kg"
            elif name == "Shoulder Press Machine":
                e["unit"] = "kg" if dt <= "2026-06-01" else "lb"
            elif name in ("Cable Hammer Curl", "Cable Lateral Raises", "One-Arm Cable Tricep", "Cable Skull Crushers"):
                e["unit"] = "kg" if dt <= "2025-05-31" else "lb"
            elif name == "Face Pulls":
                e["unit"] = "kg" if wt <= 25 else "lb"
            elif name == "Tricep Pushdown":
                e["unit"] = "kg" if (dt <= "2024-12-31" and wt <= 24) else "lb"
            elif name == "Cable Chest Flies":
                e["unit"] = "kg" if wt <= 16 else "lb"
            elif name == "Leg Extension":
                e["unit"] = "kg" if wt <= 65 else "lb"
            elif name == "Leg Curl":
                e["unit"] = "kg" if wt <= 75 else "lb"
            elif name == "Chest Fly Machine":
                e["unit"] = "kg" if wt <= 65 else "lb"
            elif name == "Barbell Bicep Curl":
                e["unit"] = "kg" if (dt <= "2023-07-14" and wt <= 20) else "lb"
            else:
                e["unit"] = "kg" if dt <= "2023-07-14" else "lb"

    return workouts


def scrub_obvious_outliers(workouts: list[dict]) -> tuple[list[dict], list[str]]:
    log: list[str] = []

    # 1) Fix unambiguous typo notes first
    for w in workouts:
        for e in w["entries"]:
            raw = (e.get("rawText") or "").strip()
            if raw == "Bb bicep curl 65 (20)" and e["weight"] == 65.0:
                e["weight"] = 20.0
                log.append(f"Fixed unit conversion spike ({w['date']}): '{raw}' 65 -> 20")
            elif raw == "One leg curl 6 x 1" and e["weight"] == 6.0:
                e["weight"] = 60.0
                log.append(f"Fixed dropped-zero typo ({w['date']}): '{raw}' 6 -> 60")

    # 2) Remove unrecorded 0-weight placeholders on strictly weighted equipment
    for w in workouts:
        if len(w["entries"]) <= 1:
            continue
        kept = []
        for e in w["entries"]:
            if not e["isCardio"] and e["weight"] <= 0 and e["exerciseName"] not in BODYWEIGHT_ALLOWED_ZERO:
                # Special case: 'Db shoulder press (do 40x 4)' had note only, no logged sets
                log.append(f"Removed unrecorded 0-weight placeholder ({w['date']}): {e['exerciseName']} | raw='{e.get('rawText')}'")
                continue
            kept.append(e)
        if kept:
            w["entries"] = kept

    # 3) Detect isolated numerical spikes & cliffs per exercise (two passes so an adjacent cliff doesn't poison its neighbor)
    assisted_lifts = {"Assisted Pull-Ups", "Assisted Dips"}

    for _pass in range(2):
        by_ex: dict[str, list[tuple[str, dict]]] = {}
        for w in workouts:
            for e in w["entries"]:
                if not e["isCardio"] and e["weight"] > 0:
                    by_ex.setdefault(e["exerciseName"], []).append((w["date"], e))

        pass_outliers: set[str] = set()
        for name, items in by_ex.items():
            n = len(items)
            if n < 4:
                continue
            weights = [to_lb(x[1]["weight"], x[1].get("unit", "lb")) for x in items]
            global_med = statistics.median(weights)

            for i, (dt, entry) in enumerate(items):
                raw_txt = (entry.get("rawText") or "").lower()
                if re.search(r"\b(kg|lbs?)\b|\d+(kg|lbs?)\b", raw_txt):
                    continue
                wt = to_lb(entry["weight"], entry.get("unit", "lb"))
                lo = max(0, i - 3)
                hi = min(n, i + 4)
                neighbors = [weights[j] for j in range(lo, hi) if j != i]
                if len(neighbors) < 2:
                    continue
                local_med = statistics.median(neighbors)

                adj = []
                if i > 0:
                    adj.append(weights[i - 1])
                if i + 1 < n:
                    adj.append(weights[i + 1])
                max_adj = max(adj)
                min_adj = min(adj)

                similar_or_higher_count = sum(1 for x in weights if x >= wt * 0.95)
                if similar_or_higher_count >= 3:
                    is_spike = False
                else:
                    is_spike = (wt > local_med * 1.60 and wt > max_adj * 1.38) or (wt > global_med * 2.5 and wt > max_adj * 1.35)
                # Never treat the very first session (i == 0) or progression toward 0 on assisted lifts as a cliff
                if i == 0 or (name in assisted_lifts and i >= n - 2):
                    is_cliff = False
                else:
                    is_cliff = wt < local_med * 0.50 and wt < min_adj * 0.68

                if is_spike or is_cliff:
                    pass_outliers.add(entry["id"])
                    kind = "spike" if is_spike else "cliff"
                    log.append(
                        f"Removed {kind} outlier ({dt}): {name} wt={wt} (local_med={local_med:.1f}, adj={adj}) | raw='{entry.get('rawText')}'"
                    )

        if not pass_outliers:
            break
        for w in workouts:
            w["entries"] = [e for e in w["entries"] if e["id"] not in pass_outliers]

    cleaned_workouts = [w for w in workouts if w["entries"]]
    return cleaned_workouts, log


def infer_workout_title(cats: list[str], entries: list[dict]) -> str:
    if not cats:
        if any(e["isCardio"] for e in entries):
            return "Cardio"
        return "Workout"
    unique = list(dict.fromkeys(cats))
    s = set(cats)
    if s <= {"Legs", "Core"} and "Legs" in s:
        return "Legs"
    if s == {"Core"}:
        return "Core & Abs"
    if "Chest" in s and "Back" in s:
        return "Chest & Back"
    if "Chest" in s and ("Shoulders" in s or "Triceps" in s) and "Back" not in s:
        return "Push (Chest & Shoulders)"
    if "Back" in s and "Biceps" in s and "Chest" not in s and "Shoulders" not in s:
        return "Pull (Back & Biceps)"
    if "Shoulders" in s and ("Biceps" in s or "Triceps" in s) and "Chest" not in s and "Back" not in s:
        return "Shoulders & Arms"
    if len(unique) == 1:
        return unique[0]
    return f"{unique[0]} & {unique[1]}"


if __name__ == "__main__":
    data = parse_all()
    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    OUT_PATH.write_text(json.dumps(data, indent=2))
    print(f"Wrote {data['workoutCount']} workouts and {data['entryCount']} entries across {len(data['exercises'])} canonical exercises.")
    print(f"First workout: {data['workouts'][0]['date']} - {data['workouts'][0]['title']}")
    print(f"Last workout:  {data['workouts'][-1]['date']} - {data['workouts'][-1]['title']}")
    print("\nCanonical exercises:")
    for ex in data["exercises"]:
        cnt = sum(1 for w in data["workouts"] for e in w["entries"] if e["exerciseName"] == ex["name"])
        max_w = max((e["weight"] for w in data["workouts"] for e in w["entries"] if e["exerciseName"] == ex["name"]), default=0)
        print(f"  [{ex['category']:9s}] {ex['name']:30s} ({ex['equipment']:20s}) -> {cnt:3d} logs, max={max_w}")
