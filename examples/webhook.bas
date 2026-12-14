' Posts a message with an embed through a webhook: no bot, no token, one
' request. Make the webhook in the channel settings (Integrations, Webhooks).
'   set DISCORD_WEBHOOK=https://discord.com/api/webhooks/...
'   qb run examples/webhook.bas
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

url$ = Sys_Env("DISCORD_WEBHOOK")
IF url$ = "" THEN PRINT "Set DISCORD_WEBHOOK first.": SYSTEM 1
DiscordEmbed "Backup done", "Every file was copied.", &H2ECC71
DiscordEmbedField "Files", "1 204", -1
DiscordEmbedField "Time", TIME$, -1
DiscordWebhook url$, "", "Backup"
IF DiscordOk THEN PRINT "Posted." ELSE PRINT "Not posted: "; DiscordError
