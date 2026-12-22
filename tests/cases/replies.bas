' Colours written as BASIC hex numbers, a second answer to an interaction,
' and the interval given in a variable.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
every# = 0.1
DiscordInterval every#
PRINT "every"; every#
DiscordEmbed "green", "", &H00FF00
DiscordEmbed "teal", "", &H8000
DiscordEmbed "almost", "", &HFFFE
DiscordEmbed "aqua", "", &HFFFF&
DiscordEmbed "white", "", &HFFFFFF
DiscordEmbed "black", "", 0
DiscordEmbed "none", "", -1
DiscordSend "1", ""
PRINT DiscordRecordedBody(1)
q$ = CHR$(34)
DiscordFakeGateway "{" + q$ + "op" + q$ + ":0," + q$ + "s" + q$ + ":2," + q$ + "t" + q$ + ":" + q$ + "INTERACTION_CREATE" + q$ + "," + q$ + "d" + q$ + ":{" + q$ + "id" + q$ + ":" + q$ + "i1" + q$ + "," + q$ + "token" + q$ + ":" + q$ + "t1" + q$ + "," + q$ + "type" + q$ + ":2," + q$ + "data" + q$ + ":{" + q$ + "name" + q$ + ":" + q$ + "hi" + q$ + "}}}"
DiscordFakeMessage "1", "a message"
DO WHILE DiscordPoll
    DiscordRespond "one"
    PRINT DiscordKind; DiscordOk; DiscordStatus; " "; DiscordError
    DiscordRespond "two"
    PRINT DiscordKind; DiscordOk; DiscordStatus; " "; DiscordError
LOOP
FOR i = 2 TO DiscordRecorded
    IF INSTR(DiscordRecordedUrl(i), "/callback") THEN PRINT DiscordRecordedUrl(i); " "; DiscordRecordedBody(i)
NEXT
SYSTEM
