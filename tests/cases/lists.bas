' Lists read page by page, lookups that are used again, names, permissions,
' purging, and long texts cut in pieces.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordFakeReply Page$(300, 100, -1)
DiscordFakeReply Page$(200, 20, -1)
PRINT "history:"; DiscordHistory("7", 150); DiscordItems; DiscordItem(1, "id"); " "; DiscordItem(101, "id"); " "; DiscordItem(120, "author.name"); "["; DiscordItem(121, "id"); DiscordItem(0, "id"); "]"
PRINT DiscordItem(2, "")
DiscordFakeReply "[]": PRINT "empty:"; DiscordHistory("7", 5, "99")
DiscordFakeReply "{'message':'Missing Access','code':50001}", 403
PRINT "refused:"; DiscordHistory("7"); DiscordOk; DiscordError
DiscordFakeReply "not json": PRINT "not JSON:"; DiscordRoles("400"); DiscordOk; DiscordError
DiscordFakeReply "[{'id':'1'},{'id'": PRINT "cut off:"; DiscordRoles("400")
DiscordFakeReply "{'items':[{'pinned_at':'x','message':{'id':'5','content':'keep, {this}'}}],'has_more':false}"
PRINT "pins:"; DiscordPins("7"); DiscordItem(1, "content")
DiscordFakeReply "[{'user':{'id':'5','username':'ann'},'nick':null,'roles':['9']}]": PRINT "members:"; DiscordMembers("400", 2000); DiscordItem(1, "user.username"); " "; DiscordItem(1, "roles[0]")
DiscordFakeReply "[]": PRINT "find:"; DiscordFindMembers("400", "น้อง a", 5)
DiscordFakeReply "[]": PRINT DiscordBans("400");
DiscordFakeReply "[]": PRINT DiscordInvites("400");
DiscordFakeReply "[]": PRINT DiscordEmojis("400");
DiscordFakeReply "[]": PRINT DiscordScheduledEvents("400");
DiscordFakeReply "[]": PRINT DiscordChannels("400");
DiscordFakeReply "{'threads':[{'id':'1'}]}": PRINT DiscordThreads("400");
DiscordFakeReply "[]": PRINT DiscordGuilds;
DiscordFakeReply "[]": PRINT DiscordReactionUsers("7", "77", "👍");
DiscordFakeReply "[]": PRINT DiscordList("/guilds/400/stickers")
Urls
PRINT "-- lookups"
DiscordFakeReply "{'id':'400','name':'บ้าน','owner_id':'5'}"
PRINT DiscordGuildInfo("400", "name"); " "; DiscordGuildInfo("400", "owner_id"); " "; DiscordGuildInfo("400", "")
DiscordFakeReply "{'id':'7','name':'news'}": PRINT DiscordChannelInfo("7", "name")
DiscordRenameChannel "7", "old news"
DiscordFakeReply "{'id':'7','name':'old news'}": PRINT DiscordChannelInfo("7", "name")
DiscordFakeReply "[{'id':'8','name':'Staff'},{'id':'9','name':'สมาชิก'}]"
PRINT DiscordFindRole("400", "staff"); " "; DiscordFindRole("400", "สมาชิก"); "["; DiscordFindRole("400", "none"); "]"
DiscordFakeReply "{'user':{'id':'5','username':'ann'},'roles':['8']}"
PRINT DiscordHasRole("400", "5", "8"); DiscordHasRole("400", "5", "9"); DiscordMemberInfo("400", "5", "user.username")
DiscordFakeReply "", 404: PRINT "["; DiscordUserInfo("6", "username"); "]"; DiscordOk; DiscordError
Urls
PRINT "-- permissions"
PRINT DiscordPermissions("kick_members manage_messages"); " "; DiscordPermissions("bypass_slowmode"); " "; DiscordPermissions(""); "["; DiscordPermissions("fly"); "]"; DiscordError
DiscordFakeReply "{'permissions':'8194'}": PRINT DiscordCan("kick_members", "5", "7"); DiscordCan("ban_members", "5", "7")
DiscordFakeReply "{'permissions':'8'}": PRINT "admin:"; DiscordCan("bypass_slowmode", "6", "7")
DiscordFakeReply "", 403: PRINT "unknown:"; DiscordCan("connect", "8", "7"); DiscordError
PRINT DiscordCan("connect"); DiscordError
DiscordFakeSlash "x"
DO WHILE DiscordPoll
    n = DiscordRecorded
    PRINT "interaction:"; DiscordCan("send_messages"); DiscordCan("kick_members"); DiscordBotCan("view_channel"); DiscordRecorded - n
LOOP
PRINT "-- purge"
DiscordFakeReply "[{'id':'1456055755000000003'},{'id':'1456055755000000002'},{'id':'175928847299117063'}]"
PRINT "deleted:"; DiscordPurge("7", 3); DiscordRecordedBody(DiscordRecorded)
PRINT DiscordIdTime("175928847299117063")
PRINT DiscordTime(DiscordIdTime("175928847299117063"), "R"); " "; DiscordMention("5"); DiscordMention("9", "role"); DiscordMention("7", "channel")
PRINT "-- pieces"
t$ = "one two three" + CHR$(10) + "four five"
FOR i = 1 TO 5: PRINT "["; DiscordPart(t$, i, 10); "]";: NEXT: PRINT
FOR i = 1 TO 4: PRINT "["; DiscordPart("ที่นี่ดี", i, 4); "]";: NEXT: PRINT
FOR i = 1 TO 4: PRINT "["; DiscordPart("😀😀😀", i, 3); "]";: NEXT: PRINT
PRINT "["; DiscordPart("", 1); DiscordPart("  ", 1); DiscordPart("abc", 0); "]"
FOR i = 1 TO 4: PRINT LEN(DiscordPart(STRING$(4100, "x"), i));: NEXT: PRINT
DiscordRecordClear
DiscordAddButton "b", "b"
DiscordSendLong "7", STRING$(1990, "x") + " " + STRING$(1990, "y") + " end"
DiscordMessageFlags "silent"
DiscordSendLong "7", "short"
FOR i = 1 TO DiscordRecorded
    b$ = DiscordRecordedBody(i)
    PRINT LEN(b$); INSTR(b$, "components") > 0; INSTR(b$, "flags") > 0; RIGHT$(DiscordRecordedUrl(i), 20)
NEXT
SYSTEM

SUB Urls
    DIM i AS LONG
    FOR i = 1 TO DiscordRecorded
        PRINT DiscordRecordedMethod(i); " "; MID$(DiscordRecordedUrl(i), 28)
    NEXT
    DiscordRecordClear
END SUB

FUNCTION Page$ (first AS LONG, n AS LONG, way AS LONG)
    DIM i AS LONG, r AS STRING
    FOR i = 0 TO n - 1
        IF i THEN r = r + ","
        r = r + "{'id':'" + LTRIM$(STR$(first + i * way)) + "','author':{'name':'a, \'b\' ]}'}}"
    NEXT
    Page$ = "[" + r + "]"
END FUNCTION
