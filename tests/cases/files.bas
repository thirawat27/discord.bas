' Files with a message (multipart/form-data), message flags, a poll, embed
' extras, and what is refused before it is sent.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"

OPEN "note.txt" FOR OUTPUT AS #1
PRINT #1, "hello";
CLOSE #1
DiscordAddFile "note.txt", "a note", -1
DiscordAddFileData "bad" + CHR$(34) + "/na" + CHR$(10) + "me.png", CHR$(137) + "PNG" + CHR$(13) + CHR$(10) + CHR$(26) + CHR$(10) + "qbnex-discord-1"
DiscordEmbed "picture"
DiscordEmbedImage "attachment://note.txt"
DiscordSend "1", "ไฟล์"
PRINT DiscordOk; DiscordSentId
Show
DiscordSend "1", "no files now"
Show

PRINT "-- edit, webhook"
DiscordAddFileData "new.txt", "new"
DiscordEdit "1", "2", "changed"
Show
DiscordAddFileData "hook.txt", ""
DiscordWebhook "https://discord.com/api/webhooks/1/x", "posted"
Show

PRINT "-- flags and poll"
DiscordMessageFlags "silent, nolinks tts"
DiscordSend "1", "quiet"
Show
DiscordAddPoll "ไปไหนดี?", 48, -1
DiscordPollAnswer "ทะเล", "🏖️"
DiscordPollAnswer "ภูเขา", "<:hill:55>"
DiscordSend "1", ""
Show
DiscordEndPoll "1", "2"
PRINT DiscordRecordedMethod(DiscordRecorded); " "; DiscordRecordedUrl(DiscordRecorded)
DiscordFakeReply "{'id':'2','poll':{'results':{'answer_counts':[{'id':1,'count':3},{'id':2,'count':7}]}}}"
PRINT "votes:"; DiscordPollVotes("1", "2", 2)

PRINT "-- embed extras"
DiscordEmbed "t"
DiscordEmbedAuthor "Ann", "https://a.example", "https://a.example/i.png"
DiscordEmbedFooter "foot", "https://a.example/f.png"
DiscordEmbedTimestamp "2026-01-31T19:00:00+07:00"
DiscordEmbed "now"
DiscordEmbedTimestamp
DiscordSend "1", ""
Show

PRINT "-- refused"
sent = DiscordRecorded
DiscordAddFile "missing.txt": Refused "a missing file"
FOR i = 1 TO 11: DiscordAddFileData "f", "x": NEXT: Refused "11 files"
DiscordEmbed STRING$(256, "x"): DiscordEmbed SPACE$(20) + STRING$(256, "x"): PRINT "256 is fine:";: DiscordSend "1", "": PRINT DiscordOk
sent = DiscordRecorded
DiscordEmbed STRING$(257, "x"): Refused "title"
DiscordEmbed "", STRING$(4097, "x"): Refused "description"
DiscordEmbed "": DiscordEmbedField "n", STRING$(1025, "x"): Refused "field"
DiscordEmbed "": FOR i = 1 TO 26: DiscordEmbedField "n", "v": NEXT: Refused "26 fields"
DiscordEmbed "", STRING$(4000, "x"): DiscordEmbed "", STRING$(2001, "x"): Refused "6001 in all"
DiscordEmbedTimestamp "tomorrow": Refused "time"
DiscordAddPoll "": Refused "no question"
DiscordAddPoll "q": Refused "no answers"
DiscordAddPoll "q", 769: DiscordPollAnswer "a": Refused "hours"
DiscordPollAnswer "a": Refused "answer first"
DiscordMessageFlags "loud": Refused "flag"
PRINT "requests sent by all those:"; DiscordRecorded - sent
DiscordSend "1", "after": PRINT DiscordOk; DiscordRecordedBody(DiscordRecorded)
SYSTEM

SUB Refused (what AS STRING)
    DiscordSend "1", "x"
    PRINT what; ":"; DiscordOk; DiscordStatus; " "; DiscordError
END SUB

SUB Show
    DIM n AS LONG, b AS STRING, i AS LONG
    n = DiscordRecorded
    PRINT DiscordRecordedMethod(n); " "; MID$(DiscordRecordedUrl(n), INSTR(DiscordRecordedUrl(n), "/api/") + 4)
    b = DiscordRecordedHeaders(n)
    PRINT MID$(b, INSTR(b, "Content-Type"))
    b = DiscordRecordedBody(n)
    i = INSTR(b, CHR$(137) + "PNG")
    IF i THEN MID$(b, i, 1) = "?"
    DO
        i = INSTR(b, CHR$(13))
        IF i = 0 THEN EXIT DO
        MID$(b, i, 1) = "~"
    LOOP
    PRINT b
END SUB
