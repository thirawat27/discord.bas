# discord

บอต Discord สำหรับ [QBNex](https://github.com/thirawat27/QBNex) ด้วยคำสั่ง BASIC ธรรมดา
ทั้งข้อความและ slash command จาก gateway คำสั่งแบบมี prefix อย่าง `!ping` การตอบกลับ embed ปุ่ม เมนู
แบบฟอร์ม ไฟล์ โพล เธรด event การดูแลสมาชิก ข้อความส่วนตัว และ webhook เขียนด้วยภาษา QBNex บน gateway ของ Discord
(โมดูล `ws` ของ QBNex) และ REST API

[English](README.md)

```basic
'$IMPORT:'discord'
'$IMPORT:'sys'
$CONSOLE:ONLY

DiscordToken Sys_Env("DISCORD_TOKEN")

DO WHILE DiscordPoll
    IF DiscordCommand("ping") THEN DiscordReply "pong"
    IF DiscordCommand("say") THEN DiscordSend DiscordChannel, DiscordArgs
    IF DiscordSlash("roll") THEN DiscordReply STR$(INT(RND * 6) + 1)
    IF INSTR(LCASE$(DiscordText), "ขอบคุณ") THEN DiscordReact "❤️"
LOOP
```

`DiscordPoll` รอข้อความหรือ interaction ถัดไป (slash command หรือการกดปุ่ม) แล้วลูปทำงานหนึ่งรอบต่อหนึ่งรายการ
`DiscordCommand`, `DiscordSlash`, `DiscordPressed`, `DiscordText`, `DiscordAuthorName` และฟังก์ชันอื่น ๆ
บอกว่าเป็นอะไร ไม่มี callback ไม่มี thread ไม่ต้องตั้งค่าอะไรก่อน

## อ่านข้อความอย่างไร: gateway

`DiscordPoll` ครั้งแรกถาม `GET /gateway/bot` หาที่อยู่ gateway เปิด WebSocket (`?v=10&encoding=json`)
แล้ว identify บอตด้วยโทเค็นและ intents จากนั้นโมดูลทำสิ่งที่ gateway ต้องการไประหว่างที่ลูปของคุณทำงาน:
heartbeat (พร้อม sequence ล่าสุด ครั้งแรกหลังเวลาสุ่มส่วนหนึ่งของช่วง) นำ `MESSAGE_CREATE` และ
`INTERACTION_CREATE` เข้าคิว ต่อใหม่และ resume (ไปที่ `resume_gateway_url` พร้อม session id และ sequence)
หลัง op 7, op 9, ไม่ได้ heartbeat ACK หรือการเชื่อมต่อหลุด และเริ่ม session ใหม่เมื่อ resume ไม่ได้
ส่วน close code ที่ต่อใหม่กี่ครั้งก็ไม่หาย (4004 โทเค็นผิด, 4010 ถึง 4013, 4014 intent ที่บอตไม่ได้รับอนุญาต)
จะจบโปรแกรมพร้อมข้อความบอกว่าต้องแก้อะไร

- intents เริ่มต้นคือ GUILDS, GUILD_MESSAGES, DIRECT_MESSAGES และ MESSAGE_CONTENT (`DiscordIntents 37377`)
  ต้องเปิด Message Content ใน Developer Portal (หน้า Bot ของแอป) ด้วย ไม่อย่างนั้น Discord ปิดการเชื่อมต่อด้วย 4014
  ถ้าไม่เปิด ให้ใช้ `DiscordIntents 4609` กับ slash command บอตจะเห็นเฉพาะข้อความที่ mention บอต
- `DiscordWatch` จำกัดข้อความให้มาจากบางแชนเนล (ค่าเริ่มต้นคือทุกแชนเนลที่บอตเห็น)
- การส่งใช้ REST API เสมอ
- การเชื่อมต่อเดียว ไม่แบ่ง shard ใช้ได้ถึง 2,500 เซิร์ฟเวอร์ ไม่รองรับการส่งเสียงพูด
- ทำทีละอย่าง ระหว่างที่ลูปของคุณทำงานหรือคำขอรอคำตอบอยู่ ข้อความถัดไปต้องรอ ข้อความที่รออยู่เก็บไว้ในหน่วยความจำ
  ไม่ได้เก็บลงดิสก์ และข้อความที่มาตอนโปรแกรมปิดอยู่จะไม่ถูกอ่านย้อนหลัง
- โมดูลรอตาม rate limit ให้เอง คำขอหนึ่งรอได้ไม่เกิน 60 วินาที ถ้า Discord ให้รอนานกว่านั้น คำขอจะล้มเหลว
  โดย `DiscordStatus` เป็น 429 และ `DiscordError` บอกว่าลองใหม่ได้เมื่อไร

`DiscordPolling` คืออีกวิธีโดยไม่ใช้ WebSocket: ทุก `DiscordInterval` วินาที (ค่าเริ่มต้น 2) จะถาม
`GET /channels/{id}/messages?after={id ล่าสุด}` ของแต่ละแชนเนลที่ให้ไว้กับ `DiscordWatch`
ไม่ต้องใช้ gateway แต่การตอบช้ากว่า อ่านได้เฉพาะแชนเนลที่เฝ้า และไม่มี slash command หรือปุ่ม

## ติดตั้ง

```sh
qbit install discord            # จากทะเบียนกลาง
qbit install ./discord          # หรือจากสำเนาของ repo นี้
```

`siamtext` (ใช้ตัดข้อความไทยยาว ๆ ไม่ให้สระและวรรณยุกต์หลุดจากตัวอักษร) และ `webnest`
(ใช้เขียนข้อความ JSON และส่วนของ URL) จะถูกติดตั้งมาด้วย
ส่วนตัวอย่าง `daily` ต้องใช้ `qbit install clockwork dataframe` เพิ่ม

## สร้างบอต

ใน [Developer Portal](https://discord.com/developers/applications) สร้างแอปพลิเคชัน ที่หน้า Bot
กด Reset Token (เก็บโทเค็นไว้ในตัวแปรสภาพแวดล้อม ไม่ใส่ในซอร์สโค้ด) และเปิด Message Content Intent
ที่หน้า OAuth2 ส่วน URL Generator เลือก `bot` กับสิทธิ์ View Channels, Send Messages, Read Message
History และ Add Reactions (เพิ่ม `applications.commands` สำหรับ slash command) แล้วเปิด URL
เพื่อเพิ่มบอตเข้าเซิร์ฟเวอร์ เมื่อเปิด Developer Mode
(User Settings, Advanced) แล้ว คลิกขวาที่แชนเนลเลือก Copy Channel ID เพื่อใช้กับ `DiscordWatch`

## Showcase

ผลที่ [`offline`](examples/offline.bas) พิมพ์ออกมา ไม่ต้องมีโทเค็น โหมดบันทึกจะสร้างข้อความเข้าให้ และแสดงสิ่งที่บอตจะส่ง ในตัวอย่างนี้การเชื่อมต่อหลุดหนึ่งครั้ง แล้วบอตต่อกลับเอง

```text
ann: !ping
ann: hello
bo: !roll
cy: !ping

GET https://discord.com/api/v10/gateway/bot
WS wss://gateway.discord.gg/?v=10&encoding=json
SEND gateway
    {"op":2,"d":{"token":"","intents":37377,"properties":{"os":"qbnex","browser":"qbnex-discord","device":"qbnex-discord"}}}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"pong","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000001","channel_id":"111","fail_if_not_exists":false}}
SEND gateway
    {"op":1,"d":3}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"You rolled 5.","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000003","channel_id":"111","fail_if_not_exists":false}}
WS wss://resume.fake.gateway/?v=10&encoding=json
SEND gateway
    {"op":6,"d":{"token":"","session_id":"fake-session-1","seq":4}}
POST https://discord.com/api/v10/channels/111/messages
    {"content":"pong","allowed_mentions":{"parse":["users"]},"message_reference":{"message_id":"1300000000000000004","channel_id":"111","fail_if_not_exists":false}}
```

## ตัวอย่าง

| | |
|---|---|
| [pingbot](examples/pingbot.bas) | `!ping`, `!roll`, `!say`, `!info` พร้อม embed และรีแอ็กชันเมื่อมีคนขอบคุณ |
| [slash](examples/slash.bas) | slash command `/echo` และ `/vote` พร้อมปุ่ม และตอบเมื่อมีคนกดปุ่ม |
| [club](examples/club.bas) | แบบฟอร์ม เมนู ไฟล์ที่ส่งตามมาทีหลัง `/timeout` สำหรับผู้ดูแล และข้อความต้อนรับ ถ้าไม่มีโทเค็นจะเล่นตัวอย่างให้ดู |
| [daily](examples/daily.bas) | รายงานร้านทุกเย็น ใช้ [clockwork](https://github.com/thirawat27/clockwork) ตั้งเวลา [dataframe](https://github.com/thirawat27/dataframe) วาดกราฟ และ [siamtext](https://github.com/thirawat27/siamtext) เขียนยอดรวมเป็นตัวหนังสือ ถ้าไม่มีโทเค็นจะเล่นตัวอย่างให้ดู |
| [offline](examples/offline.bas) | บอตกับ gateway ปลอมของโหมดบันทึก ไม่ต้องมีโทเค็น ไม่ใช้เครือข่าย |
| [webhook](examples/webhook.bas) | ส่งข้อความพร้อม embed ผ่าน webhook โดยไม่ต้องมีบอต |

## ลูป

| | |
|---|---|
| `DO WHILE DiscordPoll` ... `LOOP` | หนึ่งรอบต่อหนึ่งข้อความหรือ interaction จบหลัง `DiscordStop` |
| `DiscordCheck` | -1 เมื่อมีรายการอยู่ตอนนี้ ไม่อย่างนั้นได้ 0 ทันที สำหรับลูปที่ทำอย่างอื่นด้วย |
| `DiscordKind` | `"message"`, `"interaction"` หรือ `"event"` |
| `DiscordPrefix "?"` | เปลี่ยน prefix (ค่าเริ่มต้น `!`) และ `@Bot ping` ก็ใช้ได้ |
| `DiscordSlash("echo")`, `DiscordOption("text")` | slash command และค่าที่ใส่มากับมัน |
| `DiscordPressed("again")` | การกดปุ่มที่สร้างด้วย `DiscordAddButton` |

ข้อความของบอตและ webhook (รวมถึงของบอตเอง) จะถูกข้าม `DiscordIgnoreBots 0` ให้อ่านด้วย

## การส่ง

```basic
DiscordReply "pong"                                  ' ตอบกลับข้อความนี้
DiscordSend "123456789012345678", "สวัสดีแชนเนล"
DiscordDM DiscordAuthor, "ความลับ"
DiscordEdit DiscordChannel, DiscordSentId, "แก้แล้ว"
DiscordDelete DiscordChannel, DiscordMessageId
DiscordReact "👍"                                    ' หรือ "name:id" สำหรับอีโมจิของเซิร์ฟเวอร์
DiscordTyping DiscordChannel
DiscordWebhook webhookUrl$, "สำรองข้อมูลเสร็จแล้ว", "Backup bot"
```

slash command และปุ่ม:

```basic
DiscordRegisterCommand "echo", "พูดตาม", "text", "ข้อความ"     ' ครั้งเดียวพอ Discord เก็บไว้ให้
...
IF DiscordSlash("echo") THEN
    DiscordAddButton "อีกครั้ง", "again"
    DiscordRespond DiscordOption("text")            ' DiscordRespond text$, -1: เห็นเฉพาะคนที่ใช้
END IF
IF DiscordPressed("again") THEN DiscordUpdate "กดโดย " + DiscordAuthorName
```

ต้องตอบ interaction ภายใน 3 วินาที `DiscordReply` ก็ใช้ตอบได้ การกดปุ่มที่ลูปไม่ได้ตอบ
จะได้รับคำตอบเงียบ ๆ เมื่อรอบถัดไปเริ่ม

embed ที่สร้างก่อนส่งข้อความจะไปกับข้อความนั้น:

```basic
DiscordEmbed "อากาศ", "แดดดีทั้งวัน", &H5865F2
DiscordEmbedField "สูงสุด", "33 C", -1
DiscordEmbedField "ต่ำสุด", "26 C", -1
DiscordEmbedFooter "อัปเดต 09:00"
DiscordReply ""
```

`@everyone`, `@here` และการ mention บทบาทในข้อความที่ส่ง จะไม่แจ้งเตือนใครจนกว่าจะสั่ง
`DiscordAllowMentions "users roles everyone"` บอตที่พูดตามผู้ใช้จึงไม่ถูกใช้ปลุกคนทั้งเซิร์ฟเวอร์
`DiscordCall(verb$, route$, json$)` เรียก route อื่นใดก็ได้ ส่วน `DiscordOk`, `DiscordError` และ
`DiscordStatus` บอกผลของคำขอล่าสุด

## มากกว่าข้อความ

คำตอบที่ต้องใช้เวลา เมนู และแบบฟอร์ม:

```basic
IF DiscordSlash("report") THEN
    DiscordDefer                                    ' มีเวลา 15 นาทีแทน 3 วินาที
    DiscordAddFile "report.pdf"
    DiscordRespond "ได้แล้ว"
    DiscordFollowUp "ข้อความนี้เห็นคนเดียว", -1
END IF
IF DiscordSlash("join") THEN
    DiscordModalText "name", "ชื่อของคุณ"
    DiscordModal "signup", "สมัครเข้าชมรม"
END IF
IF DiscordModalSent("signup") THEN
    DiscordAddSelect "team", "เลือกทีม"
    DiscordSelectOption "แดง", "red"
    DiscordSelectOption "น้ำเงิน", "blue"
    DiscordRespond "สวัสดี " + DiscordInput("name")
END IF
IF DiscordSelected("team") THEN DiscordUpdate "ทีม " + DiscordChoice
```

คำสั่งที่มีตัวเลือกหลายชนิด คำสั่งย่อย และคำแนะนำระหว่างพิมพ์ (สร้างครั้งเดียวพอ):

```basic
DiscordCommandOption "who", "สมาชิก", "user", -1
DiscordCommandOption "minutes", "กี่นาที", "integer"
DiscordOptionLimits 1, 1440
DiscordCommandFor "moderate_members"                ' เห็นเฉพาะผู้ดูแล
DiscordRegisterCommand "quiet", "ให้สมาชิกพักก่อน"
```

event สมาชิก แชนเนล และรายการต่าง ๆ:

```basic
DiscordEvents "join react voice"                    ' เรียกก่อน DiscordPoll ครั้งแรก
DiscordPresence "online", "watching", "ผลการทดสอบ"
...
IF DiscordEvent("join") THEN DiscordDM DiscordAuthor, "ยินดีต้อนรับ!"
IF DiscordCommand("kick") THEN
    IF DiscordCan("kick_members") THEN DiscordKick DiscordGuild, DiscordArgs, "สั่งโดย " + DiscordUserName
END IF
IF DiscordCommand("talk") THEN DiscordThread DiscordChannel, "คุยกันต่อ", DiscordMessageId
FOR i = 1 TO DiscordHistory(DiscordChannel, 20)
    PRINT DiscordItem(i, "author.username"); ": "; DiscordItem(i, "content")
NEXT
```

นอกจากนี้ยังมีโพล โพสต์ในฟอรัม บทบาท ลิงก์เชิญ อีโมจิ กิจกรรมตามกำหนดเวลา การปักหมุด การลบหลายข้อความพร้อมกัน
การแบ่งข้อความยาวเป็นหลายข้อความ (`DiscordReplyLong`) ซึ่งไม่ตัดสระและวรรณยุกต์ไทยออกจากตัวอักษร
แคชของเซิร์ฟเวอร์ แชนเนล และบทบาท และการจำบทสนทนากับผู้ใช้แต่ละคน (`DiscordState`, `DiscordRemember`)
โมดูลตรวจขีดจำกัดของ Discord ก่อนส่ง และ `DiscordError` บอกว่าอะไรยาวเกินไป

## ทดสอบและสาธิตด้วยโหมดบันทึก

```basic
DiscordRecord                                 ' ไม่มีอะไรออกไปที่เครือข่าย
DiscordFakeMessage "111", "!ping"             ' ข้อความจาก gateway ปลอม
DiscordFakeGateway "wait 45"                  ' เวลาผ่านไป ถึงเวลา heartbeat
DiscordFakeGateway "close 4000 test"          ' บอต resume เอง
DO WHILE DiscordPoll                          ' จบเมื่อ gateway ปลอมไม่มีอะไรจะส่งแล้ว
    IF DiscordCommand("ping") THEN DiscordReply "pong"
LOOP
FOR i = 1 TO DiscordRecorded
    PRINT DiscordRecordedMethod(i); " "; DiscordRecordedUrl(i); " "; DiscordRecordedBody(i)
NEXT
```

ทุกคำขอถูกเก็บไว้พร้อมเมธอด URL เฮดเดอร์ และ body รวมถึงทุกเฟรมที่บอตส่งไปที่ gateway
(Identify, heartbeat, Resume, การปิด) ส่วน `DiscordFakeReply` กำหนดคำตอบ (รวมถึงข้อผิดพลาดและ 429)
และ `DiscordFakeGateway` รับ payload ใดก็ได้ (`INTERACTION_CREATE`, op 7, op 9 ...)
และ `DiscordFakeSlash`, `DiscordFakePress`, `DiscordFakeModal` กับ `DiscordFakeEvent` เล่นเป็นผู้ใช้
`DiscordApiBase` และ `DiscordGatewayUrl` ชี้บอตไปยังเซิร์ฟเวอร์อื่น เทสต์ของแพ็กเกจนี้จึงรันบอตผ่าน
WebSocket จริงกับ gateway ปลอมบน `127.0.0.1` ด้วย

ทุกคำสั่งและฟังก์ชันอยู่ใน [docs/reference.md](docs/reference.md)

## สัญญาอนุญาต

MIT
