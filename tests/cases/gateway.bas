' The gateway, played by the fake gateway of record mode: Hello, Identify,
' READY, messages, slash commands and button presses (INTERACTION_CREATE),
' heartbeats with the last sequence number, a missing ACK, op 7, op 9, op 1,
' and close codes that resume or start a new session.
'$IMPORT:'discord'
'$IMPORT:'json'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordIntents 33281
DiscordWatch "111"
DiscordWatch "222"
DiscordFakeMessage "111", "!ping", "ann"
DiscordFakeMessage "333", "!ping in a channel that is not watched"
DiscordFakeMessage "111", "!ping from a bot", "otherbot", -1
DiscordFakeGateway J("{'op':0,'s':9,'t':'TYPING_START','d':{'channel_id':'111'}}")
DiscordFakeGateway J("{'op':0,'s':10,'t':'INTERACTION_CREATE','d':{'id':'i1','token':'tok1','type':2,'guild_id':'900','channel_id':'222','member':{'user':{'id':'7','username':'cy','global_name':'Cy'}},'data':{'name':'Echo','options':[{'name':'text','type':3,'value':'hello there'}]}}}")
DiscordFakeGateway "wait 42"
DiscordFakeGateway J("{'op':0,'s':11,'t':'INTERACTION_CREATE','d':{'id':'i2','token':'tok2','type':3,'channel_id':'222','user':{'id':'8','username':'dee'},'message':{'id':'m55'},'data':{'custom_id':'again','component_type':2}}}")
DiscordFakeGateway J("{'op':0,'s':12,'t':'INTERACTION_CREATE','d':{'id':'i3','token':'tok3','type':3,'channel_id':'222','user':{'id':'8','username':'dee'},'message':{'id':'m56'},'data':{'custom_id':'other','component_type':2}}}")
DiscordFakeGateway J("{'op':1,'d':null}")
DiscordFakeGateway "noack"
DiscordFakeGateway "wait 42"
DiscordFakeGateway "wait 42"
DiscordFakeMessage "222", "!after resume", "ann"
DiscordFakeGateway J("{'op':7,'d':null}")
DiscordFakeGateway J("{'op':9,'d':false}")
DiscordFakeMessage "111", "!new session", "ann"
DiscordFakeGateway "close 4009 Session timed out"
DiscordFakeGateway "close 1001 going away"
DiscordFakeMessage "111", "!stop", "ann"
DO WHILE DiscordPoll
    n = n + 1
    PRINT "#"; LTRIM$(STR$(n)); " "; DiscordKind; " ch="; DiscordChannel; " guild="; DiscordGuild; " msg="; DiscordMessageId; " by "; DiscordAuthor; " "; DiscordAuthorName; " ["; DiscordText; "]"
    PRINT "   command=["; DiscordCommandName; "] slash echo:"; DiscordSlash("echo"); " option=["; DiscordOption("text"); "] pressed:"; DiscordPressed(""); DiscordPressed("again")
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordSlash("echo") THEN
        DiscordEmbed "Echo", DiscordOption("text")
        DiscordAddButton "Again", "again"
        DiscordAddButton "Delete", "del", "danger"
        DiscordAddLinkButton "Docs", "https://discord.com/developers/docs"
        DiscordReply DiscordOption("text")
    END IF
    IF DiscordPressed("again") THEN DiscordUpdate "pressed again"
    IF DiscordCommand("after") THEN DiscordReply "resumed fine"
    IF DiscordCommand("stop") THEN DiscordStop
LOOP
PRINT "bot "; DiscordBotId; " "; DiscordBotName
FOR i = 1 TO DiscordRecorded
    b$ = DiscordRecordedBody(i)
    ok$ = ""
    IF b$ <> "" THEN
        h = Json_Parse(b$)
        IF h = 0 THEN ok$ = " NOT JSON" ELSE Json_Free h
    END IF
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i); ok$
    IF b$ <> "" THEN PRINT "   "; b$
NEXT
SYSTEM

' JSON text written with ' for ".
FUNCTION J$ (s AS STRING)
    DIM i AS LONG, r AS STRING
    r = s
    FOR i = 1 TO LEN(r)
        IF MID$(r, i, 1) = "'" THEN MID$(r, i, 1) = CHR$(34)
    NEXT
    J$ = r
END FUNCTION
