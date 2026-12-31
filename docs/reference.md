# Reference

Every statement and function of discord. `[...]` may be left out. Ids (channels, users,
messages) are text: `"123456789012345678"`. Names that start with `dc` are the module's own and
may change.

## How messages are read

**The gateway (default).** The first `DiscordPoll` or `DiscordCheck` asks `GET /gateway/bot`
for the address (again only when it stops working; a token Discord refuses, 401, ends the program
with a message and exit code 1), connects with the `ws` module to `<url>/?v=10&encoding=json`, and on Hello (op 10)
sends Identify (op 2: token, intents, properties) and starts the heartbeat. From then on each
`DiscordPoll`/`DiscordCheck` reads what the gateway sent and keeps it going, also while messages
still wait for their turn (they wait in memory, however many there are):

- Heartbeat (op 1 with the last sequence number, or `null`) every `heartbeat_interval`, the first
  one after a random part of it; an op 1 from the gateway is answered at once. When the
  heartbeat before was not ACKed (op 11), the connection is a zombie: it is closed with 4000
  and resumed.
- Dispatches (op 0) keep the sequence number `s`. `READY` gives the session id,
  `resume_gateway_url`, the bot's user and application. `MESSAGE_CREATE` (in a watched channel,
  when channels are watched; not of bots and webhooks unless `DiscordIgnoreBots 0`) and
  `INTERACTION_CREATE` go into the queue, and the events named with `DiscordEvents`. Other events
  are skipped (`DiscordCache` reads what they say about servers, channels and roles).
- op 7 Reconnect, op 9 Invalid Session with `d` true, a dropped connection and close codes such
  as 1000, 1001, 4000, 4001, 4002, 4003, 4005, 4008: connect again (to `resume_gateway_url`) and
  Resume (op 6: token, session id, sequence); `RESUMED` ends it. op 9 with `d` false and close
  codes 4007 and 4009: a new session (Identify again), after 1 to 5 seconds for op 9.
- Close codes 4004 (authentication failed), 4010, 4011 (sharding required), 4012, 4013
  (invalid intents) and 4014 (disallowed intents) cannot be fixed by connecting again: the
  program prints the code, Discord's reason and what to change, and ends with exit code 1.
- A frame that is broken off, and an event that is no JSON object, are left out: they get no turn.
- A failed connect, and one without a Hello in 20 seconds, is tried again after 1, 2, 4 ... 60
  seconds. When resuming keeps failing although `GET /gateway/bot` answers, a new session is started.

One connection, no sharding (Discord asks for shards from 2,500 servers on), no compression,
no voice audio. Default intents: GUILDS (1), GUILD_MESSAGES (512),
DIRECT_MESSAGES (4096), MESSAGE_CONTENT (32768) = 37377. MESSAGE_CONTENT is privileged: turn
it on in the Developer Portal (Bot page) or Discord closes with 4014; without it `content` is
empty except in DMs and messages that mention the bot.

**Polling (`DiscordPolling`).** No gateway: each round is one
`GET /channels/{id}/messages?after={last id}&limit=100` for every watched channel, every
`DiscordInterval` seconds. The first look at a channel (`?limit=1`) only finds its newest message,
the start point: messages from before the bot started are not read. Only watched channels are
read, and there are no interactions. The bot needs View Channel and Read Message History in each
watched channel. The messages of one round are given oldest first, all channels together.
An answer with more JSON values than there is room for (32,767 up to QBNex 2.7.0, 16,777,215
from 3.0.0 on) cannot be read at once: it is asked for again with a
smaller `limit` (50, 25 ... 1; `after=0` when the channel was empty before) until the round has its
100 messages. One message that cannot be read by itself is skipped with a line on the screen
(`discord: message 123 in channel 9 cannot be read and is skipped`). An answer that is no list of
messages (an error page of a proxy) skips nothing: `DiscordOk` is 0, and the next round asks again.

## The bot

| | |
|---|---|
| `DiscordToken token$` | the bot token; sent as `Authorization: Bot <token>` |
| `DiscordApiBase url$` | where the REST API is; default `https://discord.com/api/v10` |
| `DiscordGatewayUrl url$` | the gateway address (`ws://` or `wss://`); default: from `GET /gateway/bot`. When set, it is also used to resume |
| `DiscordIntents intents` | the gateway intents; default 37377 |
| `DiscordPolling` | read by polling the watched channels instead of the gateway (call it before the first `DiscordPoll`) |
| `DiscordWatch channelId$` | only messages of the watched channels come to the loop; with `DiscordPolling` the channels to read. Up to 32 |
| `DiscordPrefix prefix$` | what starts a command; default `"!"`. `""`: only mentions of the bot |
| `DiscordInterval seconds` | with `DiscordPolling`: seconds between two rounds; default 2, at least 0.5 |
| `DiscordIgnoreBots ignore` | -1 (default): messages of bots and webhooks, the bot's own too, are skipped; 0 reads them |
| `DiscordAllowMentions kinds$` | which mentions in sent text may ping: words of `"users roles everyone"`; default `"users"`; `""` pings nobody |
| `DiscordPoll` | waits for the next message or interaction and gives -1; 0 after `DiscordStop`. In record mode: 0 when the fake gateway (or, polling, the fake channels) has nothing left |
| `DiscordCheck` | -1 when one is there now, else 0 at once |
| `DiscordStop` | `DiscordPoll` gives 0 after this turn; the gateway is closed with 1000 |
| `DiscordBotId`, `DiscordBotName` | from `READY` (polling: `GET /users/@me`), known after the first turn |

Without a token the first `DiscordPoll` or `DiscordCheck` prints
`discord: no bot token (DiscordToken token$)` and ends the program with exit code 1, and a send sets
`DiscordError` (not in record mode; `DiscordWebhook` needs no token, and `DiscordCall` asks anyway).

With `DiscordPolling` the first round calls `GET /users/@me` (401 ends the program as above), and
a channel that cannot be read (403, 404) is reported on the screen.

## The message or interaction of this turn

| | |
|---|---|
| `DiscordKind` | `"message"`, `"interaction"` or `"event"` (see Events) |
| `DiscordText` | the text (`content`; also of the event `"edit"`); `""` for an interaction |
| `DiscordChannel`, `DiscordGuild` | the channel, and the server (`""` in a DM and when polling) |
| `DiscordMessageId` | the id of the message; for a button press, of the message with the button |
| `DiscordAuthor`, `DiscordAuthorName`, `DiscordUserName` | the user id, display name (else username) and username of the sender, or of who used the interaction (`member.user` in a server, `user` in a DM) |
| `DiscordMentionsMe` | -1 when it mentions the bot |
| `DiscordAttachment` | the URL of the first attached file |
| `DiscordAttachments` | how many files the message has |
| `DiscordSaveAttachment path$[, n]` | saves file n (default 1) as `path$`; an old file of that name is replaced |
| `DiscordCommand(name$)` | -1 when the text is the prefix and `name$`, alone or followed by words (`!ping`, `!ping now`), or a mention of the bot followed by `name$` (`@Bot ping`). Letters may be in any case |
| `DiscordCommandName` | the command in lower case; `""` when the text is not a command |
| `DiscordArgs` | the text after the command, trimmed |
| `DiscordSlash(name$)` | -1 when this turn is the slash command `/name` (interaction type 2) |
| `DiscordOption(name$)` | the value given to an option of the slash command, also inside a subcommand (`""` when none). For a user, channel, role or file it is the id |
| `DiscordHasOption(name$)` | -1 when the option was given |
| `DiscordSubcommandName` | the subcommand that was used: `"list"`, or `"member add"` for one in a group |
| `DiscordPressed(customId$)` | -1 when this turn is a press of the button with that `custom_id` (interaction type 3); `""` takes any |
| `DiscordSelected(customId$)` | -1 when this turn is a choice in the menu with that `custom_id`; `""` takes any |
| `DiscordChoice[(n)]`, `DiscordChoices` | choice n (default 1; the value, or the id of a user, role or channel), and how many there are |
| `DiscordModalSent(customId$)`, `DiscordInput(customId$)` | -1 when this turn is a form that was sent; the text in one of its boxes |
| `DiscordMenu(name$)`, `DiscordTarget` | -1 when this turn is a menu command (`DiscordRegisterMenu`); the id of the user or message it was used on |
| `DiscordResolved(id$, path$)` | a field of a user, member, role, channel, message or file that came with the interaction: `DiscordResolved(DiscordOption("who"), "username")` |
| `DiscordSuggesting(name$)`, `DiscordTyped` | -1 when somebody is typing that option (made with `DiscordOptionSuggest`) and Discord wants suggestions; the text so far |
| `DiscordSuggest label$[, value$]` | one suggestion (up to 25); they are sent when the turn ends |
| `DiscordField(path$)` | any field of the message or interaction object: `DiscordField("author.id")`, `DiscordField("data.custom_id")` |
| `DiscordMessage` | the whole object, JSON text |

## Sending

| | |
|---|---|
| `DiscordReply text$` | a reply to the message of this turn (`message_reference`, without pinging its author); for an interaction, `DiscordRespond text$` |
| `DiscordRespond text$[, onlyThem]` | answers the interaction: `POST /interactions/{id}/{token}/callback` type 4; flag 64 (ephemeral) when `onlyThem` is -1. After `DiscordDefer` it fills in the answer |
| `DiscordDefer [onlyThem]` | "is thinking..." now (type 5), the answer up to 15 minutes later |
| `DiscordDeferUpdate` | the same for a button, menu or form (type 6): `DiscordUpdate` changes the message later |
| `DiscordFollowUp text$[, onlyThem]` | one more message after the answer (`POST /webhooks/{application}/{token}`) |
| `DiscordEditAnswer text$[, messageId$]`, `DiscordDeleteAnswer [messageId$]` | changes or deletes the answer, or a follow-up by its id |
| `DiscordUpdate text$` | answers a button press by changing its message (type 7) |
| `DiscordRegisterCommand name$, description$[, optName$, optDescription$[, guildId$]]` | a global slash command (`POST /applications/{id}/commands`), with one text option when `optName$` is given, or with the options made before (see Commands); with `guildId$` for that server only |
| `DiscordSend channelId$, text$` | `POST /channels/{id}/messages` |
| `DiscordSendLong channelId$, text$`, `DiscordReplyLong text$[, onlyThem]` | a text of any length: a message for every 2000 characters, cut at a line break or space; embeds, buttons and files go with the last one |
| `DiscordPart(text$, n[, limit])` | piece n of such a text (`""` after the last). An emoji counts as 2 characters; Thai vowels and tone marks stay with their letter, and letters that belong together (เรียน) stay in one piece |
| `DiscordDM userId$, text$` | opens the DM channel (`POST /users/@me/channels`) and sends to it |
| `DiscordEdit channelId$, messageId$, text$` | `PATCH` a message of the bot; embeds made before replace its embeds |
| `DiscordDelete channelId$, messageId$` | |
| `DiscordReact emoji$` | a reaction on the message of this turn: `"👍"`, or a custom emoji as `"name:id"` |
| `DiscordReactTo channelId$, messageId$, emoji$`, `DiscordUnreact channelId$, messageId$, emoji$` | |
| `DiscordTyping channelId$` | "is typing..." for up to 10 seconds |
| `DiscordWebhook url$, text$[, username$[, avatarUrl$]]` | posts through a webhook URL (`?wait=true`); no bot token is sent |
| `DiscordSentId` | the id of the message the last send, reply, DM, edit or webhook made |
| `DiscordCall(verb$, route$, json$)` | any REST route: `DiscordCall("GET", "/channels/123", "")` |
| `DiscordOk`, `DiscordError`, `DiscordStatus` | -1 when the last request worked; Discord's `message` when not; the HTTP status (-1: no answer) |

Each interaction is answered once (a second answer is not sent: `DiscordOk` is 0; `DiscordFollowUp` sends more); Discord wants it within 3 seconds. A button press the loop
did not answer gets type 6 (deferred update: nothing changes) when the next turn starts.

A request that gets 429 is sent again after `retry_after` (without one, after the `Retry-After`
header), up to 3 times. When an answer says
`X-RateLimit-Remaining: 0`, the next request waits until `X-RateLimit-Reset-After`
seconds have gone by (answers to interactions do not wait). With `X-RateLimit-Bucket` only requests
of that bucket for the same channel, server or webhook wait. While a request waits the heartbeat goes
on, and what comes from the gateway is kept for later turns. No wait is longer than 60
seconds (Discord asks for minutes when a channel is renamed again and again): then `DiscordOk` is 0,
`DiscordStatus` is 429, and `DiscordError` says in how many seconds to try again. Until then such
requests are refused without being sent.

A request without an answer ends after 30 seconds, and a second more for every 100 KB of files; the
loop stands still meanwhile. An answer of 500 or more is not tried again: look at `DiscordOk`.

Text up to 2000 characters; empty text is allowed when there are embeds.

`DiscordReply` and `DiscordReact` outside the turn of a message send nothing: `DiscordOk` is 0 and
`DiscordError` says why.

JSON given to `DiscordCall`, `DiscordFakeReply`, `DiscordFakeGateway`
and `DiscordFakeMessageJson` may be written with `'` for `"` when it starts with `{'`
or `[{'` (spaces may stand between): `DiscordCall("PATCH", "/channels/123", "{'name':'news'}")`. Write `\'` for a `'` inside a value; a `"`
inside one is escaped for you. Text a user typed does not belong in it as it is: a `'` ends the
value. All other text goes out byte for byte.

## Embeds

They go with the next `DiscordSend`, `DiscordReply`, `DiscordDM`, `DiscordEdit` or `DiscordWebhook`,
and are gone after it, also when it was not sent. Up to 10 in one message; more are dropped, and
`DiscordError` says so (also after the send, with `DiscordOk` -1).

| | |
|---|---|
| `DiscordEmbed title$[, description$[, colour]]` | starts an embed; colour as `&H5865F2` (-1: none). `&HFFFF` is -1 in BASIC: for that colour write `&HFFFF&` |
| `DiscordEmbedField name$, value$[, inline]` | up to 25 per embed |
| `DiscordEmbedUrl url$`, `DiscordEmbedAuthor name$[, url$[, iconUrl$]]`, `DiscordEmbedFooter text$[, iconUrl$]` | |
| `DiscordEmbedTimestamp [iso$]` | a time at the bottom: `"2026-01-31T19:00:00+07:00"`, or now |
| `DiscordEmbedImage url$`, `DiscordEmbedThumbnail url$` | |

Discord's limits are checked before anything is sent: title and author 256 characters, text 4096,
footer 2048, a field's name 256 and value 1024, and 6000 in all embeds of a message together. Over
one of them the message is not sent, `DiscordOk` is 0 and `DiscordError` says what is too long.

## Files, polls, flags

They go with the next message too (files also with `DiscordEdit`, `DiscordUpdate` and
`DiscordEditAnswer`, where they replace the old ones), and are gone after it.

| | |
|---|---|
| `DiscordAddFile path$[, description$[, spoiler]]` | a file; up to 10 in a message, 25 MB together. In an embed: `DiscordEmbedImage "attachment://chart.png"` |
| `DiscordAddFileData filename$, bytes$[, description$[, spoiler]]` | a file the program makes |
| `DiscordAddPoll question$[, hours[, several]]` | a poll, open for 1 to 768 hours (default 24); `several` -1: more than one answer may be chosen |
| `DiscordPollAnswer text$[, emoji$]` | an answer of the poll (up to 10, 55 characters) |
| `DiscordEndPoll channelId$, messageId$`, `DiscordPollVotes(channelId$, messageId$, answer)` | ends it now; the votes for answer 1, 2 ... |
| `DiscordMessageFlags kinds$` | words of `"silent nolinks tts"`: no push notification, no link previews, read aloud |

A missing file, a poll without answers and the like make the next send fail with the reason in
`DiscordError`; nothing is sent then.

## Buttons, menus and forms

They go with the next `DiscordSend`, `DiscordReply`, `DiscordEdit`, `DiscordRespond` or
`DiscordUpdate` (as `components`), and are gone after it, also when it was not sent.

| | |
|---|---|
| `DiscordAddButton label$, customId$[, style$[, emoji$[, disabled]]]` | style `"primary"` (default), `"secondary"`, `"success"`, `"danger"`; 5 on a row |
| `DiscordAddLinkButton label$, url$` | opens a page; gives no turn |
| `DiscordButtonRow` | the next buttons go on a new row (up to 5 rows) |
| `DiscordAddSelect customId$[, placeholder$[, kind$[, minChoices[, maxChoices]]]]` | a menu on a row of its own; `kind$` `"text"` (default), `"user"`, `"role"`, `"mentionable"`, `"channel"`; up to 25 choices |
| `DiscordSelectOption label$[, value$[, description$[, emoji$[, chosen]]]]` | an option of a text menu (up to 25) |
| `DiscordNoButtons` | the next `DiscordUpdate`, `DiscordEdit` or `DiscordEditAnswer` takes the buttons and menus away |
| `DiscordModalText customId$, label$[, style$[, required[, value$[, placeholder$[, minLength[, maxLength]]]]]]` | a text box of a form; style `"short"` (default) or `"long"`; `required` -1 by default |
| `DiscordModal customId$, title$` | answers a command, button or menu by opening a form with those text boxes (1 to 5) |

## Commands

`DiscordRegisterCommand` and `DiscordRegisterMenu` take what was made before them, and then it is
gone. A mistake (a name with a space, more than 25 options) is found before anything is sent.

| | |
|---|---|
| `DiscordCommandOption name$, description$[, kind$[, required]]` | an option; `kind$` `"text"` (default), `"integer"`, `"number"`, `"yesno"` (gives `"true"` or `"false"`), `"user"`, `"channel"`, `"role"`, `"mentionable"`, `"file"`. Required ones come first |
| `DiscordOptionChoice label$[, value$]` | a choice of that option; only the choices can be picked then |
| `DiscordOptionLimits lowest, highest` | of a number, or of the length of a text |
| `DiscordOptionSuggest` | the bot suggests values while people type (`DiscordSuggesting`) |
| `DiscordOptionChannels kinds$` | words of `"text voice category news stage forum media"` |
| `DiscordSubcommand name$, description$[, group$[, groupDescription$]]` | `/command name`, or `/command group name`; the options after it are its own |
| `DiscordCommandFor permissions$[, guildOnly]` | who sees the next command: members with these permissions, `"nobody"` (administrators only); -1: not in direct messages |
| `DiscordRegisterMenu name$, kind$[, guildId$]` | a command in the menu of a `"user"` or a `"message"` (right click, Apps) |
| `DiscordCommands([guildId$])` | the commands of the bot, as a list (see Lists) |
| `DiscordDeleteCommand name$[, guildId$]`, `DiscordClearCommands [guildId$]` | deletes one, or all |

```basic
DiscordCommandOption "sides", "How many sides", "integer", -1
DiscordOptionLimits 2, 100
DiscordRegisterCommand "dice", "Throws a dice"
```

## Messages of a channel

| | |
|---|---|
| `DiscordPin channelId$, messageId$[, reason$]`, `DiscordUnpin ...` | |
| `DiscordBulkDelete channelId$, messageIds$[, reason$]` | many messages by their ids (spaces between), not older than 14 days |
| `DiscordPurge(channelId$, howMany[, reason$])` | deletes the newest messages, gives how many |
| `DiscordPublish channelId$, messageId$` | publishes a message of an announcement channel |
| `DiscordForward channelId$, fromChannelId$, messageId$` | |
| `DiscordClearReactions channelId$, messageId$[, emoji$]`, `DiscordRemoveReaction channelId$, messageId$, emoji$, userId$` | |
| `DiscordIdTime(id$)` | when something was made, from its id: milliseconds since 1970, UTC (as the `datetime` module uses) |
| `DiscordMention(id$[, kind$])` | the text of a mention; `kind$` `"user"` (default), `"role"`, `"channel"` |
| `DiscordTime(ms[, style$])` | the text that shows a time in the reader's own zone; style `"f"` (default), `"R"` (in 5 minutes), `"t"`, `"T"`, `"d"`, `"D"`, `"F"` |

## Lists

Each of these asks Discord, gives how many things came (0 and `DiscordOk` 0 when it did not work),
and `DiscordItem` reads them until the next list. More than one page is asked for when needed.

| | |
|---|---|
| `DiscordItem(i, path$)`, `DiscordItems` | a field of thing i (1 is the first), `""`: all of it as JSON; how many there are |
| `DiscordHistory(channelId$[, howMany[, beforeId$]])` | messages, newest first (default 50): `DiscordItem(i, "content")` |
| `DiscordPins(channelId$)`, `DiscordReactionUsers(channelId$, messageId$, emoji$[, howMany])` | pinned messages; who reacted |
| `DiscordMembers(guildId$[, howMany])`, `DiscordFindMembers(guildId$, text$[, howMany])` | members (needs Server Members Intent); those whose name starts with `text$` |
| `DiscordGuilds[(howMany)]`, `DiscordChannels(guildId$)`, `DiscordThreads(guildId$)`, `DiscordRoles(guildId$)` | |
| `DiscordBans(guildId$[, howMany])`, `DiscordInvites(guildId$)`, `DiscordEmojis(guildId$)`, `DiscordScheduledEvents(guildId$)` | `DiscordEmojis("")`: those of the bot |
| `DiscordList(route$[, list$])` | the array any other GET route answers (or the array called `list$` in its answer) |

```basic
FOR i = 1 TO DiscordHistory(DiscordChannel, 20)
    PRINT DiscordItem(i, "author.username"); ": "; DiscordItem(i, "content")
NEXT
```

## Members, roles, channels

`reason$` goes into the audit log of the server. The bot needs the permission for each of these,
and its highest role must stand above the member or role it changes. `DiscordNewId` is the id of what
the last `DiscordMake...`, `DiscordThread` or `DiscordForumPost` made (`""` when it did not work).

| | |
|---|---|
| `DiscordKick guildId$, userId$[, reason$]` | |
| `DiscordBan guildId$, userId$[, reason$[, deleteSeconds]]`, `DiscordUnban guildId$, userId$[, reason$]` | also deletes their messages of the last seconds (up to 604800) |
| `DiscordTimeout guildId$, userId$, minutes[, reason$]` | up to 40320 (28 days); 0 ends it |
| `DiscordNickname guildId$, userId$, nick$[, reason$]` | `""` takes it away |
| `DiscordAddRole guildId$, userId$, roleId$[, reason$]`, `DiscordRemoveRole ...` | |
| `DiscordMakeRole guildId$, name$[, colour[, permissions$[, apart[, mentionable[, reason$]]]]]` | `apart` -1: its members are listed separately |
| `DiscordEditRole guildId$, roleId$, json$[, reason$]`, `DiscordDeleteRole guildId$, roleId$[, reason$]` | |
| `DiscordMakeChannel guildId$, name$[, kind$[, parentId$[, topic$[, reason$]]]]` | `kind$` `"text"` (default), `"voice"`, `"category"`, `"news"`, `"stage"`, `"forum"`; `parentId$`: its category |
| `DiscordRenameChannel channelId$, name$[, reason$]`, `DiscordTopic channelId$, topic$[, reason$]`, `DiscordSlowmode channelId$, seconds[, reason$]` | |
| `DiscordEditChannel channelId$, json$[, reason$]`, `DiscordDeleteChannel channelId$[, reason$]` | |
| `DiscordChannelRule channelId$, roleOrUserId$, allow$, deny$[, isUser[, reason$]]` | what a role or user may do in one channel, permissions in words; both `""`: the rule goes away |
| `DiscordInvite(channelId$[, seconds[, maxUses[, reason$]]])`, `DiscordDeleteInvite code$[, reason$]` | makes an invite and gives its code; default 86400 seconds, 0: for ever |
| `DiscordMakeEmoji guildId$, name$, path$[, reason$]`, `DiscordDeleteEmoji guildId$, emojiId$[, reason$]` | of a PNG, JPEG or GIF up to 256 KB; `guildId$` `""`: an emoji of the bot |
| `DiscordThread channelId$, name$[, messageId$[, minutes[, onlyInvited]]]` | a thread, from a message when `messageId$` is given; without messages it closes after 60, 1440 (default), 4320 or 10080 minutes |
| `DiscordForumPost channelId$, title$, text$[, tagIds$[, minutes]]` | a post in a forum channel |
| `DiscordCloseThread threadId$[, lockIt]`, `DiscordOpenThread threadId$`, `DiscordJoinThread threadId$`, `DiscordLeaveThread threadId$` | |
| `DiscordAddToThread threadId$, userId$`, `DiscordRemoveFromThread threadId$, userId$` | |
| `DiscordMakeEvent guildId$, name$, start$, place$[, finish$[, description$[, stage[, reason$]]]]` | a scheduled event; times in ISO 8601 with their zone; `place$` a voice channel id, or any place (then `finish$` is needed) |
| `DiscordSetEvent guildId$, eventId$, what$[, reason$]`, `DiscordDeleteEvent guildId$, eventId$` | `"start"`, `"end"` or `"cancel"` |

## Lookups and permissions

| | |
|---|---|
| `DiscordGuildInfo(guildId$, path$)`, `DiscordChannelInfo(channelId$, path$)`, `DiscordRoleInfo(guildId$, roleId$, path$)` | a field by its path in the API (`"name"`), `""`: all of it as JSON |
| `DiscordMemberInfo(guildId$, userId$, path$)`, `DiscordUserInfo(userId$, path$)` | |
| `DiscordHasRole(guildId$, userId$, roleId$)` | -1 when the member has it |
| `DiscordFindRole(guildId$, name$)`, `DiscordFindChannel(guildId$, name$)` | the id by the name |
| `DiscordCache keep` | -1 keeps the servers, channels, threads and roles the gateway tells about, so they need no request. Call it before the first `DiscordPoll` |
| `DiscordCan(permissions$[, userId$[, channelId$]])` | -1 when the user of this turn (or `userId$`) has all these permissions in this channel; administrators have all |
| `DiscordBotCan(permissions$[, channelId$])` | the same for the bot |
| `DiscordPermissions(names$)` | the number of Discord for them, as text |

Without the cache an answer is used again for 10 seconds (not after the bot changed something).
Permissions are the names of the API in small letters, spaces between: `kick_members`, `ban_members`,
`administrator`, `manage_channels`, `manage_guild`, `manage_messages`, `manage_roles`,
`moderate_members`, `view_channel`, `send_messages`, `pin_messages`, `mention_everyone` ...

## Events

| | |
|---|---|
| `DiscordEvents names$` | also gives a turn for these events; call it before the first `DiscordPoll`. The intents are added |
| `DiscordEvent(name$)`, `DiscordEventName` | -1 when this turn is that event; its name in the gateway |
| `DiscordEmoji` | the emoji of a reaction, as `DiscordReactTo` takes it |
| `DiscordVoiceChange`, `DiscordVoiceBefore` | `"join"`, `"leave"`, `"move"` (`""`: only the microphone or camera changed); the channel before |
| `DiscordPresence state$[, kind$[, text$[, url$]]]` | the status of the bot: `"online"`, `"idle"`, `"dnd"`, `"invisible"`; `kind$` `"playing"`, `"listening"`, `"watching"`, `"competing"`, `"custom"`, `"streaming"` (with `url$`) |

| Word | Event |
|---|---|
| `join`, `leave`, `member` | a member joins, leaves, is changed (turn on Server Members Intent in the Developer Portal, or Discord closes with 4014) |
| `ban`, `unban` | needs the permission Ban Members or View Audit Log |
| `edit`, `delete`, `bulkdelete` | messages |
| `react`, `unreact` | reactions |
| `vote`, `unvote` | polls |
| `voice` | voice channels |
| `invite`, `event`, `thread`, `typing` | an invite, scheduled event or thread was made; somebody is typing |

A name of the gateway (`CHANNEL_CREATE`) works too; give its intent with `DiscordIntents`.
`DiscordAuthor`, `DiscordChannel`, `DiscordMessageId`, `DiscordGuild`, `DiscordField`, `DiscordReply` and
`DiscordReact` work in the turn of an event as far as the event says these things (a join has no
channel). `DiscordWatch` and `DiscordIgnoreBots` hold for the events of messages, reactions, votes and
typing. There are no events with `DiscordPolling`.

## Talks

A state and values for the user of this turn in this channel, kept in memory.

| | |
|---|---|
| `DiscordState`, `DiscordSetState state$[, seconds]` | where the talk is, a word of yours (`""` at first); forgotten when nothing changed it for so many seconds (0: never) |
| `DiscordRemember name$, value$`, `DiscordRecall(name$)` | a value of the talk |
| `DiscordForget` | forgets the state and the values |

```basic
IF DiscordState = "wait name" THEN
    DiscordForget
    DiscordReply "Hello " + DiscordText
ELSEIF DiscordCommand("start") THEN
    DiscordSetState "wait name", 300
    DiscordReply "What is your name?"
END IF
```

## Record mode

| | |
|---|---|
| `DiscordRecord` | nothing goes to the network from now on; each request and gateway frame is kept and answered |
| `DiscordRecorded` | how many were kept (the first 512 are kept whole) |
| `DiscordRecordedMethod(n)`, `DiscordRecordedUrl(n)`, `DiscordRecordedHeaders(n)`, `DiscordRecordedBody(n)` | request n; header lines with `CHR$(10)` between. For the gateway the method is `WS` (connect; the URL), `SEND` (body: the frame) or `CLOSE` (URL: code and reason) |
| `DiscordRecordClear` | forgets them |
| `DiscordFakeReply json$[, status]` | the answer of the next request; status 0 is 200 (204 for `""`); -1 is no answer |
| `DiscordFakeGateway payload$` | what the fake gateway says next: a JSON payload, `"wait N"` (N seconds go by), `"noack"` (the next heartbeat gets no ACK), `"close CODE reason"` or `"@TYPE {...}"` (a dispatch of that type, numbered; `'` for `"` works here too) |
| `DiscordFakeEvent name$, json$` | an event with its data: `DiscordFakeEvent "leave", "{'guild_id':'400','user':{'id':'5'}}"` |
| `DiscordFakeSlash name$[, optionsJson$[, channelId$[, userId$]]]` | somebody uses a slash command; the options as in the API: `"[{'name':'sides','type':4,'value':20}]"` |
| `DiscordFakePress customId$[, values$[, channelId$[, userId$]]]` | a button, or with `values$` (spaces between) a choice in a menu |
| `DiscordFakeModal customId$, inputsJson$[, channelId$[, userId$]]` | a form that was sent: `"{'name':'Ann'}"` |
| `DiscordFakeSuggest name$, optName$, typed$[, channelId$[, userId$]]` | somebody is typing an option |
| `DiscordFakeMessage channelId$, text$[, authorName$[, isBot]]` | a new message: a `MESSAGE_CREATE` of the fake gateway (polling: given by the next look at that channel) |
| `DiscordFakeMessageJson json$` | the same with a whole message object (with `id` and `channel_id`) |

The fake gateway says Hello (`heartbeat_interval` 41250) on every connect, `READY` (session
`fake-session-N`, `resume_gateway_url` `wss://resume.fake.gateway`, user `testbot` id `100`) after
Identify, `RESUMED` after Resume and an ACK after every heartbeat, and numbers its dispatches.
Its scripted payloads come after `READY`, in order. Time is a fake clock: it moves only with
`"wait N"` and when a reconnect waits; nothing really waits.

Without a `DiscordFakeReply`, `/gateway/bot` answers `wss://gateway.discord.gg`, `/users/@me`
and `/applications/@me` answer `testbot` (id `100`), the first look at a polled channel finds it
empty and a later look gives its fake messages (newest first, as Discord does), a message that is
sent gets a new id, so does what the statements of this module make, and the rest answer 204. Faked
interactions come from user `500` in channel `200` of server `400`. For timeouts and timestamps the
fake clock starts at 2026-01-01T00:00:00Z.
