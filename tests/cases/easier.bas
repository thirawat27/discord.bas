' JSON written with ' for ", and calls that lose work say so.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordReply "outside a turn"
PRINT "reply:"; DiscordOk; DiscordStatus; DiscordRecorded; " "; DiscordError
DiscordReact "x"
PRINT "react:"; DiscordOk; DiscordRecorded; " "; DiscordError
FOR i = 1 TO 11: DiscordEmbed "e" + LTRIM$(STR$(i)): NEXT
PRINT "embed 11: "; DiscordError
DiscordSend "1", "cards"
PRINT "sent:"; DiscordOk; " "; DiscordError
DiscordSend "1", "plain"
PRINT "next:"; DiscordOk; " ["; DiscordError; "]"

DiscordFakeGateway "{'op':0,'s':2,'t':'INTERACTION_CREATE','d':{'id':'i1','token':'t1','type':2,'data':{'name':'hi'}}}"
DiscordFakeMessageJson "{'id':'5','channel_id':'1','author':{'id':'7'},'content':'it\'s " + CHR$(34) + "so" + CHR$(34) + "'}"
DO WHILE DiscordPoll
    PRINT DiscordKind; " "; DiscordText; DiscordSlash("hi")
LOOP
DiscordFakeReply "{'message':'it\'s wrong'}", 400
r$ = DiscordCall("post", "/x", "[{'a':1}]")
PRINT DiscordRecordedBody(DiscordRecorded); DiscordStatus; DiscordError
r$ = DiscordCall("POST", "/x", "['a']"): PRINT DiscordRecordedBody(DiscordRecorded)
SYSTEM
