"""An evening of made-up conversations, used by the tests and by scripts/screenshots.py."""
import time

PEOPLE = [
    ("Mirelle", "PRIEST", "Priest", "Human", 60, "Stormwind"),
    ("Thoregar", "WARRIOR", "Warrior", "Dwarf", 60, "Ironforge"),
    ("Sylvara", "DRUID", "Druid", "Night Elf", 58, "Felwood"),
    ("Knarx", "MAGE", "Mage", "Gnome", 60, "Winterspring"),
    ("Falkrin", "HUNTER", "Hunter", "Dwarf", 54, "Un'Goro Crater"),
    ("Ysolde", "PALADIN", "Paladin", "Human", 60, "Stormwind"),
    ("Dorn", "ROGUE", "Rogue", "Human", 47, "Tanaris"),
]
ITEM = "|cffa335ee|Hitem:18803::::::::60:::::|h[Finkle's Lava Dredger]|h|r"


def populate(game):
    lua, sim = game.lua, game.sim
    add = lua.eval("function(t, k, v) t[k] = v end")
    for i, (name, file, cls, race, level, zone) in enumerate(PEOPLE):
        add(sim.people, name, lua.table_from({"name": name, "classFile": file, "class": cls, "race": race}))
        if i < 5:
            add(sim.guildList, i + 1, lua.table_from({"name": f"{name}-Rabenfels", "level": level, "class": cls, "classFile": file, "zone": zone, "online": i != 3, "status": 1 if i == 2 else 0}))
    add(sim.friends, 1, lua.table_from({"name": "Ysolde", "connected": True, "level": 60, "area": "Stormwind", "guid": "Player-1-Ysolde", "afk": False, "dnd": False}))
    info = lua.table_from({"isOnline": True, "characterName": "Lunara", "areaName": "Moonglade", "clientProgram": "WoW", "characterLevel": 60, "className": "Druid", "classFilename": "DRUID", "gameAccountID": 77, "playerGuid": "Player-2-Lunara"})
    add(sim.bnet, 1, lua.table_from({"bnetAccountID": 5, "accountName": "|Kq1|k", "battleTag": "Nachteule#21337", "gameAccountInfo": info, "isAFK": False, "isDND": False, "lastOnlineTime": 0}))


def talk(game, lines):
    """lines: (seconds since the previous line, event, text, sender, extra)."""
    for wait, event, text, sender, *extra in lines:
        game.sim.epoch += wait
        game.sim.Chat(event, text, sender, game.lua.table_from(extra[0]) if extra else None)


def quiet_arrivals(game):
    """Messages only show a toast, so no window opens by itself."""
    for key, mode in (("whenWorld", "toast"), ("whenCity", "toast"), ("whenInstance", "toast"), ("whenCombat", "silent")):
        game.ns.Store.Set(key, mode)


def evening(game):
    populate(game)
    game.sim.epoch = time.mktime((2026, 12, 23, 18, 2, 0, 0, 0, -1)) - 2 * 86400
    game.login()
    quiet_arrivals(game)
    me = "Testheld-Rabenfels"
    talk(game, [
        (0, "WHISPER", "Hi! Are you coming to the raid tomorrow?", "Mirelle-Rabenfels"),
        (70, "WHISPER_INFORM", "Sure, I will be on at seven :)", "Mirelle-Rabenfels"),
        (30, "WHISPER", "Perfect, that makes all our healers.", "Mirelle-Rabenfels"),
        (86400, "BN_WHISPER", "questing again?", "|Kq1|k", {"bn": 5}),
        (40, "BN_WHISPER_INFORM", "always xD", "|Kq1|k", {"bn": 5}),
        (3000, "WHISPER", "Are you still selling the arcanite bar?", "Dorn-Rabenfels"),
        (60, "WHISPER_INFORM", "Already gone, sorry :(", "Dorn-Rabenfels"),
        (74000, "GUILD", "Anyone up for Dire Maul?", "Falkrin-Rabenfels"),
        (50, "GUILD", "I am in, give me 5 minutes", "Sylvara-Rabenfels"),
        (12, "GUILD", "need to repair first", "Sylvara-Rabenfels"),
        (40, "GUILD", "I will join too :D", me),
        (3800, "WHISPER", "Consumables are done. 20 healing potions and a few flasks are in the guild bank :potion:", "Mirelle-Rabenfels"),
        (25, "WHISPER", "Look what dropped yesterday: " + ITEM, "Mirelle-Rabenfels"),
        (45, "WHISPER_INFORM", "Wow, congratulations! And it looks great as well. Do you already have an enchant for it in mind?", "Mirelle-Rabenfels"),
        (90, "WHISPER", "Not yet. There is a bit about it here: https://everloot.app/items/18803", "Mirelle-Rabenfels"),
        (8, "WHISPER", "<3", "Mirelle-Rabenfels"),
        (20, "WHISPER", "Can you summon me? I am still in Winterspring.", "Knarx-Rabenfels"),
        (15, "WHISPER", "And I bring the drinks :beer:", "Knarx-Rabenfels"),
    ])
    game.advance(1)
