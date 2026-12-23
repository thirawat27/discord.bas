' The embeds and buttons of a message that was not sent (the DM channel did
' not open, or there is no message to reply to) do not go with the next one.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
q$ = CHR$(34)
DiscordSend "1", "before"
PRINT "sent id=["; DiscordSentId; "]"
DiscordFakeReply "{" + q$ + "message" + q$ + ":" + q$ + "Cannot send messages to this user" + q$ + "}", 403
DiscordEmbed "Invoice", "for Ann only"
DiscordAddButton "Pay", "pay": DiscordButtonRow: DiscordAddLinkButton "Help", "https://example.com"
DiscordDM "42", "hello Ann"
PRINT "DM"; DiscordOk; DiscordStatus; " "; DiscordError; " id=["; DiscordSentId; "]"
DiscordSend "777", "good morning"
PRINT DiscordRecordedBody(DiscordRecorded)
DiscordEmbed "Reply": DiscordAddButton "Yes", "yes"
DiscordReply "to nobody"
PRINT "reply outside a turn: id=["; DiscordSentId; "]"
DiscordSend "777", "good evening"
PRINT DiscordRecordedBody(DiscordRecorded)
DiscordEmbed "Card": DiscordAddButton "Yes", "yes"
DiscordDM "42", "a DM that works"
PRINT DiscordRecordedBody(DiscordRecorded)
SYSTEM
