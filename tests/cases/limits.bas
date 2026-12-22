' Rate limits and failures over real HTTP: a 429 waits retry_after only, an
' empty bucket makes the next request wait and not the one that worked, a 429
' without JSON uses Retry-After, and a first request that fails is not
' repeated at once.
'$IMPORT:'discord'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
DIM SHARED port AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
port = FsStart
DiscordPolling
DiscordApiBase "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordToken "NET.TOKEN"
DiscordWatch "1"
t# = TIMER(.001)
DO UNTIL DiscordBotId <> ""
    IF DiscordCheck THEN PRINT "unexpected"
LOOP
PRINT "after the failed first request it waited:"; TIMER(.001) - t# > 0.9
t# = TIMER(.001)
DiscordSend "429", "x"
PRINT "429:"; DiscordOk; " only retry_after:"; TIMER(.001) - t# < 20
DiscordSend "header", "x"
PRINT "429 without JSON:"; DiscordOk
DiscordSend "empty", "x"
t# = TIMER(.001)
DiscordSend "ok", "x"
PRINT "waited for the bucket:"; TIMER(.001) - t# > 0.8
t# = TIMER(.001)
DiscordSend "last", "x"
PRINT "the request that worked does not wait:"; TIMER(.001) - t# < 20
FsShowLog
SYSTEM

SUB Serve
    DIM idle AS DOUBLE, p AS STRING, me AS LONG, a AS LONG, b AS LONG
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER: p = FsPath
            IF p = "/users/@me" THEN
                me = me + 1
                IF me = 1 THEN FsReply 500, "{}" ELSE FsReply 200, "{" + CHR$(34) + "id" + CHR$(34) + ":" + CHR$(34) + "100" + CHR$(34) + "}"
            ELSEIF p = "/channels/429/messages" THEN
                a = a + 1
                IF a = 1 THEN Limited 429, "X-RateLimit-Remaining: 0|X-RateLimit-Reset-After: 30|Retry-After: 1", "{" + CHR$(34) + "retry_after" + CHR$(34) + ":0.2}" ELSE FsReply 200, "{}"
            ELSEIF p = "/channels/header/messages" THEN
                b = b + 1
                IF b = 1 THEN Limited 429, "Retry-After: 1", "slow down" ELSE FsReply 200, "{}"
            ELSEIF p = "/channels/empty/messages" THEN
                Limited 200, "X-RateLimit-Remaining: 0|X-RateLimit-Reset-After: 1", "{}"
            ELSEIF p = "/channels/last/messages" THEN
                Limited 200, "X-RateLimit-Remaining: 0|X-RateLimit-Reset-After: 30", "{}"
                EXIT DO
            ELSEIF p = "/channels/1/messages?limit=1" THEN
                FsReply 200, "[]"
            ELSE
                FsReply 200, "{}"
            END IF
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
    _DELAY 0.5
END SUB

' An answer with headers of its own (| between them).
SUB Limited (status AS LONG, headers AS STRING, body AS STRING)
    DIM o AS STRING, h AS STRING, crlf AS STRING, p AS LONG, f AS LONG
    crlf = CHR$(13) + CHR$(10): h = headers
    DO
        p = INSTR(h, "|")
        IF p = 0 THEN EXIT DO
        h = LEFT$(h, p - 1) + crlf + MID$(h, p + 1)
    LOOP
    o = "HTTP/1.1" + STR$(status) + " X" + crlf + h + crlf + "Content-Length: " + LTRIM$(STR$(LEN(body))) + crlf + "Connection: close" + crlf + crlf + body
    f = FREEFILE
    OPEN "requests.log" FOR APPEND AS #f
    PRINT #f, fsPath; " ->"; status
    CLOSE #f
    PUT #fsConn(fsCur), , o
    CLOSE fsConn(fsCur): fsConn(fsCur) = 0
END SUB
'$INCLUDE:'fakeserver.bm'
