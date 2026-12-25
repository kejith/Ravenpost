#!/usr/bin/env python3
# /// script
# requires-python = ">=3.11"
# dependencies = ["lupa>=2.0", "pillow"]
# ///
"""Paints the interface as the simulated client lays it out.

    uv run scripts/screenshots.py [output folder] [--locale deDE]
"""
import argparse
import pathlib
import sys

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent.parent / "tests"))
from scene import evening, talk  # noqa: E402
from simhost import Game  # noqa: E402


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out", nargs="?", default="build/shots")
    ap.add_argument("--locale", default="enUS")
    args = ap.parse_args()
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    game = Game(args.locale)
    evening(game)
    ns, sim, store = game.ns, game.sim, game.ns.Store
    # The pictures of the README show a theme without art of the game.
    store.Set("theme", "stone")
    game.screenshot(out / "toasts.png")
    chat = store.Find("w:mirelle")
    ns.Comm.Receive(chat, "Mirelle", "H")
    pane = ns.UI.OpenChat(chat, True)
    msgs = chat.messages
    ns.Comm.React(chat, msgs[5], "fire")
    pane.ReplyTo(pane, msgs[7])
    pane.composer.edit.Type(pane.composer.edit, "Thanks, I will have a look!")
    pane.composer.edit.Press(pane.composer.edit, "Enter")
    sim.Echo()
    ns.Comm.Receive(chat, "Mirelle", "R" + ns.Text.Hash("Thanks, I will have a look!"))
    ns.Comm.Receive(chat, "Mirelle", "T1")
    game.advance(4)
    for other in list(ns.Toast.active.values()):
        ns.Toast.Close(other)
    frame = ns.UI.frame
    game.screenshot(out / "window.png", crop=frame)

    ns.UI.ToggleProfile(pane, True)
    game.advance(0.5)
    game.screenshot(out / "profile.png", crop=frame)
    ns.UI.ToggleProfile(pane, False)

    pane.messages.Menu(pane.messages, msgs[4])
    game.screenshot(out / "menu.png", crop=frame)
    ns.W.HideMenu()
    ns.Emoji.Toggle(pane, pane.composer.emoji)
    game.advance(0.2)
    game.screenshot(out / "emoji.png", crop=frame)
    ns.Emoji.Hide()

    ns.UI.OpenChat(store.Find("guild"), True)
    game.advance(0.5)
    game.screenshot(out / "guild.png", crop=frame)
    ns.List.search.edit.Type(ns.List.search.edit, "in")
    game.advance(0.5)
    game.screenshot(out / "search.png", crop=frame)
    ns.List.search.edit.Type(ns.List.search.edit, "")

    for key in ("whenWorld", "whenCity", "whenInstance", "whenCombat"):
        store.Set(key, "open")
    for section in ("look", "notify", "chats", "filters", "quick", "history"):
        ns.UI.OpenSettings(section)
        game.advance(0.5)
        game.screenshot(out / f"settings-{section}.png", crop=frame)
    ns.UI.CloseSettings()

    ns.UI.OpenChat(chat, True)
    for theme in ("night", "day", "fel", "forever"):
        store.Set("theme", theme)
        game.advance(0.5)
        game.screenshot(out / f"theme-{theme}.png", crop=frame)
    ns.UI.OpenSettings("notify")
    game.advance(0.3)
    control = [r.control for r in ns.SettingsPage.pages.notify["items"].values() if r.control and r.control.long][0]
    opener = list(control.children.values())[-1]
    opener.Click(opener)
    game.screenshot(out / "forever-sounds.png", crop=frame)
    ns.W.HideMenu()
    ns.UI.CloseSettings()

    # The native look replaces the frames and controls as well.
    ns.UI.OpenSettings("look")
    game.advance(0.5)
    game.screenshot(out / "forever-settings.png", crop=frame)
    ns.UI.CloseSettings()
    ns.UI.ToggleProfile(pane, True)
    game.screenshot(out / "forever-profile.png", crop=frame)
    ns.UI.ToggleProfile(pane, False)
    pane.messages.Menu(pane.messages, msgs[4])
    game.screenshot(out / "forever-menu.png", crop=frame)
    ns.W.HideMenu()
    dialog = ns.W.Confirm("Clear history", "All messages with Mirelle are deleted. This cannot be undone.", "Clear", None)
    ns.Toast.Show(store.Find("w:knarx"), "Knarx", "And I bring the drinks")
    own = ns.UI.PopOut(store.Find("bn:nachteule#21337"))
    own.ClearAllPoints(own)
    own.SetPoint(own, "BOTTOMLEFT", 20, 40)
    frame.Hide(frame)
    game.advance(0.3)
    game.screenshot(out / "forever-windows.png")
    dialog.Hide(dialog)
    own.Hide(own)
    for other in list(ns.Toast.active.values()):
        ns.Toast.Close(other)
    ns.UI.OpenChat(chat, True)
    store.Set("theme", "stone")
    frame.SetSize(frame, 300, 380)
    game.advance(0.5)
    game.screenshot(out / "narrow-chat.png", crop=frame)
    ns.UI.CloseChat()
    game.advance(0.5)
    game.screenshot(out / "narrow-list.png", crop=frame)
    ns.UI.PopOut(store.Find("guild"))
    person = ns.UI.PopOut(store.Find("bn:nachteule#21337"))
    person.ClearAllPoints(person)
    person.SetPoint(person, "BOTTOMLEFT", 40, 20)
    person.pane.ToggleSearch(person.pane, True)
    narrow = ns.UI.PopOut(chat)
    narrow.SetSize(narrow, 240, 180)
    narrow.ClearAllPoints(narrow)
    narrow.SetPoint(narrow, "BOTTOMRIGHT", -40, 40)
    game.advance(0.5)
    game.screenshot(out / "popout.png")


if __name__ == "__main__":
    main()
