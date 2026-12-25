' What the bot remembers of a talk: one for each user in each channel, until
' it is forgotten or out of time.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordSetState "x": PRINT "no turn:"; DiscordOk; DiscordError; "["; DiscordState; "]"
Say "1", "5", "!join"
Say "1", "6", "hello"
Say "2", "5", "hello"
Say "1", "5", "สมชาย"
Say "1", "5", "42"
Say "1", "5", "after"
Say "1", "5", "!timed"
DiscordFakeGateway "wait 20"
Say "1", "5", "keep"
DiscordFakeGateway "wait 20"
Say "1", "5", "still"
DiscordFakeGateway "wait 31"
Say "1", "5", "late"
FOR i = 1 TO 100: Say "1", LTRIM$(STR$(1000 + i)), "many": NEXT
FOR i = 100 TO 1 STEP -1: Say "1", LTRIM$(STR$(1000 + i)), "check": NEXT
DO WHILE DiscordPoll
    IF DiscordText = "many" THEN
        DiscordSetState "s" + DiscordAuthor
    ELSEIF DiscordText = "check" THEN
        IF DiscordState = "s" + DiscordAuthor THEN good = good + 1
        IF VAL(DiscordAuthor) MOD 2 THEN DiscordForget: IF DiscordState = "" THEN gone = gone + 1
    ELSE
        PRINT DiscordChannel; "/"; DiscordAuthor; " "; DiscordText; " ["; DiscordState; "] "; DiscordRecall("name")
        IF DiscordCommand("join") THEN
            DiscordSetState "wait name"
        ELSEIF DiscordState = "wait name" THEN
            DiscordRemember "name", DiscordText: DiscordSetState "wait age"
        ELSEIF DiscordState = "wait age" THEN
            PRINT DiscordRecall("name"); " is "; DiscordText; "["; DiscordRecall("NAME"); "]"
            DiscordForget
        ELSEIF DiscordCommand("timed") THEN
            DiscordSetState "timed", 30
        ELSEIF DiscordText = "keep" THEN
            DiscordRemember "a.b[0]", "odd " + CHR$(34) + "name"
        ELSEIF DiscordText = "still" THEN
            PRINT DiscordRecall("a.b[0]")
        END IF
    END IF
LOOP
PRINT good; gone
SYSTEM

SUB Say (channelId AS STRING, userId AS STRING, text AS STRING)
    DiscordFakeMessageJson "{'id':'9','channel_id':'" + channelId + "','author':{'id':'" + userId + "','username':'u'},'content':'" + text + "'}"
END SUB
