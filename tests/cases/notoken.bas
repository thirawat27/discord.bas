' Without a token nothing is asked: a send says so in DiscordError, a webhook
' needs none, and the loop ends the program with a message and exit code 1.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordApiBase "http://127.0.0.1:9"
DiscordSend "42", "hello"
PRINT "send:"; DiscordOk; DiscordStatus; " "; DiscordError
DiscordWebhook "http://127.0.0.1:9/api/webhooks/1/x", "hello"
PRINT "webhook: "; LEFT$(DiscordError, 10)
DO WHILE DiscordPoll
    PRINT DiscordText
LOOP
PRINT "not reached"
