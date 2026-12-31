# Changelog

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and the package follows [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.0.1] - 2026-12-31

### Fixed

- The reference shows that the argument of `DiscordGuilds` may be left out.

## [1.0.0] - 2026-12-26

### Added

- Answers to interactions that take time: `DiscordDefer`, `DiscordDeferUpdate`, `DiscordFollowUp`, `DiscordEditAnswer` and `DiscordDeleteAnswer`.
- Menus (`DiscordAddSelect`, `DiscordSelectOption`, `DiscordSelected`, `DiscordChoice`) and forms (`DiscordModalText`, `DiscordModal`, `DiscordModalSent`, `DiscordInput`). `DiscordAddButton` takes an emoji and a disabled state.
- Commands with typed options, choices, limits, suggestions while typing and subcommands, commands for one server or for some permissions, and the menu commands of users and messages (`DiscordRegisterMenu`, `DiscordMenu`, `DiscordTarget`). `DiscordClearCommands` and `DiscordDeleteCommand`.
- Files (`DiscordAddFile`, `DiscordAddFileData`, `DiscordSaveAttachment`), polls, `DiscordMessageFlags`, and long texts in several messages (`DiscordSendLong`, `DiscordReplyLong`, `DiscordPart`).
- Forwarding, publishing, pins, `DiscordBulkDelete`, `DiscordPurge`, and removing reactions.
- Lists: `DiscordHistory`, `DiscordMembers`, `DiscordRoles`, `DiscordChannels`, `DiscordList` for any other route, and more, read with `DiscordItem` and `DiscordItems`.
- Threads, forum posts, members (kick, ban, timeout, nickname, roles), roles, channels, invites, emoji and scheduled events.
- Events of the gateway other than messages (`DiscordEvents`, `DiscordEvent`), and the status of the bot (`DiscordPresence`).
- Lookups and permissions: `DiscordGuildInfo`, `DiscordChannelInfo`, `DiscordMemberInfo`, `DiscordCan`, `DiscordBotCan` and others, with `DiscordCache` to answer them without a request.
- Talks with a user: `DiscordState`, `DiscordSetState`, `DiscordRemember`, `DiscordRecall` and `DiscordForget`.
- Embeds: `DiscordEmbedTimestamp`, and pictures and links for the author and the footer.
- Record mode: `DiscordFakeSlash`, `DiscordFakePress`, `DiscordFakeModal`, `DiscordFakeSuggest` and `DiscordFakeEvent`.
- Examples `club` and `daily`.

### Changed

- Rate limits are kept for each bucket: an empty one makes only its own route and channel wait. Before, every request waited.
- No wait for a rate limit is longer than 60 seconds. When Discord asks for more, the request fails with `DiscordStatus` 429, and `DiscordError` says when to try again.
- The limits of Discord for embeds are checked before a message is sent.
- Messages, commands and events nobody asked for are read several times faster, and `GUILD_CREATE` of large servers costs next to nothing.
- The package needs siamtext and webnest, which `qbit` installs with it.

### Fixed

- JSON handles are `LONG`, for QBNex 3.0.0, which has room for 16,777,215 values: with more than 32,767 of them an `INTEGER` named the wrong one.
- While a request waited for a rate limit no heartbeat was sent, so a longer wait lost the connection.
- An event that was no valid JSON ended the loop of the program.

### Upgrading

- Programs written for 0.1 need no change.
- There are many new names that start with `Discord`. A program with a procedure of its own called, for example, `DiscordKick` or `DiscordState` has to rename it.
- A program that renames channels or does other things with limits of minutes should look at `DiscordOk` afterwards.

## [0.1.1] - 2026-12-23

### Added

- JSON for `DiscordCall`, `DiscordFakeReply`, `DiscordFakeGateway` and `DiscordFakeMessageJson` may be written with `'` for `"`.

### Changed

- The queue of messages and interactions is no longer limited.
- A second answer to an interaction is not sent and sets `DiscordOk` to 0.

### Fixed

- Polling: an answer with more JSON values than there is room for is asked for in smaller parts; one message that is too large by itself is skipped with a message.
- The embeds and buttons of a message that could not be sent no longer go with the next one.
- A missing token, and replies and reactions outside the turn of a message, give clear errors.

## [0.1.0] - 2026-12-14

- First release: messages, slash commands and buttons from the gateway or by polling, replies, embeds, reactions, edits, direct messages and webhooks, and record mode.
