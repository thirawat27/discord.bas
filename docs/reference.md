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
  `INTERACTION_CREATE` go into the queue. Other events are skipped.
- op 7 Reconnect, op 9 Invalid Session with `d` true, a dropped connection and close codes such
  as 1000, 1001, 4000, 4001, 4002, 4003, 4005, 4008: connect again (to `resume_gateway_url`) and
  Resume (op 6: token, session id, sequence); `RESUMED` ends it. op 9 with `d` false and close
  codes 4007 and 4009: a new session (Identify again), after 1 to 5 seconds for op 9.
- Close codes 4004 (authentication failed), 4010, 4011 (sharding required), 4012, 4013
  (invalid intents) and 4014 (disallowed intents) cannot be fixed by connecting again: the
  program prints the code, Discord's reason and what to change, and ends with exit code 1.
- A failed connect, and one without a Hello in 20 seconds, is tried again after 1, 2, 4 ... 60
  seconds. When resuming keeps failing although `GET /gateway/bot` answers, a new session is started.

One connection, no sharding (Discord asks for shards from 2,500 servers on), no compression,
no voice, presence or member events. Default intents: GUILDS (1), GUILD_MESSAGES (512),
DIRECT_MESSAGES (4096), MESSAGE_CONTENT (32768) = 37377. MESSAGE_CONTENT is privileged: turn
it on in the Developer Portal (Bot page) or Discord closes with 4014; without it `content` is
empty except in DMs and messages that mention the bot.

**Polling (`DiscordPolling`).** No gateway: each round is one
`GET /channels/{id}/messages?after={last id}&limit=100` for every watched channel, every
`DiscordInterval` seconds. The first look at a channel (`?limit=1`) only finds its newest message,
the start point: messages from before the bot started are not read. Only watched channels are
read, and there are no interactions. The bot needs View Channel and Read Message History in each
watched channel. The messages of one round are given oldest first, all channels together.
An answer with more than 32,767 JSON values cannot be read at once: it is asked for again with a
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
| `DiscordKind` | `"message"` or `"interaction"` |
| `DiscordText` | the text (`content`); `""` for an interaction |
| `DiscordChannel`, `DiscordGuild` | the channel, and the server (`""` in a DM and when polling) |
| `DiscordMessageId` | the id of the message; for a button press, of the message with the button |
| `DiscordAuthor`, `DiscordAuthorName`, `DiscordUserName` | the user id, display name (else username) and username of the sender, or of who used the interaction (`member.user` in a server, `user` in a DM) |
| `DiscordMentionsMe` | -1 when it mentions the bot |
| `DiscordAttachment` | the URL of the first attached file |
| `DiscordCommand(name$)` | -1 when the text is the prefix and `name$`, alone or followed by words (`!ping`, `!ping now`), or a mention of the bot followed by `name$` (`@Bot ping`). Letters may be in any case |
| `DiscordCommandName` | the command in lower case; `""` when the text is not a command |
| `DiscordArgs` | the text after the command, trimmed |
| `DiscordSlash(name$)` | -1 when this turn is the slash command `/name` (interaction type 2) |
| `DiscordOption(name$)` | the value given to an option of the slash command (`""` when none) |
| `DiscordPressed(customId$)` | -1 when this turn is a press of the button with that `custom_id` (interaction type 3); `""` takes any |
| `DiscordField(path$)` | any field of the message or interaction object: `DiscordField("author.id")`, `DiscordField("data.custom_id")` |
| `DiscordMessage` | the whole object, JSON text |

## Sending

| | |
|---|---|
| `DiscordReply text$` | a reply to the message of this turn (`message_reference`, without pinging its author); for an interaction, `DiscordRespond text$` |
| `DiscordRespond text$[, onlyThem]` | answers the interaction: `POST /interactions/{id}/{token}/callback` type 4; flag 64 (ephemeral) when `onlyThem` is -1 |
| `DiscordUpdate text$` | answers a button press by changing its message (type 7) |
| `DiscordRegisterCommand name$, description$[, optName$, optDescription$]` | a global slash command (`POST /applications/{id}/commands`), with one text option when `optName$` is given |
| `DiscordSend channelId$, text$` | `POST /channels/{id}/messages` |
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

Each interaction is answered once (a second answer is not sent: `DiscordOk` is 0); Discord wants it within 3 seconds. A button press the loop
did not answer gets type 6 (deferred update: nothing changes) when the next turn starts.

A request that gets 429 is sent again after `retry_after` (without one, after the `Retry-After`
header when that is up to 60 seconds), up to 3 times. When an answer says
`X-RateLimit-Remaining: 0`, the next request waits until `X-RateLimit-Reset-After`
seconds have gone by (answers to interactions do not wait). Text up to
2000 characters; empty text is allowed when there are embeds.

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
| `DiscordEmbedUrl url$`, `DiscordEmbedAuthor name$`, `DiscordEmbedFooter text$` | |
| `DiscordEmbedImage url$`, `DiscordEmbedThumbnail url$` | |

## Buttons

They go with the next `DiscordSend`, `DiscordReply`, `DiscordEdit`, `DiscordRespond` or
`DiscordUpdate` (as `components`), and are gone after it, also when it was not sent.

| | |
|---|---|
| `DiscordAddButton label$, customId$[, style$]` | style `"primary"` (default), `"secondary"`, `"success"`, `"danger"`; 5 on a row |
| `DiscordAddLinkButton label$, url$` | opens a page; gives no turn |
| `DiscordButtonRow` | the next buttons go on a new row (up to 5 rows) |

## Record mode

| | |
|---|---|
| `DiscordRecord` | nothing goes to the network from now on; each request and gateway frame is kept and answered |
| `DiscordRecorded` | how many were kept (the first 512 are kept whole) |
| `DiscordRecordedMethod(n)`, `DiscordRecordedUrl(n)`, `DiscordRecordedHeaders(n)`, `DiscordRecordedBody(n)` | request n; header lines with `CHR$(10)` between. For the gateway the method is `WS` (connect; the URL), `SEND` (body: the frame) or `CLOSE` (URL: code and reason) |
| `DiscordRecordClear` | forgets them |
| `DiscordFakeReply json$[, status]` | the answer of the next request; status 0 is 200 (204 for `""`); -1 is no answer |
| `DiscordFakeGateway payload$` | what the fake gateway says next: a JSON payload, `"wait N"` (N seconds go by), `"noack"` (the next heartbeat gets no ACK) or `"close CODE reason"` |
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
sent gets a new id, and the rest answer 204.
