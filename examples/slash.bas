' Slash commands and buttons: /echo text and /vote, with buttons that change
' the message when pressed.
'   set DISCORD_TOKEN=...                  (Developer Portal, Bot, Reset Token)
'   qb run examples/slash.bas register     (once: makes the two commands)
'   qb run examples/slash.bas
' Invite the bot with the scopes bot and applications.commands. Global
' commands can take a while to show up in Discord the first time. No
' Message Content intent is needed: only interactions are used.
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

IF Sys_Env("DISCORD_TOKEN") = "" THEN PRINT "Set DISCORD_TOKEN first.": SYSTEM 1
DiscordToken Sys_Env("DISCORD_TOKEN")
DiscordIntents 1 ' GUILDS: interactions come without any message intent

IF LCASE$(COMMAND$) = "register" THEN
    DiscordRegisterCommand "echo", "Says it back", "text", "What to say"
    DiscordRegisterCommand "vote", "A yes or no vote"
    IF DiscordOk THEN PRINT "Registered /echo and /vote." ELSE PRINT "Failed: "; DiscordError
    SYSTEM
END IF

DIM yes AS LONG, no AS LONG
PRINT "Connecting to the gateway. Ctrl+C ends it."
DO WHILE DiscordPoll
    IF DiscordSlash("echo") THEN
        IF DiscordOption("text") = "" THEN
            DiscordRespond "Give me some text: /echo text", -1 ' only they see it
        ELSE
            DiscordRespond DiscordAuthorName + " says: " + DiscordOption("text")
        END IF
    END IF
    IF DiscordSlash("vote") THEN
        yes = 0: no = 0
        DiscordAddButton "Yes", "yes", "success"
        DiscordAddButton "No", "no", "danger"
        DiscordRespond "Vote! Yes 0, No 0"
    END IF
    IF DiscordPressed("yes") OR DiscordPressed("no") THEN
        IF DiscordPressed("yes") THEN yes = yes + 1 ELSE no = no + 1
        DiscordAddButton "Yes", "yes", "success"
        DiscordAddButton "No", "no", "danger"
        DiscordUpdate "Vote! Yes" + STR$(yes) + ", No" + STR$(no) + " (last: " + DiscordAuthorName + ")"
    END IF
LOOP
