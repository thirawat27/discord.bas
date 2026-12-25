' Events the bot asked for, the status of the bot, what the gateway tells
' about servers, a frame Json_Parse has no room for, and talks with users.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordEvents "join leave edit delete react voice thread CHANNEL_PINS_UPDATE"
DiscordCache -1
DiscordPresence "idle", "watching", "the tests"
DiscordFakeEvent "GUILD_CREATE", "{'id':'400','name':'บ้าน','member_count':3,'channels':[{'id':'7','name':'general'},{'id':'70','name':'___hidden___','flags':131072}],'threads':[],'roles':[{'id':'8','name':'Staff'}],'voice_states':[{'user_id':'5','channel_id':'20'}]}"
DiscordFakeEvent "GUILD_CREATE", "{'id':'401','unavailable':true}"
DiscordFakeEvent "join", "{'guild_id':'400','user':{'id':'5','username':'ann'},'roles':[]}"
DiscordFakeEvent "react", "{'user_id':'5','channel_id':'7','message_id':'77','guild_id':'400','member':{'user':{'id':'5','username':'ann'}},'emoji':{'id':null,'name':'👍'}}"
DiscordFakeEvent "react", "{'user_id':'100','channel_id':'7','message_id':'77','emoji':{'id':null,'name':'x'}}"
DiscordFakeEvent "react", "{'user_id':'6','channel_id':'7','message_id':'77','emoji':{'id':'12','name':'wave'}}"
DiscordFakeEvent "unreact", "{'user_id':'6','channel_id':'7','message_id':'77'}"
DiscordFakeEvent "edit", "{'id':'77','channel_id':'7','content':'!ping','author':{'id':'5','username':'ann'}}"
DiscordFakeEvent "delete", "{'id':'77','channel_id':'7'}"
DiscordFakeEvent "voice", "{'guild_id':'400','user_id':'5','channel_id':'21'}"
DiscordFakeEvent "voice", "{'guild_id':'400','user_id':'5','channel_id':'21','self_mute':true}"
DiscordFakeEvent "voice", "{'guild_id':'400','user_id':'5','channel_id':null}"
DiscordFakeEvent "voice", "{'guild_id':'400','user_id':'5','channel_id':'20'}"
DiscordFakeEvent "thread", "{'id':'30','guild_id':'400','parent_id':'7','name':'talk','owner_id':'5'}"
DiscordFakeEvent "CHANNEL_UPDATE", "{'id':'7','guild_id':'400','name':'renamed'}"
DiscordFakeEvent "GUILD_ROLE_CREATE", "{'guild_id':'400','role':{'id':'9','name':'New'}}"
DiscordFakeEvent "GUILD_ROLE_DELETE", "{'guild_id':'400','role_id':'8'}"
DiscordFakeEvent "GUILD_UPDATE", "{'id':'400','name':'บ้านใหม่','roles':[]}"
DiscordFakeMessage "7", "after changes"
big$ = STRING$(80001, "0")
FOR i = 2 TO 80000 STEP 2: ASC(big$, i) = 44: NEXT
DiscordFakeEvent "GUILD_CREATE", "{'id':'500','name':'huge','members':[" + big$ + "],'channels':[{'id':'50','name':'deep'}]}"
DiscordFakeGateway "wait 30"
DiscordFakeGateway "wait 20"
DiscordFakeMessage "7", "after huge"
DiscordFakeEvent "GUILD_DELETE", "{'id':'500'}"
DiscordFakeEvent "leave", "{'guild_id':'400','user':{'id':'5','username':'ann'}}"
DO WHILE DiscordPoll
    n = DiscordRecorded
    PRINT DiscordKind; " "; DiscordEventName; ": user "; DiscordAuthor; " "; DiscordUserName; " channel "; DiscordChannel; " message "; DiscordMessageId; " guild "; DiscordGuild
    IF DiscordCommandName <> "" THEN PRINT "an event is no command!"
    IF DiscordEvent("join") THEN DiscordReply "welcome": PRINT DiscordOk; DiscordError
    IF DiscordEvent("react") THEN PRINT DiscordEmoji
    IF DiscordEvent("edit") THEN PRINT DiscordText: DiscordReply "saw that": PRINT DiscordRecordedBody(DiscordRecorded)
    IF DiscordEvent("voice") THEN PRINT "voice ["; DiscordVoiceChange; "] from "; DiscordVoiceBefore
    IF DiscordEvent("THREAD_CREATE") THEN PRINT "in cache: "; DiscordChannelInfo("30", "name")
    IF DiscordText = "after changes" THEN
        n = DiscordRecorded
        PRINT DiscordGuildInfo("400", "name"); DiscordGuildInfo("400", "member_count"); " "; DiscordChannelInfo("7", "name"); " "; DiscordChannelInfo("7", "guild_id"); " "; DiscordRoleInfo("400", "9", "name"); " "; DiscordFindChannel("400", "Renamed"); "["; DiscordFindRole("400", "staff"); "]"; DiscordRecorded - n
        n = DiscordRecorded: x$ = DiscordChannelInfo("70", "name"): PRINT "a hidden channel is asked for:"; DiscordRecorded - n
        DiscordPresence "dnd"
        DiscordPresence "online", "custom", "ว่าง"
        DiscordPresence "asleep": PRINT DiscordOk; DiscordError
        DiscordPresence "online", "flying": PRINT DiscordOk; DiscordError
    END IF
    IF DiscordText = "after huge" THEN n = DiscordRecorded: PRINT DiscordGuildInfo("500", "name"); " "; DiscordChannelInfo("50", "name"); DiscordRecorded - n
LOOP
FOR i = 1 TO DiscordRecorded
    IF DiscordRecordedMethod(i) = "SEND" THEN PRINT DiscordRecordedBody(i)
NEXT
SYSTEM
