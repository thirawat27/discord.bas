' Making commands: typed options, choices, limits, suggestions, subcommands
' in groups, who sees them, menu commands, deleting them.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordCommandOption "sides", "How many sides", "integer", -1
DiscordOptionLimits 2, 100
DiscordCommandOption "colour", "สีของลูกเต๋า"
DiscordOptionChoice "แดง", "red"
DiscordOptionChoice "blue"
DiscordCommandOption "bonus", "Added", "number"
DiscordOptionChoice "half", "0.5"
DiscordCommandOption "name", "Any name", "text"
DiscordOptionLimits 1, 20
DiscordOptionSuggest
DiscordCommandOption "where", "A channel", "channel"
DiscordOptionChannels "text forum"
DiscordCommandOption "secret", "Only you", "yesno"
DiscordCommandOption "u", "u", "user"
DiscordCommandOption "r", "r", "role"
DiscordCommandOption "m", "m", "mentionable"
DiscordCommandOption "f", "f", "file"
DiscordRegisterCommand "Dice", "Throws dice", "", "", "400"
Show 2
DiscordSubcommand "list", "Shows them"
DiscordSubcommand "add", "Adds one", "member", "Members of it"
DiscordCommandOption "who", "Who", "user", -1
DiscordSubcommand "remove", "Removes one", "member"
DiscordCommandOption "who", "Who", "user", -1
DiscordCommandFor "manage_roles kick_members", -1
DiscordRegisterCommand "team", "Teams"
Show 1
DiscordRegisterCommand "plain", "As before", "text", "What"
Show 1
DiscordCommandFor "nobody"
DiscordRegisterMenu "Report it", "message"
Show 1
DiscordFakeReply "[{'id':'5','name':'dice'},{'id':'6','name':'team'}]"
DiscordDeleteCommand "team"
Show 2
DiscordFakeReply "[{'id':'5','name':'dice'}]"
DiscordDeleteCommand "team": PRINT DiscordOk; DiscordError
DiscordFakeReply "[{'id':'5','name':'dice'}]"
PRINT DiscordCommands("400"); DiscordItem(1, "name")
DiscordClearCommands "400"
Show 1
PRINT "-- refused"
n = DiscordRecorded
DiscordCommandOption "a b", "x": Refused
DiscordCommandOption "a", "": Refused
DiscordCommandOption "a", "x", "colour": Refused
DiscordCommandOption "a", "x": DiscordCommandOption "b", "x", "text", -1: Refused
DiscordCommandOption "a", "x", "integer": DiscordOptionChoice "one": Refused
DiscordCommandOption "a", "x", "user": DiscordOptionChoice "one": Refused
DiscordCommandOption "a", "x": DiscordOptionChoice "one": DiscordOptionSuggest: Refused
DiscordOptionChoice "one": Refused
DiscordCommandOption "a", "x": DiscordSubcommand "b", "x": Refused
FOR i = 1 TO 26: DiscordCommandOption "a" + LTRIM$(STR$(i)), "x": NEXT: Refused
DiscordCommandFor "fly": Refused
DiscordCommandOption "a", "x": DiscordRegisterCommand "c", "d", "old", "way": PRINT DiscordOk; DiscordError
DiscordCommandOption "a", "x": DiscordRegisterMenu "c", "user": PRINT DiscordOk; DiscordError
DiscordRegisterMenu "c", "planet": PRINT DiscordOk; DiscordError
PRINT "requests:"; DiscordRecorded - n
DiscordRegisterCommand "clean", "Again": Show 1
SYSTEM

SUB Refused
    DiscordRegisterCommand "c", "d"
    PRINT DiscordOk; DiscordError
END SUB

SUB Show (howMany AS LONG)
    DIM i AS LONG
    FOR i = DiscordRecorded - howMany + 1 TO DiscordRecorded
        PRINT DiscordRecordedMethod(i); " "; MID$(DiscordRecordedUrl(i), 28); " "; DiscordRecordedBody(i)
    NEXT
END SUB
