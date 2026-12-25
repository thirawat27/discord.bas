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
' What else there is (docs/reference.md has all of it):
'   DiscordDefer, DiscordFollowUp, DiscordEditAnswer      answers that take time
'   DiscordCommandOption, DiscordSubcommand, DiscordMenu  commands of all kinds
'   DiscordAddSelect, DiscordModalText, DiscordModal      menus and forms
'   DiscordAddFile, DiscordAddPoll, DiscordSendLong       files, polls, long texts
'   DiscordHistory, DiscordMembers, DiscordItem           lists
'   DiscordThread, DiscordForumPost, DiscordMakeChannel   threads and channels
'   DiscordKick, DiscordBan, DiscordTimeout, DiscordAddRole   members
'   DiscordEvents, DiscordEvent, DiscordPresence          events and the status
'   DiscordGuildInfo, DiscordCan, DiscordCache            lookups, permissions
'   DiscordState, DiscordSetState, DiscordRemember        talks with a user
'
' Names that start with dc are the module's own and may change.
'===============================================================================

'$IMPORT:'http'
'$IMPORT:'json'
'$IMPORT:'ws'
'$IMPORT:'datetime'
'$IMPORT:'hash'
'$IMPORT:'utf8'
'$IMPORT:'siamtext_kit' ' where a Thai text may be cut
'$IMPORT:'webnest_kit' ' JSON texts and URL parts

CONST dcgMaxChannels = 32
CONST dcgMaxRec = 512 ' requests kept in record mode
CONST dcgMaxEmbeds = 10
CONST dcgMaxFiles = 10
CONST dcgMaxUpload = 26214400 ' bytes of all files of one message (25 MB)
CONST dcgMaxSubs = 100 ' subcommands of a command
CONST dcgMaxWait = 60 ' seconds a request waits for a rate limit
CONST dcgVersion = "1.0.0" ' of this module, in the User-Agent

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
DIM SHARED dcgMsg AS STRING, dcgKind AS STRING, dcgAnswered AS LONG
' what the turn is asked again and again: the type of an interaction and the name
' of its command (small letters) or its custom_id; the command of a message; the name of the talk
DIM SHARED dcgType AS LONG, dcgName AS STRING
DIM SHARED dcgCmdRead AS LONG, dcgCmd AS STRING, dcgCmdText AS STRING
DIM SHARED dcgTalk AS STRING

' the last answer
DIM SHARED dcgOk AS LONG, dcgError AS STRING, dcgStatus AS LONG, dcgAnswer AS STRING, dcgSentId AS STRING
DIM SHARED dcgNotBefore AS DOUBLE ' the next request waits until then (rate limit)
DIM SHARED dcgComing AS LONG ' bytes the next answer has, when that is known

' the embeds and buttons of the next message
DIM SHARED dcgDropped AS LONG ' an embed was one too many
DIM SHARED dcgEmN AS LONG, dcgEmTitle(1 TO 10) AS STRING, dcgEmDesc(1 TO 10) AS STRING
DIM SHARED dcgEmColor(1 TO 10) AS LONG, dcgEmUrl(1 TO 10) AS STRING, dcgEmFooter(1 TO 10) AS STRING
DIM SHARED dcgEmImage(1 TO 10) AS STRING, dcgEmThumb(1 TO 10) AS STRING, dcgEmAuthor(1 TO 10) AS STRING
DIM SHARED dcgEmFields(1 TO 10) AS STRING
DIM SHARED dcgRows AS STRING, dcgRow AS STRING, dcgRowN AS LONG

DIM SHARED dcgEmTime(1 TO 10) AS STRING, dcgEmAuthorUrl(1 TO 10) AS STRING, dcgEmAuthorIcon(1 TO 10) AS STRING, dcgEmFooterIcon(1 TO 10) AS STRING
DIM SHARED dcgEmFieldN(1 TO 10) AS LONG, dcgEmFieldLen(1 TO 10) AS LONG, dcgEmFieldBad(1 TO 10) AS STRING
DIM SHARED dcgRowsN AS LONG, dcgNoRows AS LONG ' dcgNoRows: the old buttons go away
' the menu being made (dcgSe): its options, how many may be chosen
DIM SHARED dcgSe AS STRING, dcgSeText AS LONG, dcgSeN AS LONG, dcgSeOptions AS STRING, dcgSeMin AS LONG, dcgSeMax AS LONG
' the files, poll and flags of the next message; why it cannot be sent
DIM SHARED dcgFlN AS LONG, dcgFlName(1 TO 10) AS STRING, dcgFlData(1 TO 10) AS STRING, dcgFlDesc(1 TO 10) AS STRING, dcgFlSpoiler(1 TO 10) AS LONG
DIM SHARED dcgPoll AS STRING, dcgPollEnd AS STRING, dcgPollAnswers AS STRING, dcgPollN AS LONG
DIM SHARED dcgFlags AS LONG, dcgTts AS LONG, dcgBad AS STRING
DIM SHARED dcgBodyType AS STRING, dcgReason AS STRING, dcgNewId AS STRING
' the form and the suggestions being made
DIM SHARED dcgMo AS STRING, dcgMoN AS LONG, dcgSug AS STRING, dcgSugN AS LONG

' the command being made: the option (dcgOp), the finished ones, subcommands
DIM SHARED dcgOp AS STRING, dcgOpKind AS LONG, dcgOpChoices AS STRING, dcgOpChoiceN AS LONG, dcgOpAuto AS LONG
DIM SHARED dcgOps AS STRING, dcgOpN AS LONG, dcgOpLoose AS LONG, dcgCmFor AS STRING, dcgCmBad AS STRING
DIM SHARED dcgSubN AS LONG, dcgSubName(1 TO 100) AS STRING, dcgSubDesc(1 TO 100) AS STRING, dcgSubOps(1 TO 100) AS STRING
DIM SHARED dcgSubGroup(1 TO 100) AS STRING, dcgSubGroupDesc(1 TO 100) AS STRING

' events and the status of the bot
DIM SHARED dcgEvents AS STRING, dcgEventBits AS LONG, dcgEvent AS STRING, dcgVoiceBefore AS STRING
DIM SHARED dcgPres AS STRING, dcgPresDue AS LONG, dcgPresNext AS DOUBLE

' the last list
DIM SHARED dcgLsN AS LONG
REDIM SHARED dcgLs(1 TO 64) AS STRING

' the store (servers, channels, roles, talks; see dcFind) and the last lookups
DIM SHARED dcgCache AS LONG, dcgStN AS LONG, dcgStFree AS LONG
REDIM SHARED dcgStKey(1 TO 1) AS STRING, dcgStValue(1 TO 1) AS STRING, dcgStGuild(1 TO 1) AS STRING
REDIM SHARED dcgStNext(1 TO 1) AS LONG, dcgStUntil(1 TO 1) AS DOUBLE, dcgStHead(0 TO 1) AS LONG
DIM SHARED dcgTmN AS LONG, dcgTmNext AS LONG, dcgTmKey(1 TO 64) AS STRING, dcgTmValue(1 TO 64) AS STRING, dcgTmAt(1 TO 64) AS DOUBLE

' rate limits: the bucket of each kind of route, and when an empty one fills
DIM SHARED dcgRtN AS LONG, dcgRtNext AS LONG, dcgRtKind(1 TO 64) AS STRING, dcgRtBucket(1 TO 64) AS STRING
DIM SHARED dcgBuN AS LONG, dcgBuNext AS LONG, dcgBuName(1 TO 64) AS STRING, dcgBuUntil(1 TO 64) AS DOUBLE

' record mode
DIM SHARED dcgFakeMaking AS LONG ' the request makes something: its fake answer has an id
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
    dcgPrefix = prefix: dcgCmdRead = 0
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

' What came: "message" (a new message), "interaction" (a slash command, a
' press of a button, a choice in a menu, a form) or "event" (DiscordEvents).
FUNCTION DiscordKind$
    DiscordKind$ = dcgKind
END FUNCTION

' The text of the message ("" for an interaction; the new text in the event
' "edit").
FUNCTION DiscordText$
    IF dcgKind = "message" OR (dcgKind = "event" AND dcgEvent = "MESSAGE_UPDATE") THEN DiscordText$ = dcGet("content")
END FUNCTION

' The channel it was sent in.
FUNCTION DiscordChannel$
    DiscordChannel$ = dcGet("channel_id")
    IF dcgKind = "event" THEN ' the thread or channel itself
        IF LEFT$(dcgEvent, 7) = "THREAD_" OR LEFT$(dcgEvent, 8) = "CHANNEL_" THEN
            IF dcGet("channel_id") = "" THEN DiscordChannel$ = dcGet("id")
        END IF
    END IF
END FUNCTION

' The server (guild) it was sent in ("" in a direct message, and with
' DiscordPolling).
FUNCTION DiscordGuild$
    DiscordGuild$ = dcGet("guild_id")
END FUNCTION

' The id of the message (for a button press: the message with the button).
FUNCTION DiscordMessageId$
    IF dcgKind = "event" THEN
        IF dcGet("message_id") <> "" THEN
            DiscordMessageId$ = dcGet("message_id")
        ELSEIF LEFT$(dcgEvent, 8) = "MESSAGE_" THEN
            DiscordMessageId$ = dcGet("id")
        END IF
        EXIT FUNCTION
    END IF
    IF dcgKind = "interaction" THEN DiscordMessageId$ = dcGet("message.id") ELSE DiscordMessageId$ = dcGet("id")
END FUNCTION

' The user id of who sent it, or used the command or button (in an event: who
' joined, reacted ...).
FUNCTION DiscordAuthor$
    DIM id AS STRING
    id = dcGet(dcWho$ + ".id")
    IF id = "" AND dcgKind = "event" THEN
        id = dcGet("user_id")
        IF id = "" THEN id = dcGet("owner_id")
        IF id = "" THEN id = dcGet("creator_id")
    END IF
    DiscordAuthor$ = id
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
    DIM all AS STRING, one AS STRING, p AS LONG
    DiscordMentionsMe% = 0
    IF dcgBotId = "" OR dcgKind <> "message" THEN EXIT FUNCTION
    all = dcValue$(dcgMsg, "mentions")
    DO
        one = dcNextItem$(all, p)
        IF one = "" THEN EXIT FUNCTION
    LOOP UNTIL dcField$(one, "id") = dcgBotId
    DiscordMentionsMe% = -1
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
    IF NOT dcgCmdRead THEN dcReadCommand
    IF dcgCmd <> "" THEN DiscordCommand% = (dcgCmd = LCASE$(cmdName))
END FUNCTION

' The command, in lower case, without the prefix ("" when the message is not
' a command).
FUNCTION DiscordCommandName$
    IF NOT dcgCmdRead THEN dcReadCommand
    DiscordCommandName$ = dcgCmd
END FUNCTION

' The text after the command: "!say hello there" gives "hello there".
FUNCTION DiscordArgs$
    DIM p AS LONG
    IF NOT dcgCmdRead THEN dcReadCommand
    p = dcWordEnd(dcgCmdText)
    IF p THEN DiscordArgs$ = dcTrim$(MID$(dcgCmdText, p))
END FUNCTION

' -1 when this turn is the slash command /name (DiscordRegisterCommand makes
' one). Letters may be in any case.
'   IF DiscordSlash("roll") THEN DiscordReply "4"
FUNCTION DiscordSlash% (cmdName AS STRING)
    DiscordSlash% = 0
    IF dcgType = 2 THEN DiscordSlash% = (dcgName = LCASE$(cmdName))
END FUNCTION

' A value given to the slash command, also inside a subcommand:
' DiscordOption("text") ("" when none).
FUNCTION DiscordOption$ (optName AS STRING)
    DIM p AS STRING
    p = dcOptionPath$(optName)
    IF p <> "" THEN DiscordOption$ = dcGet(p + ".value")
END FUNCTION

' -1 when this turn is a press of a button made with DiscordAddButton with
' that customId$ ("" takes any button).
FUNCTION DiscordPressed% (customId AS STRING)
    DiscordPressed% = 0
    IF dcgType = 3 THEN DiscordPressed% = (customId = "" OR dcgName = customId)
END FUNCTION

' Any field of the message or interaction by its path in the API:
' DiscordField("author.id"), DiscordField("attachments[0].filename").
FUNCTION DiscordField$ (path AS STRING)
    DiscordField$ = dcGet(path)
END FUNCTION

' The whole message (or interaction) object as JSON text.
FUNCTION DiscordMessage$
    DiscordMessage$ = dcCompact$(dcgMsg)
END FUNCTION

'-------------------------------------------------------------------------------
' Sending
'-------------------------------------------------------------------------------

' Answers the message of this turn, as a reply to it, in its channel; for an
' interaction it is DiscordRespond.
SUB DiscordReply (text AS STRING)
    IF dcgMsg = "" THEN dcDropExtras: dcFail "no message to reply to: DiscordReply works in the turn of a message": EXIT SUB
    IF dcgKind = "interaction" THEN DiscordRespond text: EXIT SUB
    IF DiscordChannel$ = "" THEN dcDropExtras: dcFail "this event has no channel to reply in": EXIT SUB
    dcPostMessage DiscordChannel$, text, dcReplyRef$
END SUB

' Answers the interaction of this turn with a message; only who used it sees
' it when onlyThem is -1. Embeds and buttons made before go with it. Discord
' wants the answer within 3 seconds; DiscordDefer gives more time.
SUB DiscordRespond (text AS STRING, OPTIONAL onlyThem AS LONG = 0)
    DIM f AS LONG
    IF dcgKind = "interaction" AND dcgAnswered = 1 THEN DiscordEditAnswer text: EXIT SUB
    IF dcgKind = "interaction" AND dcgAnswered = 2 THEN dcFollow text, onlyThem: EXIT SUB
    IF dcRefuse(-1) THEN EXIT SUB
    IF onlyThem THEN f = 64
    dcCallback 4, wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(f, -1)
END SUB

' Answers a button press by changing the message that has the button.
' Embeds and buttons made before replace its own.
SUB DiscordUpdate (text AS STRING)
    IF dcgKind = "interaction" AND dcgAnswered > 0 THEN DiscordEditAnswer text: EXIT SUB
    IF dcRefuse(-1) THEN EXIT SUB
    dcCallback 7, wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, 0)
END SUB

' Sends text to a channel. Embeds and buttons made before go with it.
' DiscordSentId is the id of the new message.
SUB DiscordSend (channelId AS STRING, text AS STRING)
    dcPostMessage channelId, text, ""
END SUB

' Sends text to a user as a direct message.
SUB DiscordDM (userId AS STRING, text AS STRING)
    DIM r AS STRING
    r = dcApi("POST", "/users/@me/channels", "{" + wnJsonField("recipient_id", userId) + "}")
    IF NOT dcgOk THEN dcDropExtras: EXIT SUB
    dcPostMessage dcField$(r, "id"), text, ""
END SUB

' Changes the text of a message the bot sent; embeds and buttons made before
' replace its own.
SUB DiscordEdit (channelId AS STRING, messageId AS STRING, text AS STRING)
    DIM r AS STRING
    IF dcRefuse(-1) THEN EXIT SUB
    r = dcApi("PATCH", "/channels/" + channelId + "/messages/" + messageId, dcPack$("{" + wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, 0) + "}"))
    dcTakeSent
END SUB

' Makes the slash command /name for every server of the bot (a global
' command), with one text option when optName$ is given, or with the options
' and subcommands made before (DiscordCommandOption, DiscordSubcommand).
' With guildId$ only that server gets it. Commands are kept by Discord: make
' them once, not on every start.
SUB DiscordRegisterCommand (cmdName AS STRING, description AS STRING, OPTIONAL optName AS STRING = "", OPTIONAL optDescription AS STRING = "", OPTIONAL guildId AS STRING = "")
    DIM b AS STRING, r AS STRING, more AS STRING, why AS STRING
    more = dcTakeCommand$(why)
    IF why = "" AND optName <> "" AND INSTR(more, wnJsonText("options") + ":") > 0 THEN why = "options come from DiscordCommandOption or from optName$, not both"
    IF why <> "" THEN dcFail why: EXIT SUB
    IF NOT dcNeedApp THEN EXIT SUB
    b = "{" + wnJsonField("name", LCASE$(cmdName)) + "," + wnJsonPair("type", "1") + "," + wnJsonField("description", description)
    IF optName <> "" THEN
        b = b + "," + wnJsonPair("options", "[{" + wnJsonPair("type", "3") + "," + wnJsonField("name", LCASE$(optName)) + "," + wnJsonField("description", optDescription) + "," + wnJsonPair("required", "false") + "}]")
    END IF
    r = dcApi("POST", dcCommandRoute$(guildId), b + more + "}")
END SUB

' Deletes a message.
SUB DiscordDelete (channelId AS STRING, messageId AS STRING)
    DIM r AS STRING
    r = dcApi("DELETE", "/channels/" + channelId + "/messages/" + messageId, "")
END SUB

' Adds a reaction to the message of this turn: a Unicode emoji such as
' "👍", or a custom emoji as "name:id".
SUB DiscordReact (emoji AS STRING)
    IF dcgMsg = "" OR DiscordMessageId$ = "" THEN dcFail "no message to react to: DiscordReact works in the turn of a message": EXIT SUB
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
' Webhooks); no bot token is needed. Embeds, files and a poll made before
' go with it.
' username$ and avatarUrl$ change the name and picture of this one message.
SUB DiscordWebhook (webhookUrl AS STRING, text AS STRING, OPTIONAL username AS STRING = "", OPTIONAL avatarUrl AS STRING = "")
    DIM b AS STRING, u AS STRING
    IF dcRefuse(0) THEN EXIT SUB
    b = "{" + wnJsonField("content", text)
    IF username <> "" THEN b = b + "," + wnJsonField("username", username)
    IF avatarUrl <> "" THEN b = b + "," + wnJsonField("avatar_url", avatarUrl)
    b = dcPack$(b + dcEmbedsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, -1) + "}")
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
    DIM k AS LONG
    dcSend UCASE$(verb), dcgBase + route, dcJson$(json), 0
    IF dcgOk AND dcgKind = "interaction" AND dcgAnswered = 0 THEN ' the program answered by itself
        IF INSTR(route, "/interactions/" + dcGet("id") + "/") > 0 THEN
            k = VAL(dcField$(dcJson$(json), "type"))
            IF k = 5 THEN dcgAnswered = 1 ELSE IF k = 6 THEN dcgAnswered = 2 ELSE dcgAnswered = -1
        END IF
    END IF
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
' Files, polls and other parts of the next message
'-------------------------------------------------------------------------------

' A file that goes with the next message (DiscordSend, DiscordReply,
' DiscordEdit, DiscordWebhook ...). description$ is the text for people who
' cannot see it; spoiler -1 blurs it until it is clicked. Up to 10 files, 25
' MB together. A picture can stand in an embed: DiscordEmbedImage
' "attachment://chart.png".
SUB DiscordAddFile (path AS STRING, OPTIONAL description AS STRING = "", OPTIONAL spoiler AS LONG = 0)
    DIM bytes AS STRING, i AS LONG, p AS LONG
    IF NOT dcReadFile(path, dcgMaxUpload, bytes) THEN dcBadPart dcgError: EXIT SUB
    FOR i = 1 TO LEN(path)
        IF INSTR("/\:", MID$(path, i, 1)) THEN p = i
    NEXT
    DiscordAddFileData MID$(path, p + 1), bytes, description, spoiler
END SUB

' A file made by the program: its name and what is in it.
SUB DiscordAddFileData (filename AS STRING, bytes AS STRING, OPTIONAL description AS STRING = "", OPTIONAL spoiler AS LONG = 0)
    DIM i AS LONG, n AS STRING, total AS LONG
    IF dcgFlN >= dcgMaxFiles THEN dcBadPart "more than 10 files in one message": EXIT SUB
    total = LEN(bytes)
    FOR i = 1 TO dcgFlN: total = total + LEN(dcgFlData(i)): NEXT
    IF total > dcgMaxUpload THEN dcBadPart "the files are larger than 25 MB": EXIT SUB
    IF Utf8_Len(description) > 1024 THEN dcBadPart "the description of a file is longer than 1024 characters": EXIT SUB
    n = filename
    FOR i = 1 TO LEN(n) ' the name goes into a header line
        IF ASC(n, i) < 32 OR INSTR(CHR$(34) + "/\:", MID$(n, i, 1)) > 0 THEN MID$(n, i, 1) = "_"
    NEXT
    IF n = "" THEN n = "file"
    dcgFlN = dcgFlN + 1
    dcgFlName(dcgFlN) = n: dcgFlData(dcgFlN) = bytes: dcgFlDesc(dcgFlN) = description: dcgFlSpoiler(dcgFlN) = spoiler
END SUB

' How the next message goes out: words of "silent" (no push notification),
' "nolinks" (no previews of links) and "tts" (read aloud).
SUB DiscordMessageFlags (kinds AS STRING)
    DIM rest AS STRING, w AS STRING
    dcgFlags = 0: dcgTts = 0
    rest = LCASE$(kinds)
    DO
        w = dcNextWord$(rest)
        SELECT CASE w
            CASE "": EXIT DO
            CASE "silent": dcgFlags = dcgFlags OR 4096
            CASE "nolinks": dcgFlags = dcgFlags OR 4
            CASE "tts": dcgTts = -1
            CASE ELSE: dcBadPart "no message flag called " + w + " (silent, nolinks, tts)"
        END SELECT
    LOOP
END SUB

' A poll in the next message: the question (up to 300 characters), how many
' hours it is open (1 to 768) and whether more than one answer may be
' chosen. Then DiscordPollAnswer for each answer.
SUB DiscordAddPoll (question AS STRING, OPTIONAL hours AS LONG = 24, OPTIONAL several AS LONG = 0)
    dcgPollN = 0: dcgPollAnswers = ""
    IF question = "" OR Utf8_Len(question) > 300 THEN dcBadPart "the question of a poll has 1 to 300 characters"
    IF hours < 1 OR hours > 768 THEN dcBadPart "a poll is open for 1 to 768 hours"
    dcgPoll = wnJsonPair("question", "{" + wnJsonField("text", question) + "}")
    dcgPollEnd = wnJsonPair("duration", dcNum$(hours)) + "," + wnJsonPair("allow_multiselect", dcBool$(several))
END SUB

' One answer of the poll (up to 55 characters, up to 10 answers), with an
' emoji in front when emoji$ is given.
SUB DiscordPollAnswer (text AS STRING, OPTIONAL emoji AS STRING = "")
    DIM m AS STRING
    IF dcgPoll = "" THEN dcBadPart "DiscordPollAnswer comes after DiscordAddPoll": EXIT SUB
    IF dcgPollN >= 10 THEN dcBadPart "more than 10 answers in a poll": EXIT SUB
    IF text = "" OR Utf8_Len(text) > 55 THEN dcBadPart "an answer of a poll has 1 to 55 characters"
    m = wnJsonField("text", text)
    IF emoji <> "" THEN m = m + "," + wnJsonPair("emoji", dcPollEmoji$(emoji))
    IF dcgPollN > 0 THEN dcgPollAnswers = dcgPollAnswers + ","
    dcgPollAnswers = dcgPollAnswers + "{" + wnJsonPair("poll_media", "{" + m + "}") + "}"
    dcgPollN = dcgPollN + 1
END SUB

' Ends a poll of the bot now.
SUB DiscordEndPoll (channelId AS STRING, messageId AS STRING)
    dcDo "POST", "/channels/" + dcId$(channelId) + "/polls/" + dcId$(messageId) + "/expire", ""
END SUB

' How many votes an answer of a poll has (1 is the first answer).
FUNCTION DiscordPollVotes& (channelId AS STRING, messageId AS STRING, answer AS LONG)
    DIM r AS STRING, one AS STRING, p AS LONG
    r = dcApi("GET", "/channels/" + dcId$(channelId) + "/messages/" + dcId$(messageId), "")
    IF NOT dcgOk THEN EXIT FUNCTION
    r = dcValue$(r, "poll.results.answer_counts")
    DO
        one = dcNextItem$(r, p)
        IF one = "" THEN EXIT FUNCTION
    LOOP UNTIL dcMember$(one, "id") = dcNum$(answer)
    DiscordPollVotes& = dcBits(dcMember$(one, "count"))
END FUNCTION

'-------------------------------------------------------------------------------
' Long texts, forwarding, pins, history
'-------------------------------------------------------------------------------

' Sends a text of any length: one message for every 2000 characters, cut at
' the end of a line or between words. What was made for the message (embeds,
' buttons, files) goes with the last one.
SUB DiscordSendLong (channelId AS STRING, text AS STRING)
    dcSendParts channelId, text, "", 0, 0
END SUB

' The same as an answer to the message or interaction of this turn.
SUB DiscordReplyLong (text AS STRING, OPTIONAL onlyThem AS LONG = 0)
    IF dcgMsg = "" THEN DiscordReply text: EXIT SUB
    dcSendParts DiscordChannel$, text, dcReplyRef$, (dcgKind = "interaction"), onlyThem
END SUB

' Piece n (1 is the first) of a text cut into pieces of at most limit
' characters; "" after the last. An emoji counts as 2 characters, and Thai
' letters, vowels and tone marks that belong together stay in one piece.
FUNCTION DiscordPart$ (text AS STRING, n AS LONG, OPTIONAL limit AS LONG = 2000)
    STATIC lastText AS STRING, lastLimit AS LONG, k AS LONG, at AS LONG
    DIM piece AS STRING
    ' asked for one after the other, the next piece starts where the last one ended
    IF n <= k OR limit <> lastLimit OR text <> lastText THEN lastText = text: lastLimit = limit: k = 0: at = 1
    DO WHILE k < n
        piece = dcPiece$(text, at, limit): k = k + 1
        IF piece = "" THEN lastText = "": lastLimit = 0: EXIT FUNCTION
    LOOP
    DiscordPart$ = piece
END FUNCTION

' Forwards a message to another channel.
SUB DiscordForward (channelId AS STRING, fromChannelId AS STRING, messageId AS STRING)
    DIM r AS STRING
    r = dcApi("POST", "/channels/" + dcId$(channelId) + "/messages", "{" + wnJsonPair("message_reference", "{" + wnJsonPair("type", "1") + "," + wnJsonField("message_id", messageId) + "," + wnJsonField("channel_id", fromChannelId) + "}") + "}")
    dcTakeSent
END SUB

' Publishes a message of an announcement channel to the channels that follow it.
SUB DiscordPublish (channelId AS STRING, messageId AS STRING)
    dcDo "POST", "/channels/" + dcId$(channelId) + "/messages/" + dcId$(messageId) + "/crosspost", ""
END SUB

' Pins a message in its channel; DiscordUnpin takes the pin away.
SUB DiscordPin (channelId AS STRING, messageId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "PUT", "/channels/" + dcId$(channelId) + "/messages/pins/" + dcId$(messageId), reason
END SUB

SUB DiscordUnpin (channelId AS STRING, messageId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/channels/" + dcId$(channelId) + "/messages/pins/" + dcId$(messageId), reason
END SUB

' Deletes many messages at once: their ids with spaces or commas between.
' Discord takes only messages of the last 14 days here.
SUB DiscordBulkDelete (channelId AS STRING, messageIds AS STRING, OPTIONAL reason AS STRING = "")
    DIM rest AS STRING, w AS STRING, list AS STRING, n AS LONG, one AS STRING, r AS STRING
    rest = messageIds
    dcFail "no message to delete"
    DO
        w = dcNextWord$(rest)
        IF w <> "" THEN
            IF INSTR("," + list + ",", "," + wnJsonText(w) + ",") = 0 THEN ' an id twice is refused
                IF n > 0 THEN list = list + ","
                list = list + wnJsonText(w): n = n + 1: one = w
            END IF
        END IF
        IF n = 100 OR (w = "" AND n > 0) THEN
            IF n = 1 THEN
                dcDo "DELETE", "/channels/" + dcId$(channelId) + "/messages/" + dcId$(one), reason
            ELSE
                dcgReason = reason
                r = dcApi("POST", "/channels/" + dcId$(channelId) + "/messages/bulk-delete", "{" + wnJsonPair("messages", "[" + list + "]") + "}")
            END IF
            IF NOT dcgOk THEN EXIT SUB
            n = 0: list = ""
        END IF
    LOOP UNTIL w = ""
END SUB

' Deletes the newest messages of a channel (up to howMany, not older than 14
' days) and gives how many it deleted. The list of DiscordItem changes.
FUNCTION DiscordPurge& (channelId AS STRING, howMany AS LONG, OPTIONAL reason AS STRING = "")
    DIM n AS LONG, i AS LONG, ids AS STRING, k AS LONG, id AS STRING, oldest AS DOUBLE
    n = DiscordHistory(channelId, howMany)
    IF NOT dcgOk THEN EXIT FUNCTION
    oldest = dcUtc - 14 * 86400000# + 60000
    FOR i = 1 TO n
        id = DiscordItem$(i, "id")
        IF DiscordIdTime(id) > oldest THEN ids = ids + id + " ": k = k + 1
    NEXT
    IF k = 0 THEN EXIT FUNCTION
    DiscordBulkDelete channelId, ids, reason
    IF dcgOk THEN DiscordPurge& = k
END FUNCTION

' When something was made, from its id: milliseconds since 1970 (UTC), the
' number the datetime module of QBNex takes.
FUNCTION DiscordIdTime# (id AS STRING)
    DiscordIdTime# = _SHR(dcBits(id), 22) + 1420070400000&&
END FUNCTION

' Takes reactions off a message: all of them, or all with one emoji.
SUB DiscordClearReactions (channelId AS STRING, messageId AS STRING, OPTIONAL emoji AS STRING = "")
    DIM r AS STRING
    r = "/channels/" + dcId$(channelId) + "/messages/" + dcId$(messageId) + "/reactions"
    IF emoji <> "" THEN r = r + "/" + dcUrlPart$(emoji)
    dcDo "DELETE", r, ""
END SUB

' Takes the reaction of one user away.
SUB DiscordRemoveReaction (channelId AS STRING, messageId AS STRING, emoji AS STRING, userId AS STRING)
    dcDo "DELETE", "/channels/" + dcId$(channelId) + "/messages/" + dcId$(messageId) + "/reactions/" + dcUrlPart$(emoji) + "/" + dcId$(userId), ""
END SUB

' How many files the message of this turn has.
FUNCTION DiscordAttachments&
    IF dcgKind <> "interaction" THEN DiscordAttachments& = dcCount(dcValue$(dcgMsg, "attachments"))
END FUNCTION

' Saves file n of the message of this turn (1 is the first) as path$. The
' name is yours to choose: a name from Discord does not belong in a path.
SUB DiscordSaveAttachment (path AS STRING, OPTIONAL n AS LONG = 1)
    DIM u AS STRING, f AS LONG, p AS LONG, e AS LONG
    IF n >= 1 AND dcgKind <> "interaction" THEN u = dcGet("attachments[" + dcNum$(n - 1) + "].url")
    IF u = "" THEN dcFail "this message has no file" + STR$(n): EXIT SUB
    IF path = "" THEN dcFail "no name for the file": EXIT SUB
    FOR p = LEN(path) TO 1 STEP -1
        IF INSTR("/\", MID$(path, p, 1)) THEN EXIT FOR
    NEXT
    IF p > 1 THEN
        IF NOT _DIREXISTS(LEFT$(path, p)) THEN dcFail "no such folder: " + LEFT$(path, p): EXIT SUB
    END IF
    dcgComing = VAL(LEFT$(dcGet("attachments[" + dcNum$(n - 1) + "].size"), 9))
    dcSend "GET", u, "", -1
    dcgComing = 0
    IF NOT dcgOk THEN EXIT SUB
    TRY
        f = FREEFILE
        OPEN path FOR OUTPUT AS #f: CLOSE #f
        OPEN path FOR BINARY AS #f
        PUT #f, , dcgAnswer
        CLOSE #f
    CATCH e
        CLOSE #f
        dcFail "cannot write " + path
    END TRY
END SUB

'-------------------------------------------------------------------------------
' Lists: history, pins, members, roles ... read with DiscordItem
'-------------------------------------------------------------------------------

' The newest messages of a channel, newest first; gives how many came. Read
' them with DiscordItem(i, "content"), DiscordItem(i, "author.username") ...
' beforeId$: only messages older than that one.
FUNCTION DiscordHistory& (channelId AS STRING, OPTIONAL howMany AS LONG = 50, OPTIONAL beforeId AS STRING = "")
    DiscordHistory& = dcPages&("/channels/" + dcId$(channelId) + "/messages", "before", beforeId, 100, howMany)
END FUNCTION

' The pinned messages of a channel (up to 50, the last pinned first).
FUNCTION DiscordPins& (channelId AS STRING)
    DIM r AS STRING, i AS LONG
    r = dcApi("GET", "/channels/" + dcId$(channelId) + "/messages/pins", "")
    dcNewList
    IF NOT dcgOk THEN EXIT FUNCTION
    r = dcMember$(r, "items")
    IF NOT dcIsList(r) THEN EXIT FUNCTION
    dcAddItems r
    FOR i = 1 TO dcgLsN: dcgLs(i) = dcMember$(dcgLs(i), "message"): NEXT
    DiscordPins& = dcgLsN
END FUNCTION

' The users who reacted with an emoji.
FUNCTION DiscordReactionUsers& (channelId AS STRING, messageId AS STRING, emoji AS STRING, OPTIONAL howMany AS LONG = 100)
    DiscordReactionUsers& = dcPages&("/channels/" + dcId$(channelId) + "/messages/" + dcId$(messageId) + "/reactions/" + dcUrlPart$(emoji), "after", "", 100, howMany)
END FUNCTION

' The servers of the bot: DiscordItem(i, "name"), "id" ...
FUNCTION DiscordGuilds& (OPTIONAL howMany AS LONG = 200)
    DiscordGuilds& = dcPages&("/users/@me/guilds", "after", "", 200, howMany)
END FUNCTION

' The channels of a server (no threads): "id", "name", "type" (0 text, 2
' voice, 4 category, 5 announcements, 13 stage, 15 forum), "parent_id" ...
FUNCTION DiscordChannels& (guildId AS STRING)
    DiscordChannels& = dcList&("/guilds/" + dcId$(guildId) + "/channels", "")
END FUNCTION

' The threads of a server that are not archived.
FUNCTION DiscordThreads& (guildId AS STRING)
    DiscordThreads& = dcList&("/guilds/" + dcId$(guildId) + "/threads/active", "threads")
END FUNCTION

' The roles of a server: "id", "name", "position", "permissions" ...
FUNCTION DiscordRoles& (guildId AS STRING)
    DiscordRoles& = dcList&("/guilds/" + dcId$(guildId) + "/roles", "")
END FUNCTION

' Members of a server: "user.id", "user.username", "nick", "roles[0]" ... The
' Server Members Intent must be on in the Developer Portal (Bot page).
FUNCTION DiscordMembers& (guildId AS STRING, OPTIONAL howMany AS LONG = 1000)
    DiscordMembers& = dcPages&("/guilds/" + dcId$(guildId) + "/members", "after", "", 1000, howMany)
END FUNCTION

' Members whose username or nickname starts with text$.
FUNCTION DiscordFindMembers& (guildId AS STRING, text AS STRING, OPTIONAL howMany AS LONG = 25)
    DIM n AS LONG
    n = howMany
    IF n < 1 THEN n = 1
    IF n > 1000 THEN n = 1000
    DiscordFindMembers& = dcList&("/guilds/" + dcId$(guildId) + "/members/search?query=" + dcUrlPart$(text) + "&limit=" + dcNum$(n), "")
END FUNCTION

' The bans of a server: "user.id", "user.username", "reason".
FUNCTION DiscordBans& (guildId AS STRING, OPTIONAL howMany AS LONG = 1000)
    DiscordBans& = dcPages&("/guilds/" + dcId$(guildId) + "/bans", "after", "", 1000, howMany)
END FUNCTION

' The invites of a server: "code", "uses", "inviter.username", "channel.name" ...
FUNCTION DiscordInvites& (guildId AS STRING)
    DiscordInvites& = dcList&("/guilds/" + dcId$(guildId) + "/invites", "")
END FUNCTION

' The custom emoji of a server ("": those of the bot itself): "id", "name",
' "animated".
FUNCTION DiscordEmojis& (guildId AS STRING)
    IF guildId <> "" THEN DiscordEmojis& = dcList&("/guilds/" + dcId$(guildId) + "/emojis", ""): EXIT FUNCTION
    IF dcNeedApp THEN DiscordEmojis& = dcList&("/applications/" + dcgAppId + "/emojis", "items")
END FUNCTION

' The scheduled events of a server: "id", "name", "scheduled_start_time",
' "status" (1 scheduled, 2 active, 3 completed, 4 canceled), "user_count" ...
FUNCTION DiscordScheduledEvents& (guildId AS STRING)
    DiscordScheduledEvents& = dcList&("/guilds/" + dcId$(guildId) + "/scheduled-events?with_user_count=true", "")
END FUNCTION

' The commands of the bot (of one server when guildId$ is given): "id",
' "name", "description" ...
FUNCTION DiscordCommands& (OPTIONAL guildId AS STRING = "")
    IF dcNeedApp THEN DiscordCommands& = dcList&(dcCommandRoute$(guildId), "") ELSE dcNewList
END FUNCTION

' Any list: the answer of a GET route that is a JSON array. list$ is the name
' of the array when it stands inside an object.
FUNCTION DiscordList& (route AS STRING, OPTIONAL list AS STRING = "")
    DiscordList& = dcList&(route, list)
END FUNCTION

' A field of thing i (1 is the first) of the last list by its path; path$ ""
' gives the whole thing as JSON.
FUNCTION DiscordItem$ (i AS LONG, path AS STRING)
    IF i >= 1 AND i <= dcgLsN THEN DiscordItem$ = dcField$(dcgLs(i), path)
END FUNCTION

' How many things the last list has.
FUNCTION DiscordItems&
    DiscordItems& = dcgLsN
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
    dcgEmTime(dcgEmN) = "": dcgEmAuthorUrl(dcgEmN) = "": dcgEmAuthorIcon(dcgEmN) = "": dcgEmFooterIcon(dcgEmN) = ""
    dcgEmFieldN(dcgEmN) = 0: dcgEmFieldLen(dcgEmN) = 0: dcgEmFieldBad(dcgEmN) = ""
END SUB

' A name and value in the embed (up to 25); inline fields stand side by side.
SUB DiscordEmbedField (fieldName AS STRING, value AS STRING, OPTIONAL inline AS LONG = 0)
    DIM f AS STRING, n AS LONG, v AS LONG
    IF dcgEmN = 0 THEN DiscordEmbed ""
    f = "{" + wnJsonField("name", fieldName) + "," + wnJsonField("value", value)
    IF inline THEN f = f + "," + wnJsonPair("inline", "true")
    IF dcgEmFields(dcgEmN) <> "" THEN dcgEmFields(dcgEmN) = dcgEmFields(dcgEmN) + ","
    dcgEmFields(dcgEmN) = dcgEmFields(dcgEmN) + f + "}"
    dcgEmFieldN(dcgEmN) = dcgEmFieldN(dcgEmN) + 1
    n = Utf8_Len(dcTrim$(fieldName)): v = Utf8_Len(dcTrim$(value))
    dcgEmFieldLen(dcgEmN) = dcgEmFieldLen(dcgEmN) + n + v
    IF n > 256 THEN dcgEmFieldBad(dcgEmN) = "the name of an embed field is longer than 256 characters"
    IF v > 1024 THEN dcgEmFieldBad(dcgEmN) = "the value of an embed field is longer than 1024 characters"
END SUB

' The title of the embed opens this web page.
SUB DiscordEmbedUrl (url AS STRING)
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmUrl(dcgEmN) = url
END SUB

' Small text at the bottom of the embed, with a small picture (its URL).
SUB DiscordEmbedFooter (text AS STRING, OPTIONAL iconUrl AS STRING = "")
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmFooter(dcgEmN) = text: dcgEmFooterIcon(dcgEmN) = iconUrl
END SUB

' A time at the bottom of the embed, shown in the zone of who reads it: ISO
' 8601 text such as "2026-01-31T19:00:00+07:00", or now when left out.
SUB DiscordEmbedTimestamp (OPTIONAL iso AS STRING = "")
    DIM t AS DOUBLE
    IF iso = "" THEN t = dcUtc ELSE t = Date_Parse(iso)
    IF NOT Date_IsValid(t) THEN dcBadPart "not a time like 2026-01-31T19:00:00+07:00: " + iso: EXIT SUB
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmTime(dcgEmN) = Date_Iso(t)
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

' A name above the title of the embed, with the page it opens and a small
' picture (URLs).
SUB DiscordEmbedAuthor (authorName AS STRING, OPTIONAL url AS STRING = "", OPTIONAL iconUrl AS STRING = "")
    IF dcgEmN = 0 THEN DiscordEmbed ""
    dcgEmAuthor(dcgEmN) = authorName
    dcgEmAuthorUrl(dcgEmN) = url: dcgEmAuthorIcon(dcgEmN) = iconUrl
END SUB

'-------------------------------------------------------------------------------
' Buttons (they go with the next message, then are gone)
'-------------------------------------------------------------------------------

' A button under the next message (DiscordSend, DiscordReply, DiscordEdit,
' DiscordRespond, DiscordUpdate); pressing it gives a turn where
' DiscordPressed(customId$) is -1. style$: "primary" (the default),
' "secondary", "success", "danger". Up to 5 on a row, 5 rows. emoji$ stands
' before the label; disabled -1: grey, cannot be pressed.
SUB DiscordAddButton (label AS STRING, customId AS STRING, OPTIONAL style AS STRING = "primary", OPTIONAL emoji AS STRING = "", OPTIONAL disabled AS LONG = 0)
    DIM s AS STRING, more AS STRING
    SELECT CASE LCASE$(style)
        CASE "secondary": s = "2"
        CASE "success": s = "3"
        CASE "danger": s = "4"
        CASE ELSE: s = "1"
    END SELECT
    IF Utf8_Len(label) > 80 THEN dcBadPart "the label of a button is longer than 80 characters"
    IF Utf8_Len(customId) > 100 THEN dcBadPart "the custom id of a button is longer than 100 characters"
    IF emoji <> "" THEN more = "," + wnJsonPair("emoji", dcEmoji$(emoji))
    IF disabled THEN more = more + "," + wnJsonPair("disabled", "true")
    dcAddComponent "{" + wnJsonPair("type", "2") + "," + wnJsonPair("style", s) + "," + wnJsonField("label", label) + "," + wnJsonField("custom_id", customId) + more + "}"
END SUB

' A button that opens a web page (it gives no turn).
SUB DiscordAddLinkButton (label AS STRING, url AS STRING)
    dcAddComponent "{" + wnJsonPair("type", "2") + "," + wnJsonPair("style", "5") + "," + wnJsonField("label", label) + "," + wnJsonField("url", url) + "}"
END SUB

' The next buttons go on a new row.
SUB DiscordButtonRow
    dcCloseSelect
    IF dcgRow = "" THEN EXIT SUB
    dcAddRow dcgRow
    dcgRow = "": dcgRowN = 0
END SUB

' The next DiscordUpdate, DiscordEdit or DiscordEditAnswer takes the buttons
' and menus of the message away.
SUB DiscordNoButtons
    dcgNoRows = -1
END SUB

'-------------------------------------------------------------------------------
' Answering interactions: later, more than once, with a form
'-------------------------------------------------------------------------------

' Tells Discord that the answer takes longer than 3 seconds: people see "is
' thinking..." until DiscordRespond (or DiscordReply) answers, up to 15
' minutes later. onlyThem -1: only who used it will see the answer.
SUB DiscordDefer (OPTIONAL onlyThem AS LONG = 0)
    DIM d AS STRING
    IF onlyThem THEN d = wnJsonPair("flags", "64")
    dcCallback 5, d
    IF dcgOk THEN dcgAnswered = 1
END SUB

' The same for a button, a menu or a form: nothing changes on the screen
' until DiscordUpdate changes the message.
SUB DiscordDeferUpdate
    dcCallback 6, ""
    IF dcgOk THEN dcgAnswered = 2
END SUB

' One more message after the answer (or after DiscordDefer and
' DiscordRespond), up to 15 minutes after the interaction. DiscordSentId is
' its id.
SUB DiscordFollowUp (text AS STRING, OPTIONAL onlyThem AS LONG = 0)
    IF dcgKind <> "interaction" THEN dcDropExtras: dcFail "this turn is not an interaction": EXIT SUB
    IF dcgAnswered <> -1 THEN dcDropExtras: dcFail "DiscordFollowUp comes after an answer (DiscordRespond)": EXIT SUB
    dcFollow text, onlyThem
END SUB

' Changes the answer that was given to the interaction of this turn, or a
' follow-up message by its id.
SUB DiscordEditAnswer (text AS STRING, OPTIONAL messageId AS STRING = "@original")
    IF dcgKind <> "interaction" THEN dcDropExtras: dcFail "this turn is not an interaction": EXIT SUB
    IF dcRefuse(-1) THEN EXIT SUB
    dcEditOriginal messageId, wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, 0)
END SUB

' Deletes that answer, or a follow-up message by its id.
SUB DiscordDeleteAnswer (OPTIONAL messageId AS STRING = "@original")
    IF dcgKind <> "interaction" THEN dcFail "this turn is not an interaction": EXIT SUB
    dcSend "DELETE", dcgBase + dcHookRoute$ + "/messages/" + dcId$(messageId), "", -1
END SUB

' A text box of the form DiscordModal opens. style$: "short" (one line) or
' "long". Options: whether it must be filled in, the text that is there
' already, the grey text of an empty box, and the length that is taken.
SUB DiscordModalText (customId AS STRING, label AS STRING, OPTIONAL style AS STRING = "short", OPTIONAL required AS LONG = -1, OPTIONAL value AS STRING = "", OPTIONAL placeholder AS STRING = "", OPTIONAL minLength AS LONG = 0, OPTIONAL maxLength AS LONG = 4000)
    DIM t AS STRING, s AS STRING
    IF customId = "" OR Utf8_Len(customId) > 100 THEN dcBadPart "the custom id of a text box has 1 to 100 characters"
    IF label = "" OR Utf8_Len(label) > 45 THEN dcBadPart "the label of a text box has 1 to 45 characters"
    IF Utf8_Len(value) > 4000 THEN dcBadPart "the text in a text box is longer than 4000 characters"
    IF Utf8_Len(placeholder) > 100 THEN dcBadPart "the grey text of a text box is longer than 100 characters"
    IF minLength < 0 OR maxLength < 1 OR maxLength > 4000 OR minLength > maxLength THEN dcBadPart "the length of a text box is 0 to 4000 characters"
    IF LCASE$(style) = "long" THEN s = "2" ELSE s = "1"
    t = "{" + wnJsonPair("type", "4") + "," + wnJsonField("custom_id", customId) + "," + wnJsonPair("style", s) + "," + wnJsonPair("required", dcBool$(required))
    IF minLength > 0 THEN t = t + "," + wnJsonPair("min_length", dcNum$(minLength))
    IF maxLength < 4000 THEN t = t + "," + wnJsonPair("max_length", dcNum$(maxLength))
    IF value <> "" THEN t = t + "," + wnJsonField("value", value)
    IF placeholder <> "" THEN t = t + "," + wnJsonField("placeholder", placeholder)
    IF dcgMoN > 0 THEN dcgMo = dcgMo + ","
    dcgMo = dcgMo + "{" + wnJsonPair("type", "18") + "," + wnJsonField("label", label) + "," + wnJsonPair("component", t + "}") + "}"
    dcgMoN = dcgMoN + 1
END SUB

' Answers a command, button or menu by opening a form with the text boxes
' made before (1 to 5). Sending the form gives a turn where
' DiscordModalSent(customId$) is -1.
SUB DiscordModal (customId AS STRING, title AS STRING)
    DIM why AS STRING, c AS STRING
    why = dcgBad
    IF why = "" AND (customId = "" OR Utf8_Len(customId) > 100) THEN why = "the custom id of a form has 1 to 100 characters"
    IF why = "" AND (title = "" OR Utf8_Len(title) > 45) THEN why = "the title of a form has 1 to 45 characters"
    IF why = "" AND (dcgMoN < 1 OR dcgMoN > 5) THEN why = "a form has 1 to 5 text boxes (DiscordModalText)"
    IF why = "" AND dcgType = 5 THEN why = "a form cannot open another form"
    c = dcgMo
    dcgMo = "": dcgMoN = 0: dcgBad = ""
    IF why <> "" THEN dcFail why: EXIT SUB
    dcCallback 9, wnJsonField("custom_id", customId) + "," + wnJsonField("title", title) + "," + wnJsonPair("components", "[" + c + "]")
END SUB

'-------------------------------------------------------------------------------
' What an interaction says
'-------------------------------------------------------------------------------

' -1 when this turn is a choice in a menu made with DiscordAddSelect with
' that customId$ ("" takes any menu).
FUNCTION DiscordSelected% (customId AS STRING)
    DiscordSelected% = 0
    IF NOT DiscordPressed(customId) THEN EXIT FUNCTION
    IF VAL(dcGet("data.component_type")) >= 3 THEN DiscordSelected% = -1
END FUNCTION

' Choice n of that menu (1 is the first): the value$ of the option, or the
' id of the user, role or channel.
FUNCTION DiscordChoice$ (OPTIONAL n AS LONG = 1)
    IF dcgKind = "interaction" AND n >= 1 THEN DiscordChoice$ = dcGet("data.values[" + dcNum$(n - 1) + "]")
END FUNCTION

' How many were chosen.
FUNCTION DiscordChoices&
    IF dcgKind = "interaction" THEN DiscordChoices& = dcCount(dcValue$(dcgMsg, "data.values"))
END FUNCTION

' -1 when this turn is a form that was sent, opened with that customId$ (""
' takes any form).
FUNCTION DiscordModalSent% (customId AS STRING)
    DiscordModalSent% = 0
    IF dcgType = 5 THEN DiscordModalSent% = (customId = "" OR dcgName = customId)
END FUNCTION

' What was written in a text box of the form.
FUNCTION DiscordInput$ (customId AS STRING)
    DIM all AS STRING, one AS STRING, c AS STRING, p AS LONG
    IF dcgKind = "interaction" THEN all = dcValue$(dcgMsg, "data.components")
    DO
        one = dcNextItem$(all, p)
        IF one = "" THEN EXIT FUNCTION
        c = dcMember$(one, "component")
        IF c = "" THEN c = dcValue$(one, "components[0]") ' in an action row, the older way
    LOOP UNTIL dcField$(c, "custom_id") = customId
    DiscordInput$ = dcField$(c, "value")
END FUNCTION

' The subcommand that was used: "add" of /role add, or "color set" of a
' group ("" when the command has none).
FUNCTION DiscordSubcommandName$
    DIM s AS STRING, p AS STRING
    p = dcOptionsPath$(s)
    DiscordSubcommandName$ = s
END FUNCTION

' -1 when an option was given (an empty DiscordOption says nothing about 0
' or false).
FUNCTION DiscordHasOption% (optName AS STRING)
    DiscordHasOption% = (dcOptionPath$(optName) <> "")
END FUNCTION

' -1 when this turn is a command of the menu of a user or a message
' (DiscordRegisterMenu makes one). DiscordTarget is what it was used on.
FUNCTION DiscordMenu% (menuName AS STRING)
    DiscordMenu% = 0
    IF dcgType <> 2 OR dcgName <> LCASE$(menuName) THEN EXIT FUNCTION
    IF VAL(dcGet("data.type")) >= 2 THEN DiscordMenu% = -1
END FUNCTION

' The id of the user or message a menu command was used on.
FUNCTION DiscordTarget$
    IF dcgKind = "interaction" THEN DiscordTarget$ = dcGet("data.target_id")
END FUNCTION

' More about a user, role, channel, message or file that came with the
' interaction, by its id: DiscordResolved(DiscordOption("who"), "username"),
' DiscordResolved(DiscordTarget, "content"),
' DiscordResolved(DiscordOption("file"), "url").
FUNCTION DiscordResolved$ (id AS STRING, path AS STRING)
    DIM i AS LONG, k AS STRING, v AS STRING
    IF dcgKind <> "interaction" OR id = "" OR INSTR(id, ".") > 0 THEN EXIT FUNCTION
    FOR i = 1 TO 6
        k = "data.resolved." + MID$("users      members    roles      channels   messages   attachments", (i - 1) * 11 + 1, 11)
        v = dcGet(RTRIM$(k) + "." + id + "." + path)
        IF v <> "" THEN DiscordResolved$ = v: EXIT FUNCTION
    NEXT
END FUNCTION

' -1 when somebody is typing in that option of a slash command and Discord
' wants suggestions (an option made with DiscordOptionSuggest); "" takes any
' option. DiscordTyped is the text so far.
FUNCTION DiscordSuggesting% (optName AS STRING)
    DIM p AS STRING
    DiscordSuggesting% = 0
    p = dcFocused$
    IF p = "" THEN EXIT FUNCTION
    IF optName = "" OR dcGet(p + ".name") = optName THEN DiscordSuggesting% = -1
END FUNCTION

' What was typed so far in that option.
FUNCTION DiscordTyped$
    DIM p AS STRING
    p = dcFocused$
    IF p <> "" THEN DiscordTyped$ = dcGet(p + ".value")
END FUNCTION

' Suggests a value: what people see and what the option gets (the same when
' value$ is left out). Up to 25; they are sent when the turn ends.
SUB DiscordSuggest (label AS STRING, OPTIONAL value AS STRING = "")
    DIM v AS STRING, k AS STRING, l AS STRING
    IF dcFocused$ = "" OR dcgAnswered <> 0 THEN dcFail "nobody is typing an option in this turn": EXIT SUB
    IF dcgSugN >= 25 THEN EXIT SUB
    v = value: IF v = "" THEN v = label
    l = Utf8_Left(label, 100): v = Utf8_Left(v, 100)
    IF l = "" THEN EXIT SUB
    k = dcGet(dcFocused$ + ".type")
    IF k = "4" OR k = "10" THEN
        IF NOT dcIsNumber(v) THEN dcFail "a suggestion for a number must be a number: " + v: EXIT SUB
    ELSE
        v = wnJsonText(v)
    END IF
    IF dcgSugN > 0 THEN dcgSug = dcgSug + ","
    dcgSug = dcgSug + "{" + wnJsonField("name", l) + "," + wnJsonPair("value", v) + "}"
    dcgSugN = dcgSugN + 1
END SUB

'-------------------------------------------------------------------------------
' Making commands: options, choices, subcommands, menus
'-------------------------------------------------------------------------------

' An option of the command the next DiscordRegisterCommand makes. kind$:
' "text", "integer", "number", "yesno", "user", "channel", "role",
' "mentionable" (user or role) or "file". Options that must be given come
' before the others.
SUB DiscordCommandOption (optName AS STRING, description AS STRING, OPTIONAL kind AS STRING = "text", OPTIONAL required AS LONG = 0)
    DIM t AS LONG
    dcCloseOption
    SELECT CASE LCASE$(kind)
        CASE "text", "string": t = 3
        CASE "integer": t = 4
        CASE "yesno", "boolean": t = 5
        CASE "user": t = 6
        CASE "channel": t = 7
        CASE "role": t = 8
        CASE "mentionable": t = 9
        CASE "number": t = 10
        CASE "file", "attachment": t = 11
        CASE ELSE: dcBadCommand "no kind of option called " + kind
    END SELECT
    dcCheckName optName, "an option"
    dcCheckText description, "option " + optName
    IF required <> 0 AND dcgOpLoose <> 0 THEN dcBadCommand "option " + optName + " must be given, so it comes before those that may be left out"
    IF required = 0 THEN dcgOpLoose = -1
    dcgOpN = dcgOpN + 1
    IF dcgOpN > 25 THEN dcBadCommand "more than 25 options"
    dcgOpKind = t: dcgOpChoices = "": dcgOpChoiceN = 0: dcgOpAuto = 0
    dcgOp = wnJsonPair("type", dcNum$(t)) + "," + wnJsonField("name", LCASE$(optName)) + "," + wnJsonField("description", description) + "," + wnJsonPair("required", dcBool$(required))
END SUB

' A choice of that option (text, integer or number): people can only pick
' one of the choices then. Up to 25. value$ is what DiscordOption gives (the
' same as label$ when left out).
SUB DiscordOptionChoice (label AS STRING, OPTIONAL value AS STRING = "")
    DIM v AS STRING
    IF dcgOp = "" THEN dcBadCommand "DiscordOptionChoice comes after DiscordCommandOption": EXIT SUB
    v = value: IF v = "" THEN v = label
    IF label = "" OR Utf8_Len(label) > 100 OR Utf8_Len(v) > 100 THEN dcBadCommand "a choice has 1 to 100 characters"
    SELECT CASE dcgOpKind
        CASE 3: v = wnJsonText(v)
        CASE 4, 10: IF NOT dcIsNumber(v) THEN dcBadCommand "the choice " + label + " needs a number as its value"
        CASE ELSE: dcBadCommand "only text, integer and number options have choices"
    END SELECT
    dcgOpChoiceN = dcgOpChoiceN + 1
    IF dcgOpChoiceN > 25 THEN dcBadCommand "more than 25 choices"
    IF dcgOpChoiceN > 1 THEN dcgOpChoices = dcgOpChoices + ","
    dcgOpChoices = dcgOpChoices + "{" + wnJsonField("name", label) + "," + wnJsonPair("value", v) + "}"
END SUB

' The smallest and largest value of a number option, or the shortest and
' longest text of a text option.
SUB DiscordOptionLimits (lowest AS DOUBLE, highest AS DOUBLE)
    DIM k AS STRING
    SELECT CASE dcgOpKind
        CASE 3
            k = "length"
            IF lowest < 0 OR highest < 1 OR highest > 6000 THEN dcBadCommand "the length of a text option is 0 to 6000"
        CASE 4, 10: k = "value"
    END SELECT
    IF dcgOp = "" OR k = "" THEN dcBadCommand "DiscordOptionLimits comes after a text, integer or number option": EXIT SUB
    IF lowest > highest THEN dcBadCommand "the smallest value is larger than the largest"
    dcgOp = dcgOp + "," + wnJsonPair("min_" + k, dcNum$(lowest)) + "," + wnJsonPair("max_" + k, dcNum$(highest))
END SUB

' The bot suggests values for that option while people type:
' DiscordSuggesting and DiscordSuggest.
SUB DiscordOptionSuggest
    IF dcgOpKind <> 3 AND dcgOpKind <> 4 AND dcgOpKind <> 10 THEN dcBadCommand "only text, integer and number options have suggestions": EXIT SUB
    dcgOpAuto = -1
END SUB

' Only channels of these kinds can be picked in that channel option: words
' of "text voice category news stage forum media".
SUB DiscordOptionChannels (kinds AS STRING)
    DIM t AS STRING
    IF dcgOpKind <> 7 THEN dcBadCommand "DiscordOptionChannels comes after a channel option": EXIT SUB
    t = dcChannelKinds$(kinds)
    IF t = "" THEN dcBadCommand "no kind of channel in: " + kinds ELSE dcgOp = dcgOp + "," + wnJsonPair("channel_types", "[" + t + "]")
END SUB

' A subcommand: /name subName. The options made after it are its options.
' With group$ it is /name group subName.
SUB DiscordSubcommand (subName AS STRING, description AS STRING, OPTIONAL group AS STRING = "", OPTIONAL groupDescription AS STRING = "")
    dcCloseSub
    IF dcgSubN = 0 AND dcgOps <> "" THEN dcBadCommand "a command with subcommands has no options of its own"
    IF dcgSubN >= dcgMaxSubs THEN dcBadCommand "more than 100 subcommands": EXIT SUB
    dcCheckName subName, "a subcommand"
    dcCheckText description, "subcommand " + subName
    IF group <> "" THEN dcCheckName group, "a group"
    dcgSubN = dcgSubN + 1
    dcgSubName(dcgSubN) = LCASE$(subName): dcgSubDesc(dcgSubN) = description
    dcgSubGroup(dcgSubN) = LCASE$(group): dcgSubGroupDesc(dcgSubN) = groupDescription
    dcgSubOps(dcgSubN) = ""
    IF groupDescription = "" THEN dcgSubGroupDesc(dcgSubN) = group
END SUB

' Who sees the next command (made with DiscordRegisterCommand or
' DiscordRegisterMenu): members with these permissions ("manage_messages",
' "kick_members ban_members"; "nobody": only administrators), until the
' server changes it. guildOnly -1: not in direct messages.
SUB DiscordCommandFor (permissions AS STRING, OPTIONAL guildOnly AS LONG = 0)
    dcgCmFor = ""
    IF LCASE$(permissions) = "nobody" THEN
        dcgCmFor = "," + wnJsonField("default_member_permissions", "0")
    ELSEIF permissions <> "" THEN
        dcgCmFor = DiscordPermissions$(permissions)
        IF dcgCmFor = "" THEN dcBadCommand dcgError ELSE dcgCmFor = "," + wnJsonField("default_member_permissions", dcgCmFor)
    END IF
    IF guildOnly THEN dcgCmFor = dcgCmFor + "," + wnJsonPair("contexts", "[0]")
END SUB

' Makes a command in the menu of a user (kind$ "user") or a message
' ("message"): right click, Apps. The name may have spaces and capitals.
SUB DiscordRegisterMenu (menuName AS STRING, kind AS STRING, OPTIONAL guildId AS STRING = "")
    DIM t AS STRING, more AS STRING, why AS STRING
    IF LCASE$(kind) = "message" THEN t = "3" ELSE t = "2"
    IF LCASE$(kind) <> "message" AND LCASE$(kind) <> "user" THEN dcBadCommand "a menu command is for a user or a message"
    IF menuName = "" OR Utf8_Len(menuName) > 32 THEN dcBadCommand "the name of a menu command has 1 to 32 characters"
    more = dcTakeCommand$(why)
    IF why = "" AND INSTR(more, wnJsonText("options") + ":") > 0 THEN why = "a menu command has no options"
    IF why <> "" THEN dcFail why: EXIT SUB
    IF NOT dcNeedApp THEN EXIT SUB
    why = dcApi("POST", dcCommandRoute$(guildId), "{" + wnJsonField("name", menuName) + "," + wnJsonPair("type", t) + more + "}")
END SUB

' Deletes the command with that name (slash commands and menu commands).
SUB DiscordDeleteCommand (cmdName AS STRING, OPTIONAL guildId AS STRING = "")
    DIM r AS STRING, item AS STRING, p AS LONG, found AS LONG
    IF NOT dcNeedApp THEN EXIT SUB
    r = dcApi("GET", dcCommandRoute$(guildId), "")
    IF NOT dcgOk THEN EXIT SUB
    DO
        item = dcNextItem$(r, p)
        IF item = "" THEN EXIT DO
        IF LCASE$(dcField$(item, "name")) = LCASE$(cmdName) THEN
            found = -1
            dcDo "DELETE", dcCommandRoute$(guildId) + "/" + dcId$(dcField$(item, "id")), ""
            IF NOT dcgOk THEN EXIT SUB
        END IF
    LOOP
    IF NOT found THEN dcFail "no command called " + cmdName
END SUB

' Deletes all commands of the bot (of one server when guildId$ is given).
SUB DiscordClearCommands (OPTIONAL guildId AS STRING = "")
    DIM r AS STRING
    IF NOT dcNeedApp THEN EXIT SUB
    r = dcApi("PUT", dcCommandRoute$(guildId), "[]")
END SUB

'-------------------------------------------------------------------------------
' Menus to choose from (they go with the next message, on a row of their own)
'-------------------------------------------------------------------------------

' A menu under the next message; a choice gives a turn where
' DiscordSelected(customId$) is -1. kind$ is what it lists: "text" (the
' options made with DiscordSelectOption), "user", "role", "mentionable"
' (users and roles) or "channel". minChoices and maxChoices (up to 25): how
' many may be chosen.
SUB DiscordAddSelect (customId AS STRING, OPTIONAL placeholder AS STRING = "", OPTIONAL kind AS STRING = "text", OPTIONAL minChoices AS LONG = 1, OPTIONAL maxChoices AS LONG = 1)
    DIM t AS STRING
    DiscordButtonRow
    SELECT CASE LCASE$(kind)
        CASE "text": t = "3"
        CASE "user": t = "5"
        CASE "role": t = "6"
        CASE "mentionable": t = "7"
        CASE "channel": t = "8"
        CASE ELSE: dcBadPart "no kind of menu called " + kind: EXIT SUB
    END SELECT
    IF customId = "" OR Utf8_Len(customId) > 100 THEN dcBadPart "the custom id of a menu has 1 to 100 characters"
    IF Utf8_Len(placeholder) > 150 THEN dcBadPart "the grey text of a menu is longer than 150 characters"
    IF minChoices < 0 OR maxChoices < 1 OR maxChoices > 25 OR minChoices > maxChoices THEN dcBadPart "a menu takes 0 to 25 choices"
    dcgSe = wnJsonPair("type", t) + "," + wnJsonField("custom_id", customId)
    IF placeholder <> "" THEN dcgSe = dcgSe + "," + wnJsonField("placeholder", placeholder)
    dcgSeMin = minChoices: dcgSeMax = maxChoices
    dcgSeText = (t = "3"): dcgSeN = 0: dcgSeOptions = ""
END SUB

' An option of that menu: what people see, the value DiscordChoice gives, a
' smaller text under it, an emoji, and whether it is chosen already. Up to 25.
SUB DiscordSelectOption (label AS STRING, OPTIONAL value AS STRING = "", OPTIONAL description AS STRING = "", OPTIONAL emoji AS STRING = "", OPTIONAL chosen AS LONG = 0)
    DIM v AS STRING, o AS STRING
    IF dcgSe = "" OR dcgSeText = 0 THEN dcBadPart "DiscordSelectOption comes after DiscordAddSelect of the kind text": EXIT SUB
    v = value: IF v = "" THEN v = label
    IF label = "" OR Utf8_Len(label) > 100 OR Utf8_Len(v) > 100 OR Utf8_Len(description) > 100 THEN dcBadPart "an option of a menu has 1 to 100 characters"
    dcgSeN = dcgSeN + 1
    IF dcgSeN > 25 THEN dcBadPart "more than 25 options in a menu": EXIT SUB
    o = "{" + wnJsonField("label", label) + "," + wnJsonField("value", v)
    IF description <> "" THEN o = o + "," + wnJsonField("description", description)
    IF emoji <> "" THEN o = o + "," + wnJsonPair("emoji", dcEmoji$(emoji))
    IF chosen THEN o = o + "," + wnJsonPair("default", "true")
    IF dcgSeN > 1 THEN dcgSeOptions = dcgSeOptions + ","
    dcgSeOptions = dcgSeOptions + o + "}"
END SUB

'-------------------------------------------------------------------------------
' Threads and forum posts
'-------------------------------------------------------------------------------

' Starts a thread in a channel, from a message when messageId$ is given.
' minutes: how long it stays in the list without new messages (60, 1440,
' 4320 or 10080). onlyInvited -1: a private thread. DiscordNewId is its id;
' it is a channel for DiscordSend.
SUB DiscordThread (channelId AS STRING, threadName AS STRING, OPTIONAL messageId AS STRING = "", OPTIONAL minutes AS LONG = 1440, OPTIONAL onlyInvited AS LONG = 0)
    DIM b AS STRING, r AS STRING
    b = dcThreadStart$(threadName, minutes)
    IF b = "" THEN EXIT SUB
    r = "/channels/" + dcId$(channelId)
    IF messageId <> "" THEN
        r = r + "/messages/" + dcId$(messageId)
    ELSEIF onlyInvited THEN
        b = b + "," + wnJsonPair("type", "12")
    ELSE
        b = b + "," + wnJsonPair("type", "11")
    END IF
    dcMake r + "/threads", "{" + b + "}", ""
END SUB

' A new post in a forum channel: its title and first message (embeds,
' buttons and files made before go with it). tagIds$: ids of the tags of the
' forum, with spaces between (up to 5). DiscordNewId is the id of the thread.
SUB DiscordForumPost (channelId AS STRING, title AS STRING, text AS STRING, OPTIONAL tagIds AS STRING = "", OPTIONAL minutes AS LONG = 1440)
    DIM b AS STRING, m AS STRING
    IF dcgPoll <> "" THEN dcBadPart "a forum post cannot start with a poll"
    IF dcRefuse(-1) THEN EXIT SUB
    b = dcThreadStart$(title, minutes)
    IF b = "" THEN dcDropExtras: EXIT SUB
    m = wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, 0)
    b = "{" + b + "," + wnJsonPair("message", "{" + m + "}")
    IF tagIds <> "" THEN b = b + "," + wnJsonPair("applied_tags", dcIdList$(tagIds))
    dcMake "/channels/" + dcId$(channelId) + "/threads", dcPack$(b + "}"), ""
    dcgSentId = ""
    IF NOT dcgOk THEN EXIT SUB
    dcgSentId = dcField$(dcgAnswer, "message.id")
END SUB

' Closes (archives) a thread; lockIt -1: only moderators can open it again.
SUB DiscordCloseThread (threadId AS STRING, OPTIONAL lockIt AS LONG = 0)
    DIM b AS STRING
    b = wnJsonPair("archived", "true")
    IF lockIt THEN b = b + "," + wnJsonPair("locked", "true")
    DiscordEditChannel threadId, "{" + b + "}"
END SUB

' Opens a closed thread again.
SUB DiscordOpenThread (threadId AS STRING)
    DiscordEditChannel threadId, "{" + wnJsonPair("archived", "false") + "," + wnJsonPair("locked", "false") + "}"
END SUB

' The bot joins or leaves a thread.
SUB DiscordJoinThread (threadId AS STRING)
    dcDo "PUT", "/channels/" + dcId$(threadId) + "/thread-members/@me", ""
END SUB

SUB DiscordLeaveThread (threadId AS STRING)
    dcDo "DELETE", "/channels/" + dcId$(threadId) + "/thread-members/@me", ""
END SUB

' Adds a user to a thread, or takes one out.
SUB DiscordAddToThread (threadId AS STRING, userId AS STRING)
    dcDo "PUT", "/channels/" + dcId$(threadId) + "/thread-members/" + dcId$(userId), ""
END SUB

SUB DiscordRemoveFromThread (threadId AS STRING, userId AS STRING)
    dcDo "DELETE", "/channels/" + dcId$(threadId) + "/thread-members/" + dcId$(userId), ""
END SUB

'-------------------------------------------------------------------------------
' Members: kick, ban, timeout, nickname, roles. reason$ goes into the audit
' log of the server.
'-------------------------------------------------------------------------------

' Removes a member from the server (they can come back with an invite).
SUB DiscordKick (guildId AS STRING, userId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId), reason
END SUB

' Bans a user; deleteSeconds: also deletes their messages of the last
' seconds (up to 604800, 7 days).
SUB DiscordBan (guildId AS STRING, userId AS STRING, OPTIONAL reason AS STRING = "", OPTIONAL deleteSeconds AS LONG = 0)
    DIM r AS STRING
    IF deleteSeconds < 0 OR deleteSeconds > 604800 THEN dcFail "a ban deletes messages of 0 to 604800 seconds": EXIT SUB
    dcgReason = reason
    r = dcApi("PUT", "/guilds/" + dcId$(guildId) + "/bans/" + dcId$(userId), "{" + wnJsonPair("delete_message_seconds", dcNum$(deleteSeconds)) + "}")
END SUB

' Takes a ban away.
SUB DiscordUnban (guildId AS STRING, userId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/bans/" + dcId$(userId), reason
END SUB

' A member cannot write, react or speak for so many minutes (up to 40320, 28
' days); 0 ends it.
SUB DiscordTimeout (guildId AS STRING, userId AS STRING, minutes AS DOUBLE, OPTIONAL reason AS STRING = "")
    DIM t AS STRING
    IF minutes > 40320 THEN dcFail "a timeout is up to 40320 minutes (28 days)": EXIT SUB
    IF minutes <= 0 THEN t = "null" ELSE t = wnJsonText(Date_Iso(dcUtc + minutes * 60000))
    dcPatch "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId), "{" + wnJsonPair("communication_disabled_until", t) + "}", reason
END SUB

' Changes the name of a member on this server ("": back to their own name).
' With the id of the bot it changes the bot's.
SUB DiscordNickname (guildId AS STRING, userId AS STRING, nick AS STRING, OPTIONAL reason AS STRING = "")
    DIM u AS STRING
    IF Utf8_Len(nick) > 32 THEN dcFail "a nickname has up to 32 characters": EXIT SUB
    IF userId = dcgBotId AND userId <> "" THEN u = "@me" ELSE u = dcId$(userId)
    dcPatch "/guilds/" + dcId$(guildId) + "/members/" + u, "{" + wnJsonField("nick", nick) + "}", reason
END SUB

' Gives a member a role, or takes it away.
SUB DiscordAddRole (guildId AS STRING, userId AS STRING, roleId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "PUT", "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId) + "/roles/" + dcId$(roleId), reason
END SUB

SUB DiscordRemoveRole (guildId AS STRING, userId AS STRING, roleId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId) + "/roles/" + dcId$(roleId), reason
END SUB

' Makes a role; permissions$ in words ("" gives none of its own).
' DiscordNewId is its id.
SUB DiscordMakeRole (guildId AS STRING, roleName AS STRING, OPTIONAL colour AS LONG = 0, OPTIONAL permissions AS STRING = "", OPTIONAL apart AS LONG = 0, OPTIONAL mentionable AS LONG = 0, OPTIONAL reason AS STRING = "")
    DIM p AS STRING, c AS LONG
    IF roleName = "" OR Utf8_Len(roleName) > 100 THEN dcFail "the name of a role has 1 to 100 characters": EXIT SUB
    p = DiscordPermissions$(permissions)
    IF p = "" THEN dcFail dcgError: EXIT SUB
    c = colour
    IF c < 0 AND c >= -32768 THEN c = c AND &HFFFF&
    dcMake "/guilds/" + dcId$(guildId) + "/roles", "{" + wnJsonField("name", roleName) + "," + wnJsonField("permissions", p) + "," + wnJsonPair("colors", "{" + wnJsonPair("primary_color", dcNum$(c AND &HFFFFFF)) + "}") + "," + wnJsonPair("hoist", dcBool$(apart)) + "," + wnJsonPair("mentionable", dcBool$(mentionable)) + "}", reason
END SUB

' Changes a role: the fields of the API as JSON, "{'name':'Staff'}".
SUB DiscordEditRole (guildId AS STRING, roleId AS STRING, json AS STRING, OPTIONAL reason AS STRING = "")
    dcPatch "/guilds/" + dcId$(guildId) + "/roles/" + dcId$(roleId), dcJson$(json), reason
END SUB

SUB DiscordDeleteRole (guildId AS STRING, roleId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/roles/" + dcId$(roleId), reason
END SUB

'-------------------------------------------------------------------------------
' Channels, invites, emoji
'-------------------------------------------------------------------------------

' Makes a channel: kind$ "text", "voice", "category", "news", "stage" or
' "forum", in the category parentId$, with a topic. DiscordNewId is its id.
SUB DiscordMakeChannel (guildId AS STRING, channelName AS STRING, OPTIONAL kind AS STRING = "text", OPTIONAL parentId AS STRING = "", OPTIONAL topic AS STRING = "", OPTIONAL reason AS STRING = "")
    DIM t AS STRING, b AS STRING
    t = dcChannelKinds$(kind)
    IF t = "" OR INSTR(t, ",") > 0 THEN dcFail "no kind of channel called " + kind: EXIT SUB
    IF channelName = "" OR Utf8_Len(channelName) > 100 THEN dcFail "the name of a channel has 1 to 100 characters": EXIT SUB
    b = wnJsonField("name", channelName) + "," + wnJsonPair("type", t)
    IF parentId <> "" THEN b = b + "," + wnJsonField("parent_id", parentId)
    IF topic <> "" THEN b = b + "," + wnJsonField("topic", topic)
    dcMake "/guilds/" + dcId$(guildId) + "/channels", "{" + b + "}", reason
END SUB

' Changes a channel or thread: the fields of the API as JSON,
' "{'name':'news','topic':'...','rate_limit_per_user':10}".
SUB DiscordEditChannel (channelId AS STRING, json AS STRING, OPTIONAL reason AS STRING = "")
    dcPatch "/channels/" + dcId$(channelId), dcJson$(json), reason
END SUB

SUB DiscordRenameChannel (channelId AS STRING, channelName AS STRING, OPTIONAL reason AS STRING = "")
    DiscordEditChannel channelId, "{" + wnJsonField("name", channelName) + "}", reason
END SUB

SUB DiscordTopic (channelId AS STRING, topic AS STRING, OPTIONAL reason AS STRING = "")
    DiscordEditChannel channelId, "{" + wnJsonField("topic", topic) + "}", reason
END SUB

' Seconds a user waits between two messages (0 to 21600; 0 turns it off).
SUB DiscordSlowmode (channelId AS STRING, seconds AS LONG, OPTIONAL reason AS STRING = "")
    IF seconds < 0 OR seconds > 21600 THEN dcFail "slowmode is 0 to 21600 seconds": EXIT SUB
    DiscordEditChannel channelId, "{" + wnJsonPair("rate_limit_per_user", dcNum$(seconds)) + "}", reason
END SUB

' Deletes a channel or thread with all its messages. It cannot be undone.
SUB DiscordDeleteChannel (channelId AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/channels/" + dcId$(channelId), reason
END SUB

' What a role (or, with isUser -1, a user) may and may not do in one
' channel: permissions in words. The id of the server is the role @everyone.
' With allow$ and deny$ both "" the rule is taken away.
SUB DiscordChannelRule (channelId AS STRING, roleOrUserId AS STRING, allow AS STRING, deny AS STRING, OPTIONAL isUser AS LONG = 0, OPTIONAL reason AS STRING = "")
    DIM a AS STRING, d AS STRING, r AS STRING, route AS STRING, k AS STRING
    route = "/channels/" + dcId$(channelId) + "/permissions/" + dcId$(roleOrUserId)
    IF allow = "" AND deny = "" THEN dcDo "DELETE", route, reason: EXIT SUB
    a = DiscordPermissions$(allow)
    IF a <> "" THEN d = DiscordPermissions$(deny)
    IF a = "" OR d = "" THEN dcFail dcgError: EXIT SUB
    IF isUser THEN k = "1" ELSE k = "0"
    dcgReason = reason
    r = dcApi("PUT", route, "{" + wnJsonField("allow", a) + "," + wnJsonField("deny", d) + "," + wnJsonPair("type", k) + "}")
END SUB

' Makes an invite to a channel and gives its code ("" when it did not work):
' "https://discord.gg/" + code$. It works for seconds (0: for ever, up to
' 604800, 7 days) and maxUses people (0: any number, up to 100).
FUNCTION DiscordInvite$ (channelId AS STRING, OPTIONAL seconds AS LONG = 86400, OPTIONAL maxUses AS LONG = 0, OPTIONAL reason AS STRING = "")
    IF seconds < 0 OR seconds > 604800 THEN dcFail "an invite works for 0 to 604800 seconds": EXIT FUNCTION
    IF maxUses < 0 OR maxUses > 100 THEN dcFail "an invite has 0 to 100 uses": EXIT FUNCTION
    dcMake "/channels/" + dcId$(channelId) + "/invites", "{" + wnJsonPair("max_age", dcNum$(seconds)) + "," + wnJsonPair("max_uses", dcNum$(maxUses)) + "," + wnJsonPair("unique", "true") + "}", reason
    IF dcgOk THEN DiscordInvite$ = dcField$(dcgAnswer, "code")
END FUNCTION

' Ends an invite.
SUB DiscordDeleteInvite (code AS STRING, OPTIONAL reason AS STRING = "")
    dcDo "DELETE", "/invites/" + dcId$(code), reason
END SUB

' Makes a custom emoji of a PNG, JPEG or GIF file (up to 256 KB) for a
' server, or with guildId$ "" for the bot itself. DiscordNewId is its id;
' in a text it is written "<:name:id>".
SUB DiscordMakeEmoji (guildId AS STRING, emojiName AS STRING, path AS STRING, OPTIONAL reason AS STRING = "")
    DIM bytes AS STRING, m AS STRING, r AS STRING
    IF NOT dcReadFile(path, 262144, bytes) THEN dcFail dcgError: EXIT SUB
    m = dcImageType$(bytes)
    IF m = "" THEN dcFail "not a PNG, JPEG or GIF picture: " + path: EXIT SUB
    IF guildId = "" THEN
        IF NOT dcNeedApp THEN EXIT SUB
        r = "/applications/" + dcgAppId + "/emojis"
    ELSE
        r = "/guilds/" + dcId$(guildId) + "/emojis"
    END IF
    dcMake r, "{" + wnJsonField("name", emojiName) + "," + wnJsonField("image", "data:" + m + ";base64," + Base64_Encode(bytes)) + "}", reason
END SUB

SUB DiscordDeleteEmoji (guildId AS STRING, emojiId AS STRING, OPTIONAL reason AS STRING = "")
    IF guildId <> "" THEN dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/emojis/" + dcId$(emojiId), reason: EXIT SUB
    IF dcNeedApp THEN dcDo "DELETE", "/applications/" + dcgAppId + "/emojis/" + dcId$(emojiId), reason
END SUB

' The id of what the last DiscordThread, DiscordForumPost, DiscordMakeRole,
' DiscordMakeChannel, DiscordMakeEmoji or DiscordMakeEvent made ("" when it
' did not work).
FUNCTION DiscordNewId$
    DiscordNewId$ = dcgNewId
END FUNCTION

'-------------------------------------------------------------------------------
' Scheduled events
'-------------------------------------------------------------------------------

' Makes a scheduled event of a server. start$ and finish$ are ISO 8601 times
' with their zone: "2026-01-31T19:00:00+07:00". place$ is the id of a voice
' channel, or the name of a place outside Discord (finish$ is needed then).
' stage -1: the channel is a stage channel. DiscordNewId is its id.
SUB DiscordMakeEvent (guildId AS STRING, eventName AS STRING, start AS STRING, place AS STRING, OPTIONAL finish AS STRING = "", OPTIONAL description AS STRING = "", OPTIONAL stage AS LONG = 0, OPTIONAL reason AS STRING = "")
    DIM b AS STRING, a AS DOUBLE, z AS DOUBLE, outside AS LONG
    IF eventName = "" OR Utf8_Len(eventName) > 100 THEN dcFail "the name of an event has 1 to 100 characters": EXIT SUB
    IF Utf8_Len(description) > 1000 THEN dcFail "the description of an event is longer than 1000 characters": EXIT SUB
    IF place = "" OR Utf8_Len(place) > 100 THEN dcFail "the place of an event has 1 to 100 characters": EXIT SUB
    a = Date_Parse(start)
    IF NOT Date_IsValid(a) THEN dcFail "not a time like 2026-01-31T19:00:00+07:00: " + start: EXIT SUB
    outside = NOT dcAllDigits(place)
    IF finish <> "" THEN
        z = Date_Parse(finish)
        IF NOT Date_IsValid(z) THEN dcFail "not a time like 2026-01-31T19:00:00+07:00: " + finish: EXIT SUB
        IF z <= a THEN dcFail "the event ends before it starts": EXIT SUB
    ELSEIF outside THEN
        dcFail "an event outside Discord needs the time it ends": EXIT SUB
    END IF
    b = wnJsonField("name", eventName) + "," + wnJsonPair("privacy_level", "2") + "," + wnJsonField("scheduled_start_time", Date_Iso(a))
    IF finish <> "" THEN b = b + "," + wnJsonField("scheduled_end_time", Date_Iso(z))
    IF description <> "" THEN b = b + "," + wnJsonField("description", description)
    IF outside THEN
        b = b + "," + wnJsonPair("entity_type", "3") + "," + wnJsonPair("entity_metadata", "{" + wnJsonField("location", place) + "}")
    ELSEIF stage THEN
        b = b + "," + wnJsonPair("entity_type", "1") + "," + wnJsonField("channel_id", place)
    ELSE
        b = b + "," + wnJsonPair("entity_type", "2") + "," + wnJsonField("channel_id", place)
    END IF
    dcMake "/guilds/" + dcId$(guildId) + "/scheduled-events", "{" + b + "}", reason
END SUB

' Starts, ends or cancels a scheduled event: what$ is "start", "end" or
' "cancel".
SUB DiscordSetEvent (guildId AS STRING, eventId AS STRING, what AS STRING, OPTIONAL reason AS STRING = "")
    DIM s AS STRING
    SELECT CASE LCASE$(what)
        CASE "start": s = "2"
        CASE "end": s = "3"
        CASE "cancel": s = "4"
        CASE ELSE: dcFail "an event can start, end or cancel, not " + what: EXIT SUB
    END SELECT
    dcPatch "/guilds/" + dcId$(guildId) + "/scheduled-events/" + dcId$(eventId), "{" + wnJsonPair("status", s) + "}", reason
END SUB

SUB DiscordDeleteEvent (guildId AS STRING, eventId AS STRING)
    dcDo "DELETE", "/guilds/" + dcId$(guildId) + "/scheduled-events/" + dcId$(eventId), ""
END SUB

'-------------------------------------------------------------------------------
' The status of the bot
'-------------------------------------------------------------------------------

' What people see at the name of the bot: state$ "online", "idle", "dnd" (do
' not disturb) or "invisible", and what it does: kind$ "playing",
' "listening", "watching", "competing", "custom" (only the text) or
' "streaming" (url$ of Twitch or YouTube) and the text.
'   DiscordPresence "online", "watching", "the tests"
' It can be given before the first DiscordPoll, and holds for new
' connections. Several changes in 3 seconds are sent as one.
SUB DiscordPresence (state AS STRING, OPTIONAL kind AS STRING = "", OPTIONAL text AS STRING = "", OPTIONAL url AS STRING = "")
    DIM a AS STRING, t AS STRING
    SELECT CASE LCASE$(state)
        CASE "online", "idle", "dnd", "invisible"
        CASE ELSE: dcFail "no status called " + state + " (online, idle, dnd, invisible)": EXIT SUB
    END SELECT
    SELECT CASE LCASE$(kind)
        CASE ""
        CASE "playing": t = "0"
        CASE "streaming": t = "1"
        CASE "listening": t = "2"
        CASE "watching": t = "3"
        CASE "custom": t = "4"
        CASE "competing": t = "5"
        CASE ELSE: dcFail "no activity called " + kind: EXIT SUB
    END SELECT
    IF t <> "" THEN
        a = "{" + wnJsonField("name", text) + "," + wnJsonPair("type", t)
        IF t = "4" THEN a = a + "," + wnJsonField("state", text)
        IF t = "1" THEN a = a + "," + wnJsonField("url", url)
        a = a + "}"
    END IF
    dcgPres = "{" + wnJsonPair("since", "null") + "," + wnJsonPair("activities", "[" + a + "]") + "," + wnJsonField("status", LCASE$(state)) + "," + wnJsonPair("afk", "false") + "}"
    dcgPresDue = -1
    dcSendPresence
END SUB

'-------------------------------------------------------------------------------
' Events: joins, edits, reactions, voice ...
'-------------------------------------------------------------------------------

' Also gives a turn for these events, words with spaces between:
'   join leave member    somebody joins, leaves, or is changed (needs the
'                        Server Members Intent in the Developer Portal)
'   edit delete bulkdelete   messages
'   react unreact        reactions
'   voice                somebody joins, leaves or moves in voice channels
'   vote unvote          polls
'   ban unban invite event thread typing
' or a name of the gateway, such as CHANNEL_CREATE. Call it before the first
' DiscordPoll; the intents they need are added. DiscordKind is "event" then,
' and DiscordEvent("join") says which one it is.
SUB DiscordEvents (names AS STRING)
    DIM rest AS STRING, w AS STRING, t AS STRING, bits AS LONG
    rest = names
    dcgEvents = " ": dcgEventBits = 0
    DO
        w = dcNextWord$(rest)
        IF w = "" THEN EXIT DO
        IF NOT dcEventRow(w, t, bits) THEN
            IF INSTR(w, "_") = 0 THEN PRINT "discord: no event called " + w + " (DiscordEvents)": SYSTEM 1
            t = UCASE$(w)
        END IF
        dcgEvents = dcgEvents + t + " "
        dcgEventBits = dcgEventBits OR bits
    LOOP
END SUB

' -1 when this turn is that event ("join", "react" ..., or its name in the
' gateway).
FUNCTION DiscordEvent% (eventName AS STRING)
    DIM t AS STRING, bits AS LONG
    DiscordEvent% = 0
    IF dcgKind <> "event" THEN EXIT FUNCTION
    IF NOT dcEventRow(eventName, t, bits) THEN t = UCASE$(eventName)
    IF t = dcgEvent THEN DiscordEvent% = -1
END FUNCTION

' The name of the event of this turn in the gateway: "GUILD_MEMBER_ADD" (""
' for messages and interactions).
FUNCTION DiscordEventName$
    IF dcgKind = "event" THEN DiscordEventName$ = dcgEvent
END FUNCTION

' The emoji of a reaction: "👍", or "name:id" for a custom one, as
' DiscordReactTo takes it.
FUNCTION DiscordEmoji$
    IF dcgKind <> "event" THEN EXIT FUNCTION
    IF dcGet("emoji.id") = "" THEN DiscordEmoji$ = dcGet("emoji.name") ELSE DiscordEmoji$ = dcGet("emoji.name") + ":" + dcGet("emoji.id")
END FUNCTION

' In the event "voice": "join", "leave" or "move" ("" when only the
' microphone or camera changed). DiscordChannel is the channel now.
FUNCTION DiscordVoiceChange$
    DIM c AS STRING
    IF dcgEvent <> "VOICE_STATE_UPDATE" OR dcgKind <> "event" THEN EXIT FUNCTION
    c = dcGet("channel_id")
    IF c = dcgVoiceBefore THEN EXIT FUNCTION
    IF dcgVoiceBefore = "" THEN
        DiscordVoiceChange$ = "join"
    ELSEIF c = "" THEN
        DiscordVoiceChange$ = "leave"
    ELSE
        DiscordVoiceChange$ = "move"
    END IF
END FUNCTION

' The voice channel that user was in before.
FUNCTION DiscordVoiceBefore$
    IF dcgKind = "event" THEN DiscordVoiceBefore$ = dcgVoiceBefore
END FUNCTION

'-------------------------------------------------------------------------------
' Looking things up
'-------------------------------------------------------------------------------

' Keeps the servers, channels and roles the gateway tells about (-1), so
' DiscordGuildInfo, DiscordChannelInfo and DiscordRoleInfo need no request.
' Call it before the first DiscordPoll. Without it each answer of a lookup
' is used again for 10 seconds.
SUB DiscordCache (keep AS LONG)
    dcgCache = keep
END SUB

' A field of a server, by its path in the API: DiscordGuildInfo(guild$,
' "name"), "owner_id", "member_count" (with DiscordCache) ... path$ "" gives
' the whole thing as JSON.
FUNCTION DiscordGuildInfo$ (guildId AS STRING, path AS STRING)
    DiscordGuildInfo$ = dcField$(dcLook$("g:" + guildId, "/guilds/" + dcId$(guildId)), path)
END FUNCTION

' A field of a channel or thread: "name", "type", "topic", "parent_id" ...
FUNCTION DiscordChannelInfo$ (channelId AS STRING, path AS STRING)
    DIM v AS STRING, i AS LONG
    v = dcField$(dcLook$("c:" + channelId, "/channels/" + dcId$(channelId)), path)
    IF v = "" AND path = "guild_id" THEN ' the gateway leaves it out in the list of a server
        i = dcFind&("c:" + channelId)
        IF i THEN v = dcgStGuild(i)
    END IF
    DiscordChannelInfo$ = v
END FUNCTION

' A field of a role: "name", "position", "permissions", "colors.primary_color" ...
FUNCTION DiscordRoleInfo$ (guildId AS STRING, roleId AS STRING, path AS STRING)
    DiscordRoleInfo$ = dcField$(dcLook$("r:" + guildId + ":" + roleId, "/guilds/" + dcId$(guildId) + "/roles/" + dcId$(roleId)), path)
END FUNCTION

' A field of a member of a server: "nick", "joined_at", "user.username" ...
FUNCTION DiscordMemberInfo$ (guildId AS STRING, userId AS STRING, path AS STRING)
    DiscordMemberInfo$ = dcField$(dcLook$("", "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId)), path)
END FUNCTION

' A field of any user: "username", "global_name", "bot" ...
FUNCTION DiscordUserInfo$ (userId AS STRING, path AS STRING)
    DiscordUserInfo$ = dcField$(dcLook$("", "/users/" + dcId$(userId)), path)
END FUNCTION

' -1 when the member has the role.
FUNCTION DiscordHasRole% (guildId AS STRING, userId AS STRING, roleId AS STRING)
    DIM r AS STRING
    DiscordHasRole% = 0
    IF roleId = "" THEN EXIT FUNCTION
    r = dcLook$("", "/guilds/" + dcId$(guildId) + "/members/" + dcId$(userId))
    IF INSTR(dcMember$(r, "roles"), wnJsonText(roleId)) THEN DiscordHasRole% = -1
END FUNCTION

' The id of a role or channel by its name (letters in any case; "" when
' there is none): DiscordFindRole(DiscordGuild, "Members").
FUNCTION DiscordFindRole$ (guildId AS STRING, roleName AS STRING)
    DiscordFindRole$ = dcFindName$("r:", guildId, "/roles", roleName)
END FUNCTION

FUNCTION DiscordFindChannel$ (guildId AS STRING, channelName AS STRING)
    DiscordFindChannel$ = dcFindName$("c:", guildId, "/channels", channelName)
END FUNCTION

'-------------------------------------------------------------------------------
' Permissions
'-------------------------------------------------------------------------------

' -1 when the user of this turn (or userId$) has all these permissions in
' the channel of this turn (or channelId$): "manage_messages", "kick_members
' ban_members" ... Administrators have all. When it cannot be found out it
' is 0, and DiscordError says why.
FUNCTION DiscordCan% (permissions AS STRING, OPTIONAL userId AS STRING = "", OPTIONAL channelId AS STRING = "")
    DIM need AS STRING, has AS STRING, who AS STRING, ch AS STRING
    DiscordCan% = 0
    need = DiscordPermissions$(permissions)
    IF need = "" THEN dcFail dcgError: EXIT FUNCTION
    IF dcgKind = "interaction" THEN ' it says what its own user may do in its own channel
        IF channelId = "" OR channelId = DiscordChannel$ THEN
            IF userId = "" OR userId = DiscordAuthor$ THEN has = dcGet("member.permissions")
        END IF
    END IF
    IF has = "" THEN
        who = userId: IF who = "" THEN who = DiscordAuthor$
        ch = channelId: IF ch = "" THEN ch = DiscordChannel$
        has = dcMayDo$(ch, who)
    END IF
    DiscordCan% = dcHasBits(has, need)
END FUNCTION

' The same for the bot itself.
FUNCTION DiscordBotCan% (permissions AS STRING, OPTIONAL channelId AS STRING = "")
    DIM need AS STRING, has AS STRING, ch AS STRING
    DiscordBotCan% = 0
    need = DiscordPermissions$(permissions)
    IF need = "" THEN dcFail dcgError: EXIT FUNCTION
    ch = channelId: IF ch = "" THEN ch = DiscordChannel$
    IF dcgKind = "interaction" AND ch = DiscordChannel$ THEN has = dcGet("app_permissions")
    IF has = "" THEN has = dcMayDo$(ch, dcgBotId)
    DiscordBotCan% = dcHasBits(has, need)
END FUNCTION

' The number Discord uses for permissions given in words (as text: "8194"
' for "kick_members manage_messages", "0" for none; "" and DiscordError when
' a word is unknown).
FUNCTION DiscordPermissions$ (names AS STRING)
    STATIC all AS STRING
    DIM rest AS STRING, w AS STRING, p AS LONG, bit AS LONG, bits AS _INTEGER64
    IF all = "" THEN all = " " + dcPermissionNames$ + " "
    rest = LCASE$(names)
    DO
        w = dcNextWord$(rest)
        IF w = "" THEN EXIT DO
        p = INSTR(all, " " + w + " ")
        IF p = 0 THEN dcgError = "no permission called " + w: EXIT FUNCTION
        bit = 0 ' as many as there are words before it
        FOR p = p - 1 TO 1 STEP -1
            IF ASC(all, p) = 32 THEN bit = bit + 1
        NEXT
        bits = bits OR _SHL(1&&, bit)
    LOOP
    DiscordPermissions$ = LTRIM$(STR$(bits))
END FUNCTION

'-------------------------------------------------------------------------------
' What the bot remembers of a talk with a user
'-------------------------------------------------------------------------------

' Where the talk with the user of this turn in this channel is: a word of
' yours, such as "wait name" ("" at first).
FUNCTION DiscordState$
    DiscordState$ = DiscordRecall$("")
END FUNCTION

' Changes it. seconds: it is forgotten, with all of DiscordRemember, when
' nothing changed it for so long (0: never).
SUB DiscordSetState (state AS STRING, OPTIONAL seconds AS DOUBLE = 0)
    dcRemember "", state, seconds
END SUB

' Keeps a value for that user in this channel; DiscordRecall gives it back.
' It is kept in memory, until the program ends or DiscordForget.
SUB DiscordRemember (itemName AS STRING, value AS STRING)
    dcRemember itemName, value, -1
END SUB

FUNCTION DiscordRecall$ (itemName AS STRING)
    DIM i AS LONG
    i = dcFind&(dcTalk$)
    IF i THEN DiscordRecall$ = dcField$(dcgStValue(i), "v" + dcHex$(itemName))
END FUNCTION

' Forgets the state and all values of that talk.
SUB DiscordForget
    dcDrop dcTalk$
END SUB

'-------------------------------------------------------------------------------
' Small helps for texts
'-------------------------------------------------------------------------------

' The text that shows as a mention: kind$ "user", "role" or "channel".
FUNCTION DiscordMention$ (id AS STRING, OPTIONAL kind AS STRING = "user")
    SELECT CASE LCASE$(kind)
        CASE "role": DiscordMention$ = "<@&" + id + ">"
        CASE "channel": DiscordMention$ = "<#" + id + ">"
        CASE ELSE: DiscordMention$ = "<@" + id + ">"
    END SELECT
END FUNCTION

' The text that shows a time in the zone and language of who reads it.
' ms: milliseconds since 1970 (Date_Now, Date_Parse, DiscordIdTime). style$:
' "R" (in 5 minutes), "t" 16:20, "T", "d" 20/04/2021, "D", "f", "F".
FUNCTION DiscordTime$ (ms AS DOUBLE, OPTIONAL style AS STRING = "f")
    DiscordTime$ = "<t:" + dcNum$(INT(ms / 1000)) + ":" + style + ">"
END FUNCTION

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
'   "@TYPE {...}"        a dispatch of that type, with the next number
' By itself the fake gateway says Hello on connect, READY after Identify,
' RESUMED after Resume and an ACK after every heartbeat.
SUB DiscordFakeGateway (payload AS STRING)
    DIM p AS LONG
    IF dcgScriptN >= 256 THEN EXIT SUB
    dcgScriptN = dcgScriptN + 1
    p = 1: IF LEFT$(payload, 1) = "@" THEN p = INSTR(payload, " ") + 1
    dcgScript(dcgScriptN) = LEFT$(payload, p - 1) + dcJson$(MID$(payload, p))
END SUB

' A new message in a channel, as the fake gateway (or, with DiscordPolling,
' the channel) gives it in record mode.
SUB DiscordFakeMessage (channelId AS STRING, text AS STRING, OPTIONAL authorName AS STRING = "tester", OPTIONAL isBot AS LONG = 0)
    DIM m AS STRING, a AS STRING, id AS STRING
    dcgFakeSeq = dcgFakeSeq + 1
    id = dcFakeId$
    a = "{" + wnJsonField("id", "2" + RIGHT$("00000" + LTRIM$(STR$(dcgFakeSeq)), 5)) + "," + wnJsonField("username", authorName) + "," + wnJsonPair("global_name", "null")
    IF isBot THEN a = a + "," + wnJsonPair("bot", "true")
    a = a + "}"
    m = "{" + wnJsonField("id", id) + "," + wnJsonPair("type", "0") + "," + wnJsonField("channel_id", channelId) + "," + wnJsonPair("author", a)
    m = m + "," + wnJsonField("content", text) + "," + wnJsonPair("mentions", "[]") + "," + wnJsonPair("attachments", "[]") + "," + wnJsonPair("embeds", "[]") + "}"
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

' An event of the gateway in record mode: its word or name, and its data as
' JSON: DiscordFakeEvent "join", "{'guild_id':'400','user':{'id':'5'}}".
SUB DiscordFakeEvent (eventName AS STRING, json AS STRING)
    DIM t AS STRING, bits AS LONG
    IF NOT dcEventRow(eventName, t, bits) THEN t = UCASE$(eventName)
    DiscordFakeGateway "@" + t + " " + dcJson$(json)
END SUB

' Somebody uses a slash command in record mode. optionsJson$ is the list of
' the API: "[{'name':'sides','type':4,'value':20}]".
SUB DiscordFakeSlash (cmdName AS STRING, OPTIONAL optionsJson AS STRING = "", OPTIONAL channelId AS STRING = "200", OPTIONAL userId AS STRING = "500")
    DIM d AS STRING
    d = wnJsonField("id", "600") + "," + wnJsonField("name", cmdName) + "," + wnJsonPair("type", "1")
    IF optionsJson <> "" THEN d = d + "," + wnJsonPair("options", dcJson$(optionsJson))
    dcFakeInteraction 2, d, channelId, userId
END SUB

' Somebody presses a button in record mode, or with values$ (spaces between)
' chooses in a menu.
SUB DiscordFakePress (customId AS STRING, OPTIONAL values AS STRING = "", OPTIONAL channelId AS STRING = "200", OPTIONAL userId AS STRING = "500")
    DIM d AS STRING
    d = wnJsonField("custom_id", customId) + ","
    IF values = "" THEN d = d + wnJsonPair("component_type", "2") ELSE d = d + wnJsonPair("component_type", "3") + "," + wnJsonPair("values", dcIdList$(values))
    dcFakeInteraction 3, d, channelId, userId
END SUB

' Somebody sends a form in record mode; inputsJson$ has the text of each box:
' "{'name':'Somchai','about':'...'}".
SUB DiscordFakeModal (customId AS STRING, inputsJson AS STRING, OPTIONAL channelId AS STRING = "200", OPTIONAL userId AS STRING = "500")
    DIM c AS STRING, j AS STRING, p AS LONG, v AS STRING, k AS STRING
    j = dcJson$(inputsJson)
    DO
        v = dcNextMember$(j, p, k)
        IF v = "" THEN EXIT DO
        c = c + ",{" + wnJsonPair("type", "18") + "," + wnJsonPair("component", "{" + wnJsonPair("type", "4") + "," + wnJsonPair("custom_id", CHR$(34) + k + CHR$(34)) + "," + wnJsonPair("value", v) + "}") + "}"
    LOOP
    dcFakeInteraction 5, wnJsonField("custom_id", customId) + "," + wnJsonPair("components", "[" + MID$(c, 2) + "]"), channelId, userId
END SUB

' Somebody is typing an option of a slash command in record mode.
SUB DiscordFakeSuggest (cmdName AS STRING, optName AS STRING, typed AS STRING, OPTIONAL channelId AS STRING = "200", OPTIONAL userId AS STRING = "500")
    dcFakeInteraction 4, wnJsonField("id", "600") + "," + wnJsonField("name", cmdName) + "," + wnJsonPair("type", "1") + "," + wnJsonPair("options", "[{" + wnJsonPair("type", "3") + "," + wnJsonField("name", optName) + "," + wnJsonField("value", typed) + "," + wnJsonPair("focused", "true") + "}]"), channelId, userId
END SUB

SUB dcFakeInteraction (kind AS LONG, d AS STRING, channelId AS STRING, userId AS STRING)
    DIM b AS STRING
    dcgFakeSeq = dcgFakeSeq + 1
    b = wnJsonField("id", dcFakeId$) + "," + wnJsonField("application_id", "100") + "," + wnJsonPair("type", dcNum$(kind)) + "," + wnJsonField("token", "token" + dcNum$(dcgFakeSeq))
    b = b + "," + wnJsonField("guild_id", "400") + "," + wnJsonField("channel_id", channelId)
    b = b + "," + wnJsonPair("member", "{" + wnJsonPair("user", "{" + wnJsonField("id", userId) + "," + wnJsonField("username", "tester") + "}") + "," + wnJsonField("permissions", "3072") + "}")
    b = b + "," + wnJsonField("app_permissions", "3072") + "," + wnJsonPair("data", "{" + d + "}")
    IF kind = 3 THEN b = b + "," + wnJsonPair("message", "{" + wnJsonField("id", "700") + "}")
    DiscordFakeGateway "@INTERACTION_CREATE {" + b + "}"
END SUB

'-------------------------------------------------------------------------------
' The module's own
'-------------------------------------------------------------------------------

' Takes the next waiting message or interaction as the one of this turn. A
' button press that was not answered is answered first (deferred update), and
' suggestions are sent.
FUNCTION dcNext%
    dcNext% = 0
    IF dcgAnswered = 0 THEN
        IF dcgType = 3 THEN dcCallback 6, ""
        IF dcgType = 5 AND DiscordMessageId$ <> "" THEN dcCallback 6, ""
        IF dcgType = 4 THEN dcCallback 8, wnJsonPair("choices", "[" + dcgSug + "]")
    END IF
    dcgSug = "": dcgSugN = 0
    dcgMsg = "": dcgKind = "": dcgAnswered = 0: dcgType = 0: dcgName = "": dcgCmdRead = 0: dcgTalk = ""
    IF dcgQN = 0 OR dcgStop THEN EXIT FUNCTION
    dcgQHead = dcgQHead + 1: dcgQN = dcgQN - 1
    dcgMsg = dcgQ(dcgQHead): dcgKind = dcgQKind(dcgQHead)
    IF LEFT$(dcgKind, 6) = "event:" THEN dcgEvent = MID$(dcgKind, 7): dcgKind = "event": dcgVoiceBefore = dcgQId(dcgQHead)
    dcgQ(dcgQHead) = ""
    IF dcgQN = 0 THEN dcgQHead = 0
    IF dcgKind = "interaction" THEN
        dcgType = dcBits(dcGet("type"))
        dcgName = LCASE$(dcGet("data.name"))
        IF dcgType = 3 OR dcgType = 5 THEN dcgName = dcGet("data.custom_id")
    END IF
    dcNext% = -1
END FUNCTION

' Puts a message or interaction in the queue (what is no JSON object gets no turn).
SUB dcQueue (kind AS STRING, json AS STRING, id AS STRING)
    DIM i AS LONG, room AS LONG, k AS STRING
    IF NOT dcNextName(json, i, k) THEN EXIT SUB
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
    dcWho$ = "author"
    IF dcgKind <> "event" AND dcgKind <> "interaction" THEN EXIT FUNCTION
    IF dcValue$(dcgMsg, "member.user") <> "" THEN dcWho$ = "member.user": EXIT FUNCTION
    IF dcgKind = "interaction" OR dcMember$(dcgMsg, "user") <> "" THEN dcWho$ = "user": EXIT FUNCTION
    IF dcMember$(dcgMsg, "inviter") <> "" THEN dcWho$ = "inviter": EXIT FUNCTION
    IF dcMember$(dcgMsg, "creator") <> "" THEN dcWho$ = "creator"
END FUNCTION

' Answers the interaction of this turn: type 4 (a message), 5 (a message
' later), 6 (deferred update), 7 (update the message), 8 (suggestions) or 9 (a
' form); d is the inside of "data".
SUB dcCallback (kind AS LONG, d AS STRING)
    DIM b AS STRING, r AS STRING
    IF dcgKind <> "interaction" OR dcgAnswered THEN
        b = dcPack$("") ' its files are gone too
        dcgBodyType = "": dcgOk = 0: dcgStatus = -1
        IF dcgAnswered THEN dcgError = "this interaction was answered already" ELSE dcgError = "this turn is not an interaction"
        EXIT SUB
    END IF
    dcgAnswered = -1
    b = "{" + wnJsonPair("type", LTRIM$(STR$(kind)))
    IF d <> "" THEN b = b + "," + wnJsonPair("data", "{" + d + "}")
    r = dcApi("POST", "/interactions/" + dcGet("id") + "/" + dcGet("token") + "/callback", dcPack$(b + "}"))
END SUB

' Adds a button to the row being made (a new row after 5).
SUB dcAddComponent (obj AS STRING)
    dcCloseSelect
    IF dcgRowN >= 5 THEN DiscordButtonRow
    IF dcgRow <> "" THEN dcgRow = dcgRow + ","
    dcgRow = dcgRow + obj: dcgRowN = dcgRowN + 1
END SUB

' ,"components":[...] of the buttons made so far ("" when none); they are
' gone after this.
FUNCTION dcComponentsJson$
    DiscordButtonRow
    IF dcgRows = "" AND dcgNoRows = 0 THEN EXIT FUNCTION
    dcgNoRows = 0
    dcComponentsJson$ = "," + wnJsonPair("components", "[" + dcgRows + "]")
    dcgRows = "": dcgRowsN = 0
END FUNCTION

' Seconds that only grow (the fake clock in record mode).
FUNCTION dcNow#
    STATIC last AS DOUBLE, add AS DOUBLE
    DIM t AS DOUBLE
    IF dcgRec THEN dcNow# = dcgFakeNow: EXIT FUNCTION
    t = TIMER(.001)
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
        dcGwSend "{" + wnJsonPair("op", "1") + "," + wnJsonPair("d", dcgSeq) + "}"
    END IF
    dcSendPresence
END SUB

' Opens the connection: the URL from GET /gateway/bot (asked again when it
' does not work), or the resume URL of the session.
SUB dcGwConnect
    DIM r AS STRING, url AS STRING
    dcNeedToken
    IF dcgResumeFails >= 3 THEN dcgGwUrl = ""
    IF dcgGwUrl = "" THEN
        r = dcApi("GET", "/gateway/bot", "")
        IF dcgStatus = 401 THEN PRINT "discord: the bot token was refused (" + dcgError + ")": SYSTEM 1
        IF NOT dcgOk THEN dcGwRetry: EXIT SUB
        dcgGwUrl = dcField$(r, "url")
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
        dcAuto "{" + wnJsonPair("op", "10") + "," + wnJsonPair("d", "{" + wnJsonPair("heartbeat_interval", "41250") + "}") + "}"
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
    IF LEFT$(f, 1) = "@" AND INSTR(f, " ") > 0 THEN f = dcFakeDispatch$(MID$(f, 2, INSTR(f, " ") - 2), MID$(f, INSTR(f, " ") + 1))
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
    IF code = 4014 AND (dcgEventBits AND 2) <> 0 THEN msg = msg + "; the events join, leave and member need Server Members Intent there"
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
    DIM op AS LONG
    IF NOT dcgRec THEN Ws_Send dcgGw, frame: EXIT SUB
    dcRecord "SEND", "gateway", "", frame
    op = dcBits(dcMember$(frame, "op"))
    SELECT CASE op
        CASE 1
            IF dcgFakeNoAck THEN dcgFakeNoAck = 0 ELSE dcAuto "{" + wnJsonPair("op", "11") + "}"
        CASE 2
            dcgFakeSessions = dcgFakeSessions + 1
            dcgFakeS = 1
            dcAuto "{" + wnJsonPair("op", "0") + "," + wnJsonPair("s", "1") + "," + wnJsonField("t", "READY") + "," + wnJsonPair("d", "{" + wnJsonPair("v", "10") + "," + wnJsonField("session_id", "fake-session-" + LTRIM$(STR$(dcgFakeSessions))) + "," + wnJsonField("resume_gateway_url", "wss://resume.fake.gateway") + "," + wnJsonPair("user", "{" + wnJsonField("id", "100") + "," + wnJsonField("username", "testbot") + "," + wnJsonPair("bot", "true") + "}") + "," + wnJsonPair("application", "{" + wnJsonField("id", "100") + "}") + "," + wnJsonPair("guilds", "[]") + "}") + "}"
        CASE 6
            dcgFakeS = dcgFakeS + 1
            dcAuto "{" + wnJsonPair("op", "0") + "," + wnJsonPair("s", LTRIM$(STR$(dcgFakeS))) + "," + wnJsonField("t", "RESUMED") + "," + wnJsonPair("d", "{}") + "}"
    END SELECT
END SUB

' Something the fake gateway says by itself.
SUB dcAuto (frame AS STRING)
    IF dcgAutoN < 32 THEN dcgAutoN = dcgAutoN + 1: dcgAuto(dcgAutoN) = frame
END SUB

' A dispatch of the fake gateway with the next sequence number.
FUNCTION dcFakeDispatch$ (t AS STRING, d AS STRING)
    dcgFakeS = dcgFakeS + 1
    dcFakeDispatch$ = "{" + wnJsonPair("op", "0") + "," + wnJsonPair("s", LTRIM$(STR$(dcgFakeS))) + "," + wnJsonField("t", t) + "," + wnJsonPair("d", d) + "}"
END FUNCTION

' What a frame of the gateway says. Only its outer members are read here: the
' message itself is parsed when it has its turn, and what the bot does not want
' (for a server that is megabytes) is not read at all.
SUB dcGwHandle (frame AS STRING)
    DIM p AS LONG, z AS LONG, k AS STRING, v AS STRING, op AS LONG, t AS STRING, s AS STRING, d AS STRING
    DIM j AS DOUBLE, b AS STRING
    op = -1
    DO WHILE dcNextName(frame, p, k)
        IF k = "d" AND op = 0 AND t <> "" AND s <> "" THEN
            IF NOT dcWanted(t) THEN EXIT DO
        END IF
        z = dcValueEnd&(frame, p)
        IF z < p THEN EXIT DO ' the frame is broken off
        v = MID$(frame, p, z - p + 1): p = z + 1
        SELECT CASE k
            CASE "op": op = dcBits(v)
            CASE "t": t = dcText$(v)
            CASE "s": s = dcText$(v)
            CASE "d": d = v
        END SELECT
    LOOP
    SELECT CASE op
        CASE 10 ' Hello: start the heartbeat, then Identify or Resume
            dcgHb = dcNumber(dcField$(d, "heartbeat_interval")) / 1000
            IF dcgRec THEN j = 1 ELSE j = dcRandom
            dcgNextHb = dcNow + dcgHb * j
            dcgAcked = -1
            IF dcgResuming THEN
                b = "{" + wnJsonField("token", dcgToken) + "," + wnJsonField("session_id", dcgSession) + "," + wnJsonPair("seq", dcgSeq) + "}"
                dcGwSend "{" + wnJsonPair("op", "6") + "," + wnJsonPair("d", b) + "}"
            ELSE
                b = "{" + wnJsonField("token", dcgToken) + "," + wnJsonPair("intents", LTRIM$(STR$(dcgIntents OR dcgEventBits)))
                b = b + "," + wnJsonPair("properties", "{" + wnJsonField("os", "qbnex") + "," + wnJsonField("browser", "qbnex-discord") + "," + wnJsonField("device", "qbnex-discord") + "}")
                IF dcgPres <> "" THEN b = b + "," + wnJsonPair("presence", dcgPres): dcgPresDue = 0
                b = b + "}"
                dcGwSend "{" + wnJsonPair("op", "2") + "," + wnJsonPair("d", b) + "}"
            END IF
        CASE 11 ' heartbeat ACK
            dcgAcked = -1
        CASE 1 ' a heartbeat asked for now
            dcGwSend "{" + wnJsonPair("op", "1") + "," + wnJsonPair("d", dcgSeq) + "}"
        CASE 7 ' reconnect and resume
            dcGwDrop 4000, "reconnect", -1
        CASE 9 ' invalid session: d says whether it can be resumed
            IF d = "true" THEN dcGwDrop 4000, "invalid session", -1 ELSE dcGwDrop 1000, "invalid session", 0
            dcgBackoff = 0
            IF NOT dcgRec THEN dcgRetryAt = dcNow + 1 + dcRandom * 4
        CASE 0 ' a dispatch
            IF dcBits(s) > 0 THEN dcgSeq = s
            IF dcgRec AND dcBits(s) > dcgFakeS THEN dcgFakeS = dcBits(s)
            dcDispatch t, d
    END SELECT
END SUB

' -1 when the bot does something with a dispatch of this type.
FUNCTION dcWanted% (t AS STRING)
    dcWanted% = -1
    SELECT CASE t
        CASE "MESSAGE_CREATE", "INTERACTION_CREATE", "READY", "RESUMED", "VOICE_STATE_UPDATE": EXIT FUNCTION
    END SELECT
    IF INSTR(dcgEvents, " " + t + " ") > 0 OR dcLearns(t) THEN EXIT FUNCTION
    dcWanted% = 0
END FUNCTION

' A dispatch of the type t; d is its data, JSON text.
SUB dcDispatch (t AS STRING, d AS STRING)
    DIM u AS STRING, k AS STRING, b AS STRING, ch AS STRING, i AS LONG
    IF LEFT$(t, 6) = "GUILD_" OR LEFT$(t, 8) = "CHANNEL_" OR LEFT$(t, 7) = "THREAD_" THEN dcgTmN = 0: dcgTmNext = 0
    SELECT CASE t
        CASE "READY"
            dcgSession = dcField$(d, "session_id"): dcgResumeUrl = dcField$(d, "resume_gateway_url")
            u = dcMember$(d, "user")
            dcgBotId = dcField$(u, "id"): dcgBotName = dcField$(u, "username")
            dcgAppId = dcField$(dcMember$(d, "application"), "id")
            dcgReady = -1: dcgResuming = 0: dcgBackoff = 0: dcgResumeFails = 0: dcgStarted = -1
            dcDropGuild "" ' a new session tells everything again
        CASE "RESUMED"
            dcgReady = -1: dcgResuming = 0: dcgBackoff = 0: dcgResumeFails = 0
        CASE "MESSAGE_CREATE"
            IF dcForBot(d) THEN dcQueue "message", d, ""
        CASE "INTERACTION_CREATE"
            dcQueue "interaction", d, ""
        CASE ELSE
            IF t = "VOICE_STATE_UPDATE" THEN
                k = dcText$(dcMember$(d, "guild_id")): ch = dcText$(dcMember$(d, "channel_id"))
                u = "v:" + k + ":" + dcText$(dcMember$(d, "user_id"))
                i = dcFind&(u)
                IF i THEN b = dcgStValue(i)
                IF ch = "" THEN dcDrop u ELSE dcKeep u, ch, k, 0
            ELSEIF dcLearns(t) THEN
                dcLearn t, d
            END IF
            IF INSTR(dcgEvents, " " + t + " ") = 0 THEN EXIT SUB
            IF LEFT$(t, 8) = "MESSAGE_" OR t = "TYPING_START" THEN
                IF NOT dcForBot(d) THEN EXIT SUB
            END IF
            dcQueue "event:" + t, d, b
    END SELECT
END SUB

' -1 when a message, or an event about one, comes to the loop: it is in a watched
' channel, and not of a bot or webhook (DiscordIgnoreBots).
FUNCTION dcForBot% (d AS STRING)
    DIM p AS LONG, k AS STRING, v AS STRING, ch AS STRING, bot AS LONG
    dcForBot% = 0
    DO
        v = dcNextMember$(d, p, k)
        IF v = "" THEN EXIT DO
        SELECT CASE k
            CASE "channel_id": ch = dcText$(v)
            CASE "webhook_id": bot = -1
            CASE "author": IF dcMember$(v, "bot") = "true" THEN bot = -1
            CASE "member": IF dcMember$(dcMember$(v, "user"), "bot") = "true" THEN bot = -1
            CASE "user_id": IF v <> "null" AND dcText$(v) = dcgBotId THEN bot = -1
        END SELECT
    LOOP
    IF bot = 0 OR dcgSkipBots = 0 THEN dcForBot% = dcWatched(ch)
END FUNCTION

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
    DIM ids(1 TO 100) AS STRING, txt(1 TO 100) AS STRING, skip AS LONG
    DIM first AS LONG, limit AS LONG, room AS LONG, after AS STRING, id AS STRING
    first = dcgQN
    dcgLastRound = TIMER
    IF NOT dcgStarted THEN
        dcNeedToken
        r = dcApi("GET", "/users/@me", "")
        IF dcgStatus = 401 THEN PRINT "discord: the bot token was refused (" + dcgError + ")": SYSTEM 1
        IF NOT dcgOk THEN dcGwRetry: EXIT SUB
        dcgBotId = dcField$(r, "id"): dcgBotName = dcField$(r, "username")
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
                                skip = (dcValue$(txt(k), "author.bot") = "true" OR dcMember$(txt(k), "webhook_id") <> "")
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
                    IF MID$(answer, start, 4) = wnJsonText("id") AND LEFT$(rest, 1) = ":" THEN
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
    IF dcgKind <> "message" THEN EXIT FUNCTION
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

' The command of this turn, kept until the next one or another prefix.
SUB dcReadCommand
    dcgCmdText = dcCommandText$
    dcgCmd = LCASE$(dcFirstWord$(dcgCmdText))
    dcgCmdRead = -1
END SUB

' Sends a message to a channel: text, the embeds made, extra pairs.
SUB dcPostMessage (channelId AS STRING, text AS STRING, extra AS STRING)
    DIM b AS STRING, r AS STRING
    IF dcRefuse(-1) THEN EXIT SUB
    b = "{" + wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(0, -1)
    IF extra <> "" THEN b = b + "," + extra
    r = dcApi("POST", "/channels/" + channelId + "/messages", dcPack$(b + "}"))
    dcTakeSent
END SUB

' The message was not sent: what was made for it does not go with the next.
SUB dcDropExtras
    dcgRows = "": dcgRowsN = 0: dcgRow = "": dcgRowN = 0: dcgSe = "": dcgNoRows = 0
    dcDropCards
END SUB

' The same without the buttons and menus.
SUB dcDropCards
    DIM i AS LONG
    FOR i = 1 TO dcgFlN: dcgFlData(i) = "": NEXT
    dcgFlN = 0: dcgPoll = "": dcgPollAnswers = "": dcgPollN = 0: dcgFlags = 0: dcgTts = 0: dcgBad = ""
    dcgEmN = 0: dcgSentId = "": dcgDropped = 0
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
    dcgSentId = ""
    IF dcgOk THEN dcgSentId = dcField$(dcgAnswer, "id")
END SUB

' ,"embeds":[...] of the embeds made so far ("" when none); they are gone
' after this.
FUNCTION dcEmbedsJson$
    DIM e AS STRING, o AS STRING, i AS LONG
    IF dcgEmN = 0 THEN EXIT FUNCTION
    FOR i = 1 TO dcgEmN
        o = ""
        IF dcgEmTitle(i) <> "" THEN o = o + "," + wnJsonField("title", dcgEmTitle(i))
        IF dcgEmDesc(i) <> "" THEN o = o + "," + wnJsonField("description", dcgEmDesc(i))
        IF dcgEmUrl(i) <> "" THEN o = o + "," + wnJsonField("url", dcgEmUrl(i))
        IF dcgEmColor(i) >= 0 THEN o = o + "," + wnJsonPair("color", LTRIM$(STR$(dcgEmColor(i))))
        IF dcgEmAuthor(i) <> "" THEN o = o + "," + wnJsonPair("author", "{" + wnJsonField("name", dcgEmAuthor(i)) + dcMaybe$("url", dcgEmAuthorUrl(i)) + dcMaybe$("icon_url", dcgEmAuthorIcon(i)) + "}")
        IF dcgEmFields(i) <> "" THEN o = o + "," + wnJsonPair("fields", "[" + dcgEmFields(i) + "]")
        IF dcgEmThumb(i) <> "" THEN o = o + "," + wnJsonPair("thumbnail", "{" + wnJsonField("url", dcgEmThumb(i)) + "}")
        IF dcgEmImage(i) <> "" THEN o = o + "," + wnJsonPair("image", "{" + wnJsonField("url", dcgEmImage(i)) + "}")
        IF dcgEmFooter(i) <> "" THEN o = o + "," + wnJsonPair("footer", "{" + wnJsonField("text", dcgEmFooter(i)) + dcMaybe$("icon_url", dcgEmFooterIcon(i)) + "}")
        o = o + dcMaybe$("timestamp", dcgEmTime(i))
        IF i > 1 THEN e = e + ","
        e = e + "{" + MID$(o, 2) + "}"
    NEXT
    dcgEmN = 0
    dcEmbedsJson$ = "," + wnJsonPair("embeds", "[" + e + "]")
END FUNCTION

' "allowed_mentions":{"parse":[...]}
FUNCTION dcMentionsJson$
    DIM p AS STRING
    IF INSTR(dcgMentions, "users") THEN p = p + "," + wnJsonText("users")
    IF INSTR(dcgMentions, "roles") THEN p = p + "," + wnJsonText("roles")
    IF INSTR(dcgMentions, "everyone") THEN p = p + "," + wnJsonText("everyone")
    dcMentionsJson$ = wnJsonPair("allowed_mentions", "{" + wnJsonPair("parse", "[" + MID$(p, 2) + "]") + "}")
END FUNCTION

' A request to a route of the API with the bot token.
FUNCTION dcApi$ (verb AS STRING, route AS STRING, body AS STRING)
    IF dcgToken = "" AND NOT dcgRec THEN dcgBodyType = "": dcgReason = "": dcFail "no bot token (DiscordToken token$)": EXIT FUNCTION
    dcSend verb, dcgBase + route, body, 0
    dcApi$ = dcgAnswer
END FUNCTION

' One request (again after a 429, up to 3 times). noAuth: a webhook.
SUB dcSend (verb AS STRING, url AS STRING, body AS STRING, noAuth AS LONG)
    DIM hd AS STRING, tries AS LONG, ra AS DOUBLE, lf AS STRING, bucket AS STRING
    lf = CHR$(10)
    hd = "User-Agent: DiscordBot (https://github.com/thirawat27/discord.bas, " + dcgVersion + ")"
    IF NOT noAuth THEN hd = "Authorization: Bot " + dcgToken + lf + hd
    IF dcgBodyType = "" THEN dcgBodyType = "application/json"
    IF body <> "" THEN hd = hd + lf + "Content-Type: " + dcgBodyType
    IF dcgReason <> "" THEN hd = hd + lf + "X-Audit-Log-Reason: " + dcUrlPart$(Utf8_Left(dcgReason, 512))
    dcgBodyType = "": dcgReason = ""
    ' what the bot changes is looked up again
    IF verb <> "GET" AND INSTR(url, "/messages") + INSTR(url, "/interactions/") + INSTR(url, "/webhooks/") = 0 THEN dcgTmN = 0: dcgTmNext = 0
    DO
        IF NOT dcRaw(verb, url, body, hd) THEN EXIT DO ' a limit that is known already
        IF dcgStatus <> 429 THEN EXIT DO
        ra = dcNumber(dcField$(dcgAnswer, "retry_after"))
        ' the network in front of Discord: no JSON, only a header
        IF ra = 0 AND dcgRec = 0 THEN ra = dcNumber(Http_Header("retry-after"))
        IF ra <= 0 THEN ra = 1
        IF ra > dcgMaxWait THEN ' minutes (renaming a channel again and again): the bot goes on
            dcgError = dcgError + " (try again in" + STR$(INT(ra) + 1) + " seconds)"
            IF dcgRec THEN EXIT DO
            bucket = Http_Header("x-ratelimit-bucket")
            IF bucket = "" OR Http_Header("x-ratelimit-global") <> "" THEN dcgNotBefore = dcNow + ra ELSE dcBucketNote verb, url, bucket, "0", ra
            EXIT DO
        END IF
        tries = tries + 1
        IF tries > 3 THEN EXIT DO
        dcSleep ra
    LOOP
END SUB

' One request: to the network, or kept in record mode. 0 when it was not made,
' because a rate limit lasts too long.
FUNCTION dcRaw% (verb AS STRING, url AS STRING, body AS STRING, hd AS STRING)
    DIM st AS LONG, remain AS STRING
    dcRaw% = 0
    IF dcgRec THEN
        dcRecord verb, url, hd, body
        dcgAnswer = dcFakeAnswer$(verb, url, body, st)
        dcgStatus = st
    ELSE
        ' a bucket was empty: wait until it fills again (answers to interactions
        ' have a limit of their own and only 3 seconds)
        IF INSTR(url, "/interactions/") = 0 THEN
            IF dcTooLong(dcgNotBefore - dcNow) THEN EXIT FUNCTION
            IF dcTooLong(dcBucketLeft(verb, url)) THEN EXIT FUNCTION
        END IF
        ' 30 seconds, and a second more for every 100 KB of files
        dcgAnswer = Http_Request(verb, url, body, hd, 30000 + (LEN(body) + dcgComing) \ 100)
        dcgStatus = Http_Status
    END IF
    dcRaw% = -1
    dcgOk = 0: dcgError = ""
    IF dcgStatus = -1 THEN
        IF dcgRec THEN dcgError = "no answer" ELSE dcgError = "no answer: " + LastError
        EXIT FUNCTION
    END IF
    IF dcgStatus >= 200 AND dcgStatus < 300 THEN
        dcgOk = -1
    ELSE
        dcgError = dcField$(dcgAnswer, "message")
        IF dcgError = "" THEN dcgError = "HTTP" + STR$(dcgStatus)
    END IF
    IF dcgDropped AND dcgEmN = 0 AND dcgStatus <> 429 THEN ' the message with too many embeds
        IF dcgOk THEN dcgError = "more than 10 embeds: the rest were dropped"
        dcgDropped = 0
    END IF
    IF NOT dcgRec AND dcgStatus <> 429 THEN ' after a 429 dcSend waits retry_after
        remain = Http_Header("x-ratelimit-remaining")
        ' (and a little more: the clocks are not the same)
        IF Http_Header("x-ratelimit-bucket") <> "" THEN
            dcBucketNote verb, url, Http_Header("x-ratelimit-bucket"), remain, dcNumber(Http_Header("x-ratelimit-reset-after"))
        ELSEIF remain = "0" THEN
            dcgNotBefore = dcNow + dcNumber(Http_Header("x-ratelimit-reset-after")) + 0.06
        END IF
    END IF
END FUNCTION

' The answer to a request in record mode; st gets its status.
FUNCTION dcFakeAnswer$ (verb AS STRING, url AS STRING, body AS STRING, st AS LONG)
    DIM i AS LONG, k AS LONG, a AS STRING, ch AS STRING, p AS LONG, route AS STRING
    DIM content AS STRING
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
        dcFakeAnswer$ = "{" + wnJsonField("id", "100") + "," + wnJsonField("username", "testbot") + "," + wnJsonPair("bot", "true") + "}"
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
    IF dcgFakeMaking THEN ' what was made has an id
        dcgFakeSeq = dcgFakeSeq + 1
        dcFakeAnswer$ = "{" + wnJsonField("id", dcFakeId$) + "," + wnJsonField("code", "fake" + dcNum$(dcgFakeSeq)) + "," + wnJsonPair("message", "{" + wnJsonField("id", dcFakeId$) + "}") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "POST" AND (RIGHT$(route, 9) = "/messages" OR INSTR(url, "wait=true") > 0) THEN
        dcgFakeSeq = dcgFakeSeq + 1
        ch = ""
        p = INSTR(route, "/channels/")
        IF p THEN ch = MID$(route, p + 10, INSTR(p + 10, route, "/") - p - 10)
        content = dcField$(dcFakePayload$(body), "content")
        dcFakeAnswer$ = "{" + wnJsonField("id", dcFakeId$) + "," + wnJsonField("channel_id", ch) + "," + wnJsonField("content", content) + "}"
        EXIT FUNCTION
    END IF
    IF verb = "GET" AND route = "/applications/@me" THEN
        dcFakeAnswer$ = "{" + wnJsonField("id", "100") + "," + wnJsonField("name", "testbot") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "GET" AND route = "/gateway/bot" THEN
        dcFakeAnswer$ = "{" + wnJsonField("url", "wss://gateway.discord.gg") + "," + wnJsonPair("shards", "1") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "POST" AND route = "/users/@me/channels" THEN
        dcFakeAnswer$ = "{" + wnJsonField("id", "300") + "," + wnJsonPair("type", "1") + "}"
        EXIT FUNCTION
    END IF
    IF verb = "PATCH" THEN
        p = _INSTRREV(route, "/")
        content = dcField$(dcFakePayload$(body), "content")
        dcFakeAnswer$ = "{" + wnJsonField("id", MID$(route, p + 1)) + "," + wnJsonField("content", content) + "}"
        EXIT FUNCTION
    END IF
    st = 204
    dcFakeAnswer$ = ""
END FUNCTION

' The JSON of a request with files: its first part.
FUNCTION dcFakePayload$ (body AS STRING)
    DIM p AS LONG, brk AS STRING
    dcFakePayload$ = body
    IF LEFT$(body, 2) <> "--" THEN EXIT FUNCTION
    brk = CHR$(13) + CHR$(10)
    p = INSTR(body, brk + brk) + 4
    dcFakePayload$ = MID$(body, p, INSTR(p, body, brk + "--") - p)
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
    IF dcgMsg <> "" THEN dcGet$ = dcField$(dcgMsg, path)
END FUNCTION

' text for a part of a URL path: UTF-8 bytes and signs as %XX; the : of a
' custom emoji stays.
FUNCTION dcUrlPart$ (text AS STRING)
    DIM r AS STRING, rest AS STRING, p AS LONG
    rest = text
    DO
        p = INSTR(rest, ":")
        IF p = 0 THEN EXIT DO
        r = r + wnUrlEncode$(LEFT$(rest, p - 1)) + ":"
        rest = MID$(rest, p + 1)
    LOOP
    dcUrlPart$ = r + wnUrlEncode$(rest)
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

' ,"name":"text" ("" when there is no text)
FUNCTION dcMaybe$ (pname AS STRING, text AS STRING)
    IF text <> "" THEN dcMaybe$ = "," + wnJsonField(pname, text)
END FUNCTION

' 0 to 1 from the clock: RND would take numbers from the program's own row.
FUNCTION dcRandom#
    dcRandom# = ((TIMER(.001) * 1000#) MOD 1000) / 1000#
END FUNCTION

' Waits, except in record mode. A long wait keeps the heartbeat of the gateway
' going; what comes meanwhile waits for its turn.
SUB dcSleep (seconds AS DOUBLE)
    DIM ends AS DOUBLE
    IF dcgRec THEN EXIT SUB
    ends = dcNow + seconds
    DO WHILE dcgGwOn <> 0 AND ends - dcNow > 1
        dcGwStep
        _DELAY 0.25
    LOOP
    IF ends > dcNow THEN _DELAY ends - dcNow
END SUB

' A rate limit of w seconds: waits, or refuses the request (-1) when that is
' longer than a minute.
FUNCTION dcTooLong% (w AS DOUBLE)
    dcTooLong% = 0
    IF w <= 0 THEN EXIT FUNCTION
    IF w <= dcgMaxWait THEN dcSleep w: EXIT FUNCTION
    dcFail "rate limited, not sent: try again in" + STR$(INT(w) + 1) + " seconds"
    dcgStatus = 429
    dcTooLong% = -1
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: parts of messages and commands
'-------------------------------------------------------------------------------

' Something made for the next message cannot be sent: the message is refused
' with the first reason.
SUB dcBadPart (why AS STRING)
    IF dcgBad = "" THEN dcgBad = why
    dcgOk = 0: dcgStatus = -1: dcgError = why
END SUB

' The same for the next command.
SUB dcBadCommand (why AS STRING)
    IF dcgCmBad = "" THEN dcgCmBad = why
    dcgOk = 0: dcgStatus = -1: dcgError = why
END SUB

' -1 when what was made for the message is over a limit of Discord: nothing is
' sent then. rows: buttons and menus go with this message too.
FUNCTION dcRefuse% (rows AS LONG)
    DIM i AS LONG, why AS STRING, total AS LONG
    dcRefuse% = 0
    IF rows THEN
        DiscordButtonRow
        IF dcgRowsN > 5 THEN why = "more than 5 rows of buttons and menus"
    END IF
    IF dcgBad <> "" THEN why = dcgBad
    IF why = "" AND dcgPoll <> "" AND dcgPollN = 0 THEN why = "a poll without answers (DiscordPollAnswer)"
    FOR i = 1 TO dcgEmN
        IF why = "" THEN why = dcEmbedProblem$(i, total)
    NEXT
    IF why = "" AND total > 6000 THEN why = "the embeds of one message have more than 6000 characters"
    IF why = "" THEN EXIT FUNCTION
    IF rows THEN dcDropExtras ELSE dcDropCards
    dcFail why
    dcRefuse% = -1
END FUNCTION

' What is too long in embed i ("" when nothing); total grows by its length.
FUNCTION dcEmbedProblem$ (i AS LONG, total AS LONG)
    DIM n AS LONG, why AS STRING
    n = Utf8_Len(dcTrim$(dcgEmTitle(i))): total = total + n
    IF n > 256 THEN why = "the title of an embed is longer than 256 characters"
    n = Utf8_Len(dcTrim$(dcgEmDesc(i))): total = total + n
    IF n > 4096 THEN why = "the text of an embed is longer than 4096 characters"
    n = Utf8_Len(dcTrim$(dcgEmFooter(i))): total = total + n
    IF n > 2048 THEN why = "the footer of an embed is longer than 2048 characters"
    n = Utf8_Len(dcTrim$(dcgEmAuthor(i))): total = total + n
    IF n > 256 THEN why = "the author of an embed is longer than 256 characters"
    IF dcgEmFieldN(i) > 25 THEN why = "more than 25 fields in an embed"
    IF dcgEmFieldBad(i) <> "" THEN why = dcgEmFieldBad(i)
    total = total + dcgEmFieldLen(i)
    dcEmbedProblem$ = why
END FUNCTION

' The rest of the message: ,"poll":... ,"attachments":... ,"tts":...
' ,"flags":... poll 0: no poll here.
FUNCTION dcMoreJson$ (flags AS LONG, poll AS LONG)
    DIM r AS STRING, a AS STRING, i AS LONG, f AS LONG
    IF dcgPoll <> "" AND poll <> 0 THEN r = "," + wnJsonPair("poll", "{" + dcgPoll + "," + wnJsonPair("answers", "[" + dcgPollAnswers + "]") + "," + dcgPollEnd + "}")
    dcgPoll = "": dcgPollAnswers = "": dcgPollN = 0
    FOR i = 1 TO dcgFlN
        IF i > 1 THEN a = a + ","
        a = a + "{" + wnJsonPair("id", dcNum$(i - 1)) + "," + wnJsonField("filename", dcgFlName(i))
        IF dcgFlDesc(i) <> "" THEN a = a + "," + wnJsonField("description", dcgFlDesc(i))
        IF dcgFlSpoiler(i) THEN a = a + "," + wnJsonPair("is_spoiler", "true")
        a = a + "}"
    NEXT
    IF a <> "" THEN r = r + "," + wnJsonPair("attachments", "[" + a + "]")
    IF dcgTts THEN r = r + "," + wnJsonPair("tts", "true")
    f = dcgFlags OR flags
    IF f THEN r = r + "," + wnJsonPair("flags", dcNum$(f))
    dcgFlags = 0: dcgTts = 0
    dcMoreJson$ = r
END FUNCTION

' The body of the request: the JSON itself, or with files multipart/form-data
' (the JSON is its part payload_json).
FUNCTION dcPack$ (json AS STRING)
    DIM b AS STRING, mark AS STRING, crlf AS STRING, i AS LONG, k AS LONG, again AS LONG
    IF dcgFlN = 0 THEN dcPack$ = json: EXIT FUNCTION
    crlf = CHR$(13) + CHR$(10)
    DO ' a line that is in none of the files
        k = k + 1: again = 0
        mark = "qbnex-discord-" + dcNum$(k)
        IF INSTR(json, mark) THEN again = -1
        FOR i = 1 TO dcgFlN
            IF INSTR(dcgFlData(i), mark) THEN again = -1
        NEXT
    LOOP WHILE again
    b = "--" + mark + crlf + "Content-Disposition: form-data; name=" + wnJsonText("payload_json") + crlf + "Content-Type: application/json" + crlf + crlf + json + crlf
    FOR i = 1 TO dcgFlN
        b = b + "--" + mark + crlf + "Content-Disposition: form-data; name=" + wnJsonText("files[" + dcNum$(i - 1) + "]") + "; filename=" + CHR$(34) + dcgFlName(i) + CHR$(34) + crlf
        b = b + "Content-Type: " + dcFileType$(dcgFlData(i)) + crlf + crlf + dcgFlData(i) + crlf
        dcgFlData(i) = ""
    NEXT
    dcgFlN = 0
    dcgBodyType = "multipart/form-data; boundary=" + mark
    dcPack$ = b + "--" + mark + "--" + crlf
END FUNCTION

FUNCTION dcFileType$ (bytes AS STRING)
    DIM t AS STRING
    t = dcImageType$(bytes)
    IF t = "" THEN t = "application/octet-stream"
    dcFileType$ = t
END FUNCTION

' "image/png", "image/jpeg" or "image/gif" by the first bytes; "" for others.
FUNCTION dcImageType$ (bytes AS STRING)
    IF LEFT$(bytes, 8) = CHR$(137) + "PNG" + CHR$(13) + CHR$(10) + CHR$(26) + CHR$(10) THEN dcImageType$ = "image/png"
    IF LEFT$(bytes, 3) = CHR$(255) + CHR$(216) + CHR$(255) THEN dcImageType$ = "image/jpeg"
    IF LEFT$(bytes, 6) = "GIF87a" OR LEFT$(bytes, 6) = "GIF89a" THEN dcImageType$ = "image/gif"
END FUNCTION

' Reads a whole file; 0 and dcgError when it is not there or too large.
FUNCTION dcReadFile% (path AS STRING, most AS LONG, bytes AS STRING)
    DIM f AS LONG, n AS _INTEGER64
    dcReadFile% = 0
    IF path = "" THEN dcgError = "no file name": EXIT FUNCTION
    IF NOT _FILEEXISTS(path) THEN dcgError = "no such file: " + path: EXIT FUNCTION
    f = FREEFILE
    OPEN path FOR BINARY ACCESS READ AS #f
    n = LOF(f)
    IF n > most THEN
        CLOSE #f
        dcgError = "the file is larger than" + STR$(most \ 1024) + " KB: " + path
        EXIT FUNCTION
    END IF
    bytes = SPACE$(n)
    GET #f, , bytes
    CLOSE #f
    dcReadFile% = -1
END FUNCTION

' The emoji object of a button or menu: "👍", "name:id" or "<a:name:id>".
FUNCTION dcEmoji$ (emoji AS STRING)
    DIM e AS STRING, p AS LONG, moving AS LONG
    e = emoji
    IF LEFT$(e, 1) = "<" AND RIGHT$(e, 1) = ">" THEN e = MID$(e, 2, LEN(e) - 2)
    IF LEFT$(e, 2) = "a:" AND INSTR(3, e, ":") > 0 THEN moving = -1: e = MID$(e, 3)
    IF LEFT$(e, 1) = ":" THEN e = MID$(e, 2)
    p = INSTR(e, ":")
    IF p = 0 THEN dcEmoji$ = "{" + wnJsonField("name", e) + "}": EXIT FUNCTION
    e = wnJsonField("name", LEFT$(e, p - 1)) + "," + wnJsonField("id", MID$(e, p + 1))
    IF moving THEN e = e + "," + wnJsonPair("animated", "true")
    dcEmoji$ = "{" + e + "}"
END FUNCTION

' The emoji of an answer of a poll: only the id, or only the name.
FUNCTION dcPollEmoji$ (emoji AS STRING)
    DIM p AS LONG, e AS STRING
    e = emoji
    IF LEFT$(e, 1) = "<" AND RIGHT$(e, 1) = ">" THEN e = MID$(e, 2, LEN(e) - 2)
    p = _INSTRREV(e, ":")
    IF p THEN dcPollEmoji$ = "{" + wnJsonField("id", MID$(e, p + 1)) + "}" ELSE dcPollEmoji$ = "{" + wnJsonField("name", e) + "}"
END FUNCTION

' Puts the menu being made on its own row.
SUB dcCloseSelect
    DIM s AS STRING
    IF dcgSe = "" THEN EXIT SUB
    s = dcgSe
    IF dcgSeText THEN
        IF dcgSeN = 0 THEN dcBadPart "a menu without options (DiscordSelectOption)"
        s = s + "," + wnJsonPair("options", "[" + dcgSeOptions + "]")
        IF dcgSeMax > dcgSeN AND dcgSeN > 0 THEN dcgSeMax = dcgSeN
        IF dcgSeMin > dcgSeMax THEN dcgSeMin = dcgSeMax
    END IF
    IF dcgSeMin <> 1 THEN s = s + "," + wnJsonPair("min_values", dcNum$(dcgSeMin))
    IF dcgSeMax <> 1 THEN s = s + "," + wnJsonPair("max_values", dcNum$(dcgSeMax))
    dcgSe = ""
    dcAddRow "{" + s + "}"
END SUB

SUB dcAddRow (parts AS STRING)
    IF dcgRows <> "" THEN dcgRows = dcgRows + ","
    dcgRows = dcgRows + "{" + wnJsonPair("type", "1") + "," + wnJsonPair("components", "[" + parts + "]") + "}"
    dcgRowsN = dcgRowsN + 1
END SUB

' Finishes the option being made.
SUB dcCloseOption
    DIM o AS STRING
    IF dcgOp = "" THEN EXIT SUB
    o = dcgOp
    IF dcgOpAuto <> 0 AND dcgOpChoiceN > 0 THEN dcBadCommand "an option has choices or suggestions, not both"
    IF dcgOpChoiceN > 0 THEN o = o + "," + wnJsonPair("choices", "[" + dcgOpChoices + "]")
    IF dcgOpAuto THEN o = o + "," + wnJsonPair("autocomplete", "true")
    IF dcgOps <> "" THEN dcgOps = dcgOps + ","
    dcgOps = dcgOps + "{" + o + "}"
    dcgOp = "": dcgOpKind = 0: dcgOpChoices = "": dcgOpChoiceN = 0: dcgOpAuto = 0
END SUB

' Finishes the options of the subcommand being made.
SUB dcCloseSub
    dcCloseOption
    IF dcgSubN = 0 THEN EXIT SUB
    dcgSubOps(dcgSubN) = dcgOps
    dcgOps = "": dcgOpN = 0: dcgOpLoose = 0
END SUB

' ,"options":[...] and who may use it, of the command made so far; it is gone
' after this. why: what is wrong with it.
FUNCTION dcTakeCommand$ (why AS STRING)
    DIM r AS STRING, i AS LONG, k AS LONG, g AS STRING, n AS LONG, m AS LONG, s AS STRING
    dcCloseSub
    dcCloseOption
    r = dcgOps
    FOR i = 1 TO dcgSubN
        s = ""
        IF dcgSubGroup(i) = "" THEN
            s = dcSubJson$(i)
        ELSE
            FOR k = 1 TO i - 1 ' a group is written where it comes first
                IF dcgSubGroup(k) = dcgSubGroup(i) THEN EXIT FOR
            NEXT
            IF k = i THEN
                g = "": m = 0
                FOR k = i TO dcgSubN
                    IF dcgSubGroup(k) = dcgSubGroup(i) THEN
                        IF m > 0 THEN g = g + ","
                        g = g + dcSubJson$(k): m = m + 1
                    END IF
                NEXT
                IF m > 25 THEN dcBadCommand "more than 25 subcommands in a group"
                dcCheckText dcgSubGroupDesc(i), "group " + dcgSubGroup(i)
                s = "{" + wnJsonPair("type", "2") + "," + wnJsonField("name", dcgSubGroup(i)) + "," + wnJsonField("description", dcgSubGroupDesc(i)) + "," + wnJsonPair("options", "[" + g + "]") + "}"
            END IF
        END IF
        IF s <> "" THEN
            IF n > 0 THEN r = r + ","
            r = r + s: n = n + 1
        END IF
    NEXT
    IF n > 25 THEN dcBadCommand "more than 25 subcommands and groups"
    IF r <> "" THEN r = "," + wnJsonPair("options", "[" + r + "]")
    dcTakeCommand$ = r + dcgCmFor
    why = dcgCmBad
    dcgOps = "": dcgOpN = 0: dcgOpLoose = 0: dcgSubN = 0: dcgCmFor = "": dcgCmBad = ""
END FUNCTION

FUNCTION dcSubJson$ (i AS LONG)
    DIM s AS STRING
    s = wnJsonPair("type", "1") + "," + wnJsonField("name", dcgSubName(i)) + "," + wnJsonField("description", dcgSubDesc(i))
    IF dcgSubOps(i) <> "" THEN s = s + "," + wnJsonPair("options", "[" + dcgSubOps(i) + "]")
    dcSubJson$ = "{" + s + "}"
END FUNCTION

' Names of slash commands and options: 1 to 32 letters, digits, - or _.
SUB dcCheckName (nm AS STRING, what AS STRING)
    DIM i AS LONG, a AS LONG, bad AS LONG
    IF nm = "" OR Utf8_Len(nm) > 32 THEN bad = -1
    FOR i = 1 TO LEN(nm)
        a = ASC(nm, i)
        IF a < 128 AND a <> 45 AND a <> 95 AND NOT ((a >= 48 AND a <= 57) OR (a >= 65 AND a <= 90) OR (a >= 97 AND a <= 122)) THEN bad = -1
    NEXT
    IF bad THEN dcBadCommand "the name of " + what + " has 1 to 32 letters, digits, - or _: " + nm
END SUB

SUB dcCheckText (text AS STRING, what AS STRING)
    IF text = "" OR Utf8_Len(text) > 100 THEN dcBadCommand "the description of " + what + " has 1 to 100 characters"
END SUB

FUNCTION dcCommandRoute$ (guildId AS STRING)
    IF guildId = "" THEN
        dcCommandRoute$ = "/applications/" + dcgAppId + "/commands"
    ELSE
        dcCommandRoute$ = "/applications/" + dcgAppId + "/guilds/" + dcId$(guildId) + "/commands"
    END IF
END FUNCTION

' -1 when the application id is known (asked for once).
FUNCTION dcNeedApp%
    DIM r AS STRING
    IF dcgAppId = "" THEN
        r = dcApi("GET", "/applications/@me", "")
        IF dcgOk THEN dcgAppId = dcField$(r, "id")
    END IF
    IF dcgAppId = "" AND dcgOk THEN dcFail "Discord did not tell the id of the application"
    dcNeedApp% = (dcgAppId <> "")
END FUNCTION

' "0,5": the numbers of kinds of channels; "" when one is unknown.
FUNCTION dcChannelKinds$ (kinds AS STRING)
    DIM rest AS STRING, w AS STRING, r AS STRING, t AS STRING
    rest = LCASE$(kinds)
    DO
        w = dcNextWord$(rest)
        SELECT CASE w
            CASE "": EXIT DO
            CASE "text": t = "0"
            CASE "voice": t = "2"
            CASE "category": t = "4"
            CASE "news": t = "5"
            CASE "stage": t = "13"
            CASE "forum": t = "15"
            CASE "media": t = "16"
            CASE ELSE: EXIT FUNCTION
        END SELECT
        IF r <> "" THEN r = r + ","
        r = r + t
    LOOP
    dcChannelKinds$ = r
END FUNCTION

FUNCTION dcThreadStart$ (threadName AS STRING, minutes AS LONG)
    IF threadName = "" OR Utf8_Len(threadName) > 100 THEN dcFail "the name of a thread has 1 to 100 characters": EXIT FUNCTION
    IF minutes <> 60 AND minutes <> 1440 AND minutes <> 4320 AND minutes <> 10080 THEN dcFail "a thread stays for 60, 1440, 4320 or 10080 minutes": EXIT FUNCTION
    dcThreadStart$ = wnJsonField("name", threadName) + "," + wnJsonPair("auto_archive_duration", dcNum$(minutes))
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: requests
'-------------------------------------------------------------------------------

' A request without a body, with the reason for the audit log.
SUB dcDo (verb AS STRING, route AS STRING, reason AS STRING)
    DIM r AS STRING
    dcgReason = reason
    r = dcApi(verb, route, "")
END SUB

SUB dcPatch (route AS STRING, json AS STRING, reason AS STRING)
    DIM r AS STRING
    dcgReason = reason
    r = dcApi("PATCH", route, json)
END SUB

' A POST that makes something: DiscordNewId is its id.
SUB dcMake (route AS STRING, body AS STRING, reason AS STRING)
    DIM r AS STRING
    dcgNewId = ""
    dcgReason = reason
    dcgFakeMaking = -1
    r = dcApi("POST", route, body)
    dcgFakeMaking = 0
    IF dcgOk THEN dcgNewId = dcField$(r, "id")
END SUB

' The message_reference that makes a message a reply to that of this turn
' ("" when the event has no message).
FUNCTION dcReplyRef$
    IF dcgKind = "interaction" OR DiscordMessageId$ = "" THEN EXIT FUNCTION
    dcReplyRef$ = wnJsonPair("message_reference", "{" + wnJsonField("message_id", DiscordMessageId$) + "," + wnJsonField("channel_id", DiscordChannel$) + "," + wnJsonPair("fail_if_not_exists", "false") + "}")
END FUNCTION

' A long text in pieces. answers: they answer the interaction of this turn
' (the first one answers it, the others follow).
SUB dcSendParts (channelId AS STRING, text AS STRING, ref AS STRING, answers AS LONG, onlyThem AS LONG)
    DIM at AS LONG, piece AS STRING, after AS STRING, b AS STRING, r AS STRING, first AS STRING, st AS LONG
    IF dcRefuse(-1) THEN EXIT SUB
    at = 1: first = ref
    piece = dcPiece$(text, at, 2000)
    DO
        after = dcPiece$(text, at, 2000)
        IF after = "" THEN EXIT DO
        b = wnJsonField("content", piece) + "," + dcMentionsJson$
        IF answers THEN
            dcSayPlain b, onlyThem
        ELSE
            IF first <> "" THEN b = b + "," + first
            IF dcgFlags THEN b = b + "," + wnJsonPair("flags", dcNum$(dcgFlags))
            r = dcApi("POST", "/channels/" + channelId + "/messages", "{" + b + "}")
        END IF
        IF NOT dcgOk THEN
            r = dcgError: st = dcgStatus
            dcDropExtras
            dcgError = r: dcgStatus = st
            EXIT SUB
        END IF
        first = "": piece = after
    LOOP
    IF answers = 0 THEN
        dcPostMessage channelId, piece, first
    ELSEIF dcgAnswered = -1 THEN
        dcFollow piece, onlyThem
    ELSE
        DiscordRespond piece, onlyThem
    END IF
END SUB

' One of the first pieces of a long answer to an interaction.
SUB dcSayPlain (d AS STRING, onlyThem AS LONG)
    DIM b AS STRING, f AS LONG
    f = dcgFlags: b = d
    IF onlyThem THEN f = f OR 64
    IF f <> 0 AND dcgAnswered <> 1 THEN b = b + "," + wnJsonPair("flags", dcNum$(f))
    IF dcgAnswered = 0 THEN
        dcCallback 4, b
    ELSEIF dcgAnswered = 1 THEN
        dcEditOriginal "@original", b
    ELSE
        dcgFakeMaking = -1
        dcSend "POST", dcgBase + dcHookRoute$, "{" + b + "}", -1
        dcgFakeMaking = 0
        IF dcgOk THEN dcgAnswered = -1
    END IF
END SUB

' A follow-up message to the interaction of this turn.
SUB dcFollow (text AS STRING, onlyThem AS LONG)
    DIM d AS STRING, f AS LONG
    IF dcRefuse(-1) THEN EXIT SUB
    IF onlyThem THEN f = 64
    d = wnJsonField("content", text) + dcEmbedsJson$ + dcComponentsJson$ + "," + dcMentionsJson$ + dcMoreJson$(f, -1)
    dcgFakeMaking = -1
    dcSend "POST", dcgBase + dcHookRoute$, dcPack$("{" + d + "}"), -1
    dcgFakeMaking = 0
    IF dcgOk THEN dcgAnswered = -1
    dcTakeSent
END SUB

SUB dcEditOriginal (messageId AS STRING, d AS STRING)
    dcSend "PATCH", dcgBase + dcHookRoute$ + "/messages/" + dcId$(messageId), dcPack$("{" + d + "}"), -1
    IF dcgOk AND dcgAnswered > 0 AND messageId = "@original" THEN dcgAnswered = -1
    dcTakeSent
END SUB

' /webhooks/{application}/{token} of the interaction of this turn.
FUNCTION dcHookRoute$
    DIM a AS STRING
    a = dcGet("application_id")
    IF a = "" THEN a = dcgAppId
    dcHookRoute$ = "/webhooks/" + a + "/" + dcGet("token")
END FUNCTION

' GET a route that is a list, whole.
FUNCTION dcList& (route AS STRING, inside AS STRING)
    DIM r AS STRING
    r = dcApi("GET", route, "")
    dcNewList
    IF NOT dcgOk THEN EXIT FUNCTION
    IF inside <> "" THEN r = dcMember$(r, inside)
    IF NOT dcIsList(r) THEN EXIT FUNCTION
    dcAddItems r
    dcList& = dcgLsN
END FUNCTION

' GET a list in pages of at most most things, until howMany came. way:
' "before" or "after" the id of the last one.
FUNCTION dcPages& (route AS STRING, way AS STRING, start AS STRING, most AS LONG, howMany AS LONG)
    DIM n AS LONG, had AS LONG, u AS STRING, last AS STRING, r AS STRING, id AS STRING
    dcNewList
    last = start
    IF howMany < 1 THEN dcgOk = -1: dcgError = "": EXIT FUNCTION
    DO
        n = howMany - dcgLsN
        IF n > most THEN n = most
        u = route + "?limit=" + dcNum$(n)
        IF last <> "" THEN u = u + "&" + way + "=" + dcId$(last)
        r = dcApi("GET", u, "")
        IF NOT dcgOk THEN EXIT DO
        IF NOT dcIsList(r) THEN EXIT DO
        had = dcgLsN
        dcAddItems r
        IF dcgLsN > howMany THEN dcgLsN = howMany
        IF dcgLsN - had < n THEN EXIT DO
        id = dcField$(dcgLs(dcgLsN), "id")
        IF id = "" THEN id = dcField$(dcgLs(dcgLsN), "user.id")
        IF id = "" OR id = last THEN EXIT DO
        last = id
    LOOP UNTIL dcgLsN >= howMany
    dcPages& = dcgLsN
END FUNCTION

SUB dcNewList
    dcgLsN = 0
END SUB

' -1 when an answer is a JSON array ("" too: an empty one); else the request
' did not work.
FUNCTION dcIsList% (answer AS STRING)
    dcIsList% = -1
    IF answer = "" OR MID$(answer, dcSkip&(answer, 1), 1) = "[" THEN EXIT FUNCTION
    dcgOk = 0: dcgError = "HTTP" + STR$(dcgStatus) + ", not JSON"
    dcIsList% = 0
END FUNCTION

' Adds the things of a JSON array to the list.
SUB dcAddItems (json AS STRING)
    DIM p AS LONG, item AS STRING
    DO
        item = dcNextItem$(json, p)
        IF item = "" THEN EXIT DO
        dcgLsN = dcgLsN + 1
        IF dcgLsN > UBOUND(dcgLs) THEN REDIM _PRESERVE dcgLs(1 TO dcgLsN * 2) AS STRING
        dcgLs(dcgLsN) = item
    LOOP
END SUB

' A GET answer: from what the gateway told (key), from the last 10 seconds,
' or asked for now.
FUNCTION dcLook$ (keyName AS STRING, route AS STRING)
    DIM i AS LONG, r AS STRING
    IF keyName <> "" AND dcgCache <> 0 THEN
        i = dcFind&(keyName)
        IF i THEN dcLook$ = dcgStValue(i): dcgOk = -1: dcgError = "": dcgStatus = 200: EXIT FUNCTION
    END IF
    FOR i = 1 TO dcgTmN
        IF dcgTmKey(i) = route AND dcNow - dcgTmAt(i) < 10 THEN
            dcLook$ = dcgTmValue(i): dcgOk = -1: dcgError = "": dcgStatus = 200
            EXIT FUNCTION
        END IF
    NEXT
    r = dcApi("GET", route, "")
    IF NOT dcgOk THEN EXIT FUNCTION
    dcgTmNext = dcgTmNext MOD 64 + 1
    IF dcgTmN < dcgTmNext THEN dcgTmN = dcgTmNext
    dcgTmKey(dcgTmNext) = route: dcgTmValue(dcgTmNext) = r: dcgTmAt(dcgTmNext) = dcNow
    dcLook$ = r
END FUNCTION

' A field of a JSON text by its path, as text ("": all of it, as JSON).
FUNCTION dcField$ (json AS STRING, path AS STRING)
    DIM h AS INTEGER, v AS STRING
    IF path = "" THEN dcField$ = json: EXIT FUNCTION
    v = dcValue$(json, path)
    IF v = "" THEN EXIT FUNCTION
    SELECT CASE ASC(v)
        CASE 34
            IF INSTR(v, "\") = 0 THEN dcField$ = MID$(v, 2, LEN(v) - 2): EXIT FUNCTION
            h = Json_Parse(v)
            IF h THEN dcField$ = Json_Str(h): Json_Free h
        CASE 91, 123: dcField$ = dcCompact$(v)
        CASE ELSE: IF v <> "null" THEN dcField$ = v
    END SELECT
END FUNCTION

' The same as JSON text: names and 0-based places, "user.id", "roles[0]" or
' "roles.0" ("" when there is none). Only what the path goes through is read.
FUNCTION dcValue$ (json AS STRING, path AS STRING)
    DIM v AS STRING, w AS STRING, i AS LONG, n AS LONG, p AS LONG, at AS LONG
    IF INSTR(path, ".") = 0 AND INSTR(path, "[") = 0 THEN dcValue$ = dcMember$(json, path): EXIT FUNCTION
    v = json: at = 1
    FOR i = 1 TO LEN(path) + 1
        IF i <= LEN(path) THEN
            IF INSTR(".[]", MID$(path, i, 1)) = 0 THEN _CONTINUE
        END IF
        w = MID$(path, at, i - at): at = i + 1
        IF w <> "" AND LEFT$(v, 1) = "[" THEN
            IF NOT dcAllDigits(w) OR LEN(w) > 6 THEN EXIT FUNCTION
            p = 0
            FOR n = 1 TO VAL(w)
                IF dcNextItem$(v, p) = "" THEN EXIT FUNCTION
            NEXT
            v = dcNextItem$(v, p)
        ELSEIF w <> "" THEN
            v = dcMember$(v, w)
        END IF
        IF v = "" THEN EXIT FUNCTION
    NEXT
    dcValue$ = v
END FUNCTION

' JSON text as Json_Stringify writes it, without spaces ("" when it is none).
FUNCTION dcCompact$ (json AS STRING)
    DIM h AS INTEGER
    IF json = "" THEN EXIT FUNCTION
    h = Json_Parse(json)
    IF h THEN dcCompact$ = Json_Stringify(h): Json_Free h
END FUNCTION

' How many things a JSON array has.
FUNCTION dcCount& (json AS STRING)
    DIM p AS LONG, n AS LONG
    DO UNTIL dcNextItem$(json, p) = "": n = n + 1: LOOP
    dcCount& = n
END FUNCTION

' The id of the thing with that name among the roles or channels of a server.
FUNCTION dcFindName$ (kind AS STRING, guildId AS STRING, route AS STRING, wanted AS STRING)
    DIM i AS LONG, r AS STRING, p AS LONG, item AS STRING, w AS STRING
    w = LCASE$(wanted)
    IF w = "" THEN EXIT FUNCTION
    IF dcgCache THEN
        IF dcFind&("g:" + guildId) THEN
            dcgOk = -1: dcgError = "": dcgStatus = 200
            FOR i = 1 TO dcgStN
                IF dcgStGuild(i) = guildId AND LEFT$(dcgStKey(i), 2) = kind THEN
                    IF LCASE$(dcField$(dcgStValue(i), "name")) = w THEN dcFindName$ = dcField$(dcgStValue(i), "id"): EXIT FUNCTION
                END IF
            NEXT
            EXIT FUNCTION
        END IF
    END IF
    r = dcLook$("", "/guilds/" + dcId$(guildId) + route)
    DO
        item = dcNextItem$(r, p)
        IF item = "" THEN EXIT DO
        IF LCASE$(dcField$(item, "name")) = w THEN dcFindName$ = dcField$(item, "id"): EXIT FUNCTION
    LOOP
END FUNCTION

' The permissions of a user in a channel, as Discord works them out.
FUNCTION dcMayDo$ (channelId AS STRING, userId AS STRING)
    DIM r AS STRING
    IF channelId <> "" THEN
        r = "/channels/" + dcId$(channelId)
    ELSEIF DiscordGuild$ <> "" THEN ' an event without a channel: those of the server
        r = "/guilds/" + dcId$(DiscordGuild$)
    END IF
    IF r = "" OR userId = "" THEN dcFail "no channel or user to look up permissions of": EXIT FUNCTION
    dcMayDo$ = dcField$(dcLook$("", r + "/permissions/member/" + dcId$(userId)), "permissions")
END FUNCTION

' -1 when has holds all bits of need, or ADMINISTRATOR.
FUNCTION dcHasBits% (has AS STRING, need AS STRING)
    DIM h AS _INTEGER64, n AS _INTEGER64
    dcHasBits% = 0
    IF has = "" THEN EXIT FUNCTION
    h = dcBits(has): n = dcBits(need)
    IF (h AND 8) <> 0 OR (h AND n) = n THEN dcHasBits% = -1
END FUNCTION

' The words for permissions, bit 0 first.
FUNCTION dcPermissionNames$
    DIM s AS STRING
    s = "create_instant_invite kick_members ban_members administrator manage_channels manage_guild add_reactions view_audit_log "
    s = s + "priority_speaker stream view_channel send_messages send_tts_messages manage_messages embed_links attach_files "
    s = s + "read_message_history mention_everyone use_external_emojis view_guild_insights connect speak mute_members deafen_members "
    s = s + "move_members use_vad change_nickname manage_nicknames manage_roles manage_webhooks manage_guild_expressions use_application_commands "
    s = s + "request_to_speak manage_events manage_threads create_public_threads create_private_threads use_external_stickers send_messages_in_threads use_embedded_activities "
    s = s + "moderate_members view_creator_monetization_analytics use_soundboard create_guild_expressions create_events use_external_sounds send_voice_messages (47) "
    s = s + "set_voice_channel_status send_polls use_external_apps pin_messages bypass_slowmode"
    dcPermissionNames$ = s
END FUNCTION

' Rate limits: which bucket a kind of route is in, and until when a bucket is
' empty. Discord names the bucket in X-RateLimit-Bucket; each channel, server
' or webhook has its own share of it. dcBucketLeft: the seconds until then.
FUNCTION dcBucketLeft# (verb AS STRING, url AS STRING)
    DIM kind AS STRING, own AS STRING, i AS LONG
    dcRouteKind verb, url, kind, own
    FOR i = 1 TO dcgRtN
        IF dcgRtKind(i) = kind THEN EXIT FOR
    NEXT
    IF i > dcgRtN THEN EXIT FUNCTION
    own = dcgRtBucket(i) + " " + own
    FOR i = 1 TO dcgBuN
        IF dcgBuName(i) = own THEN dcBucketLeft# = dcgBuUntil(i) - dcNow
    NEXT
END FUNCTION

SUB dcBucketNote (verb AS STRING, url AS STRING, bucket AS STRING, remain AS STRING, after AS DOUBLE)
    DIM kind AS STRING, own AS STRING, i AS LONG
    dcRouteKind verb, url, kind, own
    FOR i = 1 TO dcgRtN
        IF dcgRtKind(i) = kind THEN EXIT FOR
    NEXT
    IF i > dcgRtN THEN
        dcgRtNext = dcgRtNext MOD 64 + 1: i = dcgRtNext
        IF dcgRtN < i THEN dcgRtN = i
    END IF
    dcgRtKind(i) = kind: dcgRtBucket(i) = bucket
    IF remain <> "0" THEN EXIT SUB
    own = bucket + " " + own
    FOR i = 1 TO dcgBuN
        IF dcgBuName(i) = own OR dcgBuUntil(i) < dcNow THEN EXIT FOR
    NEXT
    IF i > dcgBuN THEN
        IF dcgBuN < 64 THEN dcgBuN = dcgBuN + 1: i = dcgBuN ELSE dcgBuNext = dcgBuNext MOD 64 + 1: i = dcgBuNext
    END IF
    dcgBuName(i) = own: dcgBuUntil(i) = dcNow + after + 0.06
END SUB

' kind: the method and the route with * for its ids; own: the channel, server
' or webhook it is about.
SUB dcRouteKind (verb AS STRING, url AS STRING, kind AS STRING, own AS STRING)
    DIM rest AS STRING, p AS LONG, s AS STRING, n AS LONG, first AS STRING, prev AS STRING
    rest = url
    IF LEFT$(rest, LEN(dcgBase)) = dcgBase THEN rest = MID$(rest, LEN(dcgBase) + 1)
    p = INSTR(rest, "?")
    IF p THEN rest = LEFT$(rest, p - 1)
    kind = verb: own = ""
    DO WHILE rest <> ""
        p = INSTR(2, rest, "/")
        IF p = 0 THEN s = MID$(rest, 2): rest = "" ELSE s = MID$(rest, 2, p - 2): rest = MID$(rest, p)
        n = n + 1
        IF n = 1 THEN first = s
        IF n = 2 AND (first = "channels" OR first = "guilds" OR first = "webhooks") THEN
            own = s: s = "*"
        ELSEIF n = 3 AND first = "webhooks" THEN
            own = own + "/" + s: s = "*"
        ELSEIF prev = "reactions" OR prev = "invites" OR dcAllDigits(s) THEN
            s = "*"
        END IF
        kind = kind + "/" + s
        prev = s
    LOOP
END SUB

'-------------------------------------------------------------------------------
' The module's own: what the gateway tells, and talks
'-------------------------------------------------------------------------------

' The words for events: word=NAME=intents.
SUB dcEventTable (s AS STRING)
    s = " join=GUILD_MEMBER_ADD=2 leave=GUILD_MEMBER_REMOVE=2 member=GUILD_MEMBER_UPDATE=2 ban=GUILD_BAN_ADD=4 unban=GUILD_BAN_REMOVE=4"
    s = s + " invite=INVITE_CREATE=64 voice=VOICE_STATE_UPDATE=129 edit=MESSAGE_UPDATE=4608 delete=MESSAGE_DELETE=4608 bulkdelete=MESSAGE_DELETE_BULK=512"
    s = s + " react=MESSAGE_REACTION_ADD=9216 unreact=MESSAGE_REACTION_REMOVE=9216 typing=TYPING_START=18432"
    s = s + " event=GUILD_SCHEDULED_EVENT_CREATE=65536 vote=MESSAGE_POLL_VOTE_ADD=50331648 unvote=MESSAGE_POLL_VOTE_REMOVE=50331648 thread=THREAD_CREATE=1 "
END SUB

' The gateway name and the intents of an event word; 0 when there is no such.
FUNCTION dcEventRow% (w AS STRING, t AS STRING, bits AS LONG)
    STATIC s AS STRING
    DIM p AS LONG, q AS LONG, k AS STRING
    dcEventRow% = 0: bits = 0
    IF s = "" THEN dcEventTable s
    k = LCASE$(w)
    IF k = "" OR INSTR(k, "=") > 0 THEN EXIT FUNCTION
    p = INSTR(s, " " + k + "=")
    IF p THEN
        p = p + LEN(k) + 2
    ELSE ' the name of the gateway
        p = INSTR(s, "=" + UCASE$(w) + "=")
        IF p = 0 THEN EXIT FUNCTION
        p = p + 1
    END IF
    q = INSTR(p, s, "=")
    t = MID$(s, p, q - p)
    bits = VAL(MID$(s, q + 1, INSTR(q, s, " ") - q - 1))
    dcEventRow% = -1
END FUNCTION

' -1 when the store wants what such an event says.
FUNCTION dcLearns% (t AS STRING)
    dcLearns% = 0
    IF dcgCache = 0 AND INSTR(dcgEvents, " VOICE_STATE_UPDATE ") = 0 THEN EXIT FUNCTION
    SELECT CASE t
        CASE "GUILD_CREATE", "GUILD_UPDATE", "GUILD_DELETE", "CHANNEL_CREATE", "CHANNEL_UPDATE", "CHANNEL_DELETE": dcLearns% = -1
        CASE "THREAD_CREATE", "THREAD_UPDATE", "THREAD_DELETE", "THREAD_LIST_SYNC", "GUILD_ROLE_CREATE", "GUILD_ROLE_UPDATE", "GUILD_ROLE_DELETE": dcLearns% = -1
    END SELECT
END FUNCTION

' Keeps what an event says about servers, channels, roles and voice.
SUB dcLearn (t AS STRING, d AS STRING)
    DIM g AS STRING, id AS STRING, part AS STRING, p AS LONG, item AS STRING, keyName AS STRING, o AS STRING, i AS LONG
    DIM chans AS STRING, threads AS STRING, roles AS STRING, gone AS LONG
    IF t <> "GUILD_CREATE" THEN id = dcText$(dcMember$(d, "id")): g = dcText$(dcMember$(d, "guild_id"))
    SELECT CASE t
        CASE "GUILD_CREATE"
            DO ' the server itself goes into o, without the long lists
                item = dcNextMember$(d, p, keyName)
                IF item = "" THEN EXIT DO
                SELECT CASE keyName
                    CASE "channels": chans = item
                    CASE "threads": threads = item
                    CASE "roles": roles = item
                    CASE "voice_states": part = item
                    CASE "members", "presences", "stage_instances", "guild_scheduled_events", "soundboard_sounds", "stickers"
                    CASE ELSE
                        IF keyName = "id" THEN id = dcText$(item)
                        IF keyName = "unavailable" AND item = "true" THEN gone = -1
                        o = o + "," + wnJsonPair(keyName, item)
                END SELECT
            LOOP
            IF id = "" THEN EXIT SUB
            IF dcFind&("g:" + id) THEN dcDropGuild id
            IF gone THEN EXIT SUB
            p = 0
            DO
                item = dcNextItem$(part, p)
                IF item = "" THEN EXIT DO
                dcKeep "v:" + id + ":" + dcText$(dcMember$(item, "user_id")), dcText$(dcMember$(item, "channel_id")), id, 0
            LOOP
            IF dcgCache = 0 THEN dcKeep "g:" + id, "", id, 0: EXIT SUB
            dcKeepAll "c:", chans, id
            dcKeepAll "c:", threads, id
            dcKeepAll "r:" + id + ":", roles, id
            dcKeep "g:" + id, "{" + MID$(o, 2) + "}", id, 0
        CASE "GUILD_UPDATE"
            i = dcFind&("g:" + id)
            IF i = 0 THEN EXIT SUB
            o = dcgStValue(i)
            DO ' the new fields, then the old ones it does not name (member_count)
                item = dcNextMember$(o, p, keyName)
                IF item = "" THEN EXIT DO
                IF dcMember$(d, keyName) = "" THEN part = part + "," + wnJsonPair(keyName, item)
            LOOP
            p = 0
            DO
                item = dcNextMember$(d, p, keyName)
                IF item = "" THEN EXIT DO
                IF keyName <> "roles" AND keyName <> "stickers" THEN part = part + "," + wnJsonPair(keyName, item)
            LOOP
            dcKeep "g:" + id, "{" + MID$(part, 2) + "}", id, 0
        CASE "GUILD_DELETE": IF id <> "" THEN dcDropGuild id
        CASE "CHANNEL_CREATE", "CHANNEL_UPDATE", "THREAD_CREATE", "THREAD_UPDATE"
            IF dcgCache THEN dcKeepAll "c:", "[" + d + "]", g
        CASE "CHANNEL_DELETE", "THREAD_DELETE": dcDrop "c:" + id
        CASE "THREAD_LIST_SYNC"
            IF dcgCache THEN dcKeepAll "c:", dcMember$(d, "threads"), g
        CASE "GUILD_ROLE_CREATE", "GUILD_ROLE_UPDATE"
            IF dcgCache THEN dcKeepAll "r:" + g + ":", "[" + dcMember$(d, "role") + "]", g
        CASE "GUILD_ROLE_DELETE": dcDrop "r:" + g + ":" + dcText$(dcMember$(d, "role_id"))
    END SELECT
END SUB

' Keeps every thing of a JSON array under prefix + its id.
SUB dcKeepAll (prefix AS STRING, list AS STRING, guildId AS STRING)
    DIM p AS LONG, item AS STRING, id AS STRING
    DO
        item = dcNextItem$(list, p)
        IF item = "" THEN EXIT DO
        id = dcText$(dcMember$(item, "id"))
        ' a channel the bot may not see comes with made-up fields (flag 1 << 17)
        IF prefix = "c:" AND (dcBits(dcMember$(item, "flags")) AND 131072) <> 0 THEN
            dcDrop prefix + id
        ELSEIF id <> "" THEN
            dcKeep prefix + id, item, guildId, 0
        END IF
    LOOP
END SUB

' The store: texts by a name, with the server they belong to and the time
' after which they are forgotten (0: never). Free places have the name "".
FUNCTION dcFind& (keyName AS STRING)
    DIM i AS LONG
    IF dcgStN = 0 THEN EXIT FUNCTION
    i = dcgStHead(dcHash&(keyName))
    DO WHILE i
        IF dcgStKey(i) = keyName THEN
            IF dcgStUntil(i) > 0 AND dcNow >= dcgStUntil(i) THEN dcDrop keyName: EXIT FUNCTION
            dcFind& = i
            EXIT FUNCTION
        END IF
        i = dcgStNext(i)
    LOOP
END FUNCTION

SUB dcKeep (keyName AS STRING, value AS STRING, guildId AS STRING, ends AS DOUBLE)
    DIM i AS LONG, room AS LONG, b AS LONG
    IF dcgStN = 0 THEN REDIM dcgStHead(0 TO 4095) AS LONG
    i = dcFind&(keyName)
    IF i = 0 THEN
        IF dcgStFree = 0 AND dcgStN = UBOUND(dcgStKey) THEN ' full: what is out of date goes first
            FOR i = 1 TO dcgStN
                IF dcgStUntil(i) > 0 AND dcNow >= dcgStUntil(i) THEN dcDrop dcgStKey(i)
            NEXT
        END IF
        IF dcgStFree THEN
            i = dcgStFree: dcgStFree = dcgStNext(i)
        ELSE
            dcgStN = dcgStN + 1: i = dcgStN
            room = UBOUND(dcgStKey)
            IF i > room THEN
                room = room * 2 + 62
                REDIM _PRESERVE dcgStKey(1 TO room) AS STRING, dcgStValue(1 TO room) AS STRING, dcgStGuild(1 TO room) AS STRING
                REDIM _PRESERVE dcgStNext(1 TO room) AS LONG, dcgStUntil(1 TO room) AS DOUBLE
            END IF
        END IF
        b = dcHash&(keyName)
        dcgStKey(i) = keyName
        dcgStNext(i) = dcgStHead(b): dcgStHead(b) = i
    END IF
    dcgStValue(i) = value: dcgStGuild(i) = guildId: dcgStUntil(i) = ends
END SUB

SUB dcDrop (wanted AS STRING)
    DIM keyName AS STRING, i AS LONG, before AS LONG, b AS LONG
    IF dcgStN = 0 THEN EXIT SUB
    keyName = wanted ' wanted may be the very place that is cleared
    b = dcHash&(keyName)
    i = dcgStHead(b)
    DO WHILE i
        IF dcgStKey(i) = keyName THEN
            IF before THEN dcgStNext(before) = dcgStNext(i) ELSE dcgStHead(b) = dcgStNext(i)
            dcgStKey(i) = "": dcgStValue(i) = "": dcgStGuild(i) = "": dcgStUntil(i) = 0
            dcgStNext(i) = dcgStFree: dcgStFree = i
            EXIT SUB
        END IF
        before = i
        i = dcgStNext(i)
    LOOP
END SUB

' Forgets a server and all of it ("": every server).
SUB dcDropGuild (guildId AS STRING)
    DIM i AS LONG
    FOR i = 1 TO dcgStN
        IF dcgStGuild(i) <> "" AND (guildId = "" OR dcgStGuild(i) = guildId) THEN dcDrop dcgStKey(i)
    NEXT
END SUB

FUNCTION dcHash& (keyName AS STRING)
    DIM i AS LONG, v AS LONG
    FOR i = 1 TO LEN(keyName)
        v = (v * 31 + ASC(keyName, i)) AND &HFFFFFF
    NEXT
    dcHash& = v AND 4095
END FUNCTION

' The name in the store of the talk with the user of this turn.
FUNCTION dcTalk$
    IF dcgTalk = "" THEN dcgTalk = "t:" + DiscordChannel$ + ":" + DiscordAuthor$
    dcTalk$ = dcgTalk
END FUNCTION

' seconds -1: as long as before.
SUB dcRemember (itemName AS STRING, value AS STRING, seconds AS DOUBLE)
    DIM i AS LONG, h AS INTEGER, k AS STRING, ends AS DOUBLE, s AS DOUBLE
    IF dcgMsg = "" THEN dcFail "a talk is with the user of a turn": EXIT SUB
    k = dcTalk$
    i = dcFind&(k)
    IF i THEN h = Json_Parse(dcgStValue(i))
    IF h = 0 THEN h = Json_Object
    IF h = 0 THEN EXIT SUB
    s = seconds
    IF s < 0 THEN s = Json_Num(h, "for") ELSE Json_SetNum h, "for", s
    IF s > 0 THEN ends = dcNow + s
    Json_SetStr h, "v" + dcHex$(itemName), value
    dcKeep k, Json_Stringify(h), "", ends
    Json_Free h
END SUB

' Sends the status of the bot when it changed, at most every 3 seconds (the
' gateway takes 120 frames in a minute).
SUB dcSendPresence
    IF dcgPresDue = 0 OR dcgGwOn = 0 OR dcgReady = 0 THEN EXIT SUB
    IF dcNow < dcgPresNext THEN EXIT SUB
    dcgPresDue = 0: dcgPresNext = dcNow + 3
    dcGwSend "{" + wnJsonPair("op", "3") + "," + wnJsonPair("d", dcgPres) + "}"
END SUB

'-------------------------------------------------------------------------------
' The module's own: options of a slash command
'-------------------------------------------------------------------------------

' The path of the options that were filled in, inside a subcommand; s gets
' its name.
FUNCTION dcOptionsPath$ (s AS STRING)
    DIM p AS STRING, t AS STRING, k AS LONG
    s = "": p = "data.options"
    IF dcgKind = "interaction" THEN
        FOR k = 1 TO 2
            t = dcGet(p + "[0].type")
            IF t <> "1" AND t <> "2" THEN EXIT FOR
            IF s <> "" THEN s = s + " "
            s = s + dcGet(p + "[0].name")
            p = p + "[0].options"
        NEXT
    END IF
    dcOptionsPath$ = p
END FUNCTION

FUNCTION dcOptionPath$ (optName AS STRING)
    DIM i AS LONG, p AS STRING, s AS STRING
    IF dcgKind <> "interaction" THEN EXIT FUNCTION
    p = dcOptionsPath$(s)
    FOR i = 0 TO dcCount(dcValue$(dcgMsg, p)) - 1
        IF dcGet(p + "[" + dcNum$(i) + "].name") = optName THEN dcOptionPath$ = p + "[" + dcNum$(i) + "]": EXIT FUNCTION
    NEXT
END FUNCTION

' The path of the option somebody is typing ("" when none).
FUNCTION dcFocused$
    DIM i AS LONG, p AS STRING, s AS STRING
    IF dcgType <> 4 THEN EXIT FUNCTION
    p = dcOptionsPath$(s)
    FOR i = 0 TO dcCount(dcValue$(dcgMsg, p)) - 1
        IF dcGet(p + "[" + dcNum$(i) + "].focused") = "true" THEN dcFocused$ = p + "[" + dcNum$(i) + "]": EXIT FUNCTION
    NEXT
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: JSON text of any size, read without Json_Parse
'-------------------------------------------------------------------------------

' Where the JSON value that starts at i ends (its last character); 0 when the
' text stops before that.
FUNCTION dcValueEnd& (t AS STRING, i AS LONG)
    DIM k AS LONG, c AS LONG, depth AS LONG, n AS LONG, q AS STRING
    q = CHR$(34)
    k = i
    DO WHILE k <= LEN(t)
        c = ASC(t, k)
        SELECT CASE c
            CASE 34
                DO
                    k = INSTR(k + 1, t, q)
                    IF k = 0 THEN EXIT FUNCTION
                    n = 0 ' a quote after an odd number of \ belongs to the text
                    DO WHILE ASC(t, k - 1 - n) = 92: n = n + 1: LOOP
                LOOP WHILE n AND 1
                IF depth = 0 THEN dcValueEnd& = k: EXIT FUNCTION
            CASE 123, 91: depth = depth + 1
            CASE 125, 93
                IF depth = 0 THEN dcValueEnd& = k - 1: EXIT FUNCTION
                depth = depth - 1
                IF depth = 0 THEN dcValueEnd& = k: EXIT FUNCTION
            CASE 44, 32, 9, 10, 13
                IF depth = 0 THEN dcValueEnd& = k - 1: EXIT FUNCTION
        END SELECT
        k = k + 1
    LOOP
    IF depth = 0 THEN dcValueEnd& = LEN(t)
END FUNCTION

' The next place after i that is no space, comma or colon.
FUNCTION dcSkip& (t AS STRING, i AS LONG)
    DIM k AS LONG
    k = i
    DO WHILE k <= LEN(t)
        SELECT CASE ASC(t, k)
            CASE 32, 9, 10, 13, 44, 58
            CASE ELSE: EXIT DO
        END SELECT
        k = k + 1
    LOOP
    dcSkip& = k
END FUNCTION

' The next thing of a JSON array ("" after the last); p is 0 at first.
FUNCTION dcNextItem$ (t AS STRING, p AS LONG)
    DIM a AS LONG, z AS LONG
    IF p = 0 THEN
        a = dcSkip&(t, 1)
        IF MID$(t, a, 1) <> "[" THEN EXIT FUNCTION
        p = a + 1
    END IF
    a = dcSkip&(t, p)
    IF a > LEN(t) THEN EXIT FUNCTION
    IF ASC(t, a) = 93 THEN EXIT FUNCTION
    z = dcValueEnd&(t, a)
    IF z < a THEN EXIT FUNCTION
    p = z + 1
    dcNextItem$ = MID$(t, a, z - a + 1)
END FUNCTION

' -1 when a JSON object has one more member: keyName is its name, p goes to
' where its value starts. p is 0 at first, then the place behind that value.
FUNCTION dcNextName% (t AS STRING, p AS LONG, keyName AS STRING)
    DIM a AS LONG, z AS LONG
    dcNextName% = 0
    IF p = 0 THEN
        a = dcSkip&(t, 1)
        IF a > LEN(t) THEN EXIT FUNCTION
        IF ASC(t, a) <> 123 THEN EXIT FUNCTION
        p = a + 1
    END IF
    a = dcSkip&(t, p)
    IF a > LEN(t) THEN EXIT FUNCTION
    IF ASC(t, a) <> 34 THEN EXIT FUNCTION
    z = dcValueEnd&(t, a)
    IF z = 0 THEN EXIT FUNCTION
    keyName = MID$(t, a + 1, z - a - 1)
    p = dcSkip&(t, z + 1)
    dcNextName% = (p <= LEN(t))
END FUNCTION

' The next member of a JSON object: its value, and its name in keyName.
FUNCTION dcNextMember$ (t AS STRING, p AS LONG, keyName AS STRING)
    DIM z AS LONG
    IF NOT dcNextName(t, p, keyName) THEN EXIT FUNCTION
    z = dcValueEnd&(t, p)
    IF z < p THEN EXIT FUNCTION
    dcNextMember$ = MID$(t, p, z - p + 1)
    p = z + 1
END FUNCTION

' The value of a member of a JSON object, as JSON text ("" when missing).
FUNCTION dcMember$ (t AS STRING, wanted AS STRING)
    DIM p AS LONG, z AS LONG, k AS STRING
    DO WHILE dcNextName(t, p, k)
        z = dcValueEnd&(t, p)
        IF z < p THEN EXIT FUNCTION
        IF k = wanted THEN dcMember$ = MID$(t, p, z - p + 1): EXIT FUNCTION
        p = z + 1
    LOOP
END FUNCTION

' An id or name in JSON text without its quotes ("" for null).
FUNCTION dcText$ (json AS STRING)
    IF LEFT$(json, 1) = CHR$(34) THEN dcText$ = MID$(json, 2, LEN(json) - 2) ELSE IF json <> "null" THEN dcText$ = json
END FUNCTION

'-------------------------------------------------------------------------------
' The module's own: small things
'-------------------------------------------------------------------------------

' The next word of rest (spaces or commas between), which gets shorter.
FUNCTION dcNextWord$ (rest AS STRING)
    DIM i AS LONG, a AS LONG
    FOR i = 1 TO LEN(rest)
        SELECT CASE ASC(rest, i)
            CASE 32, 44, 9, 10, 13
                IF a > 0 THEN EXIT FOR
            CASE ELSE
                IF a = 0 THEN a = i
        END SELECT
    NEXT
    IF a = 0 THEN rest = "": EXIT FUNCTION
    dcNextWord$ = MID$(rest, a, i - a)
    rest = MID$(rest, i + 1)
END FUNCTION

' ["1","2"] of ids with spaces or commas between.
FUNCTION dcIdList$ (ids AS STRING)
    DIM rest AS STRING, w AS STRING, r AS STRING
    rest = ids
    DO
        w = dcNextWord$(rest)
        IF w = "" THEN EXIT DO
        r = r + "," + wnJsonText(w)
    LOOP
    dcIdList$ = "[" + MID$(r, 2) + "]"
END FUNCTION

' An id as a part of a route: other signs than letters, digits, - _ @ would
' make it another route.
FUNCTION dcId$ (id AS STRING)
    IF LEFT$(id, 1) = "@" THEN dcId$ = "@" + dcUrlPart$(MID$(id, 2)): EXIT FUNCTION
    IF id = "" OR id = "." OR id = ".." THEN dcId$ = "0" ELSE dcId$ = dcUrlPart$(id)
END FUNCTION

' A number as text, whole numbers without a point or exponent.
FUNCTION dcNum$ (n AS DOUBLE)
    DIM v AS _INTEGER64
    IF n = INT(n) AND ABS(n) < 9007199254740992# THEN
        v = n
        dcNum$ = LTRIM$(STR$(v))
    ELSE
        dcNum$ = dcFixNumber$(LTRIM$(STR$(n)))
    END IF
END FUNCTION

' BASIC writes .5 and 1D+20 where JSON wants 0.5 and 1E+20.
FUNCTION dcFixNumber$ (t AS STRING)
    DIM r AS STRING, p AS LONG
    r = t
    p = INSTR(r, "D")
    IF p THEN MID$(r, p, 1) = "E"
    IF LEFT$(r, 1) = "." THEN r = "0" + r
    IF LEFT$(r, 2) = "-." THEN r = "-0" + MID$(r, 2)
    dcFixNumber$ = r
END FUNCTION

FUNCTION dcBool$ (v AS LONG)
    IF v THEN dcBool$ = "true" ELSE dcBool$ = "false"
END FUNCTION

' A number in an answer or a header (without an exponent); 0 for anything else.
FUNCTION dcNumber# (t AS STRING)
    IF LEN(t) < 20 THEN
        IF dcIsNumber(t) THEN dcNumber# = VAL(t)
    END IF
END FUNCTION

FUNCTION dcAllDigits% (t AS STRING)
    DIM i AS LONG
    dcAllDigits% = 0
    FOR i = 1 TO LEN(t)
        IF ASC(t, i) < 48 OR ASC(t, i) > 57 THEN EXIT FUNCTION
    NEXT
    IF t <> "" THEN dcAllDigits% = -1
END FUNCTION

' -1 when t is a number as JSON writes it (without an exponent).
FUNCTION dcIsNumber% (t AS STRING)
    DIM s AS STRING, p AS LONG
    s = t
    IF LEFT$(s, 1) = "-" THEN s = MID$(s, 2)
    p = INSTR(s, ".")
    IF p THEN
        dcIsNumber% = dcAllDigits(LEFT$(s, p - 1)) AND dcAllDigits(MID$(s, p + 1)) AND (p = 2 OR LEFT$(s, 1) <> "0")
    ELSE
        dcIsNumber% = dcAllDigits(s) AND (LEN(s) = 1 OR LEFT$(s, 1) <> "0")
    END IF
END FUNCTION

' A whole number in text as 64 bits (permissions and ids).
FUNCTION dcBits&& (t AS STRING)
    DIM i AS LONG, c AS LONG, v AS _INTEGER64
    FOR i = 1 TO LEN(t)
        c = ASC(t, i)
        IF c < 48 OR c > 57 OR i > 19 THEN EXIT FOR
        v = v * 10 + c - 48
    NEXT
    dcBits&& = v
END FUNCTION

FUNCTION dcHex$ (t AS STRING)
    DIM r AS STRING, i AS LONG
    FOR i = 1 TO LEN(t): r = r + RIGHT$("0" + HEX$(ASC(t, i)), 2): NEXT
    dcHex$ = r
END FUNCTION

' The piece of text from at on, up to limit characters; at moves behind it.
' It ends at a line break, else at a space, when one is in its second half,
' else between two Thai character clusters.
FUNCTION dcPiece$ (text AS STRING, at AS LONG, limit AS LONG)
    DIM i AS LONG, n AS LONG, a AS LONG, ln AS LONG, sp AS LONG, cut AS LONG, u AS LONG, most AS LONG
    most = limit
    IF most < 2 THEN most = 2
    DO WHILE at <= LEN(text) ' a piece of nothing but spaces is no message
        SELECT CASE ASC(text, at)
            CASE 32, 9, 10, 13: at = at + 1
            CASE ELSE: EXIT DO
        END SELECT
    LOOP
    IF at > LEN(text) THEN EXIT FUNCTION
    i = at
    DO WHILE i <= LEN(text)
        a = ASC(text, i)
        IF (a AND 192) <> 128 THEN ' a new character
            IF a >= 240 THEN u = 2 ELSE u = 1
            IF n + u > most THEN EXIT DO
            IF a = 10 AND n * 2 >= most THEN ln = i
            IF a = 32 AND n * 2 >= most THEN sp = i
            n = n + u
        END IF
        i = i + 1
    LOOP
    IF i <= LEN(text) THEN
        IF ASC(text, i) = 10 THEN
            cut = i
        ELSEIF ln THEN
            cut = ln
        ELSEIF ASC(text, i) = 32 THEN
            cut = i
        ELSEIF sp THEN
            cut = sp
        ELSE
            u = at ' from cluster to cluster
            DO WHILE u <= i
                IF NOT dcJoined(text, u) THEN cut = u
                u = stNextCluster&(text, u)
                DO WHILE u <= i
                    IF (ASC(text, u) AND 192) <> 128 THEN EXIT DO
                    u = u + 1
                LOOP
            LOOP
            IF cut <= at THEN ' one cluster is longer than the piece: before a letter in it
                cut = i
                DO WHILE cut > at
                    IF (ASC(text, cut) AND 192) <> 128 AND NOT stMarkAt(text, cut) AND NOT dcJoined(text, cut) THEN EXIT DO
                    cut = cut - 1
                LOOP
                IF cut = at THEN cut = i
            END IF
        END IF
    ELSE
        cut = i
    END IF
    dcPiece$ = MID$(text, at, cut - at)
    at = cut
END FUNCTION

' -1 when the character at i is one emoji with the one before it: a joiner
' (U+200D), what comes after a joiner, or a variation selector (U+FE0F).
FUNCTION dcJoined% (t AS STRING, i AS LONG)
    dcJoined% = 0
    IF MID$(t, i, 3) = CHR$(226) + CHR$(128) + CHR$(141) OR MID$(t, i, 3) = CHR$(239) + CHR$(184) + CHR$(143) THEN dcJoined% = -1
    IF i > 3 THEN
        IF MID$(t, i - 3, 3) = CHR$(226) + CHR$(128) + CHR$(141) THEN dcJoined% = -1
    END IF
END FUNCTION

' Now, in milliseconds since 1970 (UTC). The fake clock of record mode starts
' at 2026-01-01T00:00:00Z.
FUNCTION dcUtc#
    IF dcgRec THEN dcUtc# = 1767225600000# + (dcgFakeNow - 1000) * 1000 ELSE dcUtc# = Date_Now
END FUNCTION
