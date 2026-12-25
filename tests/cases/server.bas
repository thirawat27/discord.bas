' Members, roles, channels, threads, invites, emoji and scheduled events, with
' reasons for the audit log, and values that are refused.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordKick "400", "5", "สแปม 1"
DiscordBan "400", "5", "", 3600
DiscordUnban "400", "5"
DiscordTimeout "400", "5", 90, "calm down"
DiscordTimeout "400", "5", 0
DiscordNickname "400", "5", "น้อง"
DiscordAddRole "400", "5", "9"
DiscordRemoveRole "400", "5", "9"
DiscordMakeRole "400", "Staff", &H00FF00, "kick_members moderate_members", -1: PRINT "role "; DiscordNewId
DiscordEditRole "400", "9", "{'name':'Crew'}"
DiscordDeleteRole "400", "9"
DiscordMakeChannel "400", "ห้องใหม่", "forum", "3", "topic": PRINT "channel "; DiscordNewId
DiscordRenameChannel "7", "news"
DiscordTopic "7", "all news"
DiscordSlowmode "7", 10
DiscordChannelRule "7", "9", "view_channel", "send_messages"
DiscordChannelRule "7", "9", "", ""
DiscordDeleteChannel "7", "old"
PRINT "invite "; DiscordInvite("7", 3600, 5)
DiscordDeleteInvite "abc"
PRINT "-- threads"
DiscordThread "7", "talk": PRINT "thread "; DiscordNewId
DiscordThread "7", "about it", "77", 60
DiscordThread "7", "staff", "", 10080, -1
DiscordEmbed "e"
DiscordForumPost "7", "Title", "text", "11, 12": PRINT "post "; DiscordNewId; " "; DiscordSentId
DiscordCloseThread "8", -1
DiscordOpenThread "8"
DiscordJoinThread "8"
DiscordLeaveThread "8"
DiscordAddToThread "8", "5"
DiscordRemoveFromThread "8", "5"
PRINT "-- emoji, events"
OPEN "e.gif" FOR OUTPUT AS #1: PRINT #1, "GIF89a!";: CLOSE #1
DiscordMakeEmoji "400", "wave", "e.gif": PRINT "emoji "; DiscordNewId
DiscordMakeEmoji "", "mine", "e.gif"
DiscordDeleteEmoji "400", "55"
DiscordMakeEvent "400", "ปาร์ตี้", "2026-01-31T19:00:00+07:00", "เชียงใหม่", "2026-01-31T21:00:00+07:00", "Bring food"
DiscordMakeEvent "400", "Talk", "2026-01-31T12:00:00Z", "123"
DiscordSetEvent "400", "66", "start"
DiscordDeleteEvent "400", "66"
PRINT "-- messages"
DiscordPin "7", "77", "good"
DiscordUnpin "7", "77"
DiscordPublish "7", "77"
DiscordForward "7", "6", "66"
DiscordClearReactions "7", "77"
DiscordClearReactions "7", "77", "👍"
DiscordRemoveReaction "7", "77", "a:1", "5"
DiscordBulkDelete "7", "1 2, 2 3"
DiscordBulkDelete "7", "4"
FOR i = 1 TO 101: ids$ = ids$ + STR$(1000 + i): NEXT
n = DiscordRecorded
DiscordBulkDelete "7", ids$: PRINT "101 messages:"; DiscordRecorded - n
FOR i = 1 TO DiscordRecorded
    h$ = DiscordRecordedHeaders(i): p = INSTR(h$, "X-Audit")
    b$ = DiscordRecordedBody(i): IF LEN(b$) > 600 THEN b$ = LEFT$(b$, 40) + "..."
    PRINT DiscordRecordedMethod(i); " "; MID$(DiscordRecordedUrl(i), 28); " "; b$
    IF p THEN PRINT "    "; MID$(h$, p)
NEXT
PRINT "-- refused"
n = DiscordRecorded
DiscordBan "400", "5", "", 604801: Why
DiscordTimeout "400", "5", 40321: Why
DiscordNickname "400", "5", STRING$(33, "x"): Why
DiscordMakeRole "400", "x", 0, "fly": Why
DiscordMakeChannel "400", "x", "moon": Why
DiscordMakeChannel "400", "": Why
DiscordSlowmode "7", 21601: Why
DiscordChannelRule "7", "9", "view_channel", "fly": Why
PRINT DiscordInvite("7", 604801);: Why
DiscordThread "7", "", "": Why
DiscordThread "7", "x", "", 61: Why
DiscordMakeEmoji "400", "x", "none.png": Why
OPEN "bad.png" FOR OUTPUT AS #1: PRINT #1, "text": CLOSE #1
DiscordMakeEmoji "400", "x", "bad.png": Why
DiscordMakeEvent "400", "x", "tomorrow", "y": Why
DiscordMakeEvent "400", "x", "2026-01-31T12:00:00Z", "y": Why
DiscordMakeEvent "400", "x", "2026-01-31T12:00:00Z", "y", "2026-01-31T11:00:00Z": Why
DiscordSetEvent "400", "66", "pause": Why
DiscordBulkDelete "7", " , ": Why
PRINT "requests:"; DiscordRecorded - n
DiscordDeleteChannel "../guilds/400": PRINT DiscordRecordedUrl(DiscordRecorded)
DiscordDeleteChannel "": PRINT DiscordRecordedUrl(DiscordRecorded)
SYSTEM

SUB Why
    PRINT DiscordOk; DiscordError
END SUB
