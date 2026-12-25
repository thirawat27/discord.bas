' discord with the other packages in one program: a clockwork reminder, a QR
' picture of codemark, a dataframe chart and a Thai date of siamtext.
' Needs: qbit install clockwork codemark dataframe siamtext
'$IMPORT:'discord'
'$IMPORT:'clockwork'
'$IMPORT:'codemark'
'$IMPORT:'dataframe'
'$IMPORT:'siamtext'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
ClockSetTime "2026-12-25 08:59"
Job "pay", "daily 09:00"
Job "chart", "daily 09:30"
DiscordFakeMessage "7", "!when"
FOR minute = 1 TO 40
    ClockAdvance 60
    IF ClockPoll THEN
        IF Due("pay") THEN
            DiscordAddFileData "qr.png", QrPng(PromptPayPayload("0812345678", 50), 4)
            DiscordEmbed "จ่ายเงินวัน" + ThaiWeekdayName(WeekdayOf(LEFT$(ClockText, 10))), ThaiDate(LEFT$(ClockText, 10))
            DiscordEmbedImage "attachment://qr.png"
            DiscordSend "7", BahtText(50)
            Show
        END IF
        IF Due("chart") THEN
            df = DF_ParseCSV("day,n" + CHR$(10) + "a,1" + CHR$(10) + "b,2" + CHR$(10))
            DF_Plot df, "bar", "day", "n", "chart.png"
            DF_Plot df, "bar", "day", "n", "chart.svg"
            DiscordAddFile "chart.png": DiscordAddFile "chart.svg"
            DiscordSend "7", "```" + CHR$(10) + DF_Str(df) + "```"
            Show
        END IF
    END IF
    IF DiscordCheck THEN
        IF DiscordCommand("when") THEN DiscordReply NextRun("pay"): PRINT DiscordRecordedBody(DiscordRecorded)
    END IF
NEXT
' DiscordPart cuts where siamtext sees no mark: no piece starts with one
t$ = "ที่นี่มีน้ำแข็งเย็นจัดให้ผู้ใหญ่ทุกคนดื่มก่อนไปเที่ยวป่า"
FOR size = 4 TO 12
    n = 0: all$ = ""
    DO
        n = n + 1: p$ = DiscordPart(t$, n, size)
        IF p$ = "" THEN EXIT DO
        all$ = all$ + p$
        IF ThaiWidth(LEFT$(p$, 3)) = 0 THEN bad = bad + 1
    LOOP
    IF all$ <> t$ THEN PRINT "lost letters at"; size
NEXT
PRINT "pieces that start with a mark:"; bad
SYSTEM

SUB Show
    DIM b AS STRING, i AS LONG, p AS LONG, crlf AS STRING
    crlf = CHR$(13) + CHR$(10)
    b = DiscordRecordedBody(DiscordRecorded)
    p = INSTR(b, "{")
    PRINT MID$(b, p, INSTR(p, b, crlf) - p)
    DO
        p = INSTR(p, b, "filename=")
        IF p = 0 THEN EXIT DO
        i = INSTR(p, b, crlf + crlf)
        PRINT MID$(b, p, INSTR(p, b, crlf) - p); " "; MID$(b, i - 9, 9); INSTR(MID$(b, i + 4, 8), "PNG") > 0
        p = i
    LOOP
END SUB
