' Rate limits that last long, over real HTTP and a real WebSocket: a limit of
' minutes does not stop the bot (the request fails with 429 and is not sent
' again before its time), and while a request waits for a few seconds the
' heartbeat goes on and a message that comes meanwhile is kept.
'$IMPORT:'discord'
'$IMPORT:'hash'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
'$INCLUDE:'fakegateway.bi'
DIM SHARED port AS LONG, beats AS LONG, waiting AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
port = FsStart
DiscordApiBase "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordToken "NET.TOKEN"
t# = TIMER(.001)
DiscordRenameChannel "1", "a": Tell
DiscordRenameChannel "1", "b": Tell
DiscordRenameChannel "2", "b": Tell
DiscordRenameChannel "3", "a": Tell
DiscordRenameChannel "3", "b": Tell
PRINT "without waiting:"; TIMER(.001) - t# < 20
DO WHILE DiscordPoll
    PRINT DiscordText
    IF DiscordCommand("first") THEN
        DiscordSend "9", "waits": Tell
    ELSE
        DiscordStop
    END IF
LOOP
r$ = DiscordCall("GET", "/quit", "")
PRINT r$
SYSTEM

SUB Tell
    DIM p AS LONG, e AS STRING
    e = DiscordError: p = INSTR(e, " in ")
    IF p THEN e = LEFT$(e, p + 3) + "N" + MID$(e, INSTR(p + 4, e, " ")) ' the seconds left
    PRINT DiscordOk; DiscordStatus; " "; e
END SUB

SUB Serve
    DIM idle AS DOUBLE, p AS STRING, f AS STRING, op AS LONG, asked AS LONG
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER: p = FsPath
            IF LCASE$(FsHeader("upgrade")) = "websocket" THEN
                WsAccept
                WsText J("{'op':10,'d':{'heartbeat_interval':1000}}")
            ELSEIF p = "/gateway/bot" THEN
                FsReply 200, J("{'url':'ws://127.0.0.1:" + LTRIM$(STR$(port)) + "/gw'}")
            ELSEIF p = "/channels/1" THEN
                asked = asked + 1
                Answer 429, "X-RateLimit-Bucket: names", J("{'message':'You are being rate limited.','retry_after':300.5}")
            ELSEIF p = "/channels/3" THEN
                asked = asked + 1
                Answer 200, "X-RateLimit-Bucket: names|X-RateLimit-Remaining: 0|X-RateLimit-Reset-After: 600", "{}"
            ELSEIF p = "/channels/9/messages" THEN
                IF waiting = 0 THEN
                    waiting = -1: beats = 0
                    Answer 429, "Retry-After: 5", J("{'message':'slow','retry_after':5}")
                    WsText J("{'op':0,'s':3,'t':'MESSAGE_CREATE','d':{'id':'502','channel_id':'9','author':{'id':'7'},'content':'!second'}}")
                ELSE
                    waiting = 0
                    Answer 200, "X-A: b", J("{'id':'600'}")
                END IF
            ELSEIF p = "/quit" THEN
                FsReply 200, "renames sent:" + STR$(asked) + ", heartbeats while it waited:" + STR$(beats >= 3)
                EXIT DO
            ELSE
                FsReply 200, "{}"
            END IF
        END IF
        IF wsC THEN
            DO
                f = WsFrame$(op)
                IF op = 0 OR op = 8 THEN EXIT DO
                idle = TIMER
                IF INSTR(f, J("'op':2,")) THEN
                    WsText J("{'op':0,'s':1,'t':'READY','d':{'session_id':'s','resume_gateway_url':'ws://127.0.0.1:1','user':{'id':'100','username':'b'},'application':{'id':'100'}}}")
                    WsText J("{'op':0,'s':2,'t':'MESSAGE_CREATE','d':{'id':'501','channel_id':'9','author':{'id':'7'},'content':'!first'}}")
                ELSEIF INSTR(f, J("'op':1,")) THEN
                    IF waiting THEN beats = beats + 1
                    WsText J("{'op':11}")
                END IF
            LOOP
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
END SUB

' An answer with headers of its own (| between them).
SUB Answer (status AS LONG, headers AS STRING, body AS STRING)
    DIM o AS STRING, h AS STRING, crlf AS STRING, p AS LONG
    crlf = CHR$(13) + CHR$(10): h = headers
    DO
        p = INSTR(h, "|")
        IF p = 0 THEN EXIT DO
        h = LEFT$(h, p - 1) + crlf + MID$(h, p + 1)
    LOOP
    o = "HTTP/1.1" + STR$(status) + " X" + crlf + h + crlf + "Content-Length: " + LTRIM$(STR$(LEN(body))) + crlf + "Connection: close" + crlf + crlf + body
    PUT #fsConn(fsCur), , o
    CLOSE fsConn(fsCur): fsConn(fsCur) = 0
END SUB
'$INCLUDE:'fakegateway.bm'
'$INCLUDE:'fakeserver.bm'
