' A bot that is slower than its messages, and a resume address that is gone:
' 300 messages at once all get their turn while the heartbeat goes on, and
' after a few failed resumes the bot starts a new session.
'$IMPORT:'discord'
'$IMPORT:'hash'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
'$INCLUDE:'fakegateway.bi'
DIM SHARED port AS LONG, identified AS LONG, beats AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
port = FsStart
DiscordApiBase "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordToken "NET.TOKEN"
DO WHILE DiscordPoll
    IF DiscordCommand("stop") THEN
        PRINT "new session: "; DiscordText
        DiscordStop
    ELSE
        n = n + 1
        IF n = 1 THEN _DELAY 0.5
        IF DiscordText <> "m" + LTRIM$(STR$(n)) THEN PRINT "expected"; n; "got "; DiscordText
        _DELAY 0.01
        IF n = 300 THEN PRINT "messages:"; n: r$ = DiscordCall("POST", "/all-read", "")
    END IF
LOOP
r$ = DiscordCall("POST", "/quit", "")
FsShowLog
SYSTEM

' The fake Discord. /resume is not a WebSocket: every resume fails.
SUB Serve
    DIM idle AS DOUBLE, p AS STRING, f AS STRING, op AS LONG, i AS LONG
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER: p = FsPath
            IF LEFT$(p, 4) = "/gw/" AND LCASE$(FsHeader("upgrade")) = "websocket" THEN
                WsAccept
                WsText J("{'op':10,'d':{'heartbeat_interval':200}}")
            ELSEIF p = "/gateway/bot" THEN
                FsReply 200, J("{'url':'ws://127.0.0.1:" + LTRIM$(STR$(port)) + "/gw'}")
            ELSEIF p = "/all-read" THEN
                IF beats THEN Note "heartbeats while the messages were read" ELSE Note "no heartbeat"
                FsReply 200, "{}"
                WsText J("{'op':7,'d':null}")
            ELSEIF p = "/quit" THEN
                WsFinish
                FsReply 200, "{}"
                EXIT DO
            ELSE
                FsReply 404, "{}"
            END IF
        END IF
        IF wsC THEN
            f = WsFrame$(op)
            IF op = 1 THEN
                idle = TIMER
                IF INSTR(f, J("'op':2,")) THEN
                    identified = identified + 1
                    Note "identify"
                    WsText J("{'op':0,'s':1,'t':'READY','d':{'session_id':'s','resume_gateway_url':'ws://127.0.0.1:" + LTRIM$(STR$(port)) + "/resume','user':{'id':'100','username':'netbot'},'application':{'id':'100'}}}")
                    IF identified = 1 THEN
                        FOR i = 1 TO 300: Say i + 1, "m" + LTRIM$(STR$(i)): NEXT
                    ELSE
                        Say 2, "!stop"
                    END IF
                ELSEIF INSTR(f, J("'op':1,")) THEN
                    WsText J("{'op':11}")
                    IF INSTR(f, "null") = 0 THEN beats = beats + 1
                END IF
            END IF
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
END SUB

SUB Say (s AS LONG, text AS STRING)
    WsText J("{'op':0,'s':" + LTRIM$(STR$(s)) + ",'t':'MESSAGE_CREATE','d':{'id':'" + LTRIM$(STR$(1000 + s)) + "','channel_id':'1','author':{'id':'7','username':'ann'},'content':'" + text + "'}}")
END SUB

'$INCLUDE:'fakegateway.bm'
'$INCLUDE:'fakeserver.bm'
