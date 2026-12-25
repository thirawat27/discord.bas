' New parts of discord checked with qbtest.
' Needs: qbit install qbtest
'$IMPORT:'discord'
'$IMPORT:'qbtest'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
TestTiming 0

Test "permissions in words are the numbers of the API"
ExpectText DiscordPermissions("create_instant_invite"), "1"
ExpectText DiscordPermissions("administrator, view_channel"), "1032"
ExpectText DiscordPermissions("moderate_members"), "1099511627776"
ExpectText DiscordPermissions("KICK_MEMBERS kick_members"), "2"
ExpectText DiscordPermissions("nonsense"), ""

Test "an id holds its time"
ExpectEqual DiscordIdTime("175928847299117063"), 1462015105796
ExpectEqual DiscordIdTime(""), 1420070400000

Test "a text in pieces"
ExpectText DiscordPart("one two", 1, 4), "one"
ExpectText DiscordPart("one two", 2, 4), "two"
ExpectText DiscordPart("one two", 3, 4), ""
ExpectText DiscordPart("กำ", 1, 2), "กำ"
ExpectText DiscordPart("ดีเรียน", 1, 4), "ดี"
ExpectText DiscordPart("ดีเรียน", 2, 5), "เรียน"
ExpectText DiscordPart("เปลี่ยน", 1, 4), "เป"
ExpectText DiscordPart("ab👨‍👩", 1, 5), "ab"
ExpectText DiscordPart("ab👨‍👩", 2, 5), "👨‍👩"

Test "mentions and times"
ExpectText DiscordMention("5"), "<@5>"
ExpectText DiscordTime(1000, "R"), "<t:1:R>"

Test "a request that is refused is not made"
before = DiscordRecorded
DiscordTimeout "1", "2", 99999
ExpectFalse DiscordOk
ExpectContains DiscordError, "28 days"
ExpectEqual DiscordRecorded, before

TestDone
