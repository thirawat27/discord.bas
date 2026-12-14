' A bot without a token or a network: record mode plays the gateway. It
' shows what the bot would send, request by request and frame by frame.
'   qb run examples/offline.bas
'$IMPORT:'discord'
$CONSOLE:ONLY

DiscordRecord
DiscordFakeMessage "111", "!ping", "ann"
DiscordFakeMessage "111", "hello", "ann"
DiscordFakeGateway "wait 45" ' 45 seconds go by: a heartbeat
DiscordFakeMessage "111", "!roll", "bo"
DiscordFakeGateway "close 1001 going away" ' the bot resumes by itself
DiscordFakeMessage "111", "!ping", "cy"

RANDOMIZE 1
DO WHILE DiscordPoll
    PRINT DiscordAuthorName; ": "; DiscordText
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordCommand("roll") THEN DiscordReply "You rolled" + STR$(INT(RND * 6) + 1) + "."
LOOP

PRINT
FOR i = 1 TO DiscordRecorded
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i)
    IF DiscordRecordedBody(i) <> "" THEN PRINT "    "; DiscordRecordedBody(i)
NEXT
