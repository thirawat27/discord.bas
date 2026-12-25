' A club: /join opens a form, a menu picks the team, /members takes its time
' and answers later with a file, /timeout is for moderators, and everybody who
' joins the server is welcomed.
'   qb run examples/club.bas               (without a token: a demo, no network)
'   set DISCORD_TOKEN=...                  (Developer Portal, Bot, Reset Token)
'   qb run examples/club.bas register 123  (once; 123 is the id of your server)
'   qb run examples/club.bas
' The welcome needs Server Members Intent (Developer Portal, Bot page), and
' /timeout the permission Moderate Members for the bot. WELCOME_CHANNEL is the
' id of the channel for the welcome.
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

DIM names AS STRING, demo AS LONG, i AS LONG
demo = (Sys_Env("DISCORD_TOKEN") = "")
DiscordToken Sys_Env("DISCORD_TOKEN")
IF demo THEN Rehearse

IF LCASE$(COMMAND$(1)) = "register" THEN
    DiscordRegisterCommand "join", "Join the club", "", "", COMMAND$(2)
    DiscordRegisterCommand "members", "Who is in the club", "", "", COMMAND$(2)
    DiscordCommandOption "who", "The member", "user", -1
    DiscordCommandOption "minutes", "How long", "integer", -1
    DiscordOptionLimits 0, 1440
    DiscordCommandFor "moderate_members", -1
    DiscordRegisterCommand "timeout", "A break for somebody", "", "", COMMAND$(2)
    IF DiscordOk THEN PRINT "Registered." ELSE PRINT "Failed: "; DiscordError
    SYSTEM
END IF

DiscordIntents 1
DiscordEvents "join"
DiscordPresence "online", "watching", "the club"
DO WHILE DiscordPoll
    IF DiscordEvent("join") AND Sys_Env("WELCOME_CHANNEL") <> "" THEN
        DiscordSend Sys_Env("WELCOME_CHANNEL"), "Welcome " + DiscordMention(DiscordAuthor) + "! Type /join."
    END IF
    IF DiscordSlash("join") THEN
        DiscordModalText "name", "Your name", "short", -1, "", "", 1, 40
        DiscordModalText "about", "About you", "long", 0
        DiscordModal "signup", "Join the club"
    END IF
    IF DiscordModalSent("signup") THEN
        DiscordRemember "name", DiscordInput("name") ' kept for this user until the menu is used
        DiscordAddSelect "team", "Your team"
        DiscordSelectOption "Red", "red", "", "🟥"
        DiscordSelectOption "Blue", "blue", "", "🟦"
        DiscordRespond "Hello " + DiscordInput("name") + ", choose a team.", -1
    END IF
    IF DiscordSelected("team") THEN
        names = names + DiscordRecall("name") + " (" + DiscordChoice + ")" + CHR$(10)
        DiscordForget
        DiscordNoButtons ' the menu goes away
        DiscordUpdate "You are in the " + DiscordChoice + " team."
    END IF
    IF DiscordSlash("members") THEN
        DiscordDefer ' now there are 15 minutes instead of 3 seconds
        DiscordAddFileData "members.txt", names
        DiscordReply "The members:"
    END IF
    IF DiscordSlash("timeout") THEN
        DiscordTimeout DiscordGuild, DiscordOption("who"), VAL(DiscordOption("minutes")), "by " + DiscordUserName
        IF DiscordOk THEN DiscordReply "Done." ELSE DiscordRespond "That did not work: " + DiscordError, -1
    END IF
LOOP

IF demo THEN
    FOR i = 1 TO DiscordRecorded
        IF LEFT$(DiscordRecordedUrl(i), 4) = "http" THEN PRINT DiscordRecordedMethod(i); " "; MID$(DiscordRecordedUrl(i), 28): PRINT "    "; DiscordRecordedBody(i)
    NEXT
END IF
SYSTEM

' The demo: record mode plays a user.
SUB Rehearse
    PRINT "No DISCORD_TOKEN: this is what the bot would send."
    DiscordRecord
    DiscordFakeSlash "join"
    DiscordFakeModal "signup", "{'name':'Ann','about':'I like BASIC'}"
    DiscordFakePress "team", "blue"
    DiscordFakeSlash "members"
    DiscordFakeSlash "timeout", "[{'name':'who','type':6,'value':'555'},{'name':'minutes','type':4,'value':10}]"
END SUB
