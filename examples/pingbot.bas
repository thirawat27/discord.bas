' A prefix-command bot: !ping, !roll, !say, !info (an embed) and a reaction
' to every message that says "thanks".
'   set DISCORD_TOKEN=...                  (Developer Portal, Bot, Reset Token)
'   set DISCORD_CHANNEL=123456789012345678 (optional: only this channel)
'   qb run examples/pingbot.bas
' The bot needs the Message Content intent (Developer Portal, Bot page) and
' the View Channel, Send Messages and Add Reactions permissions.
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

DiscordToken Sys_Env("DISCORD_TOKEN")
IF Sys_Env("DISCORD_TOKEN") = "" THEN PRINT "Set DISCORD_TOKEN first.": SYSTEM 1
IF Sys_Env("DISCORD_CHANNEL") <> "" THEN DiscordWatch Sys_Env("DISCORD_CHANNEL")
RANDOMIZE TIMER
PRINT "Connecting to the gateway. Ctrl+C ends it."

DO WHILE DiscordPoll
    PRINT DiscordAuthorName; ": "; DiscordText
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordCommand("roll") THEN DiscordReply "You rolled" + STR$(INT(RND * 6) + 1) + "."
    IF DiscordCommand("say") THEN DiscordSend DiscordChannel, DiscordArgs
    IF DiscordCommand("info") THEN
        DiscordEmbed "About me", "A bot written in QBNex BASIC.", &H5865F2
        DiscordEmbedField "Prefix", "!", -1
        DiscordEmbedField "Commands", "ping, roll, say, info", -1
        DiscordEmbedFooter "discord package for QBNex"
        DiscordReply ""
    END IF
    IF INSTR(LCASE$(DiscordText), "thanks") THEN DiscordReact "❤️"
LOOP
