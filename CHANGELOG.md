# Changelog

All notable changes to Ravenpost. The section of a version becomes the text of its release on GitHub and CurseForge.

## [Unreleased]

- A text starting with `/` in a window or a toast is no longer passed to the game's chat input: an addon that writes there can make the game block the command. It stays selected, ready to copy, and a toast no longer sends it as a whisper.
- Search, filters and name calls ignore the case of Cyrillic and accented letters.

## [0.2.1] - 2026-12-27

- Cyrillic names and messages are readable in the default theme, which showed no letters for them.

## [0.2.0] - 2026-12-27

- Close all windows at once, with a key of your choice or the new button in the title bar, which shows while more than one window is open. Hidden windows are closed too.
- A popped out window opens in the size you last gave to any of them. Its place is still remembered for each window.
- `/raven search` without a text opens the window instead of a chat with somebody called "search".
- Sending a failed reply again keeps the quoted message.
- Once the game has said that a player is offline, no more read receipts or reactions are sent to them.
- A toast with a half written answer stays when more messages arrive or the chat is read elsewhere.
- A group message no longer counts as calling you when your name only appears in the middle of another word.
- A filter no longer hides your own messages from the game's chat.
- Your own messages in a community are no longer shown twice, counted as unread or marked as failed.

## [0.1.1] - 2026-12-25

- The info panel no longer cuts off a line in Spanish and Portuguese.

## [0.1.0] - 2026-12-25

First version.

- Whispers, Battle.net, guild and group chats in one window with a chat list, folders, pins, archive and drafts. Every whisper can have a window of its own.
- Message bubbles with emoji, item links, clickable addresses and class colors. Level, class, guild and zone come from the game, also from `/who`.
- Open, toast or silent, chosen separately for the world, cities, instances and combat, with answers right inside the toast. While the window is hidden in combat, a whisper waits as a toast and its window opens after the fight. The minimap button counts whispers and messages that name you, not all group chatter.
- Ten sounds of its own and seven of the game, chosen separately for whispers, Battle.net friends, your name in a group, the guild and other groups.
- History with search, deletion by message, day or chat, limits by count and age, and copying as text or BBCode.
- Filters for texts, senders and strangers.
- Typing, read receipts, reactions and replies between players who both use Ravenpost.
- Five themes. The default one is made of the frames, buttons and font of the game's own windows.
- English, German, Spanish, French, Portuguese (Brazil) and Russian, following the language of the game.
