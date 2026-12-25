' Over real HTTP: each rate-limit bucket makes only its own route and channel
' wait, files arrive as multipart/form-data, the reason is a header, and a
' file of a message is saved.
'$IMPORT:'discord'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
DIM SHARED port AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
IF _FILEEXISTS("seen.log") THEN KILL "seen.log"
port = FsStart
DiscordPolling
DiscordApiBase "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordToken "NET.TOKEN"
DiscordSend "11", "empties its bucket"
t# = TIMER(.001)
DiscordSend "22", "another channel"
DiscordEdit "11", "5", "another route"
PRINT "others do not wait:"; TIMER(.001) - t# < 3
DiscordSend "11", "waits"
PRINT "the same one does:"; TIMER(.001) - t# > 3.5
z$ = STRING$(70000, "z") + CHR$(0) + "end"
DiscordAddFileData "big.bin", z$
DiscordSend "33", "ไฟล์"
PRINT "file:"; DiscordOk; " "; DiscordSentId
DiscordKick "400", "5", "ลา ก่อน"
DiscordWatch "44"
IF DiscordPoll THEN
    PRINT DiscordAttachments; DiscordText
    DiscordSaveAttachment "saved.txt": PRINT DiscordOk
    OPEN "saved.txt" FOR BINARY AS #1: a$ = SPACE$(LOF(1)): GET #1, , a$: CLOSE #1: PRINT "["; a$; "]"
    DiscordSaveAttachment "saved.txt": PRINT "again:"; DiscordOk; _FILEEXISTS("saved.txt")
    DiscordSaveAttachment "x.txt", 2: PRINT DiscordOk; DiscordError
    DiscordSaveAttachment "no/such/folder/x.txt": PRINT DiscordOk; DiscordError
    ' a folder has this name: the bot goes on
    IF NOT _DIREXISTS("taken.txt") THEN MKDIR "taken.txt"
    DiscordSaveAttachment "taken.txt": PRINT DiscordOk; DiscordError
    RMDIR "taken.txt"
END IF
r$ = Http_Get("http://127.0.0.1:" + LTRIM$(STR$(port)) + "/quit")
OPEN "seen.log" FOR INPUT AS #1
DO WHILE NOT EOF(1): LINE INPUT #1, a$: PRINT a$: LOOP
CLOSE #1
SYSTEM

SUB Serve
    DIM idle AS DOUBLE, p AS STRING, q AS STRING
    q = CHR$(34)
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER: p = FsPath
            IF p = "/channels/11/messages" THEN
                Bucket "X-RateLimit-Bucket: abc|X-RateLimit-Remaining: 0|X-RateLimit-Reset-After: 4", "{}"
            ELSEIF p = "/channels/22/messages" THEN
                Bucket "X-RateLimit-Bucket: abc|X-RateLimit-Remaining: 3|X-RateLimit-Reset-After: 30", "{}"
            ELSEIF p = "/channels/33/messages" THEN
                Seen FsHeader("content-type")
                Seen "length is right:" + STR$(VAL(FsHeader("content-length")) = LEN(fsBody)) + ", file is whole:" + STR$(INSTR(fsBody, STRING$(70000, "z") + CHR$(0) + "end" + CHR$(13)) > 0)
                FsReply 200, "{" + q + "id" + q + ":" + q + "9" + q + "}"
            ELSEIF p = "/guilds/400/members/5" THEN
                Seen fsMethod + " " + FsHeader("x-audit-log-reason")
                FsReply 204, ""
            ELSEIF p = "/channels/44/messages?limit=1" THEN
                FsReply 200, "[{" + q + "id" + q + ":" + q + "1" + q + "}]"
            ELSEIF LEFT$(p, 21) = "/channels/44/messages" THEN
                FsReply 200, "[{" + q + "id" + q + ":" + q + "2" + q + "," + q + "channel_id" + q + ":" + q + "44" + q + "," + q + "content" + q + ":" + q + "look" + q + "," + q + "attachments" + q + ":[{" + q + "url" + q + ":" + q + "http://127.0.0.1:" + LTRIM$(STR$(port)) + "/file" + q + "}]}]"
            ELSEIF p = "/file" THEN
                Seen "file, token sent:" + STR$(FsHeader("authorization") <> "")
                FsReply 200, "file data"
            ELSE
                FsReply 200, "{" + q + "id" + q + ":" + q + "100" + q + "}"
                IF p = "/quit" THEN EXIT DO
            END IF
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
    _DELAY 0.5
END SUB

SUB Seen (s AS STRING)
    DIM f AS LONG
    f = FREEFILE
    OPEN "seen.log" FOR APPEND AS #f
    PRINT #f, s
    CLOSE #f
END SUB

' An answer with headers of its own (| between them).
SUB Bucket (headers AS STRING, body AS STRING)
    DIM o AS STRING, h AS STRING, crlf AS STRING, p AS LONG
    crlf = CHR$(13) + CHR$(10): h = headers
    DO
        p = INSTR(h, "|")
        IF p = 0 THEN EXIT DO
        h = LEFT$(h, p - 1) + crlf + MID$(h, p + 1)
    LOOP
    o = "HTTP/1.1 200 X" + crlf + h + crlf + "Content-Length: " + LTRIM$(STR$(LEN(body))) + crlf + "Connection: close" + crlf + crlf + body
    PUT #fsConn(fsCur), , o
    CLOSE fsConn(fsCur): fsConn(fsCur) = 0
END SUB
'$INCLUDE:'fakeserver.bm'
