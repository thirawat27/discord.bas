' A shop report every evening, made of four packages: clockwork says when,
' dataframe adds up the sales and draws the chart, siamtext writes
' the total in words, and discord sends it while the bot goes on reading commands.
'   qbit install clockwork dataframe siamtext
'   qb run examples/daily.bas              (without a token: a demo, no network)
'   set DISCORD_TOKEN=...  and  set REPORT_CHANNEL=...   (a channel id)
'   qb run examples/daily.bas
'$IMPORT:'discord'
'$IMPORT:'clockwork'
'$IMPORT:'dataframe'
'$IMPORT:'siamtext_numbers'
'$IMPORT:'sys'
$CONSOLE:ONLY

DIM SHARED sales AS LONG
DIM channel AS STRING, demo AS LONG, done AS LONG, i AS LONG
sales = DF_ParseCSV("item,sold,baht" + CHR$(10) + "Coffee,42,2100" + CHR$(10) + "Tea,17,680" + CHR$(10) + "Cake,9,765" + CHR$(10))
channel = Sys_Env("REPORT_CHANNEL")
demo = (Sys_Env("DISCORD_TOKEN") = "")
DiscordToken Sys_Env("DISCORD_TOKEN")
IF demo THEN
    PRINT "No DISCORD_TOKEN: this is what the bot would send."
    channel = "200"
    DiscordRecord
    DiscordFakeMessage channel, "!report"
    ClockSetTime "2026-12-25 19:59" ' the clock of the demo
END IF

Job "report", "daily 20:00"
DO UNTIL done
    IF ClockPoll THEN
        IF Due("report") THEN SendReport channel
    END IF
    IF DiscordCheck THEN
        IF DiscordCommand("report") THEN SendReport DiscordChannel
    END IF
    IF demo THEN
        ClockAdvance 20
        IF ClockNow > ClockSeconds("2026-12-25 20:01") THEN done = -1
    ELSE
        _DELAY 0.05
    END IF
LOOP

FOR i = 1 TO DiscordRecorded
    IF DiscordRecordedMethod(i) = "POST" THEN PRINT DiscordRecordedUrl(i): PRINT "    "; OnlyJson(DiscordRecordedBody(i))
NEXT
SYSTEM

SUB SendReport (channel AS STRING)
    DIM c AS LONG, i AS LONG, total AS DOUBLE, file AS STRING
    file = "sales.png"
    c = DF_Chart("bar")
    DIM y(1 TO 3) AS DOUBLE
    FOR i = 0 TO DF_Rows(sales) - 1
        y(i + 1) = DF_Get(sales, i, "baht"): total = total + y(i + 1)
    NEXT
    DF_ChartSeries c, "baht", y()
    DF_ChartSave c, file
    DF_ChartFree c
    DiscordAddFile file, "Sales of the day"
    DiscordEmbed "Sales of " + ClockText(ClockNow, "long"), "", &H2E86DE
    FOR i = 0 TO DF_Rows(sales) - 1
        DiscordEmbedField DF_GetText(sales, i, "item"), LTRIM$(STR$(DF_Get(sales, i, "baht"))) + " baht", -1
    NEXT
    DiscordEmbedFooter "Total: " + BahtTextEnglish(total)
    DiscordEmbedImage "attachment://sales.png"
    DiscordSend channel, ""
    KILL file
END SUB

' The line with the message, without the bytes of the picture.
FUNCTION OnlyJson$ (body AS STRING)
    DIM p AS LONG
    p = INSTR(body, "{")
    OnlyJson$ = MID$(body, p, INSTR(p, body, CHR$(13)) - p)
END FUNCTION
