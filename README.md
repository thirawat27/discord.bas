# discord

Discord bots for [QBNex](https://github.com/thirawat27/QBNex), as plain BASIC statements:
messages and slash commands from the gateway, prefix commands like `!ping`, replies, embeds,
buttons, menus and forms, files, polls, threads, events, moderation, direct messages and webhooks.
Written in QBNex BASIC on the Discord gateway (the native `ws` module of QBNex) and the REST API.

[ภาษาไทย](README.th.md)

```basic
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

DiscordToken Sys_Env("DISCORD_TOKEN")

DO WHILE DiscordPoll
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordCommand("say") THEN DiscordSend DiscordChannel, DiscordArgs
    IF DiscordSlash("roll") THEN DiscordReply STR$(INT(RND * 6) + 1)
    IF INSTR(LCASE$(DiscordText), "thanks") THEN DiscordReact "❤️"
LOOP
```

`DiscordPoll` waits for the next message or interaction (a slash command, a press of a button)
and the loop runs once for each of them. `DiscordCommand`, `DiscordSlash`, `DiscordPressed`,
`DiscordText`, `DiscordAuthorName` and the others say what it is. There are no callbacks, no
threads and nothing to set up.

## How it reads: the gateway

The first `DiscordPoll` asks `GET /gateway/bot` for the gateway address, opens the WebSocket
(`?v=10&encoding=json`), and identifies the bot with its token and intents. From then on the
module does what the gateway wants while your loop runs: the heartbeat (with the last sequence
number, first one after a random part of the interval), `MESSAGE_CREATE` and
`INTERACTION_CREATE` into the queue, a reconnect and resume (to `resume_gateway_url`, with the
session id and sequence) after op 7, op 9, a missing heartbeat ACK or a dropped connection, and
a new session when the old one cannot be resumed. Close codes that no reconnect can fix (4004
bad token, 4010 to 4013, 4014 an intent the bot may not use) end the program with a message
that says what to change.

- The default intents are GUILDS, GUILD_MESSAGES, DIRECT_MESSAGES and MESSAGE_CONTENT
  (`DiscordIntents 37377`). Message Content must also be turned on in the Developer Portal
  (your app, Bot page), or Discord closes the connection with 4014. Without it, use
  `DiscordIntents 4609` and slash commands: the bot then sees only messages that mention it.
- `DiscordWatch` limits messages to some channels (by default all channels the bot can see).
- Sending is always the REST API.
- One connection, no sharding: fine up to 2,500 servers. No voice audio.
- One thing at a time: while a turn of your loop runs, or a request waits for its answer, the next
  message waits. Messages are kept in memory, not on disk; what comes while the program is off is
  not read later.
- Rate limits are kept by themselves. A request waits up to 60 seconds for one; when Discord asks for
  more, it fails with `DiscordStatus` 429 and `DiscordError` says when to try again.

`DiscordPolling` is the other way, without a WebSocket: every `DiscordInterval` seconds (2 by
default) it asks `GET /channels/{id}/messages?after={last id}` for each channel given to
`DiscordWatch`. It needs no gateway, but replies come late, only watched channels are read and
there are no slash commands or buttons.

## Install

```sh
qbit install discord            # from the registry
qbit install ./discord          # or from a copy of this repository
```

`siamtext` (long Thai texts are cut between letter groups, not inside them) and `webnest` (JSON
texts and URL parts) are installed with it. The example `daily` also needs
`qbit install clockwork dataframe`.

## A bot

In the [Developer Portal](https://discord.com/developers/applications), make an application; on
its Bot page, reset the token (keep it in an environment variable, never in the source) and turn
on Message Content Intent; on OAuth2, URL Generator, tick `bot` and the permissions View
Channels, Send Messages, Read Message History and Add Reactions, and open the URL to add the bot
to your server (add `applications.commands` too for slash commands). With Developer Mode on
(User Settings, Advanced), right click a channel and Copy Channel ID for `DiscordWatch`.

## Showcase

What [`offline`](examples/offline.bas) prints. It needs no token: record mode makes up the messages and shows
what the bot would send. It also loses its connection
once and takes it up again.

```text
ann: !ping
ann: hello
bo: !roll
cy: !ping

GET https://discord.com/api/v10/gateway/bot
WS wss://gateway.discord.gg/?v=10&encoding=json
SEND gateway
    {"op":2,"d":{"token":"","intents":37377,"properties":{"os":"qbnex","browser":"qbnex-discord","device":"qbnex-discord"}}}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"pong","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000001","channel_id":"111","fail_if_not_exists":false}}
SEND gateway
    {"op":1,"d":3}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"You rolled 5.","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000003","channel_id":"111","fail_if_not_exists":false}}
WS wss://resume.fake.gateway/?v=10&encoding=json
SEND gateway
    {"op":6,"d":{"token":"","session_id":"fake-session-1","seq":4}}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"pong","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000004","channel_id":"111","fail_if_not_exists":false}}
```

## Examples

| | |
|---|---|
| [pingbot](examples/pingbot.bas) | `!ping`, `!roll`, `!say`, `!info` with an embed, and a reaction to "thanks" |
| [slash](examples/slash.bas) | the slash commands `/echo` and `/vote` with buttons, answered by pressing them |
| [club](examples/club.bas) | a form, a menu, a file sent later, `/timeout` for moderators and a welcome; without a token it plays a demo |
| [daily](examples/daily.bas) | a shop report every evening with [clockwork](https://github.com/thirawat27/clockwork) (when), [dataframe](https://github.com/thirawat27/dataframe) (the chart) and [siamtext](https://github.com/thirawat27/siamtext) (the total in words); a demo without a token |
| [offline](examples/offline.bas) | a bot against the fake gateway of record mode: no token, no network |
| [webhook](examples/webhook.bas) | one message with an embed through a webhook, without a bot |

## The loop

| | |
|---|---|
| `DO WHILE DiscordPoll` ... `LOOP` | one turn for every message or interaction; ends after `DiscordStop` |
| `DiscordCheck` | -1 when one is there now, else 0 at once: for a loop that does other things too |
| `DiscordKind` | `"message"`, `"interaction"` or `"event"` |
| `DiscordPrefix "?"` | another prefix (default `!`); `@Bot ping` works too |
| `DiscordSlash("echo")`, `DiscordOption("text")` | a slash command and the values given to it |
| `DiscordPressed("again")` | a press of a button made with `DiscordAddButton` |

Messages of bots and webhooks (also the bot's own) are skipped; `DiscordIgnoreBots 0` reads them.

## Sending

```basic
DiscordReply "pong"                                  ' a reply to this message
DiscordSend "123456789012345678", "Hello, channel"
DiscordDM DiscordAuthor, "A secret"
DiscordEdit DiscordChannel, DiscordSentId, "Changed"
DiscordDelete DiscordChannel, DiscordMessageId
DiscordReact "👍"                                    ' or "name:id" for a custom emoji
DiscordTyping DiscordChannel
DiscordWebhook webhookUrl$, "Backup done", "Backup bot"
```

Slash commands and buttons:

```basic
DiscordRegisterCommand "echo", "Says it back", "text", "What to say"   ' once; Discord keeps it
...
IF DiscordSlash("echo") THEN
    DiscordAddButton "Again", "again"
    DiscordRespond DiscordOption("text")            ' DiscordRespond text$, -1: only they see it
END IF
IF DiscordPressed("again") THEN DiscordUpdate "Pressed by " + DiscordAuthorName
```

An interaction must be answered within 3 seconds. `DiscordReply` answers it too; a button press
the loop did not answer gets a silent answer when the next turn starts.

An embed made before a message goes with it:

```basic
DiscordEmbed "Weather", "Sunny all day", &H5865F2
DiscordEmbedField "High", "33 C", -1
DiscordEmbedField "Low", "26 C", -1
DiscordEmbedFooter "updated 09:00"
DiscordReply ""
```

`@everyone`, `@here` and role mentions in text you send do not ping anyone unless
`DiscordAllowMentions "users roles everyone"` says so, so a bot that repeats what users type
cannot be used to ping the whole server. `DiscordCall(verb$, route$, json$)` calls any other route;
`DiscordOk`, `DiscordError` and `DiscordStatus` tell how the last request went.

## More than messages

Answers that take time, menus and forms:

```basic
IF DiscordSlash("report") THEN
    DiscordDefer                                    ' 15 minutes instead of 3 seconds
    DiscordAddFile "report.pdf"
    DiscordRespond "Here it is"
    DiscordFollowUp "Only you see this", -1
END IF
IF DiscordSlash("join") THEN
    DiscordModalText "name", "Your name"
    DiscordModal "signup", "Join the club"
END IF
IF DiscordModalSent("signup") THEN
    DiscordAddSelect "team", "Your team"
    DiscordSelectOption "Red", "red"
    DiscordSelectOption "Blue", "blue"
    DiscordRespond "Hello " + DiscordInput("name")
END IF
IF DiscordSelected("team") THEN DiscordUpdate "Team " + DiscordChoice
```

Commands with typed options, subcommands and suggestions (make them once):

```basic
DiscordCommandOption "who", "The member", "user", -1
DiscordCommandOption "minutes", "How long", "integer"
DiscordOptionLimits 1, 1440
DiscordCommandFor "moderate_members"                ' only moderators see it
DiscordRegisterCommand "quiet", "A break for somebody"
```

Events, members, channels and lists:

```basic
DiscordEvents "join react voice"                    ' before the first DiscordPoll
DiscordPresence "online", "watching", "the tests"
...
IF DiscordEvent("join") THEN DiscordDM DiscordAuthor, "Welcome!"
IF DiscordCommand("kick") THEN
    IF DiscordCan("kick_members") THEN DiscordKick DiscordGuild, DiscordArgs, "asked by " + DiscordUserName
END IF
IF DiscordCommand("talk") THEN DiscordThread DiscordChannel, "A talk", DiscordMessageId
FOR i = 1 TO DiscordHistory(DiscordChannel, 20)
    PRINT DiscordItem(i, "author.username"); ": "; DiscordItem(i, "content")
NEXT
```

There are also polls, forum posts, roles, invites, emoji, scheduled events, pins, bulk delete, long
texts in pieces (`DiscordReplyLong`), a cache of servers, channels and roles, and what the bot
remembers of a talk with a user (`DiscordState`, `DiscordRemember`). Discord's limits are checked
before a message goes out, and `DiscordError` says what is too long.

## Tests and demos: record mode

```basic
DiscordRecord                                 ' nothing goes to the network
DiscordFakeMessage "111", "!ping"             ' a message from the fake gateway
DiscordFakeGateway "wait 45"                  ' time goes by: heartbeats fall due
DiscordFakeGateway "close 4000 test"          ' the bot resumes
DO WHILE DiscordPoll                          ' ends when the fake gateway is done
    IF DiscordCommand("ping") THEN DiscordReply "pong"
LOOP
FOR i = 1 TO DiscordRecorded
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i); " "; DiscordRecordedBody(i)
NEXT
```

Every request is kept with its method, URL, headers and body, and every gateway frame the bot
sends (Identify, heartbeats, Resume, closes), and `DiscordFakeReply` gives the answers (errors and
429 too). `DiscordFakeGateway` takes any payload (`INTERACTION_CREATE`, op 7, op 9 ...), and `DiscordFakeSlash`,
`DiscordFakePress`, `DiscordFakeModal` and `DiscordFakeEvent` play a user.
`DiscordApiBase` and `DiscordGatewayUrl` point the bot at other servers: this package's tests
also run the bot over a real WebSocket against a fake gateway on `127.0.0.1`.

[docs/reference.md](docs/reference.md) has every statement and function.

## License

MIT
