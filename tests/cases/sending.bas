' Sending: text with JSON escapes, embeds, edits, direct messages, webhooks,
' allowed mentions, raw calls, errors and 429 retries, in record mode.
'$IMPORT:'discord'
'$IMPORT:'json'
$CONSOLE:ONLY
q$ = CHR$(34)
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordSend "111", "He said " + q$ + "hi" + q$ + " \ " + CHR$(10) + "ไทย @everyone"
PRINT "sent "; DiscordSentId; " ok"; DiscordOk; DiscordStatus
DiscordEmbed "Weather", "Sunny all day", &H5865F2
DiscordEmbedUrl "https://example.com/w"
DiscordEmbedAuthor "Forecast bot"
DiscordEmbedField "High", "33 C", -1
DiscordEmbedField "Low", "26 C", -1
DiscordEmbedField "Wind", "light"
DiscordEmbedThumbnail "https://example.com/sun.png"
DiscordEmbedImage "https://example.com/map.png"
DiscordEmbedFooter "updated 09:00"
DiscordEmbed "Second card"
DiscordSend "111", ""
DiscordEmbedField "only a field", "x"
DiscordSend "111", "a field makes an embed"
DiscordSend "111", "embeds are gone"
DiscordEmbed "Edited", "", 0
DiscordEdit "111", "1300000000000000002", "changed"
PRINT "edited "; DiscordSentId
DiscordAllowMentions "users roles everyone"
DiscordDM "555", "a secret"
PRINT "dm "; DiscordSentId
DiscordAllowMentions ""
DiscordEmbed "Hook", "from a webhook"
DiscordWebhook "https://discord.com/api/webhooks/1/abc", "hello from a hook", "Reporter", "https://example.com/me.png"
PRINT "webhook "; DiscordSentId
DiscordWebhook "https://discord.com/api/webhooks/1/abc?thread_id=9", "in a thread"
DiscordUnreact "111", "1300000000000000002", "✅"
DiscordRegisterCommand "Echo", "Says it back", "Text", "What to say"
DiscordRegisterCommand "ping", "Answers pong"
r$ = DiscordCall("get", "/channels/111", "")
PRINT "raw ["; r$; "]"; DiscordStatus
DiscordFakeReply "{" + q$ + "message" + q$ + ":" + q$ + "Missing Permissions" + q$ + "," + q$ + "code" + q$ + ":50013}", 403
DiscordSend "111", "not allowed"
PRINT "error:"; DiscordOk; DiscordStatus; " "; DiscordError; " id=["; DiscordSentId; "]"
DiscordFakeReply "{" + q$ + "message" + q$ + ":" + q$ + "You are being rate limited." + q$ + "," + q$ + "retry_after" + q$ + ":0.25," + q$ + "global" + q$ + ":false}", 429
DiscordSend "111", "after a wait"
PRINT "retried:"; DiscordOk; DiscordStatus; " "; DiscordSentId
DiscordFakeReply "", -1
DiscordSend "111", "no answer"
PRINT "no answer:"; DiscordOk; DiscordStatus; " "; DiscordError
FOR i = 1 TO DiscordRecorded
    b$ = DiscordRecordedBody(i)
    ok$ = ""
    IF b$ <> "" THEN
        h = Json_Parse(b$)
        IF h = 0 THEN ok$ = " NOT JSON" ELSE Json_Free h
    END IF
    a$ = ""
    IF INSTR(DiscordRecordedHeaders(i), "Authorization: Bot TEST.TOKEN") = 0 THEN a$ = " (no token)"
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i); a$; ok$
    IF b$ <> "" THEN PRINT "   "; b$
NEXT
SYSTEM
