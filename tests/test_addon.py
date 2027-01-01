#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["lupa>=2.0", "pillow"]
# ///
"""Behaviour of the whole addon in the simulated client. Run with: uv run tests/test_addon.py"""
import pathlib
import sys
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from scene import ITEM, evening, populate, quiet_arrivals  # noqa: E402
from simhost import Game  # noqa: E402

MIRELLE = "Mirelle-Rabenfels"


def values(table):
    return list(table.values())


class Case(unittest.TestCase):
    locale = "enUS"
    surnames = False
    # Most tests want the chats closed when messages arrive; OwnWindow covers the defaults.
    toasts_only = True

    def setUp(self):
        self.game = Game(self.locale, surnames=self.surnames)
        populate(self.game)
        self.game.login()
        self.ns, self.sim, self.store = self.game.ns, self.game.sim, self.game.ns.Store
        if self.toasts_only:
            quiet_arrivals(self.game)

    def pop(self, key):
        return self.ns.UI.pops[key]

    def chat(self, key):
        return self.store.Find(key)

    def texts(self, key):
        return [m.x for m in values(self.chat(key).messages)]

    def whisper(self, text, sender=MIRELLE, **extra):
        return self.sim.Chat("WHISPER", text, sender, self.game.lua.table_from(extra))

    def open(self, key):
        return self.ns.UI.OpenChat(self.chat(key), True)

    def write(self, pane, text):
        edit = pane.composer.edit
        edit.Type(edit, text)
        edit.Press(edit, "Enter")

    def toasts(self):
        return values(self.ns.Toast.active)

    def fight(self, on=True):
        self.sim.state.combat = on
        self.sim.Fire("PLAYER_REGEN_DISABLED" if on else "PLAYER_REGEN_ENABLED")
        if not on:
            self.game.advance(1.2)


class Conversations(Case):
    def test_messages_are_painted(self):
        self.whisper("Hello")
        for show in (lambda: self.open("w:mirelle"), lambda: self.ns.UI.PopOut(self.chat("w:mirelle")).pane):
            row = show().messages.rows[self.chat("w:mirelle").messages[1]]
            self.assertIsInstance(self.sim.rect(row.bubble), tuple)
            drawn = [i.text for i in values(self.sim.Draw()) if i.kind == "text"]
            self.assertTrue(any(t.startswith("Hello |T") for t in drawn))

    def test_incoming_whisper_is_filed_counted_and_hidden_in_the_default_chat(self):
        self.assertFalse(self.whisper("Hello"))
        chat = self.chat("w:mirelle")
        self.assertEqual((chat.name, chat.unread, self.texts("w:mirelle")), ("Mirelle", 1, ["Hello"]))
        self.assertEqual(len(self.toasts()), 1)
        self.assertEqual(values(self.sim.sounds), ["Chime"])

    def test_the_reply_key_of_the_game_keeps_its_target(self):
        self.whisper("Hello")
        self.assertEqual(values(self.sim.lastTell), [MIRELLE, "WHISPER"])

    def test_default_chat_keeps_whispers_when_asked(self):
        self.store.Set("hideDefault", False)
        self.assertTrue(self.whisper("Hello"))

    def test_battle_net_whisper_without_a_battletag_stays_in_the_default_chat(self):
        self.assertTrue(self.sim.Chat("BN_WHISPER", "hi", "|Kq9|k", self.game.lua.table_from({"bn": 99})))

    def test_own_message_waits_for_the_echo(self):
        self.whisper("Hello")
        pane = self.open("w:mirelle")
        self.write(pane, "Hi there")
        m = values(self.chat("w:mirelle").messages)[-1]
        self.assertEqual((m.x, m.o, m.st), ("Hi there", True, 0))
        self.sim.Echo()
        self.assertEqual(m.st, 1)
        self.assertEqual(self.texts("w:mirelle"), ["Hello", "Hi there"])

    def test_no_echo_marks_the_message_failed_and_a_late_one_repairs_it(self):
        self.whisper("Hello")
        self.write(self.open("w:mirelle"), "Hi")
        self.game.advance(16)
        m = values(self.chat("w:mirelle").messages)[-1]
        self.assertEqual(m.st, 3)
        self.sim.Echo()
        self.assertEqual(m.st, 1)
        self.assertEqual(self.texts("w:mirelle"), ["Hello", "Hi"])

    def test_player_not_found(self):
        self.ns.UI.OpenChat(self.store.WhisperChat("Nobody"), True)
        self.ns.Engine.Send(self.chat("w:nobody"), "Hi")
        self.sim.Chat("SYSTEM", "No player named 'Nobody' is currently playing.", "")
        first, second = values(self.chat("w:nobody").messages)
        self.assertEqual((first.st, second.k), (3, "sys"))

    def test_resend(self):
        self.whisper("Hello")
        chat = self.chat("w:mirelle")
        self.ns.Engine.Send(chat, "again")
        self.game.advance(16)
        self.ns.Engine.Resend(chat, values(chat.messages)[-1])
        self.assertEqual(self.texts("w:mirelle"), ["Hello", "again"])
        self.assertEqual(values(chat.messages)[-1].st, 0)

    def test_resend_keeps_the_quote(self):
        self.whisper("Hello")
        chat = self.chat("w:mirelle")
        self.ns.Engine.Send(chat, "again", values(chat.messages)[0])
        self.game.advance(16)
        self.ns.Engine.Resend(chat, values(chat.messages)[-1])
        quote = values(chat.messages)[-1].q
        self.assertEqual((quote.s, quote.x), ("Mirelle", "Hello"))

    def test_answer_from_elsewhere_clears_the_counter(self):
        self.whisper("Hello")
        self.sim.Chat("WHISPER_INFORM", "Hi", MIRELLE)
        self.assertEqual(self.chat("w:mirelle").unread, 0)

    def test_long_text_is_split_with_links_whole(self):
        self.whisper("Hello")
        text = "word " * 47 + ITEM + " äöü" * 40
        self.write(self.open("w:mirelle"), text)
        sent = [m.text for m in values(self.sim.sent)]
        self.assertGreater(len(sent), 1)
        self.assertTrue(all(len(t.encode()) <= 255 for t in sent))
        self.assertEqual(sum(ITEM in t for t in sent), 1)
        self.assertEqual(" ".join(sent).split(), text.split())

    def test_battle_net(self):
        self.sim.Chat("BN_WHISPER", "hi", "|Kq1|k", self.game.lua.table_from({"bn": 5}))
        pane = self.open("bn:nachteule#21337")
        self.write(pane, "hey")
        self.assertEqual(values(self.sim.sent)[0].target, 5)
        self.sim.Echo()
        self.assertEqual(self.texts("bn:nachteule#21337"), ["hi", "hey"])

    def test_groups_and_their_channels(self):
        self.sim.state.party = 3
        for event, key, kind in (("GUILD", "guild", "GUILD"), ("PARTY", "party", "PARTY")):
            self.sim.Chat(event, "hi all", MIRELLE)
            self.write(self.open(key), "hey")
            self.assertEqual(values(self.sim.sent)[0].type, kind)
            self.sim.Echo()
            self.assertEqual(self.texts(key), ["hi all", "hey"])
        self.sim.Chat("RAID", "x", MIRELLE)
        ok, why = self.ns.Engine.CanSend(self.chat("raid"))
        self.assertFalse(ok)
        self.assertTrue(why)

    def test_community_and_channel(self):
        self.store.Set("showChannels", True)
        self.sim.Chat("COMMUNITIES_CHANNEL", "hi", "Mirelle", self.game.lua.table_from({"base": "Community:12:3"}))
        self.write(self.open("club:12:3"), "yo")
        self.assertEqual(values(self.sim.sent)[0].target, "12:3")
        self.sim.sent = self.game.lua.table()
        self.sim.Chat("CHANNEL", "WTS", MIRELLE, self.game.lua.table_from({"zone": 2, "base": "Trade", "index": 2}))
        self.write(self.open("c:z2"), "wtb")
        self.assertEqual((values(self.sim.sent)[0].type, values(self.sim.sent)[0].target), ("CHANNEL", 2))

    def test_own_community_message_is_the_echo_and_not_news(self):
        where = {"base": "Community:12:3"}
        self.sim.Chat("COMMUNITIES_CHANNEL", "hi", "Mirelle", self.game.lua.table_from(where))
        self.write(self.open("club:12:3"), "yo")
        sounds = len(self.sim.sounds)
        self.sim.Chat("COMMUNITIES_CHANNEL", "yo", "Testheld", self.game.lua.table_from(where))
        self.assertEqual(self.texts("club:12:3"), ["hi", "yo"])
        self.assertEqual(values(self.chat("club:12:3").messages)[-1].st, 1)
        self.assertEqual((self.chat("club:12:3").unread, len(self.sim.sounds)), (0, sounds))

    def test_groups_only_notify_when_named(self):
        self.sim.Chat("GUILD", "hello", MIRELLE)
        self.assertEqual(len(self.toasts()), 0)
        self.sim.Chat("GUILD", "Testheld, are you there?", MIRELLE)
        self.assertEqual(len(self.toasts()), 1)

    def test_a_name_counts_at_the_start_of_a_word_only(self):
        mentions = self.ns.Notify.Mentions
        for text in ("Testheld?", "hi @testheld!", "Testhelds turn", "„Testheld“ …", "so—Testheld"):
            self.assertTrue(mentions(text), text)
        for text in ("xTestheld", "äTestheld", "жTestheld", "nobody"):
            self.assertFalse(mentions(text), text)

    def test_away_note(self):
        self.whisper("Hello")
        self.sim.Chat("AFK", "eating", MIRELLE)
        self.assertEqual(values(self.chat("w:mirelle").messages)[-1].x, "Away: eating")

    def test_commands_go_to_the_game(self):
        self.whisper("Hello")
        pane = self.open("w:mirelle")
        edit = pane.composer.edit
        edit.Type(edit, "/w Nolc hi")
        self.assertEqual((self.sim.openedChat, edit.GetText(edit)), ("/w Nolc hi", ""))
        self.write(pane, "  /dance")
        self.assertEqual(self.sim.openedChat, "/dance")
        self.assertEqual(len(self.sim.sent), 0)

    def test_toast_hands_a_command_to_the_game(self):
        self.whisper("Hello")
        toast = self.toasts()[0]
        toast.reply.Click(toast.reply)
        toast.edit.Type(toast.edit, "/dance")
        toast.edit.Press(toast.edit, "Enter")
        self.assertEqual(self.sim.openedChat, "/dance")
        self.assertEqual(len(self.sim.sent), 0)

    def test_search_and_filters_ignore_case_beyond_ascii(self):
        self.whisper("\u041f\u0440\u0438\u0432\u0435\u0442 \u0401\u0436, \u00c4rmel")
        for query in ("\u043f\u0440\u0438\u0432\u0435\u0442", "\u0451\u0416", "\u00e4RMEL"):
            self.assertEqual(len(self.store.Search(query)), 1, query)
        self.assertEqual(self.ns.Fold("\u042f\u0426\u0410\u042c"), "\u044f\u0446\u0430\u044c")
        # The keys of stored chats stay as they were.
        self.assertEqual(self.ns.Lower("\u042f"), "\u042f")


class Surnames(Case):
    """Forever: names are "First Last" and there is no realm in them."""

    surnames = True

    def test_character_key_and_own_name(self):
        self.assertEqual((self.store.me, self.ns.PlayerName()), ("Testheld Winterborn", "Testheld Winterborn"))

    def test_history_of_the_first_version_is_taken_over(self):
        game = Game(surnames=True)
        game.g.RavenpostDB = game.lua.eval(
            """{ chars = { ["Testheld-"] = { chats = { ["w:nolc berg"] = { key = "w:nolc berg", kind = "whisper",
            name = "Nolc Berg", target = "Nolc Berg", unread = 0, last = 1, messages = { { t = 1, x = "old" } } } } } } }"""
        )
        game.login()
        self.assertEqual(game.ns.Store.Find("w:nolc berg").messages[1].x, "old")
        self.assertIsNone(game.g.RavenpostDB.chars["Testheld-"])

    def test_whisper_both_ways(self):
        self.whisper("Hello", "Nolc Berg")
        self.write(self.open("w:nolc berg"), "Hi")
        self.assertEqual(values(self.sim.sent)[0].target, "Nolc Berg")
        self.sim.Echo()
        self.assertEqual(self.texts("w:nolc berg"), ["Hello", "Hi"])

    def test_name_from_a_link_is_the_same_chat(self):
        self.whisper("Hello", "Nolc Berg")
        self.sim.GameWhisper("Nolc-Berg")
        self.game.advance(0.1)
        self.assertIsNotNone(self.pop("w:nolc berg"))

    def test_own_guild_message_is_recognized(self):
        self.sim.Chat("GUILD", "hi", "Nolc Berg")
        self.write(self.open("guild"), "hey")
        self.sim.Echo()
        self.assertEqual(self.texts("guild"), ["hi", "hey"])
        self.assertEqual(self.chat("guild").unread, 0)

    def test_slash_command_and_search(self):
        slash = self.game.g.SlashCmdList.RAVENPOST
        slash("Nolc Berg how are you")
        slash("Nolc-Berg again")
        self.assertEqual([(m.target, m.text) for m in values(self.sim.sent)], [("Nolc Berg", "how are you"), ("Nolc Berg", "again")])
        edit = self.ns.List.search.edit
        edit.Type(edit, "frau holle")
        self.assertIn("Frau Holle", [i.name for i in values(self.ns.List["items"])])

    def test_unit_names(self):
        self.sim.people.Mira = self.game.lua.table_from({"class": "Mage", "classFile": "MAGE", "race": "Gnome"})
        self.sim.units = self.game.lua.table_from({"target": self.game.lua.table_from({"name": "Mira", "surname": "Tal", "level": 33})})
        self.sim.Fire("PLAYER_TARGET_CHANGED")
        self.assertEqual(self.ns.Players.Get("Mira Tal").level, 33)


class Names(Case):
    """Names carry the class color everywhere, and the level as soon as the game has told it."""
    def table(self, **kw):
        return self.game.lua.table_from(kw)

    def person(self, name="Mira", **kw):
        self.sim.people[name] = self.table(**{"class": "Mage", "classFile": "MAGE", "race": "Gnome", **kw})

    def color(self, region):
        return tuple(round(region.color[i], 2) for i in (1, 2, 3))

    def class_color(self, file):
        c = self.game.g.C_ClassColor.GetClassColor(file)
        return round(c.r, 2), round(c.g, 2), round(c.b, 2)

    def row(self, name):
        for row in values(self.ns.List.rows):
            if row.IsShown(row) and name in (row.name.GetText(row.name) or ""):
                return row

    def test_whisper_everywhere(self):
        self.person()
        self.sim.units = self.game.lua.table_from({"nameplate1": self.table(name="Mira", level=33)})
        self.whisper("hello", "Mira-Rabenfels")
        chat = self.chat("w:mira")
        self.assertEqual((chat["class"], chat.level), ("MAGE", 33))
        self.ns.UI.OpenChat(chat, True)
        mage = self.class_color("MAGE")
        header = self.ns.UI.frame.pane.header
        self.assertEqual(self.color(header.title), mage)
        self.assertIn("33", header.title.GetText(header.title))
        self.assertEqual(self.ns.List.selected.key, chat.key)
        row = self.row("Mira")
        self.assertEqual((self.color(row.name), row.levelText.GetText(row.levelText)), (mage, "33"))
        self.ns.UI.PopOut(chat, False)
        self.assertEqual(self.color(self.ns.UI.pops["w:mira"].bar.title), mage)

    def test_level_arrives_later_in_an_open_group_chat(self):
        self.person()
        self.sim.Chat("GUILD", "hello", "Mira-Rabenfels", None)
        self.ns.UI.OpenChat(self.chat("guild"), True)
        view = self.ns.UI.frame.pane.messages
        name = next(iter(view.rows.values())).bubble.name
        self.assertEqual((name.GetText(name), self.color(name)), ("Mira", self.class_color("MAGE")))
        self.sim.whoList[1] = self.table(fullName="Mira-Rabenfels", fullGuildName="", level=41, raceStr="Gnome", classStr="Mage", area="Gnomeregan", filename="MAGE", gender=2)
        self.sim.Fire("WHO_LIST_UPDATE")
        self.game.advance(0.5)
        name = next(iter(view.rows.values())).bubble.name
        self.assertIn("41", name.GetText(name))
        who = next(iter(view.rows.values())).bubble.who
        opened = []
        self.ns.W.Menu = lambda items, *_: opened.append([i.text for i in values(items)])
        who.Click(who)
        self.assertIn("Whisper to Mira", opened[0])

    def test_short_who_answer_comes_as_a_line_of_text(self):
        self.whisper("hello", "Fremder-Rabenfels")
        chat = self.chat("w:fremder")
        self.ns.UI.OpenChat(chat, True)
        self.ns.UI.ToggleProfile(self.ns.UI.frame.pane, True)
        self.sim.epoch += 3600
        line = "|Hplayer:Fremder|h[Fremder]|h: Level 60 Night Elf Druid <The Night - Watch> - Un'Goro Crater"
        self.sim.Chat("SYSTEM", line, "")
        self.sim.Chat("SYSTEM", "1 player total", "")
        self.game.advance(0.5)
        self.assertEqual((chat["class"], chat.level), ("DRUID", 60))
        header = self.ns.UI.frame.pane.header
        self.assertIn("60", header.title.GetText(header.title))
        self.assertEqual(self.color(header.title), self.class_color("DRUID"))
        self.assertEqual(header.status.GetText(header.status), "online · Un'Goro Crater")
        rows = [r.title.GetText(r.title) for r in values(self.ns.UI.frame.pane.profile.rows) if r.IsShown(r)]
        self.assertEqual(rows[:5], ["60", "Druid", "Night Elf", "The Night - Watch", "Un'Goro Crater"])
        # Old news: where somebody was is not where they are.
        self.game.sim.epoch += 600
        self.ns.Fire("PRESENCE")
        self.assertNotIn("Un'Goro", header.status.GetText(header.status))

    def test_other_lines_of_the_game_are_no_who_answer(self):
        self.sim.Chat("SYSTEM", "|Hplayer:Mira|h[Mira]|h has come online.", "")
        self.assertIsNone(self.ns.Players.Get("Mira"))
        self.sim.Fire("CHAT_MSG_SYSTEM", self.sim.Secret("x"), "")

    def test_who_answer_in_other_languages(self):
        ru = (
            "|Hplayer:%1$s|h[%2$s]|h:  |3-6(%4$s), |3-6(%5$s) %3$d-го уровня – %6$s",
            "|Hplayer:%1$s|h[%2$s]|h: |3-6(%4$s), |3-6(%5$s) %3$d-го уровня <%6$s> - %7$s",
        )
        for locale, formats, line, guild in (
            ("deDE", (None, None), "|Hplayer:Mira-Tal|h[Mira Tal]|h: Stufe 60 Gnom Magierin - Winterquell", None),
            ("deDE", (None, None), "|Hplayer:Mira-Tal|h[Mira Tal]|h: Stufe 60 Gnom Magier <Nachtwache> - Winterquell", "Nachtwache"),
            ("ruRU", ru, "|Hplayer:Mira-Tal|h[Mira Tal]|h: |3-6(Gnom), |3-6(Mage) 60-го уровня <Wache> - Winterquell", "Wache"),
        ):
            game = Game(locale, surnames=True, who_formats=formats)
            populate(game)
            game.login()
            game.sim.Chat("SYSTEM", line, "")
            e = game.ns.Players.Get("Mira Tal")
            self.assertEqual((e.level, e.classFile, e.race, e.guild, e.zone), (60, "MAGE", "Gnom", guild, "Winterquell"))

    def test_unknown_people_and_groups_are_neutral(self):
        self.whisper("hello", "Fremder-Rabenfels")
        self.ns.UI.OpenChat(self.chat("w:fremder"), True)
        title = self.ns.UI.frame.pane.header.title
        self.assertEqual(title.GetText(title), "Fremder")
        self.assertEqual(self.color(title), tuple(round(self.ns.Theme.Get("text")[i], 2) for i in (1, 2, 3)))

    def test_friend_in_another_game_has_no_class_or_level(self):
        info = self.table(gameAccountInfo=self.table(isOnline=True, classFilename="EVOKER", characterLevel=80, wowProjectID=1))
        self.assertIsNone(self.ns.Players.BNetCharacter(info))
        info.gameAccountInfo.wowProjectID = 99
        self.assertEqual(self.ns.Players.BNetCharacter(info), ("EVOKER", 80))

    def test_secret_answers_are_left_alone(self):
        self.sim.whoList[1] = self.table(fullName=self.sim.Secret("Mira"), level=self.sim.Secret(4))
        self.sim.Fire("WHO_LIST_UPDATE")
        self.assertIsNone(self.ns.Players.Get("Mira"))

    def test_hidden_name_plates_are_left_alone(self):
        self.sim.units = self.game.lua.table_from({"nameplate1": self.table(name="Mira", level=33)})
        self.game.g.UnitIsPlayer = lambda _: self.sim.Secret(True)
        self.sim.Fire("NAME_PLATE_UNIT_ADDED", "nameplate1")
        self.assertIsNone(self.ns.Players.Get("Mira"))


class Lockdown(Case):
    def test_readable_messages_are_recovered_and_the_rest_is_counted(self):
        self.sim.state.locked = True
        self.assertTrue(self.whisper("later", recoverable=True))
        self.whisper("lost")
        self.assertIsNone(self.chat("w:mirelle"))
        self.sim.state.locked = False
        self.game.advance(3)
        self.assertEqual(self.texts("w:mirelle"), ["later"])
        self.assertTrue(any("1 messages arrived" in p for p in values(self.sim.prints)))

    def test_nothing_is_sent_while_locked(self):
        self.whisper("Hello")
        pane = self.open("w:mirelle")
        self.sim.state.locked = True
        self.sim.Fire("ADDON_RESTRICTION_STATE_CHANGED")
        self.game.advance(1)
        self.assertTrue(pane.composer.blocked.IsShown(pane.composer.blocked))
        ok, _ = self.ns.Engine.Send(self.chat("w:mirelle"), "x")
        self.assertFalse(ok)
        self.assertEqual(len(self.sim.sent), 0)


class Rules(Case):
    def rule(self, text, by, action):
        self.ns.Filters.Add(self.game.lua.table_from({"text": text, "by": by, "action": action}))

    def test_block_and_mute(self):
        self.rule("boost", "text", "block")
        self.rule("%d+g", "pattern", "mute")
        self.assertFalse(self.whisper("cheap BOOST now"))
        self.assertIsNone(self.chat("w:mirelle"))
        self.whisper("only 50g")
        self.assertEqual(self.chat("w:mirelle").unread, 1)
        self.assertEqual(len(self.toasts()), 0)

    def test_a_filter_never_hides_what_the_player_said(self):
        self.ns.Filters.Add(self.game.lua.table_from({"text": "gold", "by": "text", "action": "block"}))
        self.assertTrue(self.sim.Chat("SAY", "no gold here", "Testheld"))
        self.assertFalse(self.sim.Chat("SAY", "cheap gold", MIRELLE))

    def test_broken_pattern_is_refused(self):
        self.assertFalse(self.ns.Filters.Valid(self.game.lua.table_from({"text": "(", "by": "pattern"})))

    def test_strangers(self):
        self.store.Set("quietStrangers", True)
        self.whisper("hi", "Dorn-Rabenfels")
        self.assertEqual(len(self.toasts()), 0)
        self.whisper("hi")
        self.assertEqual(len(self.toasts()), 1)


class Notifications(Case):
    def test_combat_is_silent_and_summed_up(self):
        self.sim.state.combat = True
        self.sim.Fire("PLAYER_REGEN_DISABLED")
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        self.assertEqual(len(self.toasts()), 0)
        self.sim.state.combat = False
        self.sim.Fire("PLAYER_REGEN_ENABLED")
        self.game.advance(1.2)
        self.assertEqual([t.text.GetText(t.text) for t in self.toasts()], ["2 new messages in 2 chats"])

    def test_window_hides_in_combat_and_returns_with_the_text(self):
        self.whisper("one")
        pane = self.open("w:mirelle")
        pane.composer.edit.Type(pane.composer.edit, "half a sen")
        self.sim.Fire("PLAYER_REGEN_DISABLED")
        self.assertFalse(self.ns.UI.IsShown())
        self.sim.Fire("PLAYER_REGEN_ENABLED")
        self.assertTrue(self.ns.UI.IsShown())
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "half a sen")

    def test_opening_a_chat_leaves_the_previous_one_unread(self):
        self.whisper("one")
        self.open("w:mirelle")
        self.ns.UI.Toggle()
        self.whisper("two")
        self.whisper("three", "Knarx-Rabenfels")
        self.open("w:knarx")
        self.assertEqual(self.chat("w:mirelle").unread, 1)

    def test_every_kind_of_message_has_its_own_sound(self):
        for key, name in (("sound", "Raven"), ("bnSound", "Flute"), ("mentionSound", "Drum"), ("guildSound", "Glass"), ("groupSound", "Pop")):
            self.store.Set(key, name)
        self.store.Set("notifyGroups", True)
        me = self.ns.PlayerName()
        self.whisper("hi")
        self.sim.Chat("BN_WHISPER", "hi", "|Kq1|k", self.game.lua.table_from({"bn": 5}))
        self.sim.Chat("GUILD", f"where is {me}?", "Falkrin-Rabenfels")
        self.sim.Chat("GUILD", "hi", "Falkrin-Rabenfels")
        self.sim.Chat("PARTY", "hi", "Falkrin-Rabenfels")
        self.assertEqual(values(self.sim.sounds), ["Raven", "Flute", "Drum", "Glass", "Pop"])

    def test_every_sound_can_be_played_and_starts_as_a_known_one(self):
        names = [s[1] for s in values(self.ns.Notify.SOUNDS) if not s.heading]
        for name in names:
            self.ns.Notify.Play(name)
        self.assertEqual(values(self.sim.sounds), names[1:])
        self.assertIn(3332, names)
        for key in ("sound", "bnSound", "mentionSound", "guildSound", "groupSound"):
            self.assertIn(self.ns.settings[key], names)

    def test_a_sound_of_the_game_is_picked_from_the_menu(self):
        self.ns.UI.OpenSettings("notify")
        control = next(r.control for r in values(self.ns.SettingsPage.pages.notify["items"]) if r.title.GetText(r.title) == "Whispers")
        button = values(control.children)[-1]
        button.Click(button)
        rows = [r for r in values(self.game.g.RavenpostMenu.rows) if r.IsShown(r)]
        heading = next(r for r in rows if r.label.GetText(r.label) == "From the game")
        self.assertFalse(heading.mouse)
        entry = next(r for r in rows if r.label.GetText(r.label) == "Somebody comes online")
        entry.Click(entry)
        self.whisper("hi")
        self.assertEqual((self.ns.settings.sound, values(self.sim.sounds)), (3332, [3332, 3332]))

    def test_minimap_counts_whispers_and_your_name_only(self):
        badge = self.ns.minimapButton.badge
        shown = lambda: badge.text.GetText(badge.text) if badge.IsShown(badge) else None
        self.sim.Chat("GUILD", "anyone for the dungeon?", "Falkrin-Rabenfels")
        self.assertIsNone(shown())
        self.sim.Chat("GUILD", f"where is {self.ns.PlayerName()}?", "Falkrin-Rabenfels")
        self.sim.Chat("GUILD", "never mind", "Falkrin-Rabenfels")
        self.assertEqual(shown(), "1")
        self.whisper("hi")
        self.assertEqual(shown(), "2")
        self.store.Set("notifyGroups", True)
        self.assertEqual(shown(), "4")

    def test_do_not_disturb(self):
        self.store.Set("dnd", True)
        self.whisper("one")
        self.assertEqual((len(self.toasts()), len(self.sim.sounds)), (0, 0))

    def test_answer_inside_the_toast(self):
        self.whisper("one")
        toast = self.toasts()[0]
        toast.reply.Click(toast.reply)
        toast.edit.Type(toast.edit, "yes")
        toast.edit.Press(toast.edit, "Enter")
        self.assertEqual(values(self.sim.sent)[0].text, "yes")
        self.assertEqual((len(self.toasts()), self.chat("w:mirelle").unread), (0, 0))

    def test_an_answer_being_written_keeps_its_toast(self):
        self.whisper("Hello")
        toast = self.toasts()[0]
        toast.reply.Click(toast.reply)
        toast.edit.Type(toast.edit, "half an ans")
        for name in ("Aa", "Bb", "Cc", "Dd", "Ee"):
            self.whisper("hi", name)
        self.store.MarkRead(self.chat("w:mirelle"))
        self.assertIn("Mirelle", [t.chat.name for t in self.toasts()])
        self.assertEqual((len(self.toasts()), toast.edit.GetText(toast.edit)), (4, "half an ans"))
        toast.edit.ClearFocus(toast.edit)
        self.game.advance(60)
        self.assertEqual([t.chat.name for t in self.toasts()], ["Mirelle"])
        toast.edit.SetFocus(toast.edit)
        toast.edit.Press(toast.edit, "Enter")
        self.assertNotIn("Mirelle", [t.chat.name for t in self.toasts()])

    def test_toast_goes_away(self):
        self.whisper("one")
        self.game.advance(7)
        self.assertEqual(len(self.toasts()), 0)
        self.assertEqual(self.chat("w:mirelle").unread, 1)


class OwnWindow(Case):
    """Whispers come up in a window of their own; only the minimap button and /raven show the main window."""

    toasts_only = False

    def test_every_situation(self):
        for change in ({}, {"resting": True}, {"instance": "party"}):
            self.setUp()
            for key, value in change.items():
                self.sim.state[key] = value
            self.whisper("one")
            pop = self.pop("w:mirelle")
            self.assertTrue(pop.IsShown(pop), change)
            self.assertFalse(self.ns.UI.IsShown())
            self.assertEqual((len(self.toasts()), values(self.sim.sounds)), (0, ["Chime"]))
            self.assertIsNone(self.sim.focus)

    def test_each_person_has_a_window_and_groups_have_none(self):
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        self.sim.Chat("GUILD", "hi Testheld", MIRELLE)
        self.assertEqual(sorted(self.ns.UI.pops), ["w:knarx", "w:mirelle"])
        first, second = self.sim.rect(self.pop("w:mirelle")), self.sim.rect(self.pop("w:knarx"))
        self.assertNotEqual(first[:2], second[:2])

    def test_open_window_still_makes_a_sound_unless_writing_in_it(self):
        self.whisper("one")
        self.whisper("two")
        self.assertEqual(len(values(self.sim.sounds)), 2)
        pane = self.pop("w:mirelle").pane
        pane.Focus(pane)
        self.whisper("three")
        self.assertEqual(len(values(self.sim.sounds)), 2)
        self.assertEqual(self.chat("w:mirelle").unread, 0)

    def test_writing_to_somebody_else_goes_on(self):
        self.whisper("one")
        pane = self.pop("w:mirelle").pane
        pane.composer.edit.SetFocus(pane.composer.edit)
        pane.composer.edit.Type(pane.composer.edit, "half a sen")
        self.whisper("two", "Knarx-Rabenfels")
        self.assertTrue(pane.composer.edit.HasFocus(pane.composer.edit))
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "half a sen")

    def test_main_window_keeps_the_chat_it_shows(self):
        self.whisper("one")
        self.pop("w:mirelle").Hide(self.pop("w:mirelle"))
        self.game.g.SlashCmdList.RAVENPOST("")
        self.assertTrue(self.ns.UI.IsShown())
        self.open("w:mirelle")
        self.whisper("two")
        self.whisper("three", "Knarx-Rabenfels")
        self.assertEqual(list(self.ns.UI.pops), ["w:knarx"])
        self.assertEqual(self.ns.UI.frame.pane.chat.key, "w:mirelle")

    def test_no_window_opens_in_a_fight_that_clears_the_screen(self):
        self.fight()
        self.whisper("one")
        self.assertIsNone(self.pop("w:mirelle"))
        self.assertEqual((len(self.toasts()), values(self.sim.sounds)), (1, ["Chime"]))
        self.fight(False)
        pop = self.pop("w:mirelle")
        self.assertTrue(pop.IsShown(pop))
        self.assertIsNone(self.sim.focus)

    def test_window_opens_in_a_fight_when_nothing_is_hidden(self):
        self.store.Set("hideInCombat", False)
        self.fight()
        self.whisper("one")
        pop = self.pop("w:mirelle")
        self.assertTrue(pop.IsShown(pop))
        self.assertEqual(len(self.toasts()), 0)

    def test_a_whisper_answered_in_the_fight_opens_nothing_afterwards(self):
        self.fight()
        self.whisper("one")
        toast = self.toasts()[0]
        toast.reply.Click(toast.reply)
        toast.edit.Type(toast.edit, "yes")
        toast.edit.Press(toast.edit, "Enter")
        self.fight(False)
        self.assertIsNone(self.pop("w:mirelle"))

    def test_window_closed_in_combat_stays_closed(self):
        self.whisper("one")
        self.fight()
        pop = self.pop("w:mirelle")
        self.assertFalse(pop.IsShown(pop))
        self.whisper("two")
        self.assertFalse(pop.IsShown(pop))
        toast = self.toasts()[0]
        toast.Click(toast)
        pop = self.pop("w:mirelle")
        self.assertTrue(pop.IsShown(pop))
        pop.Hide(pop)
        self.fight(False)
        self.assertFalse(pop.IsShown(pop))

    def test_toast_click_opens_the_own_window(self):
        self.store.Set("whenWorld", "toast")
        self.whisper("one")
        toast = self.toasts()[0]
        toast.Click(toast)
        self.assertEqual(list(self.ns.UI.pops), ["w:mirelle"])


class Extras(Case):
    def setUp(self):
        super().setUp()
        self.whisper("Hello")
        self.pane = self.open("w:mirelle")

    def receive(self, text):
        self.sim.Fire("CHAT_MSG_ADDON", "Ravenpost", text, "WHISPER", MIRELLE)

    def test_nothing_but_a_hello_goes_to_players_without_the_addon(self):
        self.pane.composer.edit.Type(self.pane.composer.edit, "typing")
        self.ns.Comm.React(self.chat("w:mirelle"), self.chat("w:mirelle").messages[1], "fire")
        self.assertEqual([m.text for m in values(self.sim.addon)], ["H"])

    def test_typing_read_reaction_and_reply(self):
        self.receive("H")
        self.pane.composer.edit.Type(self.pane.composer.edit, "typing")
        self.receive("T1")
        self.assertIn("typing", self.pane.header.status.GetText(self.pane.header.status))
        self.game.advance(8)
        self.assertNotIn("typing", self.pane.header.status.GetText(self.pane.header.status))
        self.pane.ReplyTo(self.pane, self.chat("w:mirelle").messages[1])
        self.write(self.pane, "Hi")
        self.sim.Echo()
        m = self.chat("w:mirelle").messages[2]
        self.assertEqual(m.q.x, "Hello")
        digest = self.ns.Text.Hash("Hi")
        self.receive("R" + digest)
        self.assertEqual(m.st, 2)
        self.receive(f"E{digest}:heart")
        self.assertEqual(values(m.r.heart), ["Mirelle"])
        self.receive(f"E{digest}:fire")
        self.assertIsNone(m.r.heart)
        self.receive(f"E{digest}:")
        self.assertIsNone(m.r)
        ops = [a.text[0] for a in values(self.sim.addon)]
        for op in "HATQ":
            self.assertIn(op, ops)

    def test_reply_arriving_before_its_message(self):
        self.write(self.pane, "Question?")
        self.sim.Echo()
        h = self.ns.Text.Hash
        self.receive(f"Q{h('Answer')}:{h('Question?')}")
        self.whisper("Answer")
        self.assertEqual(self.chat("w:mirelle").messages[3].q.x, "Question?")

    def test_nothing_is_sent_to_a_peer_who_went_offline(self):
        self.whisper("Hello")
        chat = self.chat("w:mirelle")
        self.ns.Comm.Receive(chat, chat.name, "H")
        self.assertTrue(self.ns.Comm.HasPeer(chat))
        self.sim.Chat("SYSTEM", "Mirelle has gone offline.", "")
        sent = len(self.sim.addon)
        self.ns.Comm.React(chat, chat.messages[1], "fire")
        self.store.MarkRead(chat)
        self.assertEqual(len(self.sim.addon), sent)

    def test_garbage_and_strangers_are_ignored(self):
        for text in ("", "E", "Ezz", "Q1:2", "R", "E12:nonsense", "X"):
            self.receive(text)
        self.sim.Fire("CHAT_MSG_ADDON", "Ravenpost", "H", "WHISPER", "Unknown-Rabenfels")
        self.assertIsNone(self.chat("w:unknown"))


class History(Case):
    def test_search_days_delete_and_export(self):
        self.whisper("first day")
        self.sim.epoch += 86400
        self.whisper("second day " + ITEM)
        chat = self.chat("w:mirelle")
        self.assertEqual(len(self.store.Search("lava dredger", None, 10)), 1)
        self.assertEqual(len(self.store.Search("hitem", None, 10)), 0)
        days = values(self.store.Days(chat))
        self.assertEqual(len(days), 2)
        text = self.ns.Text.Export(chat, chat.messages, "text")
        self.assertIn("Mirelle: first day", text)
        self.assertNotIn("|", text)
        self.store.DeleteDay(chat, days[-1].key)
        self.assertEqual(len(chat.messages), 1)

    def test_bbcode_links(self):
        self.whisper("see https://example.com/a_(b) and more")
        chat = self.chat("w:mirelle")
        self.assertIn("[url]https://example.com/a_(b)[/url] and", self.ns.Text.Export(chat, chat.messages, "bbcode"))

    def test_limits(self):
        self.store.Set("keepMessages", 200)
        for i in range(320):
            self.whisper(f"m{i}")
        self.assertLessEqual(len(self.chat("w:mirelle").messages), 300)
        self.assertEqual(self.texts("w:mirelle")[-1], "m319")

    def test_age_limit(self):
        self.whisper("old")
        self.sim.epoch += 40 * 86400
        self.whisper("new")
        self.store.Set("keepDays", 30)
        self.store.PruneAll()
        self.assertEqual(self.texts("w:mirelle"), ["new"])

    def test_everything_survives_a_reload(self):
        self.whisper("Hello")
        pane = self.open("w:mirelle")
        pane.composer.edit.Type(pane.composer.edit, "draft")
        self.sim.Fire("PLAYER_LOGOUT")
        dump = self.game.lua.eval(
            """function(t) local function d(v) if type(v) ~= 'table' then return type(v) == 'string' and ('%q'):format(v) or tostring(v) end
            local o = {} for k, x in pairs(v) do o[#o + 1] = '[' .. d(k) .. ']=' .. d(x) end return '{' .. table.concat(o, ',') .. '}' end return d(t) end"""
        )(self.game.g.RavenpostDB)
        again = Game(self.locale)
        again.g.RavenpostDB = again.lua.eval(dump)
        populate(again)
        again.login()
        chat = again.ns.Store.Find("w:mirelle")
        self.assertEqual((chat.messages[1].x, chat.draft), ("Hello", "draft"))
        pane = again.ns.UI.OpenChat(chat, True)
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "draft")

    def test_long_history_scrolls_and_jumps(self):
        for i in range(400):
            self.whisper(f"message number {i}")
        pane = self.open("w:mirelle")
        view = pane.messages
        self.assertLess(len(view.rows), 100)
        for _ in range(12):
            view.scroll.ScrollTo(view.scroll, 0, True)
        self.assertLessEqual(len(view.rows), 245)
        self.assertEqual(view.first, 1)
        view.Jump(view, 200)
        self.assertIsNotNone(view.rows[self.chat("w:mirelle").messages[200]])
        view.ToEnd(view)
        self.game.advance(2)
        self.assertTrue(view.AtEnd(view))

    def test_scrolled_up_reader_is_not_moved(self):
        for i in range(60):
            self.whisper(f"message number {i}")
        view = self.open("w:mirelle").messages
        view.scroll.ScrollTo(view.scroll, 500, True)
        before = view.scroll.offset
        self.whisper("new")
        self.assertEqual(view.scroll.offset, before)
        self.assertEqual((self.chat("w:mirelle").unread, view.below), (1, 1))


class Window(Case):
    def test_whisper_started_in_the_game_opens_here(self):
        self.sim.GameWhisper("Knarx", "hey")
        self.game.advance(0.1)
        pane = self.pop("w:knarx").pane
        self.assertFalse(self.ns.UI.IsShown())
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "hey")
        self.assertFalse(self.game.g.ChatFrame1.editBox.IsShown(self.game.g.ChatFrame1.editBox))

    def test_hand_over_can_be_turned_off_and_rests_while_locked(self):
        self.store.Set("takeOver", False)
        self.sim.GameWhisper("Knarx", "hey")
        self.game.advance(0.1)
        self.store.Set("takeOver", True)
        self.sim.state.locked = True
        self.sim.GameWhisper("Knarx", "hey")
        self.game.advance(0.1)
        self.assertEqual(values(self.ns.UI.pops), [])

    def test_links_land_in_the_open_chat(self):
        self.whisper("Hello")
        pane = self.open("w:mirelle")
        self.game.g.ChatFrameUtil.InsertLink(ITEM)
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), ITEM)

    def test_pop_out_and_back(self):
        self.whisper("Hello")
        self.open("w:mirelle")
        chat = self.chat("w:mirelle")
        pop = self.ns.UI.PopOut(chat)
        self.assertIsNone(self.ns.UI.frame.pane.chat)
        self.assertTrue(self.game.g.rawequal(self.ns.UI.OpenChat(chat, True), pop.pane))
        self.ns.UI.ClearScreen()
        self.assertFalse(pop.IsShown(pop))
        self.ns.UI.ClearScreen()
        self.assertTrue(pop.IsShown(pop))
        pop.bar.dock.Click(pop.bar.dock)
        self.assertEqual(self.ns.UI.frame.pane.chat.key, "w:mirelle")
        self.assertIsNone(self.ns.UI.pops["w:mirelle"])

    def windows(self):
        """The main window with a chat and two popped out ones, one of them with a draft."""
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        self.open("w:mirelle")
        first = self.ns.UI.PopOut(self.chat("w:mirelle"))
        first.pane.composer.edit.Type(first.pane.composer.edit, "draft")
        second = self.ns.UI.PopOut(self.chat("w:knarx"))
        return self.ns.UI.frame, first, second

    def assert_closed(self, windows):
        self.assertEqual([w.IsShown(w) for w in windows], [False] * len(windows))
        self.assertEqual(list(self.ns.UI.pops), [])
        self.ns.UI.ClearScreen()
        self.assertEqual([w.IsShown(w) for w in windows], [False] * len(windows))
        pane = self.ns.UI.PopOut(self.chat("w:mirelle")).pane
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "draft")
        self.assertEqual(self.texts("w:mirelle"), ["one"])

    def test_close_all_button_shows_with_more_than_one_window(self):
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        pop = self.ns.UI.PopOut(self.chat("w:mirelle"))
        button = pop.bar.closeAll
        self.assertFalse(button.IsShown(button))
        other = self.ns.UI.PopOut(self.chat("w:knarx"))
        self.assertTrue(button.IsShown(button))
        other.Hide(other)
        self.assertFalse(button.IsShown(button))
        self.open("w:knarx")
        main = self.ns.UI.frame
        self.assertTrue(button.IsShown(button))
        self.assertTrue(main.bar.closeAll.IsShown(main.bar.closeAll))

    def test_close_all_by_button(self):
        windows = self.windows()
        button = windows[1].bar.closeAll
        button.Click(button)
        self.assert_closed(windows)

    def test_close_all_by_key_includes_hidden_windows(self):
        windows = self.windows()
        self.ns.UI.ClearScreen()
        self.game.g.Ravenpost_Binding("closeall")
        self.assert_closed(windows)

    def test_close_all_in_a_fight_brings_nothing_back_after_it(self):
        windows = self.windows()
        self.fight()
        self.game.g.Ravenpost_Binding("closeall")
        self.fight(False)
        self.assert_closed(windows)

    def resize(self, window, width, height):
        window.SetSize(window, width, height)
        window.grip.scripts.OnMouseUp(window.grip)

    def size(self, window):
        return window.GetWidth(window), window.GetHeight(window)

    def test_popped_out_windows_share_the_last_given_size(self):
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        first = self.ns.UI.PopOut(self.chat("w:mirelle"))
        self.assertEqual(self.size(first), (320, 300))
        second = self.ns.UI.PopOut(self.chat("w:knarx"))
        self.resize(first, 260, 220)
        self.assertEqual(self.size(second), (320, 300))
        second.Hide(second)
        self.assertEqual(self.size(self.ns.UI.PopOut(self.chat("w:knarx"))), (260, 220))
        first.bar.scripts.OnDragStop(first.bar)
        self.assertEqual(self.ns.db.popSize.w, 260)
        main = self.ns.UI.Create()
        self.resize(main, 500, 400)
        self.assertEqual(self.ns.db.popSize.w, 260)

    def test_the_shared_size_beats_the_old_size_of_a_window(self):
        self.whisper("one")
        self.ns.db.windows = self.game.lua.eval("{ pop1 = { x = 100, y = 600, w = 400, h = 350 } }")
        self.ns.db.popSize = self.game.lua.eval("{ w = 280, h = 240 }")
        pop = self.ns.UI.PopOut(self.chat("w:mirelle"))
        self.assertEqual(self.size(pop), (280, 240))
        self.assertEqual((pop.GetLeft(pop), pop.GetTop(pop)), (100, 600))

    def test_title_bar_is_the_header_of_a_popped_out_chat(self):
        self.whisper("Hello")
        pop = self.ns.UI.PopOut(self.chat("w:mirelle"))
        pane, rect = pop.pane, self.sim.rect
        self.assertTrue(self.game.g.rawequal(pane.header, pop.bar))
        self.assertEqual(rect(pane.messages.frame)[3], rect(pop.bar)[1])
        pop.bar.search.Click(pop.bar.search)
        self.assertEqual(rect(pane.messages.frame)[3], rect(pane.searchBar)[1])
        self.assertTrue(pop.bar.IsShown(pop.bar))
        pop.bar.search.Click(pop.bar.search)
        self.assertEqual(rect(pane.messages.frame)[3], rect(pop.bar)[1])
        pop.bar.Click(pop.bar)
        self.assertTrue(pane.profile.IsShown(pane.profile))
        pop.bar.more.Click(pop.bar.more)
        self.assertTrue(self.game.g.RavenpostMenu.IsShown(self.game.g.RavenpostMenu))

    def test_reply_binding_takes_the_latest_whisper(self):
        self.whisper("one")
        self.sim.epoch += 60
        self.whisper("two", "Knarx-Rabenfels")
        self.game.g.Ravenpost_Binding("reply")
        self.assertEqual(list(self.ns.UI.pops), ["w:knarx"])

    def test_drafts_stay_with_their_chat(self):
        self.whisper("one")
        self.whisper("two", "Knarx-Rabenfels")
        pane = self.open("w:mirelle")
        pane.composer.edit.Type(pane.composer.edit, "for Mirelle")
        self.open("w:knarx")
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "")
        self.open("w:mirelle")
        self.assertEqual(pane.composer.edit.GetText(pane.composer.edit), "for Mirelle")

    def test_delete_chat(self):
        self.whisper("one")
        self.open("w:mirelle")
        self.store.DeleteChat(self.chat("w:mirelle"))
        self.assertIsNone(self.chat("w:mirelle"))
        self.assertIsNone(self.ns.UI.frame.pane.chat)

    def test_search_command_without_a_text_opens_no_chat(self):
        self.game.lua.globals().SlashCmdList.RAVENPOST("search")
        self.assertIsNone(self.chat("w:search"))
        self.assertTrue(self.ns.UI.IsShown())

    def test_slash_command(self):
        slash = self.game.g.SlashCmdList.RAVENPOST
        slash("Knarx hello you")
        self.assertEqual(values(self.sim.sent)[0].text, "hello you")
        for command in ("", "settings", "dnd", "clear", "search hello", "help"):
            slash(command)


class Clicks(Case):
    """Links in messages and menu entries that need the game's own commands."""

    QUEST = "|cff40c040|Hquest:3981:0|h[Commander Gor'shak]|h|r"

    def text(self, body, key="w:mirelle"):
        self.whisper(body)
        pane = self.open(key)
        return pane.messages.rows[self.chat(key).messages[1]].bubble.text

    def menu(self, label):
        rows = values(self.game.g.RavenpostMenu.rows)
        return next(r for r in rows if r.IsShown(r) and r.label.GetText(r.label) == label)

    def test_quest_and_item_links_open(self):
        for link, target in ((self.QUEST, "quest:3981:0"), (ITEM, "item:18803::::::::60:::::")):
            self.setUp()
            self.sim.ClickLink(self.text(f"who needs {link}?"))
            self.assertEqual(self.sim.itemRef, target)

    HELD = "Mirelle's message might be offensive. |Hcensoredmessage:%d|h[Show Message]|h"

    def test_a_held_back_message_is_shown_after_a_click(self):
        self.whisper(self.HELD, held="you fool")
        pane = self.open("w:mirelle")
        message = self.chat("w:mirelle").messages[1]
        self.sim.ClickLink(pane.messages.rows[message].bubble.text)
        self.assertEqual(self.texts("w:mirelle"), ["you fool"])
        self.assertTrue(pane.messages.rows[message].bubble.text.GetText(pane.messages.rows[message].bubble.text).startswith("you fool"))
        # The game's handler still gets the click and uncovers the line in its own chat.
        self.assertTrue(self.sim.itemRef.startswith("censoredmessage:"))

    def test_a_note_from_an_earlier_session_takes_no_text_of_somebody_else(self):
        self.whisper(self.HELD, held="you fool")
        note = self.texts("w:mirelle")[0]
        line = int(note.split("censoredmessage:")[1].split("|")[0])
        self.sim.state.lines[line] = self.game.lua.table_from(["something else", "Nolc-Berg"])
        self.sim.ClickLink(self.open("w:mirelle").messages.rows[self.chat("w:mirelle").messages[1]].bubble.text)
        self.assertEqual(self.texts("w:mirelle"), [note])

    def test_addresses_open_the_copy_dialog(self):
        self.sim.ClickLink(self.text("see https://example.org/a"))
        self.assertTrue(self.game.g.RavenpostDialog.IsShown(self.game.g.RavenpostDialog))

    def test_right_click_works_on_a_link_and_next_to_it(self):
        text = self.text(f"look {ITEM}")
        for click in (
            lambda: self.sim.ClickLink(text, "RightButton"),
            lambda: text.parent.scripts.OnMouseUp(text.parent, "RightButton"),
        ):
            click()
            self.assertTrue(self.game.g.RavenpostMenu.IsShown(self.game.g.RavenpostMenu))
            self.ns.W.HideMenu()
        self.assertIsNone(self.sim.itemRef)

    def test_who_and_friend_run_as_commands_of_the_game(self):
        for name, spelled in (("Mirelle", "Mirelle"), ("Nolc Berg", "Nolc-Berg")):
            self.ns.W.Menu(self.ns.PersonItems(name, True))
            row = self.menu("Who is this?")
            row.command.Click(row.command)
            self.assertEqual(self.sim.who, "x-" + spelled)
            self.assertFalse(self.game.g.RavenpostMenu.IsShown(self.game.g.RavenpostMenu))
            self.ns.W.Menu(self.ns.PersonItems(name, True))
            row = self.menu("Add friend")
            row.command.Click(row.command)
            self.assertEqual(self.sim.addedFriend, spelled)

    def test_ordinary_entries_have_no_command(self):
        self.ns.W.Menu(self.ns.PersonItems("Mirelle", True))
        row = self.menu("Invite to group")
        self.assertFalse(row.command.IsShown(row.command))


class NativeLook(Case):
    """The theme that uses the frames and controls of the game's own windows."""

    def look(self):
        """What is on the screen: art of the game, and everything else."""
        items = values(self.sim.Draw())
        art = [i for i in items if i.kind == "tex" and (i.atlas or (i.file or "").startswith("Interface\\Buttons"))]
        return {i.atlas or i.file for i in art}, len(items) - len(art)

    def test_a_new_installation_starts_with_it_and_a_choice_stays(self):
        self.assertEqual(self.ns.settings.theme, "forever")
        self.assertTrue(self.ns.Skin.On())
        self.assertEqual(sorted(values(self.ns.Theme.ORDER)), ["day", "fel", "forever", "night", "stone"])
        again = Game(self.locale)
        again.g.RavenpostDB = again.lua.eval('{ settings = { theme = "stone" } }')
        again.login()
        self.assertEqual(again.ns.settings.theme, "stone")
        self.assertFalse(again.ns.Skin.On())

    def test_other_themes_use_no_art_of_the_game(self):
        self.store.Set("theme", "stone")
        self.whisper("hi")
        self.open("w:mirelle")
        self.game.advance(10)
        before = self.look()
        self.assertEqual(before[0], set())
        self.store.Set("theme", "forever")
        art, _ = self.look()
        for name in ("UI-Frame-Metal-CornerTopLeft", "RedButton-Exit", "common-search-border-left"):
            self.assertIn(name, art)
        self.store.Set("theme", "stone")
        self.assertEqual(self.look(), before)

    def test_every_font_can_write_cyrillic_in_every_theme(self):
        regular = "Interface\\AddOns\\Ravenpost\\Media\\Fonts\\Inter-"
        for theme in values(self.ns.Theme.ORDER):
            self.store.Set("theme", theme)
            self.store.Set("fontSize", 14)
            for key, font in self.ns.Theme.Fonts.items():
                russian = font.members.russian
                if theme == "forever":
                    self.assertEqual(russian.file, "Fonts\\FRIZQT___CYR.TTF")
                else:
                    self.assertTrue(russian.file.startswith(regular), (theme, key, russian.file))
                self.assertEqual(russian.height, font.size)

    def test_title_bar_lies_above_the_frame_and_the_content_below(self):
        self.store.Set("theme", "forever")
        self.whisper("hi")
        self.open("w:mirelle")
        self.ns.UI.OpenSettings("look")
        frame = self.ns.UI.frame
        level = next(f.level for f in values(frame.children) if f.TopEdge)
        self.assertGreater(frame.bar.level, level)
        self.assertLess(frame.settings.level, level)

    def test_nothing_shines_through_the_settings(self):
        self.whisper("hi")
        self.open("w:mirelle")
        frame = self.ns.UI.frame
        self.ns.UI.OpenSettings("look")
        self.assertEqual((frame.list.alpha, frame.pane.frame.alpha), (0, 0))
        self.ns.UI.CloseSettings()
        self.assertEqual((frame.list.alpha, frame.pane.frame.alpha), (1, 1))

    def test_lock_notice_takes_the_place_of_the_title(self):
        self.whisper("hi")
        self.open("w:mirelle")
        bar = self.ns.UI.frame.bar
        self.store.Set("theme", "forever")
        self.ns.Engine.locked = True
        self.ns.Fire("LOCK", True)
        self.assertTrue(bar.lock.IsShown(bar.lock))
        self.assertFalse(bar.title.IsShown(bar.title))
        self.store.Set("theme", "stone")
        self.assertTrue(bar.title.IsShown(bar.title))

    def test_check_boxes(self):
        self.store.Set("theme", "forever")
        switch = self.ns.W.Switch(self.game.g.UIParent, lambda: self.ns.settings.dnd, lambda on: self.store.Set("dnd", on))
        self.assertFalse(switch.check.IsShown(switch.check))
        switch.Click(switch)
        self.assertTrue(switch.check.IsShown(switch.check))


class Layout(unittest.TestCase):
    """Nothing sticks out or loses its room, in every language, all themes, wide and narrow."""

    def no_overlap(self, sim, row, where):
        l1, b1, r1, t1 = sim.rect(row.help or row.title)
        l1 = sim.rect(row.title)[0]
        l2, b2, r2, t2 = sim.rect(row.control)
        text = row.title.GetText(row.title)
        self.assertTrue(r1 <= l2 or b1 >= t2, (*where, text))
        self.assertLessEqual(r2, sim.rect(row)[2], (*where, text))

    def check(self, locale):
        game = Game(locale)
        evening(game)
        ns, sim = game.ns, game.sim
        chat = ns.Store.Find("w:mirelle")
        ns.UI.OpenChat(chat, True)
        frame = ns.UI.frame
        for theme, size, width in (("stone", 12, 640), ("night", 13, 820), ("day", 18, 700), ("stone", 11, 480), ("fel", 20, 280), ("forever", 12, 640), ("forever", 18, 280)):
            ns.Store.Set("theme", theme)
            ns.Store.Set("fontSize", size)
            frame.SetSize(frame, width, 520)
            game.advance(0.2)
            for section in ("look", "notify", "chats", "privacy", "filters", "quick", "history"):
                ns.UI.OpenSettings(section)
                game.advance(0.1)
                self.assertEqual(values(sim.Overflow(frame)), [], (locale, theme, section))
                for row in values(ns.SettingsPage.pages[section]["items"]):
                    if row.control:
                        self.no_overlap(sim, row, (locale, width, section))
            for key in ("w:mirelle", "guild", "bn:nachteule#21337"):
                ns.UI.OpenChat(ns.Store.Find(key), True)
                for tab in ("info", "links", "items", "history"):
                    ns.UI.ToggleProfile(frame.pane, True)
                    frame.pane.profile.tab = tab
                    ns.Fire("CHATS")
                    self.assertEqual(values(sim.Overflow(frame)), [], (locale, theme, key, tab))
                ns.UI.ToggleProfile(frame.pane, False)

    def test_title_bar_of_a_popped_out_chat(self):
        for locale, theme in (("enUS", "stone"), ("deDE", "stone"), ("deDE", "forever")):
            game = Game(locale)
            evening(game)
            ns, sim = game.ns, game.sim
            ns.Store.Set("theme", theme)
            for key in ("w:mirelle", "guild", "bn:nachteule#21337"):
                chat = ns.Store.Find(key)
                pop = ns.UI.PopOut(chat)
                bar = pop.bar
                for name in (chat.name, "Bartholomeus Rabenfelsen"):
                    chat.name = name
                    for typing in (False, True) if key == "w:mirelle" else (False,):
                        ns.Comm.IsTyping = lambda c, on=typing: on
                        for width in (240, 320, 500):
                            pop.SetSize(pop, width, 300)
                            game.advance(0.2)
                            ns.Fire("CHATS")
                            where = (locale, key, name, typing, width)
                            self.assertEqual(values(sim.Overflow(pop)), [], where)
                            parts = [r for r in (bar.title, bar.dot, bar.status, bar.search, bar.more, bar.dock, bar.close) if r.IsShown(r)]
                            for a, b in zip(parts, parts[1:]):
                                self.assertLess(sim.rect(a)[2], sim.rect(b)[0], where)
                            if typing or width == 500:
                                self.assertTrue(bar.status.IsShown(bar.status), where)
                pop.Hide(pop)

    def test_compact_list(self):
        game = Game("deDE")
        evening(game)
        ns, sim = game.ns, game.sim
        ns.Store.Set("compactList", True)
        chat = ns.Store.Find("w:knarx")
        chat.muted = True
        ns.UI.OpenChat(ns.Store.Find("guild"), True)
        frame = ns.UI.frame
        for size, width in ((12, 640), (20, 280)):
            ns.Store.Set("fontSize", size)
            frame.SetSize(frame, width, 420)
            if width < 480:
                ns.UI.CloseChat()
            game.advance(0.2)
            self.assertEqual(values(sim.Overflow(frame)), [])
            for row in values(ns.List.rows):
                if row.IsShown(row):
                    self.assertLessEqual(sim.rect(row.name)[2], sim.rect(row.text)[0])
                    if row.levelText.IsShown(row.levelText):
                        self.assertLessEqual(sim.rect(row.name)[2], sim.rect(row.levelText)[0])
                        self.assertLessEqual(sim.rect(row.levelText)[2], sim.rect(row.text)[0])
                    self.assertLessEqual(sim.rect(row.text)[2], sim.rect(row.time)[0])

    def test_search_frame_follows_the_focus(self):
        game = Game("enUS")
        evening(game)
        ns = game.ns
        ns.UI.OpenChat(ns.Store.Find("guild"), False)
        painted = []
        search = ns.List.search
        search.bg.edge.Paint = lambda _, key: painted.append(key)
        search.edit.SetFocus(search.edit)
        search.edit.ClearFocus(search.edit)
        self.assertEqual(painted, ["borderHi", "border"])

    def test_english(self):
        self.check("enUS")

    def test_german(self):
        self.check("deDE")

    def test_spanish(self):
        self.check("esES")

    def test_french(self):
        self.check("frFR")

    def test_portuguese(self):
        self.check("ptBR")

    def test_russian(self):
        self.check("ruRU")

    def test_client_locale_picks_the_catalog(self):
        for locale, guild in (("esMX", "Hermandad"), ("ruRU", "Гильдия"), ("itIT", "Guild")):
            self.assertEqual(Game(locale).ns.L["Guild"], guild, locale)


if __name__ == "__main__":
    unittest.main()
