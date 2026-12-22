' Over a real WebSocket: a second copy of this program plays Discord on
' 127.0.0.1 (the REST API and the gateway, with RFC 6455 frames written by
' hand). The bot gets the gateway URL from GET /gateway/bot, identifies,
' heartbeats with the sequence number, gets a message and a slash command,
' answers through REST, reconnects on op 7 to resume_gateway_url, resumes,
' and closes with 1000 after DiscordStop.
'$IMPORT:'discord'
'$IMPORT:'hash'
'$IMPORT:'http'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
'$INCLUDE:'fakegateway.bi'
DIM SHARED port AS LONG, stage AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
port = FsStart
base$ = "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordApiBase base$ + "/api/v10"
DiscordToken "NET.TOKEN"
DO WHILE DiscordPoll
    PRINT DiscordKind; " "; DiscordChannel; " "; DiscordAuthorName; " ["; DiscordText; "]"
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordSlash("echo") THEN DiscordRespond "echo: " + DiscordOption("text"), -1
    IF DiscordCommand("stop") THEN DiscordStop
LOOP
PRINT "bot "; DiscordBotId; " "; DiscordBotName
r$ = Http_Get(base$ + "/quit")
FsShowLog
SYSTEM

' The fake Discord: REST and the gateway on one port.
SUB Serve
    DIM idle AS DOUBLE, p AS STRING, f AS STRING, op AS LONG, worked AS LONG
    FsListen port
    idle = TIMER
    DO
        worked = 0
        IF FsPoll THEN
            worked = -1: idle = TIMER
            p = FsPath
            IF LCASE$(FsHeader("upgrade")) = "websocket" THEN
                WsFinish ' the bot may be back before the close of its old socket is read
                Note "WS " + p
                WsAccept
                WsText J("{'op':10,'d':{'heartbeat_interval':1000}}")
            ELSEIF p = "/api/v10/gateway/bot" THEN
                FsReply 200, J("{'url':'ws://127.0.0.1:" + LTRIM$(STR$(port)) + "/gw','shards':1,'session_start_limit':{'total':1000,'remaining':999,'reset_after':0,'max_concurrency':1}}")
            ELSEIF p = "/api/v10/channels/111/messages" THEN
                FsReply 200, J("{'id':'600','channel_id':'111','content':'pong'}")
            ELSEIF LEFT$(p, 22) = "/api/v10/interactions/" THEN
                FsReply 204, ""
                IF stage = 3 THEN WsText J("{'op':7,'d':null}"): stage = 4
            ELSEIF p = "/quit" THEN
                WsFinish
                FsReply 200, "{}"
                EXIT DO
            ELSE
                FsReply 404, J("{'message':'404: Not Found','code':0}")
            END IF
        END IF
        IF wsC THEN
            DO
                f = WsFrame$(op)
                IF op = 0 THEN EXIT DO
                worked = -1: idle = TIMER
                IF op = 8 THEN EXIT DO
                IF op = 1 THEN Gateway f
            LOOP
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        IF NOT worked THEN _DELAY 0.01
    LOOP
END SUB

' What the bot said on the gateway.
SUB Gateway (f AS STRING)
    DIM b AS STRING
    IF INSTR(f, J("'op':2,")) THEN
        Note "identify " + f
        b = J("{'op':0,'s':1,'t':'READY','d':{'v':10,'session_id':'net-session','resume_gateway_url':'ws://127.0.0.1:") + LTRIM$(STR$(port)) + J("/resume','user':{'id':'100','username':'netbot','bot':true},'application':{'id':'100'},'guilds':[]}}")
        WsText b
        stage = 2
    ELSEIF INSTR(f, J("'op':1,")) THEN
        WsText J("{'op':11}")
        IF stage = 2 AND INSTR(f, "null") = 0 THEN
            Note "heartbeat " + f
            stage = 3
            WsText J("{'op':0,'s':2,'t':'MESSAGE_CREATE','d':{'id':'501','channel_id':'111','guild_id':'900','author':{'id':'7','username':'ann','global_name':'Ann'},'content':'!ping','mentions':[]}}")
            WsText J("{'op':0,'s':3,'t':'TYPING_START','d':{'channel_id':'111','user_id':'7'}}")
            WsText J("{'op':0,'s':4,'t':'INTERACTION_CREATE','d':{'id':'i1','token':'tok-1','type':2,'channel_id':'111','guild_id':'900','member':{'user':{'id':'8','username':'bo'}},'data':{'name':'echo','options':[{'name':'text','type':3,'value':'hello'}]}}}")
        END IF
    ELSEIF INSTR(f, J("'op':6,")) THEN
        Note "resume " + f
        WsText J("{'op':0,'s':5,'t':'RESUMED','d':{}}")
        WsText J("{'op':0,'s':6,'t':'MESSAGE_CREATE','d':{'id':'502','channel_id':'111','author':{'id':'7','username':'ann'},'content':'!stop','mentions':[]}}")
        stage = 5
    ELSE
        Note "other " + f
    END IF
END SUB

'$INCLUDE:'fakegateway.bm'
'$INCLUDE:'fakeserver.bm'
