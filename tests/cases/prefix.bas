' Other prefixes, messages of bots read with DiscordIgnoreBots 0,
' DiscordCheck, and the start point of a channel that has messages already.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordPolling
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordApiBase "http://127.0.0.1:9/api/"
DiscordPrefix "bot "
DiscordIgnoreBots 0
DiscordWatch "111"
' the channel has a message from before: it is the start point, not read
DiscordFakeReply "{" + Q("id") + ":" + Q("100") + "," + Q("username") + ":" + Q("testbot") + "}"
DiscordFakeReply "[{" + Q("id") + ":" + Q("1250000000000000000") + "}]"
PRINT "check:"; DiscordCheck
DiscordFakeMessage "111", "BOT help me", "ann"
DiscordFakeMessage "111", "!ping", "otherbot", -1
DiscordFakeMessage "111", "bot", "ann"
DiscordFakeMessage "111", "botany is fun", "ann"
DO WHILE DiscordPoll
    PRINT "["; DiscordText; "] command=["; DiscordCommandName; "] args=["; DiscordArgs; "] "; DiscordAuthorName; " bot:"; DiscordField("author.bot")
LOOP
DiscordPrefix ""
DiscordFakeMessage "111", "ping", "ann"
DiscordFakeMessage "111", "<@!100> ping now", "ann"
DO WHILE DiscordPoll
    PRINT "["; DiscordText; "] command=["; DiscordCommandName; "] args=["; DiscordArgs; "]"
LOOP
FOR i = 1 TO DiscordRecorded
    IF DiscordRecordedMethod(i) = "GET" THEN PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i)
NEXT
SYSTEM

FUNCTION Q$ (s AS STRING)
    Q$ = CHR$(34) + s + CHR$(34)
END FUNCTION
