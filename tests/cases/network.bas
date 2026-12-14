' Over real HTTP: a second copy of this program plays the REST API on
' 127.0.0.1, and the bot talks to it with DiscordApiBase: the token header,
' the start point, after=, oldest first, a 429 retried after retry_after, a
' reply with an embed, a reaction (204) and a webhook.
'$IMPORT:'discord'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
DIM SHARED port AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
port = FsStart
base$ = "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordPolling
DiscordApiBase base$ + "/api/v10"
DiscordToken "NET.TOKEN"
DiscordWatch "111"
DiscordInterval 0.5
DO WHILE DiscordPoll
    PRINT DiscordChannel; " "; DiscordMessageId; " "; DiscordAuthorName; " "; DiscordText
    IF DiscordCommand("ping") THEN DiscordEmbed "Pong", "fast", 65280: DiscordReply "pong": DiscordReact "👍"
    IF DiscordCommand("stop") THEN DiscordStop
LOOP
PRINT "bot "; DiscordBotName; " sent "; DiscordSentId; " last:"; DiscordOk; DiscordStatus
DiscordWebhook base$ + "/api/webhooks/9/secret", "bye", "Hook"
PRINT "webhook "; DiscordSentId; " ok"; DiscordOk
r$ = Http_Get(base$ + "/quit")
FsShowLog
SYSTEM

' The fake REST API.
SUB Serve
    DIM polls AS LONG, idle AS DOUBLE, p AS STRING
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER
            p = FsPath
            IF p = "/api/v10/users/@me" THEN
                FsReply 200, J("{'id':'100','username':'netbot','bot':true}")
            ELSEIF p = "/api/v10/channels/111/messages?limit=1" THEN
                FsReply 200, J("[{'id':'500','channel_id':'111','author':{'id':'7','username':'old'},'content':'from before'}]")
            ELSEIF LEFT$(p, 31) = "/api/v10/channels/111/messages?" THEN
                polls = polls + 1
                IF polls = 1 THEN
                    FsReply 429, J("{'message':'You are being rate limited.','retry_after':0.3,'global':false}")
                ELSEIF polls = 2 THEN
                    FsReply 200, J("[{'id':'502','channel_id':'111','author':{'id':'7','username':'ann'},'content':'!stop'},{'id':'501','channel_id':'111','author':{'id':'7','username':'ann','global_name':'Ann'},'content':'!ping'}]")
                ELSE
                    FsReply 200, "[]"
                END IF
            ELSEIF p = "/api/v10/channels/111/messages" THEN
                FsReply 200, J("{'id':'600','channel_id':'111','content':'pong'}")
            ELSEIF INSTR(p, "/reactions/") THEN
                FsReply 204, ""
            ELSEIF LEFT$(p, 13) = "/api/webhooks" THEN
                FsReply 200, J("{'id':'700','channel_id':'111','content':'bye','webhook_id':'9'}")
            ELSEIF p = "/quit" THEN
                FsReply 200, "{}"
                EXIT DO
            ELSE
                FsReply 404, J("{'message':'Unknown','code':0}")
            END IF
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
END SUB

' JSON text written with ' for ".
FUNCTION J$ (s AS STRING)
    DIM i AS LONG, r AS STRING
    r = s
    FOR i = 1 TO LEN(r)
        IF MID$(r, i, 1) = "'" THEN MID$(r, i, 1) = CHR$(34)
    NEXT
    J$ = r
END FUNCTION
'$INCLUDE:'fakeserver.bm'
