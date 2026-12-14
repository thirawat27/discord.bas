' A close code the bot cannot get over (4014: an intent that is not allowed)
' ends the program with a message and exit code 1.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordGatewayUrl "wss://fake.gateway/"
DiscordFakeMessage "111", "!ping"
DiscordFakeGateway "close 4014 Disallowed intent(s)."
DO WHILE DiscordPoll
    PRINT "["; DiscordText; "]"
LOOP
PRINT "not reached"
