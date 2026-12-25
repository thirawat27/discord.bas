' DiscordPolling: reading new messages by polling the watched channels: the start point, after=,
' oldest first, bots and webhooks skipped, prefix and mention commands, and
' replies, reactions, edits and deletes, in record mode (no network).
'$IMPORT:'discord'
'$IMPORT:'json'
$CONSOLE:ONLY
DiscordPolling
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordWatch "111"
DiscordWatch "222"
DiscordWatch "111"
DiscordFakeMessage "111", "!ping", "ann"
DiscordFakeMessage "222", "!Say   hello  there ", "bo"
DiscordFakeMessage "111", "hello everyone", "ann"
DiscordFakeMessage "111", "!ping from a bot", "otherbot", -1
DiscordFakeMessage "333", "!ping in a channel nobody watches"
DiscordFakeMessageJson J("{'id':'1200000000000000001','channel_id':'222','author':{'id':'9','username':'hook','bot':true},'webhook_id':'5','content':'!ping by a webhook'}")
DiscordFakeMessageJson J("{'id':'1200000000000000002','channel_id':'222','author':{'id':'7','username':'cy','global_name':'Cy Lee'},'content':'<@100> roll 2d6','mentions':[{'id':'100','username':'testbot'}],'attachments':[{'id':'1','filename':'a.png','url':'https://cdn.example/a.png'}]}")
DiscordFakeMessage "111", "! ping", "ann"
DiscordFakeMessage "111", "!stop", "ann"
DO WHILE DiscordPoll
    n = n + 1
    PRINT "#"; LTRIM$(STR$(n)); " "; DiscordChannel; " "; DiscordMessageId; " "; DiscordAuthor; " "; DiscordAuthorName; " ("; DiscordUserName; ") ["; DiscordText; "]"
    PRINT "   command=["; DiscordCommandName; "] args=["; DiscordArgs; "] me:"; DiscordMentionsMe; " file=["; DiscordAttachment; "] "; DiscordField("attachments[0].filename")
    IF DiscordCommand("ping") THEN DiscordReply "pong": DiscordReact "👍"
    IF DiscordCommand("say") THEN DiscordSend DiscordChannel, DiscordArgs: PRINT "   sent "; DiscordSentId
    IF DiscordCommand("roll") THEN DiscordReactTo DiscordChannel, DiscordMessageId, "dice:123456": DiscordTyping DiscordChannel
    IF DiscordCommand("STOP") THEN DiscordDelete DiscordChannel, DiscordMessageId: DiscordStop
LOOP
PRINT "bot "; DiscordBotId; " "; DiscordBotName; "  poll again:"; DiscordPoll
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
PRINT "headers of #1: "; Lines(DiscordRecordedHeaders(1))
FOR i = DiscordRecorded TO 1 STEP -1
    IF DiscordRecordedMethod(i) = "POST" AND DiscordRecordedBody(i) <> "" THEN p = i
NEXT
PRINT "headers of a POST: "; Lines(DiscordRecordedHeaders(p))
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

' Header lines joined with " | ", with * for the version of discord.
FUNCTION Lines$ (s AS STRING)
    DIM i AS LONG, r AS STRING, p AS LONG
    FOR i = 1 TO LEN(s)
        IF MID$(s, i, 1) = CHR$(10) THEN r = r + " | " ELSE r = r + MID$(s, i, 1)
    NEXT
    p = INSTR(r, "discord.bas, ") + 13
    Lines$ = LEFT$(r, p - 1) + "*" + MID$(r, INSTR(p, r, ")"))
END FUNCTION
