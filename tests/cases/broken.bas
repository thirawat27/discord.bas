' What a gateway should never send: frames broken off, events that are no JSON
' or miss what they need. They get no turn, and the bot goes on. Then an
' invalid session that can be resumed (op 9, true), and every close code after
' which connecting again is of no use: the program ends with a message.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
IF COMMAND$ <> "" THEN
    DiscordFakeGateway "close " + COMMAND$ + " no"
    DO WHILE DiscordPoll: LOOP
    PRINT "not reached": SYSTEM
END IF
DiscordFakeMessage "1", "!one"
DiscordFakeGateway "{"
DiscordFakeGateway "not JSON"
DiscordFakeGateway "[1,2]"
DiscordFakeGateway "{'op':0,'s':50,'t':'MESSAGE_CREATE','d':{'id':'9','content':'cut"
DiscordFakeGateway "{'op':0,'s':51,'t':'MESSAGE_CREATE','d':null}"
DiscordFakeGateway "{'op':0,'s':52,'t':'MESSAGE_CREATE','d':[]}"
DiscordFakeGateway "{'op':0,'s':53,'t':'MESSAGE_CREATE'}"
DiscordFakeGateway "{'op':'x','s':{},'t':7,'d':5}"
DiscordFakeGateway "{'op':99,'d':{}}"
DiscordFakeGateway "@INTERACTION_CREATE 12"
DiscordFakeGateway "@GUILD_CREATE {'id':5,'channels':7,'roles':null}"
DiscordFakeMessage "1", "!two"
DiscordFakeGateway "{'op':9,'d':true}"
DiscordFakeMessage "1", "!stop"
DO WHILE DiscordPoll
    PRINT DiscordKind; " "; DiscordText
    IF DiscordCommand("stop") THEN DiscordStop
LOOP
FOR i = 1 TO DiscordRecorded
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i); " "; LEFT$(DiscordRecordedBody(i), 9)
NEXT
me$ = COMMAND$(0)
FOR i = 1 TO 6
    SHELL CHR$(34) + me$ + CHR$(34) + STR$(VAL(MID$("400440104011401240134014", i * 4 - 3, 4))) + " > closed.txt"
    OPEN "closed.txt" FOR INPUT AS #1
    LINE INPUT #1, a$: PRINT a$
    CLOSE #1
NEXT
SYSTEM
