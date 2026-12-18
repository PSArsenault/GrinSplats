"""Extract numeric damage spell facts from the pinned Forever class cards."""
import argparse
from collections import defaultdict
from pathlib import Path
import re


REVISION = "a608ab818d8596a5739697cfb958744ba8292f0d"
SCHOOLS = {"physical": 1, "holy": 2, "fire": 4, "nature": 8, "frost": 16, "shadow": 32, "arcane": 64}


def class_cards(paths):
    cards = {}
    for path in paths:
        for block in re.split(r"^=+\s*$", path.read_text(encoding="utf-8"), flags=re.M):
            header = re.search(r"^(\d+) [^\n]+", block, re.M)
            if header:
                cards[int(header[1])] = block
    return cards


def school(card):
    line = re.search(r"^school[ \t]+([a-z+]+)[ \t]*$", card, re.M)
    elements = line[1].split("+") if line else []
    if elements and all(element in SCHOOLS for element in elements):
        return sum(SCHOOLS[element] for element in set(elements))


DIRECT = re.compile(r"^[ \t]*E_(?:SCHOOL_DAMAGE|HEALTH_LEECH|WEAPON_DAMAGE(?:_NOSCHOOL)?|NORMALIZED_WEAPON_DMG|WEAPON_PERCENT_DAMAGE)\b[^\n]*", re.M)
HOSTILE_AREA = {15, 16, 24, 54, 104}
# For estimates only. These single-target families can have travel time.
# Never assume every ranged ability has a projectile (e.g. Mind Blast).
PROJECTILE_FAMILIES = {
    "Fireball", "Pyroblast", "Frostbolt", "Ice Lance", "Shadow Bolt", "Incinerate",
    "Lightning Bolt", "Lava Burst", "Wrath", "Arcane Shot", "Aimed Shot", "Steady Shot",
    "Frostfire Bolt", "Spellfrost Bolt", "Chaos Bolt", "Hammer of Wrath", "Arcane Barrage",
}
# Only verified non-damaging actions. Some control debuffs have a delayed
# damage component in a separate spell, so an aura effect alone is insufficient.
UTILITY_FAMILIES = {
    "druid": {"Soothe Animal", "Hibernate"},
    "hunter": {"Hunter's Mark", "Concussive Shot"},
    "mage": {"Polymorph"},
    "paladin": {"Hammer of Justice", "Turn Undead", "Repentance"},
    "priest": {"Silence", "Mind Soothe", "Shackle Undead"},
    "rogue": {"Sap", "Blind"},
    "shaman": {"Purge"},
    "warlock": {"Curse of Weakness", "Fear", "Banish"},
    "warrior": {"Disarm"},
}
# Other cards of the same name include triggers or proc effects.
UTILITY_IDS = {
    2096, 10909, 15286,  # Mind Vision, Vampiric Embrace
    8122, 8124, 10888, 10890, 27610,  # Psychic Scream (area fear)
    5484, 17928,  # Howl of Terror (area fear)
}


def weapon_action(card, name, rows):
    """Identify explicit single-target weapon actions with a known school."""
    # NOSCHOOL uses the equipped weapon's school, which can differ from
    # the spell card. Require player-action metadata to avoid passive strikes.
    if not any("WEAPON" in row and "target=[6,0]" in row for row in rows):
        return False
    if any("NOSCHOOL" in row or area_effect(row) for row in rows):
        return False
    tooltip = re.search(r"^tooltip\s+(.+)$", card, re.M)
    return (not name.startswith(("Test ", "Copy of "))
            and bool(re.search(r"^(cost|cooldown|cast|gcd)[ \t]+", card, re.M))
            and bool(tooltip)
            and not re.search(r"\b(enemies|multiple targets|other targets|additional targets)\b", tooltip[1], re.I))


def area_effect(line):
    targets = re.search(r"target=\[(\d+),(\d+)\]", line)
    chain = re.search(r"\bchain=(\d+)", line)
    return (targets and (int(targets[1]) in HOSTILE_AREA or int(targets[2]) in HOSTILE_AREA)) or (chain and int(chain[1]) > 1)


def targeted_periodic(card, cards):
    duration = re.search(r"^duration[ \t]+([\d.]+) s\s*$", card, re.M)
    if not duration:
        return None
    seconds = float(duration[1])
    channel = bool(re.search(r"^attrs[^\n]*\bchanneled\b", card, re.M))
    candidates = set()
    for line in card.splitlines():
        effect = re.match(r"\s*E_APPLY_AURA A_PERIODIC_(DAMAGE(?:_PERCENT)?|LEECH|TRIGGER_SPELL)\b", line)
        tick = re.search(r"\bperiod=(\d+)ms\b", line)
        if not effect or not tick:
            continue
        interval = int(tick[1]) / 1000
        if not 0.25 <= interval <= seconds <= 600:
            continue
        element = school(card)
        targeted = "target=[6,0]" in line
        if effect[1] == "TRIGGER_SPELL":
            child_id = re.search(r"\btrigger=(\d+)\b", line)
            child = cards.get(int(child_id[1]), "") if child_id else ""
            if not any("target=[6,0]" in row for row in DIRECT.findall(child)):
                continue
            if channel and "target=[1,0]" in line:
                targeted = True
            element = school(child)
        if element and (targeted or area_effect(line)):
            candidates.add((element, interval, seconds, bool(DIRECT.search(card)), channel, not targeted))
    if len(candidates) == 1:
        return candidates.pop()


def generate_combat(source):
    periodic, areas, direct_schools = defaultdict(set), defaultdict(set), defaultdict(set)
    weapons = defaultdict(set)
    releases = defaultdict(set)
    projectiles, utility = set(), set()
    for directory in sorted(path for path in source.iterdir() if path.is_dir()):
        cards = class_cards(directory.glob("*.txt"))
        families = defaultdict(list)
        for spell, card in cards.items():
            rank = re.search(r"^\d+ (.+?) \(Rank \d+\)[ \t]*$", card, re.M)
            if rank:
                families[rank[1]].append(spell)
        family_id = {spell: min(ids) for ids in families.values() if len(ids)>1 for spell in ids}
        for spell, card in cards.items():
            element = school(card)
            header = re.search(r"^\d+ (.+?)(?: \(Rank \d+\))?[ \t]*$", card, re.M)
            name = header[1] if header else ""
            rows = DIRECT.findall(card)
            if spell in UTILITY_IDS or (name in UTILITY_FAMILIES.get(directory.name, ())
                                        and "target=[6,0]" in card):
                if rows or re.search(r"\b(?:A_PERIODIC_\w+|E_TRIGGER_SPELL|E_CREATE_AREATRIGGER)\b", card):
                    raise ValueError(f"Review utility spell {spell} for damage or triggered effects")
                utility.add(spell)
            if element and any(row.lstrip().startswith(('E_SCHOOL_DAMAGE ', 'E_HEALTH_LEECH ')) and 'target=[6,0]' in row for row in rows):
                direct_schools[element].add(spell)
                if name in PROJECTILE_FAMILIES:
                    projectiles.add(spell)
            elif element and weapon_action(card, name, rows):
                weapons[element].add(spell)
                if name in PROJECTILE_FAMILIES or re.search(r"^defense[ \t]+ranged\b", card, re.M):
                    projectiles.add(spell)
            if element and any(area_effect(line) for line in rows):
                areas[element].add(spell)
            rule = targeted_periodic(card, cards)
            if rule:
                periodic[rule + (family_id.get(spell, 0),)].add(spell)
                # A targeted channel can launch a distinct damage spell on
                # each tick. Keep the exact parent/child rank association.
                if rule[4] and not rule[5]:
                    for child in re.findall(r"^\s*E_APPLY_AURA A_PERIODIC_TRIGGER_SPELL\b[^\n]*?\btrigger=(\d+)\b", card, re.M):
                        data = cards.get(int(child), "")
                        damage = DIRECT.findall(data)
                        if (school(data) == rule[0] and len(damage) == 1
                                and "target=[6,0]" in damage[0] and not area_effect(damage[0])):
                            releases[spell].add(int(child))
    if not periodic or not areas:
        raise ValueError("The input contains no class periodic or direct area effects")
    lines = [
        "-- Generated numeric spell facts, WoW Forever 1.60.1.71139.",
        "-- https://github.com/wowsims/gamedata/tree/" + REVISION + "/spells",
        "local _, H = ...", "H.periodicSpells={}", "H.areaDamageSpells={}",
        "local function periodic(school,period,duration,direct,channel,auraOnly,family,ids)",
        "    local rule={school=school,period=period,duration=duration,direct=direct,channel=channel,auraOnly=auraOnly,family=family}",
        "    for _,id in ipairs(ids) do H.periodicSpells[id]=rule end", "end",
        "local function area(school,ids)",
        "    for _,id in ipairs(ids) do H.areaDamageSpells[id]=school end", "end",
    ]
    for (element, period, duration, direct, channel, owned, family), ids in sorted(periodic.items()):
        flags = ",".join(str(flag).lower() for flag in (direct, channel, owned))
        members = ",".join(map(str,sorted(ids)))
        lines.append(f"periodic({element},{period:g},{duration:g},{flags},{family or 'nil'},{{{members}}})")
    lines.append("H.channelChildren={" + ",".join(
        f"[{parent}]={next(iter(children))}" for parent, children in sorted(releases.items())
        if len(children) == 1) + "}")
    lines += ["H.directSpellSchools={}", "local function direct(school,ids)",
              "    for _,id in ipairs(ids) do H.directSpellSchools[id]=school end", "end"]
    for element, ids in sorted(direct_schools.items()):
        members = ",".join(map(str, sorted(ids)))
        lines.append(f"direct({element},{{{members}}})")
    lines.append("H.weaponSpellSchools={}")
    for element, ids in sorted(weapons.items()):
        members = ",".join(map(str, sorted(ids)))
        lines.append(f"for _,id in ipairs({{{members}}}) do H.weaponSpellSchools[id]={element} end")
    lines += ["H.utilitySpells={}", "for _,id in ipairs({" + ",".join(map(str, sorted(utility))) +
              "}) do H.utilitySpells[id]=true end"]
    lines += ["H.projectileSpells={}", "for _,id in ipairs({" + ",".join(map(str, sorted(projectiles))) +
              "}) do H.projectileSpells[id]=true end"]
    for element, ids in sorted(areas.items()):
        members = ",".join(map(str,sorted(ids)))
        lines.append(f"area({element},{{{members}}})")
    return "\n".join(lines) + "\n"


def ground_rule(card, cards):
    if "E_CREATE_AREATRIGGER" not in card:
        return None
    ticks = set(re.findall(r"^\s*E_APPLY_AURA A_PERIODIC_DUMMY [^\n]*?period=(\d+)ms\b", card, re.M))
    duration = re.search(r"^duration\s+([\d.]+) s\s*$", card, re.M)
    description = re.search(r"^tooltip\s+([^\n]+)", card, re.M)
    element = school(card)
    if len(ticks) != 1 or not (duration and description and element):
        return None
    # Healing fields have the same periodic dummy effect. Require a referenced
    # spell in this class's data whose effect actually deals matching damage.
    children = [cards.get(int(spell), "") for spell in re.findall(r"\$(\d+)[ms]\d+", description[1])]
    if not any(re.search(r"^\s*E_SCHOOL_DAMAGE\b", child, re.M) and school(child) == element for child in children):
        return None
    period, seconds = int(next(iter(ticks))) / 1000, float(duration[1])
    if not 0.25 <= period <= seconds <= 60:
        return None
    channel = bool(re.search(r"^attrs[^\n]*\bchanneled\b", card, re.M))
    return element, period, seconds, channel


def generate(source):
    rules = defaultdict(set)
    for directory in sorted(path for path in source.iterdir() if path.is_dir()):
        cards = class_cards(directory.glob("*.txt"))
        for spell, card in cards.items():
            rule = ground_rule(card, cards)
            if rule:
                rules[rule].add(spell)
    if not rules:
        raise ValueError("No qualifying ground spells found in the input spell directory")
    lines = [
        "-- Generated by build_spell_data.py from WoW Forever 1.60.1.71139.",
        "-- Numeric facts from https://github.com/wowsims/gamedata/tree/" + REVISION + "/spells",
        "local _, H = ...", "H.groundDamageSpells={}",
        "local function add(school,period,duration,channel,ids)",
        "    local rule={school=school,period=period,duration=duration,channel=channel}",
        "    for _,id in ipairs(ids) do H.groundDamageSpells[id]=rule end", "end",
    ]
    for (element, period, duration, channel), ids in sorted(rules.items()):
        spell_ids = ",".join(str(spell) for spell in sorted(ids))
        lines.append(f"add({element},{period:g},{duration:g},{str(channel).lower()},{{{spell_ids}}})")
    return "\n".join(lines) + "\n"


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path, help="spells directory from wowsims/gamedata at " + REVISION)
    args = parser.parse_args()
    directory = Path(__file__).resolve().parent / "GrinHits"
    for name, content in (("GroundData.lua", generate(args.source)), ("PeriodicData.lua", generate_combat(args.source))):
        with (directory / name).open("w", encoding="utf-8", newline="\n") as dest:
            dest.write(content)
