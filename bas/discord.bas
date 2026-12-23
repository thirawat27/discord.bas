'===============================================================================
' discord ('$IMPORT:'discord')
'===============================================================================
' Discord bots as plain BASIC statements, on the Discord gateway and REST API:
'
'   '$IMPORT:'discord'
'   DiscordToken Sys_Env("DISCORD_TOKEN")
'   DO WHILE DiscordPoll
'       IF DiscordCommand("ping") THEN DiscordReply "pong"
'       IF DiscordSlash("roll") THEN DiscordReply STR$(INT(RND * 6) + 1)
'       IF DiscordPressed("again") THEN DiscordUpdate "Pressed again"
'   LOOP
'
' DiscordPoll waits for the next message or interaction (a slash command, a
' press of a button) and gives -1; the loop runs once for every one of them.
'
' Messages and interactions come through the gateway, a WebSocket (the ws
' module of QBNex): the module identifies the bot, keeps the heartbeat going
' from the loop, and reconnects and resumes by itself. Everything the bot
' does is the REST API. DiscordPolling is the other way, without the
' gateway: it asks GET /channels/{id}/messages?after= for the watched
' channels every few seconds (no interactions then).
'
' DiscordRecord turns the network off: every request and every gateway frame
' the bot sends is kept (DiscordRecorded...), and DiscordFakeGateway,
' DiscordFakeMessage and DiscordFakeReply play Discord. Tests and demos run
' without a token and without Discord.
'
' Names that start with dc are the module's own and may change.
'===============================================================================

'$IMPORT:'http'
'$IMPORT:'json'
'$IMPORT:'ws'

CONST dcgMaxChannels = 32
CONST dcgMaxRec = 512 ' requests kept in record mode
CONST dcgMaxEmbeds = 10

' the bot
DIM SHARED dcgToken AS STRING, dcgBase AS STRING, dcgPrefix AS STRING, dcgInterval AS DOUBLE
DIM SHARED dcgStop AS LONG, dcgStarted AS LONG, dcgBotId AS STRING, dcgBotName AS STRING, dcgAppId AS STRING
DIM SHARED dcgSkipBots AS LONG, dcgMentions AS STRING, dcgLastRound AS DOUBLE, dcgEmpty AS LONG
DIM SHARED dcgPolling AS LONG

' the gateway: its address, the connection, the session, the heartbeat
DIM SHARED dcgGwUrl AS STRING, dcgGwFixed AS LONG, dcgIntents AS LONG
DIM SHARED dcgGw AS LONG, dcgGwOn AS LONG, dcgReady AS LONG, dcgResuming AS LONG
DIM SHARED dcgSession AS STRING, dcgResumeUrl AS STRING, dcgSeq AS STRING
DIM SHARED dcgHb AS DOUBLE, dcgNextHb AS DOUBLE, dcgAcked AS LONG
DIM SHARED dcgRetryAt AS DOUBLE, dcgBackoff AS DOUBLE, dcgHelloBy AS DOUBLE, dcgResumeFails AS LONG

' the watched channels: id, the newest message id seen, whether the start is known
DIM SHARED dcgChN AS LONG, dcgCh(1 TO 32) AS STRING, dcgChLast(1 TO 32) AS STRING, dcgChReady(1 TO 32) AS LONG

' the messages and interactions waiting (dcgQN of them, after the dcgQHead that
' had their turn; the room grows), and the one of this turn
DIM SHARED dcgQN AS LONG, dcgQHead AS LONG
REDIM SHARED dcgQ(1 TO 64) AS STRING, dcgQId(1 TO 64) AS STRING, dcgQKind(1 TO 64) AS STRING
DIM SHARED dcgMsg AS STRING, dcgCur AS INTEGER, dcgKind AS STRING, dcgAnswered AS LONG

' the last answer
DIM SHARED dcgOk AS LONG, dcgError AS STRING, dcgStatus AS LONG, dcgAnswer AS STRING, dcgSentId AS STRING
DIM SHARED dcgNotBefore AS DOUBLE ' the next request waits until then (rate limit)

' the embeds and buttons of the next message
DIM SHARED dcgDropped AS LONG ' an embed was one too many
DIM SHARED dcgEmN AS LONG, dcgEmTitle(1 TO 10) AS STRING, dcgEmDesc(1 TO 10) AS STRING
DIM SHARED dcgEmColor(1 TO 10) AS LONG, dcgEmUrl(1 TO 10) AS STRING, dcgEmFooter(1 TO 10) AS STRING
DIM SHARED dcgEmImage(1 TO 10) AS STRING, dcgEmThumb(1 TO 10) AS STRING, dcgEmAuthor(1 TO 10) AS STRING
DIM SHARED dcgEmFields(1 TO 10) AS STRING
DIM SHARED dcgRows AS STRING, dcgRow AS STRING, dcgRowN AS LONG

' record mode
DIM SHARED dcgRec AS LONG, dcgRecN AS LONG
DIM SHARED dcgRecMethod(1 TO 512) AS STRING, dcgRecUrl(1 TO 512) AS STRING
DIM SHARED dcgRecHead(1 TO 512) AS STRING, dcgRecBody(1 TO 512) AS STRING
DIM SHARED dcgFakeN AS LONG, dcgFake(1 TO 128) AS STRING, dcgFakeSt(1 TO 128) AS LONG
DIM SHARED dcgFakeMsgN AS LONG, dcgFakeMsg(1 TO 256) AS STRING, dcgFakeMsgCh(1 TO 256) AS STRING
DIM SHARED dcgFakeSeq AS LONG
' the fake gateway: what it says by itself, what the test gave it, its clock
DIM SHARED dcgAutoN AS LONG, dcgAuto(1 TO 32) AS STRING
DIM SHARED dcgScriptN AS LONG, dcgScript(1 TO 256) AS STRING
DIM SHARED dcgFakeNow AS DOUBLE, dcgFakeClose AS LONG, dcgFakeReason AS STRING
DIM SHARED dcgFakeS AS LONG, dcgFakeNoAck AS LONG, dcgFakeSessions AS LONG

dcgBase = "https://discord.com/api/v10"
dcgPrefix = "!"
dcgInterval = 2
dcgSkipBots = -1
dcgMentions = "users"
dcgIntents = 37377 ' GUILDS, GUILD_MESSAGES, DIRECT_MESSAGES, MESSAGE_CONTENT
dcgSeq = "null"
dcgFakeNow = 1000

'-------------------------------------------------------------------------------
' The bot
'-------------------------------------------------------------------------------

' The bot token from the Developer Portal (Bot page). Keep it out of the
' source: DiscordToken Sys_Env("DISCORD_TOKEN").
SUB DiscordToken (token AS STRING)
    dcgToken = token
END SUB

' Where the REST API is: "https://discord.com/api/v10" (the default), or a
' fake one in a test.
SUB DiscordApiBase (url AS STRING)
    dcgBase = url
    DO WHILE RIGHT$(dcgBase, 1) = "/"
        dcgBase = LEFT$(dcgBase, LEN(dcgBase) - 1)
    LOOP
END SUB

' The address of the gateway (wss://...). By default it comes from GET
' /gateway/bot; set it for a fake gateway in a test.
SUB DiscordGatewayUrl (url AS STRING)
    dcgGwUrl = url
    dcgGwFixed = (url <> "")
END SUB

' The gateway intents: what Discord sends the bot. The default 37377 is
' GUILDS (1) + GUILD_MESSAGES (512) + DIRECT_MESSAGES (4096) +
' MESSAGE_CONTENT (32768). MESSAGE_CONTENT must also be turned on in the
' Developer Portal (Bot page), or Discord closes the connection with 4014.
SUB DiscordIntents (intents AS LONG)
    dcgIntents = intents
END SUB

' Reads messages without the gateway: every DiscordInterval seconds, GET
' /channels/{id}/messages?after= for each watched channel. No slash commands
' or buttons in this way. Call it before the first DiscordPoll.
SUB DiscordPolling
    dcgPolling = -1
END SUB

' Only messages of the watched channels come to the loop (with the gateway:
' all channels the bot can see when no channel is watched). The id: Developer
' Mode on, right click the channel, Copy Channel ID. Up to 32 channels.
SUB DiscordWatch (channelId AS STRING)
    DIM i AS LONG
    FOR i = 1 TO dcgChN
        IF dcgCh(i) = channelId THEN EXIT SUB
    NEXT
    IF dcgChN >= dcgMaxChannels THEN PRINT "discord: more than"; dcgMaxChannels; "channels": SYSTEM 1
    dcgChN = dcgChN + 1
    dcgCh(dcgChN) = channelId: dcgChLast(dcgChN) = "": dcgChReady(dcgChN) = 0
END SUB

' What starts a command: "!" (the default), "?", "bot " ...
SUB DiscordPrefix (prefix AS STRING)
    dcgPrefix = prefix
END SUB

' With DiscordPolling: seconds between two looks at the channels (default 2,
' at least 0.5). Each look is one request for each watched channel.
SUB DiscordInterval (seconds AS DOUBLE)
    IF seconds < 0.5 THEN dcgInterval = 0.5 ELSE dcgInterval = seconds
END SUB

' Messages of bots and webhooks (also this bot's own) are skipped (-1, the
' default); DiscordIgnoreBots 0 reads them too.
SUB DiscordIgnoreBots (ignore AS LONG)
    dcgSkipBots = ignore
END SUB

' Which mentions in the text of sent messages may ping: words of "users",
' "roles", "everyone" ("users" is the default; "" pings nobody). @everyone in
' a text that came from a user does not ping anyone unless you allow it.
SUB DiscordAllowMentions (kinds AS STRING)
    dcgMentions = LCASE$(kinds)
END SUB

' Waits for the next message or interaction and gives -1 when it is there; 0
' once DiscordStop was called. The loop of a bot:
'   DO WHILE DiscordPoll ... LOOP
' In record mode it gives 0 when the fake gateway (or the fake channels) has
' nothing left to say.
FUNCTION DiscordPoll%
    DIM t AS DOUBLE, w AS DOUBLE, ms AS LONG
    DO
        dcKeepAlive
        IF dcNext THEN DiscordPoll% = -1: EXIT FUNCTION
        IF dcgStop THEN dcFinish: DiscordPoll% = 0: EXIT FUNCTION
        IF dcgPolling THEN
            IF dcgRec THEN
                IF dcgStarted AND (dcgFakeMsgN = 0 OR dcgEmpty >= 3) THEN DiscordPoll% = 0: EXIT FUNCTION
            ELSEIF dcgStarted THEN
                t = TIMER
                w = dcgInterval - (t - dcgLastRound)
                IF t >= dcgLastRound AND w > 0 THEN _DELAY w
            ELSE
                w = dcgRetryAt - dcNow ' the first request failed
                IF w > 0 THEN _DELAY w
            END IF
            dcRound
        ELSE
            IF dcgRec THEN
                IF dcgGwOn AND dcgReady AND dcgScriptN = 0 AND dcgAutoN = 0 THEN DiscordPoll% = 0: EXIT FUNCTION
            END IF
            dcGwStep
            IF dcgQN = 0 AND NOT dcgRec THEN
                IF dcgGwOn THEN
                    ms = 250
                    IF dcgHb > 0 THEN
                        w = (dcgNextHb - dcNow) * 1000
                        IF w < ms THEN ms = w
                    END IF
                    IF ms < 1 THEN ms = 1
                    IF Ws_Wait(dcgGw, ms) THEN ms = 0
                ELSE
                    _DELAY 0.05
                END IF
            END IF
        END IF
    LOOP
END FUNCTION

' Like DiscordPoll but never waits: -1 when a message or interaction is there
' now, else 0. With DiscordPolling it asks Discord at most once every
' DiscordInterval seconds.
FUNCTION DiscordCheck%
    DIM t AS DOUBLE
    DiscordCheck% = 0
    dcKeepAlive
    IF dcNext THEN DiscordCheck% = -1: EXIT FUNCTION
    IF dcgStop THEN dcFinish: EXIT FUNCTION
    IF dcgPolling THEN
        t = TIMER
        IF NOT dcgRec AND dcgStarted THEN
            IF t >= dcgLastRound AND t - dcgLastRound < dcgInterval THEN EXIT FUNCTION
        END IF
        IF NOT dcgRec AND NOT dcgStarted AND dcNow < dcgRetryAt THEN EXIT FUNCTION
        dcRound
    ELSE
        dcGwStep
    END IF
    IF dcNext THEN DiscordCheck% = -1
END FUNCTION

' Ends the loop: DiscordPoll gives 0 after this turn, and the gateway closes.
SUB DiscordStop
    dcgStop = -1
END SUB

' The user id of the bot (known after the first DiscordPoll).
FUNCTION DiscordBotId$
    DiscordBotId$ = dcgBotId
END FUNCTION

' The username of the bot (known after the first DiscordPoll).
FUNCTION DiscordBotName$
    DiscordBotName$ = dcgBotName
END FUNCTION

'-------------------------------------------------------------------------------
' The message or interaction of this turn
'-------------------------------------------------------------------------------

' What came: "message" (a new message) or "interaction" (a slash command or a
' press of a button).
FUNCTION DiscordKind$
    DiscordKind$ = dcgKind
END FUNCTION

' The text of the message ("" for an interaction).
FUNCTION DiscordText$
    IF dcgKind = "message" THEN DiscordText$ = dcGet("content")
END FUNCTION

' The channel it was sent in.
FUNCTION DiscordChannel$
    DiscordChannel$ = dcGet("channel_id")
END FUNCTION

' The server (guild) it was sent in ("" in a direct message, and with
' DiscordPolling).
FUNCTION DiscordGuild$
    DiscordGuild$ = dcGet("guild_id")
END FUNCTION

' The id of the message (for a button press: the message with the button).
FUNCTION DiscordMessageId$
    IF dcgKind = "interaction" THEN DiscordMessageId$ = dcGet("message.id") ELSE DiscordMessageId$ = dcGet("id")
END FUNCTION

' The user id of who sent it, or used the command or button.
FUNCTION DiscordAuthor$
    DiscordAuthor$ = dcGet(dcWho$ + ".id")
END FUNCTION

' The name shown for that user (display name, else username).
FUNCTION DiscordAuthorName$
    DIM n AS STRING
    n = dcGet(dcWho$ + ".global_name")
    IF n = "" THEN n = dcGet(dcWho$ + ".username")
    DiscordAuthorName$ = n
END FUNCTION

' The username of that user.
FUNCTION DiscordUserName$
    DiscordUserName$ = dcGet(dcWho$ + ".username")
END FUNCTION

' -1 when the message mentions the bot.
FUNCTION DiscordMentionsMe%
    DIM i AS LONG
    DiscordMentionsMe% = 0
    IF dcgCur = 0 OR dcgBotId = "" OR dcgKind <> "message" THEN EXIT FUNCTION
    FOR i = 0 TO Json_Count(dcgCur, "mentions") - 1
        IF Json_Str(dcgCur, "mentions[" + LTRIM$(STR$(i)) + "].id") = dcgBotId THEN DiscordMentionsMe% = -1: EXIT FUNCTION
    NEXT
END FUNCTION

' The URL of the first file attached to the message ("" when none).
FUNCTION DiscordAttachment$
    IF dcgKind = "message" THEN DiscordAttachment$ = dcGet("attachments[0].url")
END FUNCTION

' -1 when the message is the command name with the prefix: "!ping" or
' "!ping something"; also "@Bot ping". Letters may be in any case.
'   IF DiscordCommand("ping") THEN DiscordReply "pong"
FUNCTION DiscordCommand% (cmdName AS STRING)
    DiscordCommand% = 0
    IF cmdName <> "" AND DiscordCommandName$ = LCASE$(cmdName) THEN DiscordCommand% = -1
END FUNCTION

' The command, in lower case, without the prefix ("" when the message is not
' a command).
FUNCTION DiscordCommandName$
    DIM t AS STRING
    t = dcCommandText$
    IF t = "" THEN EXIT FUNCTION
    DiscordCommandName$ = LCASE$(dcFirstWord$(t))
END FUNCTION

' The text after the command: "!say hello there" gives "hello there".
FUNCTION DiscordArgs$
    DIM t AS STRING, p AS LONG
    t = dcCommandText$
    p = dcWordEnd(t)
    IF t = "" OR p = 0 THEN EXIT FUNCTION
    DiscordArgs$ = dcTrim$(MID$(t, p))
END FUNCTION

' -1 when this turn is the slash command /name (DiscordRegisterCommand makes
' one). Letters may be in any case.
'   IF DiscordSlash("roll") THEN DiscordReply "4"
FUNCTION DiscordSlash% (cmdName AS STRING)
    DiscordSlash% = 0
    IF dcgKind <> "interaction" OR dcGet("type") <> "2" THEN EXIT FUNCTION
    IF LCASE$(dcGet("data.name")) = LCASE$(cmdName) THEN DiscordSlash% = -1
END FUNCTION

' A value given to the slash command: DiscordOption("text") ("" when none).
FUNCTION DiscordOption$ (optName AS STRING)
    DIM i AS LONG, p AS STRING
    IF dcgKind <> "interaction" THEN EXIT FUNCTION
    FOR i = 0 TO Json_Count(dcgCur, "data.options") - 1
        p = "data.options[" + LTRIM$(STR$(i)) + "]"
        IF Json_Str(dcgCur, p + ".name") = optName THEN DiscordOption$ = Json_Str(dcgCur, p + ".value"): EXIT FUNCTION
    NEXT
END FUNCTION

' -1 when this turn is a press of a button made with DiscordAddButton with
' that customId$ ("" takes any button).
FUNCTION DiscordPressed% (customId AS STRING)
    DiscordPressed% = 0
    IF dcgKind <> "interaction" OR dcGet("type") <> "3" THEN EXIT FUNCTION
    IF customId = "" OR dcGet("data.custom_id") = customId THEN DiscordPressed% = -1
END FUNCTION

' Any field of the message or interaction by its path in the API:
' DiscordField("author.id"), DiscordField("attachments[0].filename").
FUNCTION DiscordField$ (path AS STRING)
    DiscordField$ = dcGet(path)
END FUNCTION

' The whole message (or interaction) object as JSON text.
FUNCTION DiscordMessage$
    DiscordMessage$ = dcgMsg
END FUNCTION

'-------------------------------------------------------------------------------
' Sending
'-------------------------------------------------------------------------------

' Answers the message of this turn, as a reply to it, in its channel; for an
' interaction it is DiscordRespond.
SUB DiscordReply (text AS STRING)
    DIM ref AS STRING
    IF dcgCur = 0 THEN dcDropExtras: dcFail "no message to reply to: DiscordReply works in the turn of a message": EXIT SUB
    IF dcgKind = "interaction" THEN DiscordRespond text: EXIT SUB
    ref = dcPair("message_reference", "{" + dcPair("message_id", dcStr(DiscordMessageId$)) + "," + dcPair("channel_id", dcStr(DiscordChannel$)) + "," + dcPair("fail_if_not_exists", "false") + "}")
    dcPostMessage DiscordChannel$, text, ref
END SUB

' Answers the interaction of this turn with a message; only who used it sees
' it when onlyThem is -1. Embeds and buttons made before go with it. Discord
' wants the answer within 3 seconds.
SUB DiscordRespond (text AS STRING, OPTIONAL onlyThem AS LONG = 0)
    DIM d AS STRING
    d = dcPair("content", dcStr(text)) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$
    IF onlyThem THEN d = d + "," + dcPair("flags", "64")
    dcCallback 4, d
END SUB

' Answers a button press by changing the message that has the button.
' Embeds and buttons made before replace its own.
SUB DiscordUpdate (text AS STRING)
    dcCallback 7, dcPair("content", dcStr(text)) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$
END SUB

' Sends text to a channel. Embeds and buttons made before go with it.
' DiscordSentId is the id of the new message.
SUB DiscordSend (channelId AS STRING, text AS STRING)
    dcPostMessage channelId, text, ""
END SUB

' Sends text to a user as a direct message.
SUB DiscordDM (userId AS STRING, text AS STRING)
    DIM r AS STRING, h AS INTEGER, ch AS STRING
    r = dcApi("POST", "/users/@me/channels", "{" + dcPair("recipient_id", dcStr(userId)) + "}")
    IF NOT dcgOk THEN dcDropExtras: EXIT SUB
    h = Json_Parse(r)
    IF h THEN ch = Json_Str(h, "id"): Json_Free h
    dcPostMessage ch, text, ""
END SUB

' Changes the text of a message the bot sent; embeds and buttons made before
' replace its own.
SUB DiscordEdit (channelId AS STRING, messageId AS STRING, text AS STRING)
    DIM r AS STRING
    r = dcApi("PATCH", "/channels/" + channelId + "/messages/" + messageId, "{" + dcPair("content", dcStr(text)) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + "}")
    dcTakeSent
END SUB

' Makes the slash command /name for every server of the bot (a global
' command), with one text option when optName$ is given. Commands are kept
' by Discord: make them once, not on every start.
SUB DiscordRegisterCommand (cmdName AS STRING, description AS STRING, OPTIONAL optName AS STRING = "", OPTIONAL optDescription AS STRING = "")
    DIM b AS STRING, r AS STRING, h AS INTEGER
    IF dcgAppId = "" THEN
        r = dcApi("GET", "/applications/@me", "")
        IF NOT dcgOk THEN EXIT SUB
        h = Json_Parse(r)
        IF h THEN dcgAppId = Json_Str(h, "id"): Json_Free h
    END IF
    b = "{" + dcPair("name", dcStr(LCASE$(cmdName))) + "," + dcPair("type", "1") + "," + dcPair("description", dcStr(description))
    IF optName <> "" THEN
        b = b + "," + dcPair("options", "[{" + dcPair("type", "3") + "," + dcPair("name", dcStr(LCASE$(optName))) + "," + dcPair("description", dcStr(optDescription)) + "," + dcPair("required", "false") + "}]")
    END IF
    r = dcApi("POST", "/applications/" + dcgAppId + "/commands", b + "}")
END SUB

' Deletes a message.
SUB DiscordDelete (channelId AS STRING, messageId AS STRING)
    DIM r AS STRING
    r = dcApi("DELETE", "/channels/" + channelId + "/messages/" + messageId, "")
END SUB

' Adds a reaction to the message of this turn: a Unicode emoji such as
' "👍", or a custom emoji as "name:id".
SUB DiscordReact (emoji AS STRING)
    IF dcgCur = 0 THEN dcFail "no message to react to: DiscordReact works in the turn of a message": EXIT SUB
    DiscordReactTo DiscordChannel$, DiscordMessageId$, emoji
END SUB

' Adds a reaction to any message.
SUB DiscordReactTo (channelId AS STRING, messageId AS STRING, emoji AS STRING)
    DIM r AS STRING
    r = dcApi("PUT", "/channels/" + channelId + "/messages/" + messageId + "/reactions/" + dcUrlPart$(emoji) + "/@me", "")
END SUB

' Takes the bot's reaction away.
SUB DiscordUnreact (channelId AS STRING, messageId AS STRING, emoji AS STRING)
    DIM r AS STRING
    r = dcApi("DELETE", "/channels/" + channelId + "/messages/" + messageId + "/reactions/" + dcUrlPart$(emoji) + "/@me", "")
END SUB

' Shows "Bot is typing..." in a channel for up to 10 seconds.
SUB DiscordTyping (channelId AS STRING)
    DIM r AS STRING
    r = dcApi("POST", "/channels/" + channelId + "/typing", "")
END SUB

' Posts text through a webhook URL (channel settings, Integrations,
' Webhooks); no bot token is needed. Embeds made before go with it.
' username$ and avatarUrl$ change the name and picture of this one message.
SUB DiscordWebhook (webhookUrl AS STRING, text AS STRING, OPTIONAL username AS STRING = "", OPTIONAL avatarUrl AS STRING = "")
    DIM b AS STRING, u AS STRING
    b = "{" + dcPair("content", dcStr(text))
    IF username <> "" THEN b = b + "," + dcPair("username", dcStr(username))
    IF avatarUrl <> "" THEN b = b + "," + dcPair("avatar_url", dcStr(avatarUrl))
    b = b + dcEmbedsJson$ + "," + dcMentionsJson$ + "}"
    u = webhookUrl
    IF INSTR(u, "?") THEN u = u + "&wait=true" ELSE u = u + "?wait=true"
    dcSend "POST", u, b, -1
    dcTakeSent
END SUB

' The id of the message the last DiscordSend, DiscordReply, DiscordDM,
' DiscordEdit or DiscordWebhook made.
FUNCTION DiscordSentId$
    DiscordSentId$ = dcgSentId
END FUNCTION

' Calls any REST route: DiscordCall("GET", "/channels/123", "") gives the
' answer (JSON text). DiscordOk and DiscordError tell how it went.
FUNCTION DiscordCall$ (verb AS STRING, route AS STRING, json AS STRING)
    dcSend UCASE$(verb), dcgBase + route, dcJson$(json), 0
    DiscordCall$ = dcgAnswer
END FUNCTION

' -1 when the last request worked.
FUNCTION DiscordOk%
    DiscordOk% = dcgOk
END FUNCTION

' Why the last request did not work ("" when it did).
FUNCTION DiscordError$
    DiscordError$ = dcgError
END FUNCTION

' The HTTP status of the last answer (200, 204, 403, 429, ...; -1 when none).
FUNCTION DiscordStatus&
    DiscordStatus& = dcgStatus
END FUNCTION

'-------------------------------------------------------------------------------
' Embeds (they go with the next message, then are gone)
'-------------------------------------------------------------------------------

' Starts an embed (a card under the text): a title, a text and a colour such
' as &H5865F2 (-1: none). Up to 10 embeds in one message.
' &H8000 to &HFFFF (&H00FF00 too) are negative INTEGERs in BASIC and are taken
' as the colour they look like, but &HFFFF is -1: write &HFFFF&.
SUB DiscordEmbed (title AS STRING, OPTIONAL description AS STRING = "", OPTIONAL colour AS LONG = -1)
    DIM c AS LONG
    IF dcgEmN >= dcgMaxEmbeds THEN dcgDropped = -1: dcgError = "more than 10 embeds: the rest were dropped": EXIT SUB
    c = colour
    IF c < -1 AND c >= -32768 THEN c = c AND &HFFFF&
    dcgEmN = dcgEmN + 1
    dcgEmTitle(dcgEmN) = title: dcgEmDesc(dcgEmN) = description: dcgEmColor(dcgEmN) = c
    dcgEmUrl(dcgEmN) = "": dcgEmFooter(dcgEmN) = "": dcgEmImage(dcgEmN) = ""
    dcgEmThumb(dcgEmN) = "": dcgEmAuthor(dcgEmN) = "": dcgEmFields(dcgEmN) = ""
END SUB

' A name and value in the embed; inline fields stand side by side.
SUB DiscordEmbedField (fieldName AS STRING, value AS STRING, OPTIONAL inline AS LONG = 0)
    DIM f AS STRING
    IF dcgEmN = 0 THEN DiscordEmbed ""
    f = "{" + dcPair("name", dcStr(fieldName)) + "," + dcPair("value", dcStr(value))
    IF inline THEN f = f + "," + dcPair("inline", "true")
    IF dcgEmFields(dcgEmN) <> "" THEN dcgEmFields(dcgEmN) = dcgEmFields(dcgEmN) + ","
    dcgEmFields(dcgEmN) = dcgEmFields(dcgEmN) + f + "}"
END SUB

' The title of the embed opens this web page.
SUB DiscordEmbedUrl (url AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmUrl(dcgEmN) = url
END SUB

' Small text at the bottom of the embed.
SUB DiscordEmbedFooter (text AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmFooter(dcgEmN) = text
END SUB

' A large picture in the embed (its URL).
SUB DiscordEmbedImage (url AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmImage(dcgEmN) = url
END SUB

' A small picture at the top right of the embed (its URL).
SUB DiscordEmbedThumbnail (url AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmThumb(dcgEmN) = url
END SUB

' A name above the title of the embed.
SUB DiscordEmbedAuthor (authorName AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmAuthor(dcgEmN) = authorName
END SUB

'-------------------------------------------------------------------------------
' Buttons (they go with the next message, then are gone)
'-------------------------------------------------------------------------------

' A button under the next message (DiscordSend, DiscordReply, DiscordEdit,
' DiscordRespond, DiscordUpdate); pressing it gives a turn where
' DiscordPressed(customId$) is -1. style$: "primary" (the default),
' "secondary", "success", "danger". Up to 5 on a row, 5 rows.
SUB DiscordAddButton (label AS STRING, customId AS STRING, OPTIONAL style AS STRING = "primary")
    DIM s AS STRING
    SELECT CASE LCASE$(style)
        CASE "secondary": s = "2"
        CASE "success": s = "3"
        CASE "danger": s = "4"
        CASE ELSE: s = "1"
    END SELECT
    dcAddComponent "{" + dcPair("type", "2") + "," + dcPair("style", s) + "," + dcPair("label", dcStr(label)) + "," + dcPair("custom_id", dcStr(customId)) + "}"
END SUB

' A button that opens a web page (it gives no turn).
SUB DiscordAddLinkButton (label AS STRING, url AS STRING)
    dcAddComponent "{" + dcPair("type", "2") + "," + dcPair("style", "5") + "," + dcPair("label", dcStr(label)) + "," + dcPair("url", dcStr(url)) + "}"
END SUB

' The next buttons go on a new row.
SUB DiscordButtonRow
    IF dcgRow = "" THEN EXIT SUB
    IF dcgRows <> "" THEN dcgRows = dcgRows + ","
    dcgRows = dcgRows + "{" + dcPair("type", "1") + "," + dcPair("components", "[" + dcgRow + "]") + "}"
    dcgRow = "": dcgRowN = 0
END SUB

'-------------------------------------------------------------------------------
' Record mode: no network; for tests and demos
'-------------------------------------------------------------------------------

' From now on nothing goes to the network: each request and each gateway
' frame the bot sends is kept. Requests get the next DiscordFakeReply, or an
' answer that says it worked; the gateway is played by DiscordFakeGateway.
SUB DiscordRecord
    dcgRec = -1
END SUB

' How many requests (and gateway frames) were kept.
FUNCTION DiscordRecorded&
    DiscordRecorded& = dcgRecN
END FUNCTION

' The method of kept request n (1 is the first): GET, POST, ...; for the
' gateway WS (connect), SEND (a frame) and CLOSE.
FUNCTION DiscordRecordedMethod$ (n AS LONG)
    IF n >= 1 AND n <= dcgRecN AND n <= dcgMaxRec THEN DiscordRecordedMethod$ = dcgRecMethod(n)
END FUNCTION

' The URL of kept request n (for CLOSE: the code and the reason).
FUNCTION DiscordRecordedUrl$ (n AS LONG)
    IF n >= 1 AND n <= dcgRecN AND n <= dcgMaxRec THEN DiscordRecordedUrl$ = dcgRecUrl(n)
END FUNCTION

' The header lines of kept request n, one per line (CHR$(10) between).
FUNCTION DiscordRecordedHeaders$ (n AS LONG)
    IF n >= 1 AND n <= dcgRecN AND n <= dcgMaxRec THEN DiscordRecordedHeaders$ = dcgRecHead(n)
END FUNCTION

' The body of kept request n (for SEND: the JSON of the frame).
FUNCTION DiscordRecordedBody$ (n AS LONG)
    IF n >= 1 AND n <= dcgRecN AND n <= dcgMaxRec THEN DiscordRecordedBody$ = dcgRecBody(n)
END FUNCTION

' Forgets the kept requests.
SUB DiscordRecordClear
    dcgRecN = 0
END SUB

' The answer the next request gets in record mode (JSON text, or "" for 204).
' status 0 is 200 (204 for ""); -1 is no answer at all.
SUB DiscordFakeReply (json AS STRING, OPTIONAL status AS LONG = 0)
    IF dcgFakeN >= 128 THEN EXIT SUB
    dcgFakeN = dcgFakeN + 1
    dcgFake(dcgFakeN) = dcJson$(json): dcgFakeSt(dcgFakeN) = status
END SUB

' What the fake gateway says next, once the bot is identified (record mode):
'   a JSON payload       {"op":0,"s":5,"t":"INTERACTION_CREATE","d":{...}}
'   "wait 45"            45 seconds go by (heartbeats fall due)
'   "noack"              the next heartbeat gets no ACK
'   "close 4000 reason"  the gateway closes the connection with that code
' By itself the fake gateway says Hello on connect, READY after Identify,
' RESUMED after Resume and an ACK after every heartbeat.
SUB DiscordFakeGateway (payload AS STRING)
    IF dcgScriptN >= 256 THEN EXIT SUB
    dcgScriptN = dcgScriptN + 1
    dcgScript(dcgScriptN) = dcJson$(payload)
END SUB

' A new message in a channel, as the fake gateway (or, with DiscordPolling,
' the channel) gives it in record mode.
SUB DiscordFakeMessage (channelId AS STRING, text AS STRING, OPTIONAL authorName AS STRING = "tester", OPTIONAL isBot AS LONG = 0)
    DIM m AS STRING, a AS STRING, id AS STRING
    dcgFakeSeq = dcgFakeSeq + 1
    id = dcFakeId$
    a = "{" + dcPair("id", dcStr("2" + RIGHT$("00000" + LTRIM$(STR$(dcgFakeSeq)), 5))) + "," + dcPair("username", dcStr(authorName)) + "," + dcPair("global_name", "null")
    IF isBot THEN a = a + "," + dcPair("bot", "true")
    a = a + "}"
    m = "{" + dcPair("id", dcStr(id)) + "," + dcPair("type", "0") + "," + dcPair("channel_id", dcStr(channelId)) + "," + dcPair("author", a)
    m = m + "," + dcPair("content", dcStr(text)) + "," + dcPair("mentions", "[]") + "," + dcPair("attachments", "[]") + "," + dcPair("embeds", "[]") + "}"
    DiscordFakeMessageJson m
END SUB

' A new message in record mode as a whole message object (JSON text with id
' and channel_id).
SUB DiscordFakeMessageJson (json AS STRING)
    DIM h AS INTEGER
    IF NOT dcgPolling THEN DiscordFakeGateway "@MESSAGE_CREATE " + dcJson$(json): EXIT SUB
    IF dcgFakeMsgN >= 256 THEN EXIT SUB
    h = Json_Parse(dcJson$(json))
    IF h = 0 THEN EXIT SUB
    dcgFakeMsgN = dcgFakeMsgN + 1
    dcgFakeMsg(dcgFakeMsgN) = dcJson$(json): dcgFakeMsgCh(dcgFakeMsgN) = Json_Str(h, "channel_id")
    Json_Free h
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Takes the next waiting message or interaction as the one of this turn. A
' button press that was not answered is answered first (deferred update).
FUNCTION dcNext%
    dcNext% = 0
    IF dcgCur <> 0 AND dcgKind = "interaction" AND NOT dcgAnswered THEN
        IF dcGet("type") = "3" THEN dcCallback 6, ""
    END IF
    IF dcgCur THEN Json_Free dcgCur: dcgCur = 0
    dcgMsg = "": dcgKind = "": dcgAnswered = 0
    IF dcgQN = 0 OR dcgStop THEN EXIT FUNCTION
    dcgQHead = dcgQHead + 1: dcgQN = dcgQN - 1
    dcgMsg = dcgQ(dcgQHead): dcgKind = dcgQKind(dcgQHead)
    dcgQ(dcgQHead) = ""
    IF dcgQN = 0 THEN dcgQHead = 0
    dcgCur = Json_Parse(dcgMsg)
    IF dcgCur THEN dcNext% = -1
END FUNCTION

' Puts a message or interaction in the queue.
SUB dcQueue (kind AS STRING, json AS STRING, id AS STRING)
    DIM i AS LONG, room AS LONG
    room = UBOUND(dcgQ)
    IF dcgQHead + dcgQN = room THEN
        IF dcgQHead > room \ 2 THEN ' the front half is free again
            FOR i = 1 TO dcgQN
                dcgQ(i) = dcgQ(dcgQHead + i): dcgQId(i) = dcgQId(dcgQHead + i): dcgQKind(i) = dcgQKind(dcgQHead + i)
            NEXT
            dcgQHead = 0
        ELSE
            room = room * 2
            REDIM _PRESERVE dcgQ(1 TO room) AS STRING, dcgQId(1 TO room) AS STRING, dcgQKind(1 TO room) AS STRING
        END IF
    END IF
    dcgQN = dcgQN + 1: i = dcgQHead + dcgQN
    dcgQ(i) = json: dcgQId(i) = id: dcgQKind(i) = kind
END SUB

' While messages wait for their turn the gateway is still served: without a
' heartbeat Discord drops a bot that is slower than its messages.
SUB dcKeepAlive
    IF dcgQN > 0 AND NOT dcgStop AND NOT dcgPolling AND NOT dcgRec THEN dcGwStep
END SUB

' -1 when a message of this channel may come to the loop.
FUNCTION dcWatched% (channelId AS STRING)
    DIM i AS LONG
    dcWatched% = -1
    IF dcgChN = 0 THEN EXIT FUNCTION
    FOR i = 1 TO dcgChN
        IF dcgCh(i) = channelId THEN EXIT FUNCTION
    NEXT
    dcWatched% = 0
END FUNCTION

' The user of this turn: the author of a message, or who used an interaction.
FUNCTION dcWho$
    IF dcgKind <> "interaction" THEN dcWho$ = "author": EXIT FUNCTION
    IF dcgCur <> 0 THEN
        IF Json_Has(dcgCur, "member.user") THEN dcWho$ = "member.user": EXIT FUNCTION
    END IF
    dcWho$ = "user"
END FUNCTION

' Answers the interaction of this turn: type 4 (a message), 6 (deferred
' update) or 7 (update the message); d is the inside of "data".
SUB dcCallback (kind AS LONG, d AS STRING)
    DIM b AS STRING, r AS STRING
    IF dcgKind <> "interaction" OR dcgAnswered OR dcgCur = 0 THEN
        dcgOk = 0: dcgStatus = -1
        IF dcgAnswered THEN dcgError = "this interaction was answered already" ELSE dcgError = "this turn is not an interaction"
        EXIT SUB
    END IF
    dcgAnswered = -1
    b = "{" + dcPair("type", LTRIM$(STR$(kind)))
    IF d <> "" THEN b = b + "," + dcPair("data", "{" + d + "}")
    r = dcApi("POST", "/interactions/" + dcGet("id") + "/" + dcGet("token") + "/callback", b + "}")
END SUB

' Adds a button to the row being made (a new row after 5).
SUB dcAddComponent (obj AS STRING)
    IF dcgRowN >= 5 THEN DiscordButtonRow
    IF dcgRow <> "" THEN dcgRow = dcgRow + ","
    dcgRow = dcgRow + obj: dcgRowN = dcgRowN + 1
END SUB

' ,"components":[...] of the buttons made so far ("" when none); they are
' gone after this.
FUNCTION dcComponentsJson$
    DiscordButtonRow
    IF dcgRows = "" THEN EXIT FUNCTION
    dcComponentsJson$ = "," + dcPair("components", "[" + dcgRows + "]")
    dcgRows = ""
END FUNCTION

' Seconds that only grow (the fake clock in record mode).
FUNCTION dcNow#
    STATIC last AS DOUBLE, add AS DOUBLE
    DIM t AS DOUBLE
    IF dcgRec THEN dcNow# = dcgFakeNow: EXIT FUNCTION
    t = TIMER
    IF t < last THEN add = add + 86400
    last = t
    dcNow# = t + add
END FUNCTION

' After DiscordStop: the gateway closes.
SUB dcFinish
    IF dcgGwOn THEN dcGwDrop 1000, "stop", 0
END SUB

'-------------------------------------------------------------------------------
' The gateway
'-------------------------------------------------------------------------------

' One step: connect when needed, read what came, keep the heartbeat.
SUB dcGwStep
    DIM now AS DOUBLE, f AS STRING, got AS LONG, code AS LONG, why AS STRING
    now = dcNow
    IF NOT dcgGwOn THEN
        IF now < dcgRetryAt THEN
            IF NOT dcgRec THEN EXIT SUB
            dcgFakeNow = dcgRetryAt
        END IF
        dcGwConnect
        IF NOT dcgGwOn THEN EXIT SUB
    END IF
    DO
        f = dcGwRead$(got)
        IF NOT got THEN EXIT DO
        dcGwHandle f
        IF NOT dcgGwOn THEN EXIT SUB
    LOOP
    IF dcGwClosed(code, why) THEN dcGwLost code, why: EXIT SUB
    now = dcNow
    IF dcgHb = 0 AND now >= dcgHelloBy AND NOT dcgRec THEN
        dcgError = "gateway: no Hello"
        dcGwDrop 4000, "no Hello", -1: dcGwFailed: dcGwRetry: EXIT SUB
    END IF
    IF dcgHb > 0 AND now >= dcgNextHb THEN
        IF NOT dcgAcked THEN dcGwDrop 4000, "no heartbeat ACK", -1: EXIT SUB
        dcgAcked = 0
        dcgNextHb = now + dcgHb
        dcGwSend "{" + dcPair("op", "1") + "," + dcPair("d", dcgSeq) + "}"
    END IF
END SUB

' Opens the connection: the URL from GET /gateway/bot (asked again when it
' does not work), or the resume URL of the session.
SUB dcGwConnect
    DIM r AS STRING, h AS INTEGER, url AS STRING
    dcNeedToken
    IF dcgResumeFails >= 3 THEN dcgGwUrl = ""
    IF dcgGwUrl = "" THEN
        r = dcApi("GET", "/gateway/bot", "")
        IF dcgStatus = 401 THEN PRINT "discord: the bot token was refused (" + dcgError + ")": SYSTEM 1
        IF NOT dcgOk THEN dcGwRetry: EXIT SUB
        h = Json_Parse(r)
        IF h THEN dcgGwUrl = Json_Str(h, "url"): Json_Free h
        IF dcgGwUrl = "" THEN dcGwRetry: EXIT SUB
    END IF
    url = dcgGwUrl
    IF dcgResuming AND dcgResumeUrl <> "" AND NOT dcgGwFixed THEN url = dcgResumeUrl
    DO WHILE RIGHT$(url, 1) = "/"
        url = LEFT$(url, LEN(url) - 1)
    LOOP
    url = url + "/?v=10&encoding=json"
    dcgHb = 0: dcgAcked = -1: dcgReady = 0
    IF dcgRec THEN
        dcRecord "WS", url, "", ""
        dcgFakeClose = 0: dcgAutoN = 0
        dcAuto "{" + dcPair("op", "10") + "," + dcPair("d", "{" + dcPair("heartbeat_interval", "41250") + "}") + "}"
        dcgGwOn = -1
    ELSE
        dcgGw = Ws_Connect(url, "", 15000)
        IF dcgGw = 0 THEN
            dcgError = "gateway: " + LastError
            dcGwFailed: dcGwRetry: EXIT SUB
        END IF
        dcgGwOn = -1: dcgHelloBy = dcNow + 20
    END IF
END SUB

' A connection did not come to a session. After 3 failed resumes the next try
' asks GET /gateway/bot first; when Discord answers that and the resume fails
' again, the resume URL is dead (not the network): a new session.
SUB dcGwFailed
    IF dcgGwFixed THEN EXIT SUB
    IF NOT dcgResuming THEN dcgGwUrl = "": EXIT SUB
    dcgResumeFails = dcgResumeFails + 1
    IF dcgResumeFails > 3 THEN dcgResuming = 0: dcgSession = "": dcgSeq = "null": dcgResumeFails = 0: dcgBackoff = 0
END SUB

' Tries again later: 1, 2, 4 ... 60 seconds.
SUB dcGwRetry
    IF dcgBackoff = 0 THEN dcgBackoff = 1 ELSE dcgBackoff = dcgBackoff * 2
    IF dcgBackoff > 60 THEN dcgBackoff = 60
    dcgRetryAt = dcNow + dcgBackoff
END SUB

' The next frame that came ("" and got 0 when none).
FUNCTION dcGwRead$ (got AS LONG)
    DIM f AS STRING, i AS LONG
    got = 0
    IF NOT dcgRec THEN
        f = Ws_Receive(dcgGw)
        got = Ws_Got
        dcGwRead$ = f
        EXIT FUNCTION
    END IF
    IF dcgFakeClose THEN EXIT FUNCTION
    IF dcgAutoN > 0 THEN
        f = dcgAuto(1)
        FOR i = 1 TO dcgAutoN - 1: dcgAuto(i) = dcgAuto(i + 1): NEXT
        dcgAutoN = dcgAutoN - 1
        got = -1: dcGwRead$ = f
        EXIT FUNCTION
    END IF
    IF dcgQN > 0 THEN EXIT FUNCTION ' the bot reads what came before, then the script goes on
    DO
        IF NOT dcgReady OR dcgScriptN = 0 THEN EXIT FUNCTION
        f = dcgScript(1)
        FOR i = 1 TO dcgScriptN - 1: dcgScript(i) = dcgScript(i + 1): NEXT
        dcgScriptN = dcgScriptN - 1
        IF f <> "noack" THEN EXIT DO
        dcgFakeNoAck = -1
    LOOP
    IF LEFT$(f, 5) = "wait " THEN dcgFakeNow = dcgFakeNow + VAL(MID$(f, 6)): EXIT FUNCTION
    IF LEFT$(f, 6) = "close " THEN
        f = MID$(f, 7)
        dcgFakeClose = VAL(f)
        IF INSTR(f, " ") THEN dcgFakeReason = MID$(f, INSTR(f, " ") + 1) ELSE dcgFakeReason = ""
        EXIT FUNCTION
    END IF
    IF LEFT$(f, 16) = "@MESSAGE_CREATE " THEN f = dcFakeDispatch$("MESSAGE_CREATE", MID$(f, 17))
    got = -1: dcGwRead$ = f
END FUNCTION

' -1 when the connection has ended: code and why say how.
FUNCTION dcGwClosed% (code AS LONG, why AS STRING)
    dcGwClosed% = 0
    IF dcgRec THEN
        IF dcgFakeClose THEN code = dcgFakeClose: why = dcgFakeReason: dcGwClosed% = -1
        EXIT FUNCTION
    END IF
    IF Ws_Connected(dcgGw) = 0 THEN
        code = Ws_CloseCode(dcgGw): why = Ws_CloseReason(dcgGw)
        dcGwClosed% = -1
    END IF
END FUNCTION

' The gateway closed the connection: resume, start again, or stop the program.
SUB dcGwLost (code AS LONG, why AS STRING)
    DIM msg AS STRING
    SELECT CASE code
        CASE 4004: msg = "the bot token was refused"
        CASE 4010: msg = "invalid shard"
        CASE 4011: msg = "sharding required (the bot is in too many servers for one connection)"
        CASE 4012: msg = "invalid API version"
        CASE 4013: msg = "invalid intents (DiscordIntents)"
        CASE 4014: msg = "an intent the bot may not use: turn on Message Content Intent in the Developer Portal (Bot page), or leave it out with DiscordIntents"
    END SELECT
    IF msg <> "" THEN
        dcGwDrop 1000, "", 0
        PRINT "discord: the gateway closed the connection with" + STR$(code) + " " + why + ": " + msg
        SYSTEM 1
    END IF
    IF code = 4007 OR code = 4009 THEN
        dcGwDrop 1000, "", 0
    ELSE
        dcGwDrop 4000, "", -1
        IF dcgResuming THEN dcGwFailed
    END IF
    dcGwRetry
END SUB

' Closes the connection. resume: keep the session to resume it.
SUB dcGwDrop (code AS LONG, why AS STRING, resume AS LONG)
    IF dcgRec THEN
        IF dcgFakeClose = 0 THEN dcRecord "CLOSE", LTRIM$(STR$(code)) + " " + why, "", ""
        dcgFakeClose = 0: dcgAutoN = 0
    ELSE
        IF dcgGw THEN Ws_Close dcgGw, code, why
        dcgGw = 0
    END IF
    dcgGwOn = 0: dcgReady = 0: dcgHb = 0
    dcgResuming = resume AND dcgSession <> ""
    IF NOT dcgResuming THEN dcgSession = "": dcgSeq = "null"
END SUB

' Sends a frame (kept in record mode, where the fake gateway answers it).
SUB dcGwSend (frame AS STRING)
    DIM h AS INTEGER, op AS LONG
    IF NOT dcgRec THEN Ws_Send dcgGw, frame: EXIT SUB
    dcRecord "SEND", "gateway", "", frame
    h = Json_Parse(frame)
    IF h = 0 THEN EXIT SUB
    op = Json_Num(h, "op")
    Json_Free h
    SELECT CASE op
        CASE 1
            IF dcgFakeNoAck THEN dcgFakeNoAck = 0 ELSE dcAuto "{" + dcPair("op", "11") + "}"
        CASE 2
            dcgFakeSessions = dcgFakeSessions + 1
            dcgFakeS = 1
            dcAuto "{" + dcPair("op", "0") + "," + dcPair("s", "1") + "," + dcPair("t", dcStr("READY")) + "," + dcPair("d", "{" + dcPair("v", "10") + "," + dcPair("session_id", dcStr("fake-session-" + LTRIM$(STR$(dcgFakeSessions)))) + "," + dcPair("resume_gateway_url", dcStr("wss://resume.fake.gateway")) + "," + dcPair("user", "{" + dcPair("id", dcStr("100")) + "," + dcPair("username", dcStr("testbot")) + "," + dcPair("bot", "true") + "}") + "," + dcPair("application", "{" + dcPair("id", dcStr("100")) + "}") + "," + dcPair("guilds", "[]") + "}") + "}"
        CASE 6
            dcgFakeS = dcgFakeS + 1
            dcAuto "{" + dcPair("op", "0") + "," + dcPair("s", LTRIM$(STR$(dcgFakeS))) + "," + dcPair("t", dcStr("RESUMED")) + "," + dcPair("d", "{}") + "}"
    END SELECT
END SUB

' Something the fake gateway says by itself.
SUB dcAuto (frame AS STRING)
    IF dcgAutoN < 32 THEN dcgAutoN = dcgAutoN + 1: dcgAuto(dcgAutoN) = frame
END SUB

' A dispatch of the fake gateway with the next sequence number.
FUNCTION dcFakeDispatch$ (t AS STRING, d AS STRING)
    dcgFakeS = dcgFakeS + 1
    dcFakeDispatch$ = "{" + dcPair("op", "0") + "," + dcPair("s", LTRIM$(STR$(dcgFakeS))) + "," + dcPair("t", dcStr(t)) + "," + dcPair("d", d) + "}"
END FUNCTION

' What a frame of the gateway says.
SUB dcGwHandle (frame AS STRING)
    DIM h AS INTEGER, op AS LONG, t AS STRING, s AS STRING, j AS DOUBLE, b AS STRING
    h = Json_Parse(frame)
    IF h = 0 THEN EXIT SUB
    op = Json_Num(h, "op")
    SELECT CASE op
        CASE 10 ' Hello: start the heartbeat, then Identify or Resume
            dcgHb = Json_Num(h, "d.heartbeat_interval") / 1000
            IF dcgRec THEN j = 1 ELSE j = dcRandom
            dcgNextHb = dcNow + dcgHb * j
            dcgAcked = -1
            IF dcgResuming THEN
                b = "{" + dcPair("token", dcStr(dcgToken)) + "," + dcPair("session_id", dcStr(dcgSession)) + "," + dcPair("seq", dcgSeq) + "}"
                dcGwSend "{" + dcPair("op", "6") + "," + dcPair("d", b) + "}"
            ELSE
                b = "{" + dcPair("token", dcStr(dcgToken)) + "," + dcPair("intents", LTRIM$(STR$(dcgIntents)))
                b = b + "," + dcPair("properties", "{" + dcPair("os", dcStr("qbnex")) + "," + dcPair("browser", dcStr("qbnex-discord")) + "," + dcPair("device", dcStr("qbnex-discord")) + "}") + "}"
                dcGwSend "{" + dcPair("op", "2") + "," + dcPair("d", b) + "}"
            END IF
        CASE 11 ' heartbeat ACK
            dcgAcked = -1
        CASE 1 ' a heartbeat asked for now
            dcGwSend "{" + dcPair("op", "1") + "," + dcPair("d", dcgSeq) + "}"
        CASE 7 ' reconnect and resume
            Json_Free h
            dcGwDrop 4000, "reconnect", -1
            EXIT SUB
        CASE 9 ' invalid session: d says whether it can be resumed
            IF Json_Bool(h, "d") THEN
                Json_Free h
                dcGwDrop 4000, "invalid session", -1
            ELSE
                Json_Free h
                dcGwDrop 1000, "invalid session", 0
            END IF
            dcgBackoff = 0
            IF NOT dcgRec THEN dcgRetryAt = dcNow + 1 + dcRandom * 4
            EXIT SUB
        CASE 0 ' a dispatch
            s = Json_Str(h, "s")
            IF s <> "" THEN dcgSeq = s
            IF dcgRec AND VAL(s) > dcgFakeS THEN dcgFakeS = VAL(s)
            t = Json_Str(h, "t")
            SELECT CASE t
                CASE "READY"
                    dcgSession = Json_Str(h, "d.session_id")
                    dcgResumeUrl = Json_Str(h, "d.resume_gateway_url")
                    dcgBotId = Json_Str(h, "d.user.id"): dcgBotName = Json_Str(h, "d.user.username")
                    dcgAppId = Json_Str(h, "d.application.id")
                    dcgReady = -1: dcgResuming = 0: dcgBackoff = 0: dcgResumeFails = 0: dcgStarted = -1
                CASE "RESUMED"
                    dcgReady = -1: dcgResuming = 0: dcgBackoff = 0: dcgResumeFails = 0
                CASE "MESSAGE_CREATE"
                    IF dcWatched(Json_Str(h, "d.channel_id")) THEN
                        IF NOT (dcgSkipBots AND (Json_Bool(h, "d.author.bot") OR Json_Has(h, "d.webhook_id"))) THEN
                            dcQueue "message", Json_Stringify(Json_Get(h, "d")), Json_Str(h, "d.id")
                        END IF
                    END IF
                CASE "INTERACTION_CREATE"
                    dcQueue "interaction", Json_Stringify(Json_Get(h, "d")), Json_Str(h, "d.id")
            END SELECT
    END SELECT
    Json_Free h
END SUB

' Keeps a request in record mode.
SUB dcRecord (verb AS STRING, url AS STRING, hd AS STRING, body AS STRING)
    dcgRecN = dcgRecN + 1
    IF dcgRecN <= dcgMaxRec THEN
        dcgRecMethod(dcgRecN) = verb: dcgRecUrl(dcgRecN) = url
        dcgRecHead(dcgRecN) = hd: dcgRecBody(dcgRecN) = body
    END IF
END SUB

' One look at every watched channel: the new messages go into the queue,
' oldest first.
SUB dcRound
    DIM i AS LONG, r AS STRING, h AS INTEGER, n AS LONG, k AS LONG, j AS LONG
    DIM ids(1 TO 100) AS STRING, txt(1 TO 100) AS STRING, m AS INTEGER, skip AS LONG
    DIM first AS LONG, limit AS LONG, room AS LONG, after AS STRING, id AS STRING
    first = dcgQN
    dcgLastRound = TIMER
    IF NOT dcgStarted THEN
        dcNeedToken
        r = dcApi("GET", "/users/@me", "")
        IF dcgStatus = 401 THEN PRINT "discord: the bot token was refused (" + dcgError + ")": SYSTEM 1
        IF NOT dcgOk THEN dcGwRetry: EXIT SUB
        h = Json_Parse(r)
        IF h THEN dcgBotId = Json_Str(h, "id"): dcgBotName = Json_Str(h, "username"): Json_Free h
        dcgStarted = -1
        IF dcgChN = 0 THEN PRINT "discord: no channel to read (DiscordWatch channelId$)"
    END IF
    FOR i = 1 TO dcgChN
        IF NOT dcgChReady(i) THEN
            ' where the channel is now: its newest message
            r = dcApi("GET", "/channels/" + dcgCh(i) + "/messages?limit=1", "")
            IF dcgStatus = 403 OR dcgStatus = 404 THEN PRINT "discord: channel " + dcgCh(i) + " cannot be read (" + dcgError + ")"
            IF dcgOk THEN
                h = Json_Parse(r)
                IF h THEN
                    IF Json_Count(h) > 0 THEN dcgChLast(i) = Json_Str(h, "[0].id")
                    Json_Free h
                    dcgChReady(i) = -1
                ELSE
                    dcgOk = 0: dcgError = "HTTP" + STR$(dcgStatus) + ", not JSON"
                    dcgChLast(i) = dcUnread$(r, 1)
                    IF dcgChLast(i) <> "" THEN dcgChReady(i) = -1
                END IF
            END IF
        ELSE
            limit = 100: room = 100
            DO
                after = dcgChLast(i)
                IF after = "" AND limit < 100 THEN after = "0" ' from the oldest on
                IF after = "" THEN
                    r = dcApi("GET", "/channels/" + dcgCh(i) + "/messages?limit=100", "")
                ELSE
                    r = dcApi("GET", "/channels/" + dcgCh(i) + "/messages?after=" + after + "&limit=" + LTRIM$(STR$(limit)), "")
                END IF
                IF NOT dcgOk THEN EXIT DO
                h = Json_Parse(r)
                IF h THEN
                    n = Json_Count(h)
                    IF n > 100 THEN n = 100
                    FOR k = 0 TO n - 1
                        ids(k + 1) = Json_Str(h, "[" + LTRIM$(STR$(k)) + "].id")
                        txt(k + 1) = Json_Stringify(Json_Get(h, "[" + LTRIM$(STR$(k)) + "]"))
                    NEXT
                    Json_Free h
                    ' oldest first, whatever order they came in
                    FOR k = 2 TO n
                        FOR j = k TO 2 STEP -1
                            IF dcLess(ids(j), ids(j - 1)) THEN
                                SWAP ids(j), ids(j - 1): SWAP txt(j), txt(j - 1)
                            ELSE
                                EXIT FOR
                            END IF
                        NEXT
                    NEXT
                    FOR k = 1 TO n
                        IF dcgChLast(i) = "" OR dcLess(dcgChLast(i), ids(k)) THEN
                            dcgChLast(i) = ids(k)
                            skip = 0
                            IF dcgSkipBots THEN
                                m = Json_Parse(txt(k))
                                IF m THEN
                                    IF Json_Bool(m, "author.bot") OR Json_Has(m, "webhook_id") THEN skip = -1
                                    Json_Free m
                                END IF
                            END IF
                            IF NOT skip THEN dcQueue "message", txt(k), ids(k)
                        END IF
                    NEXT
                    room = room - n
                    IF limit = 100 OR n < limit OR room <= 0 THEN EXIT DO
                    limit = limit * 2 ' the rest of the 100
                ELSE
                    ' messages that cannot be parsed (Json_Parse has room for 32767
                    ' values): ask for fewer, down to one, and step past that one
                    dcgOk = 0: dcgError = "HTTP" + STR$(dcgStatus) + ", not JSON"
                    id = dcUnread$(r, limit)
                    IF id = "" THEN EXIT DO
                    IF limit > 1 THEN
                        limit = limit \ 2
                    ELSE
                        IF NOT dcJsonRoom OR (dcgChLast(i) <> "" AND NOT dcLess(dcgChLast(i), id)) THEN EXIT DO
                        dcgChLast(i) = id
                        dcgError = "message " + id + " in channel " + dcgCh(i) + " cannot be read"
                        PRINT "discord: " + dcgError + " and is skipped"
                        room = room - 1
                        IF room <= 0 THEN EXIT DO
                        limit = 2
                    END IF
                END IF
                IF limit > room THEN limit = room
            LOOP
        END IF
    NEXT
    ' the messages of all channels in the order they were written
    first = dcgQHead + first
    FOR k = first + 1 TO dcgQHead + dcgQN
        FOR j = k TO first + 2 STEP -1
            IF dcLess(dcgQId(j), dcgQId(j - 1)) THEN
                SWAP dcgQ(j), dcgQ(j - 1): SWAP dcgQId(j), dcgQId(j - 1): SWAP dcgQKind(j), dcgQKind(j - 1)
            ELSE
                EXIT FOR
            END IF
        NEXT
    NEXT
    IF dcgQN = 0 THEN dcgEmpty = dcgEmpty + 1 ELSE dcgEmpty = 0
END SUB

' The id of the first message in an answer that Json_Parse did not take; ""
' when the text is no whole list of messages (an error page of a proxy) or
' holds more messages than the limit asked for.
FUNCTION dcUnread$ (answer AS STRING, limit AS LONG)
    DIM i AS LONG, start AS LONG, depth AS LONG, c AS LONG, rest AS STRING, id AS STRING, n AS LONG
    IF LEFT$(dcTrim$(LEFT$(answer, 100)), 1) <> "[" OR RIGHT$(dcTrim$(RIGHT$(answer, 100)), 1) <> "]" THEN EXIT FUNCTION
    FOR i = 1 TO LEN(answer)
        c = ASC(answer, i)
        SELECT CASE c
            CASE 123, 91: depth = depth + 1
            CASE 125, 93: depth = depth - 1
            CASE 44: IF depth = 1 THEN n = n + 1
            CASE 34
                start = i
                DO
                    i = i + 1
                    IF i > LEN(answer) THEN EXIT FUNCTION
                    c = ASC(answer, i)
                    IF c = 92 THEN i = i + 1
                LOOP UNTIL c = 34
                ' [{"id": is two deep (the id of the author is deeper)
                IF depth = 2 AND i - start = 3 AND id = "" THEN
                    rest = dcTrim$(MID$(answer, i + 1, 60))
                    IF MID$(answer, start, 4) = dcStr("id") AND LEFT$(rest, 1) = ":" THEN
                        rest = dcTrim$(MID$(rest, 2))
                        IF VAL(MID$(rest, 2)) > 0 THEN id = MID$(rest, 2, INSTR(2, rest, CHR$(34)) - 2)
                    END IF
                END IF
        END SELECT
    NEXT
    IF n < limit THEN dcUnread$ = id
END FUNCTION

' -1 when Json_Parse has room for 16000 values; 0 when the program itself
' holds so many that a message may not be to blame.
FUNCTION dcJsonRoom%
    DIM t AS STRING, i AS LONG, h AS INTEGER
    t = STRING$(31999, "0")
    FOR i = 2 TO 31998 STEP 2: ASC(t, i) = 44: NEXT
    h = Json_Parse("[" + t + "]")
    IF h THEN Json_Free h: dcJsonRoom% = -1 ELSE dcJsonRoom% = 0
END FUNCTION

' -1 when snowflake a is older (smaller) than b.
FUNCTION dcLess% (a AS STRING, b AS STRING)
    IF LEN(a) <> LEN(b) THEN dcLess% = (LEN(a) < LEN(b)) ELSE dcLess% = (a < b)
END FUNCTION

' The text after the prefix (or after a mention of the bot); "" when the
' message is not a command.
FUNCTION dcCommandText$
    DIM t AS STRING, m AS STRING
    t = dcTrim$(dcGet("content"))
    IF t = "" THEN EXIT FUNCTION
    IF dcgBotId <> "" THEN
        m = "<@" + dcgBotId + ">"
        IF LEFT$(t, LEN(m)) = m THEN dcCommandText$ = dcTrim$(MID$(t, LEN(m) + 1)): EXIT FUNCTION
        m = "<@!" + dcgBotId + ">"
        IF LEFT$(t, LEN(m)) = m THEN dcCommandText$ = dcTrim$(MID$(t, LEN(m) + 1)): EXIT FUNCTION
    END IF
    IF dcgPrefix = "" THEN EXIT FUNCTION
    IF LCASE$(LEFT$(t, LEN(dcgPrefix))) <> LCASE$(dcgPrefix) THEN EXIT FUNCTION
    t = MID$(t, LEN(dcgPrefix) + 1)
    IF LEFT$(t, 1) = " " AND RIGHT$(dcgPrefix, 1) <> " " THEN EXIT FUNCTION
    dcCommandText$ = dcTrim$(t)
END FUNCTION

' Sends a message to a channel: text, the embeds made, extra pairs.
SUB dcPostMessage (channelId AS STRING, text AS STRING, extra AS STRING)
    DIM b AS STRING, r AS STRING
    b = "{" + dcPair("content", dcStr(text)) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$
    IF extra <> "" THEN b = b + "," + extra
    r = dcApi("POST", "/channels/" + channelId + "/messages", b + "}")
    dcTakeSent
END SUB

' The message was not sent: what was made for it does not go with the next.
SUB dcDropExtras
    dcgEmN = 0: dcgRows = "": dcgRow = "": dcgRowN = 0: dcgSentId = "": dcgDropped = 0
END SUB

' A request that is not made, and why.
SUB dcFail (why AS STRING)
    dcgOk = 0: dcgStatus = -1: dcgAnswer = "": dcgError = why
END SUB

' A bot without a token cannot start.
SUB dcNeedToken
    IF dcgToken = "" AND NOT dcgRec THEN PRINT "discord: no bot token (DiscordToken token$)": SYSTEM 1
END SUB

SUB dcTakeSent
    DIM h AS INTEGER
    dcgSentId = ""
    IF NOT dcgOk THEN EXIT SUB
    h = Json_Parse(dcgAnswer)
    IF h THEN dcgSentId = Json_Str(h, "id"): Json_Free h
END SUB

' ,"embeds":[...] of the embeds made so far ("" when none); they are gone
' after this.
FUNCTION dcEmbedsJson$
    DIM e AS STRING, o AS STRING, i AS LONG
    IF dcgEmN = 0 THEN EXIT FUNCTION
    FOR i = 1 TO dcgEmN
        o = ""
        IF dcgEmTitle(i) <> "" THEN o = o + "," + dcPair("title", dcStr(dcgEmTitle(i)))
        IF dcgEmDesc(i) <> "" THEN o = o + "," + dcPair("description", dcStr(dcgEmDesc(i)))
        IF dcgEmUrl(i) <> "" THEN o = o + "," + dcPair("url", dcStr(dcgEmUrl(i)))
        IF dcgEmColor(i) >= 0 THEN o = o + "," + dcPair("color", LTRIM$(STR$(dcgEmColor(i))))
        IF dcgEmAuthor(i) <> "" THEN o = o + "," + dcPair("author", "{" + dcPair("name", dcStr(dcgEmAuthor(i))) + "}")
        IF dcgEmFields(i) <> "" THEN o = o + "," + dcPair("fields", "[" + dcgEmFields(i) + "]")
        IF dcgEmThumb(i) <> "" THEN o = o + "," + dcPair("thumbnail", "{" + dcPair("url", dcStr(dcgEmThumb(i))) + "}")
        IF dcgEmImage(i) <> "" THEN o = o + "," + dcPair("image", "{" + dcPair("url", dcStr(dcgEmImage(i))) + "}")
        IF dcgEmFooter(i) <> "" THEN o = o + "," + dcPair("footer", "{" + dcPair("text", dcStr(dcgEmFooter(i))) + "}")
        IF i > 1 THEN e = e + ","
        e = e + "{" + MID$(o, 2) + "}"
    NEXT
    dcgEmN = 0
    dcEmbedsJson$ = "," + dcPair("embeds", "[" + e + "]")
END FUNCTION

' "allowed_mentions":{"parse":[...]}
FUNCTION dcMentionsJson$
    DIM p AS STRING
    IF INSTR(dcgMentions, "users") THEN p = p + "," + dcStr("users")
    IF INSTR(dcgMentions, "roles") THEN p = p + "," + dcStr("roles")
    IF INSTR(dcgMentions, "everyone") THEN p = p + "," + dcStr("everyone")
    dcMentionsJson$ = dcPair("allowed_mentions", "{" + dcPair("parse", "[" + MID$(p, 2) + "]") + "}")
END FUNCTION

' A request to a route of the API with the bot token.
FUNCTION dcApi$ (verb AS STRING, route AS STRING, body AS STRING)
    IF dcgToken = "" AND NOT dcgRec THEN dcFail "no bot token (DiscordToken token$)": EXIT FUNCTION
    dcSend verb, dcgBase + route, body, 0
    dcApi$ = dcgAnswer
END FUNCTION

' One request (again after a 429, up to 3 times). noAuth: a webhook.
SUB dcSend (verb AS STRING, url AS STRING, body AS STRING, noAuth AS LONG)
    DIM hd AS STRING, tries AS LONG, h AS INTEGER, ra AS DOUBLE, lf AS STRING
    lf = CHR$(10)
    hd = "User-Agent: DiscordBot (https://github.com/thirawat27/discord.bas, 0.1.0)"
    IF NOT noAuth THEN hd = "Authorization: Bot " + dcgToken + lf + hd
    IF body <> "" THEN hd = hd + lf + "Content-Type: application/json"
    DO
        dcRaw verb, url, body, hd
        IF dcgStatus <> 429 THEN EXIT DO
        tries = tries + 1
        IF tries > 3 THEN EXIT DO
        ra = 1
        h = Json_Parse(dcgAnswer)
        IF h THEN
            ra = Json_Num(h, "retry_after"): Json_Free h
        ELSEIF NOT dcgRec THEN ' the network in front of Discord: no JSON, only a header
            ra = VAL(Http_Header("retry-after"))
            IF ra > 60 THEN EXIT DO
        END IF
        IF ra <= 0 THEN ra = 1
        dcSleep ra
    LOOP
END SUB

' One request: to the network, or kept in record mode.
SUB dcRaw (verb AS STRING, url AS STRING, body AS STRING, hd AS STRING)
    DIM h AS INTEGER, st AS LONG, remain AS STRING, w AS DOUBLE
    IF dcgRec THEN
        dcgRecN = dcgRecN + 1
        IF dcgRecN <= dcgMaxRec THEN
            dcgRecMethod(dcgRecN) = verb: dcgRecUrl(dcgRecN) = url
            dcgRecHead(dcgRecN) = hd: dcgRecBody(dcgRecN) = body
        END IF
        dcgAnswer = dcFakeAnswer$(verb, url, body, st)
        dcgStatus = st
    ELSE
        ' a bucket was empty: wait until it fills again (answers to interactions
        ' have a limit of their own and only 3 seconds)
        w = dcgNotBefore - dcNow
        IF w > 0 AND INSTR(url, "/interactions/") = 0 THEN dcSleep w
        dcgAnswer = Http_Request(verb, url, body, hd, 30000)
        dcgStatus = Http_Status
    END IF
    dcgOk = 0: dcgError = ""
    IF dcgStatus = -1 THEN
        IF dcgRec THEN dcgError = "no answer" ELSE dcgError = "no answer: " + LastError
        EXIT SUB
    END IF
    IF dcgStatus >= 200 AND dcgStatus < 300 THEN
        dcgOk = -1
    ELSE
        h = Json_Parse(dcgAnswer)
        IF h THEN dcgError = Json_Str(h, "message"): Json_Free h
        IF dcgError = "" THEN dcgError = "HTTP" + STR$(dcgStatus)
    END IF
    IF dcgDropped AND dcgEmN = 0 AND dcgStatus <> 429 THEN ' the message with too many embeds
        IF dcgOk THEN dcgError = "more than 10 embeds: the rest were dropped"
        dcgDropped = 0
    END IF
    IF NOT dcgRec AND dcgStatus <> 429 THEN ' after a 429 dcSend waits retry_after
        remain = Http_Header("x-ratelimit-remaining")
        ' (and a little more: TIMER moves in steps of 0.055 s)
        IF remain = "0" THEN dcgNotBefore = dcNow + VAL(Http_Header("x-ratelimit-reset-after")) + 0.06
    END IF
END SUB

' The answer to a request in record mode; st gets its status.
FUNCTION dcFakeAnswer$ (verb AS STRING, url AS STRING, body AS STRING, st AS LONG)
    DIM i AS LONG, k AS LONG, a AS STRING, ch AS STRING, p AS LONG, route AS STRING
    DIM h AS INTEGER, content AS STRING
    IF dcgFakeN > 0 THEN
        a = dcgFake(1): st = dcgFakeSt(1)
        FOR i = 1 TO dcgFakeN - 1: dcgFake(i) = dcgFake(i + 1): dcgFakeSt(i) = dcgFakeSt(i + 1): NEXT
        dcgFakeN = dcgFakeN - 1
        IF st = 0 THEN
            IF a = "" THEN st = 204 ELSE st = 200
        END IF
        dcFakeAnswer$ = a
        EXIT FUNCTION
    END IF
    st = 200
    route = url
    IF LEFT$(route, LEN(dcgBase)) = dcgBase THEN route = MID$(route, LEN(dcgBase) + 1)
    IF verb = "GET" AND route = "/users/@me" THEN
        dcFakeAnswer$ = "{" + dcPair("id", dcStr("100")) + "," + dcPair("username", dcStr("testbot")) + "," + dcPair("bot", "true") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "GET" AND LEFT$(route, 10) = "/channels/" AND INSTR(route, "/messages?") > 0 THEN
        ch = MID$(route, 11, INSTR(route, "/messages?") - 11)
        IF INSTR(route, "?limit=1") AND INSTR(route, "&") = 0 AND INSTR(route, "limit=100") = 0 THEN dcFakeAnswer$ = "[]": EXIT FUNCTION
        ' the fake messages of that channel, newest first as Discord gives them
        a = ""
        k = 1
        FOR i = 1 TO dcgFakeMsgN
            IF dcgFakeMsgCh(i) = ch THEN
                IF a = "" THEN a = dcgFakeMsg(i) ELSE a = dcgFakeMsg(i) + "," + a
            ELSE
                dcgFakeMsg(k) = dcgFakeMsg(i): dcgFakeMsgCh(k) = dcgFakeMsgCh(i): k = k + 1
            END IF
        NEXT
        dcgFakeMsgN = k - 1
        dcFakeAnswer$ = "[" + a + "]"
        EXIT FUNCTION
    END IF
    IF verb = "POST" AND (RIGHT$(route, 9) = "/messages" OR INSTR(url, "wait=true") > 0) THEN
        dcgFakeSeq = dcgFakeSeq + 1
        ch = ""
        p = INSTR(route, "/channels/")
        IF p THEN ch = MID$(route, p + 10, INSTR(p + 10, route, "/") - p - 10)
        h = Json_Parse(body)
        IF h THEN content = Json_Str(h, "content"): Json_Free h
        dcFakeAnswer$ = "{" + dcPair("id", dcStr(dcFakeId$)) + "," + dcPair("channel_id", dcStr(ch)) + "," + dcPair("content", dcStr(content)) + "}"
        EXIT FUNCTION
    END IF
    IF verb = "GET" AND route = "/applications/@me" THEN
        dcFakeAnswer$ = "{" + dcPair("id", dcStr("100")) + "," + dcPair("name", dcStr("testbot")) + "}"
        EXIT FUNCTION
    END IF
    IF verb = "GET" AND route = "/gateway/bot" THEN
        dcFakeAnswer$ = "{" + dcPair("url", dcStr("wss://gateway.discord.gg")) + "," + dcPair("shards", "1") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "POST" AND route = "/users/@me/channels" THEN
        dcFakeAnswer$ = "{" + dcPair("id", dcStr("300")) + "," + dcPair("type", "1") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "PATCH" THEN
        p = _INSTRREV(route, "/")
        h = Json_Parse(body)
        IF h THEN content = Json_Str(h, "content"): Json_Free h
        dcFakeAnswer$ = "{" + dcPair("id", dcStr(MID$(route, p + 1))) + "," + dcPair("content", dcStr(content)) + "}"
        EXIT FUNCTION
    END IF
    st = 204
    dcFakeAnswer$ = ""
END FUNCTION

' JSON text from the program. Text that starts with {' or [{' is JSON written
' with ' for " (\' for a ' inside a value); all other text stays as it is.
FUNCTION dcJson$ (text AS STRING)
    DIM r AS STRING, head AS STRING, i AS LONG, c AS LONG, q AS LONG
    FOR i = 1 TO LEN(text)
        c = ASC(text, i)
        IF c > 32 THEN head = head + CHR$(c)
        IF LEN(head) = 3 OR (c > 32 AND c <> 91 AND c <> 123) THEN EXIT FOR
    NEXT
    IF head <> "{'" AND head <> "[{'" THEN dcJson$ = text: EXIT FUNCTION
    FOR i = 1 TO LEN(text)
        c = ASC(text, i)
        IF c = 92 AND q <> 0 THEN
            i = i + 1
            IF MID$(text, i, 1) <> "'" THEN r = r + "\"
            r = r + MID$(text, i, 1)
        ELSEIF q = 0 AND (c = 39 OR c = 34) THEN
            q = c: r = r + CHR$(34)
        ELSEIF q <> 0 AND c = q THEN
            q = 0: r = r + CHR$(34)
        ELSE
            IF q = 39 AND c = 34 THEN r = r + "\"
            r = r + CHR$(c)
        END IF
    NEXT
    dcJson$ = r
END FUNCTION

' A snowflake for a fake message: 19 digits, growing with dcgFakeSeq.
FUNCTION dcFakeId$
    dcFakeId$ = "1300000000000" + RIGHT$("000000" + LTRIM$(STR$(dcgFakeSeq)), 6)
END FUNCTION

' A field of the message of this turn as text.
FUNCTION dcGet$ (path AS STRING)
    IF dcgCur = 0 THEN EXIT FUNCTION
    dcGet$ = Json_Str(dcgCur, path)
END FUNCTION

' text for a part of a URL path: UTF-8 bytes and signs as %XX; the : of a
' custom emoji stays.
FUNCTION dcUrlPart$ (text AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG, c AS STRING
    FOR i = 1 TO LEN(text)
        c = MID$(text, i, 1): a = ASC(c)
        IF (a >= 48 AND a <= 57) OR (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122) OR INSTR("-_.~:", c) > 0 THEN
            r = r + c
        ELSE
            r = r + "%" + RIGHT$("0" + HEX$(a), 2)
        END IF
    NEXT
    dcUrlPart$ = r
END FUNCTION

' The first word of text.
FUNCTION dcFirstWord$ (text AS STRING)
    DIM p AS LONG
    p = dcWordEnd(text)
    IF p = 0 THEN dcFirstWord$ = text ELSE dcFirstWord$ = LEFT$(text, p - 1)
END FUNCTION

' Where the first word of text ends (0 when it is all one word).
FUNCTION dcWordEnd& (text AS STRING)
    DIM i AS LONG, c AS LONG
    FOR i = 1 TO LEN(text)
        c = ASC(text, i)
        IF c = 32 OR c = 10 OR c = 13 OR c = 9 THEN dcWordEnd& = i: EXIT FUNCTION
    NEXT
    dcWordEnd& = 0
END FUNCTION

' text without spaces, tabs and line breaks at both ends.
FUNCTION dcTrim$ (text AS STRING)
    DIM a AS LONG, b AS LONG
    a = 1: b = LEN(text)
    DO WHILE a <= b
        IF INSTR(" " + CHR$(9) + CHR$(10) + CHR$(13), MID$(text, a, 1)) = 0 THEN EXIT DO
        a = a + 1
    LOOP
    DO WHILE b >= a
        IF INSTR(" " + CHR$(9) + CHR$(10) + CHR$(13), MID$(text, b, 1)) = 0 THEN EXIT DO
        b = b - 1
    LOOP
    dcTrim$ = MID$(text, a, b - a + 1)
END FUNCTION

' "name":value
FUNCTION dcPair$ (pname AS STRING, value AS STRING)
    dcPair$ = dcStr(pname) + ":" + value
END FUNCTION

' text as a JSON string, with its quotes.
FUNCTION dcStr$ (text AS STRING)
    DIM r AS STRING, i AS LONG, a AS LONG, start AS LONG
    r = CHR$(34)
    start = 1
    FOR i = 1 TO LEN(text)
        a = ASC(text, i)
        IF a < 32 OR a = 34 OR a = 92 THEN
            r = r + MID$(text, start, i - start)
            SELECT CASE a
                CASE 34: r = r + "\" + CHR$(34)
                CASE 92: r = r + "\\"
                CASE 10: r = r + "\n"
                CASE 13: r = r + "\r"
                CASE 9: r = r + "\t"
                CASE ELSE: r = r + "\u00" + RIGHT$("0" + LCASE$(HEX$(a)), 2)
            END SELECT
            start = i + 1
        END IF
    NEXT
    dcStr$ = r + MID$(text, start) + CHR$(34)
END FUNCTION

' 0 to 1 from the clock: RND would take numbers from the program's own row.
FUNCTION dcRandom#
    dcRandom# = ((TIMER(.001) * 1000#) MOD 1000) / 1000#
END FUNCTION

' Waits, except in record mode.
SUB dcSleep (seconds AS DOUBLE)
    IF NOT dcgRec THEN _DELAY seconds
END SUB
