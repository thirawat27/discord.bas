' DiscordPolling and answers that Json_Parse has no room for (32767 values):
' the bot asks for fewer messages, and they still come in the order they were
' written, all channels together. One message that is too big by itself is
' stepped past. A first look answered with the error page of a proxy is
' repeated: messages from before the start are not read.
'$IMPORT:'discord'
$CONSOLE:ONLY
'$INCLUDE:'fakeserver.bi'
DIM SHARED port AS LONG
IF LEFT$(COMMAND$, 6) = "serve " THEN port = VAL(MID$(COMMAND$, 7)): Serve: SYSTEM
JsonPoolLimit& = 32767 ' QBNex after 2.7.0 has room for more: hold it to this
port = FsStart
DiscordPolling
DiscordApiBase "http://127.0.0.1:" + LTRIM$(STR$(port))
DiscordToken "NET.TOKEN"
DiscordWatch "1": DiscordWatch "2": DiscordWatch "3"
DiscordInterval 0.5
dummy = DiscordCheck
PRINT "after the error page:"; DiscordOk; " "; DiscordError
last = 100
DO WHILE DiscordPoll
    n = n + 1
    IF VAL(DiscordMessageId) <> last + 1 THEN PRINT "after"; last; "came "; DiscordMessageId; " "; DiscordText
    last = VAL(DiscordMessageId)
    IF DiscordCommand("stop") THEN DiscordStop
LOOP
PRINT "turns:"; n
r$ = Http_Get("http://127.0.0.1:" + LTRIM$(STR$(port)) + "/quit")
OPEN "requests.log" FOR INPUT AS #1
DO WHILE NOT EOF(1)
    LINE INPUT #1, a$
    IF INSTR(a$, "/channels/") THEN PRINT a$
LOOP
CLOSE #1
SYSTEM

' The fake REST API. Channel 1: message 100 from before the start, then the
' odd ones from 101 to 143. Channel 2: empty at the start, then the even ones
' from 102 to 142. Each has 2000 numbers, 141 has 40000. Channel 3: 90 from
' before the start, and 200.
SUB Serve
    DIM idle AS DOUBLE, a AS STRING, m AS STRING, i AS LONG, n AS LONG, ch AS LONG, after AS LONG, most AS LONG, looks AS LONG, here AS LONG
    FsListen port
    idle = TIMER
    DO
        IF FsPoll THEN
            idle = TIMER
            IF FsPath = "/quit" THEN FsReply 200, "{}": EXIT DO
            IF LEFT$(FsPath, 10) = "/channels/" THEN
                ch = VAL(MID$(FsPath, 11)): most = VAL(MID$(FsPath, INSTR(FsPath, "limit=") + 6)): after = 0
                IF INSTR(FsPath, "after=") THEN after = VAL(MID$(FsPath, INSTR(FsPath, "after=") + 6))
                IF ch = 3 THEN looks = looks + 1
                a = "": n = 0
                FOR i = after + 1 TO 200
                    SELECT CASE ch
                        CASE 1: here = (i >= 101 AND i <= 143 AND i MOD 2 = 1)
                        CASE 2: here = (i >= 102 AND i <= 142 AND i MOD 2 = 0)
                        CASE 3: here = (i = 90 OR (i = 200 AND looks > 2))
                    END SELECT
                    IF after = 0 AND most = 1 THEN here = (ch = 1 AND i = 100) OR (ch = 3 AND i = 90)
                    IF here AND n < most THEN
                        n = n + 1
                        m = J("{'author':{'id':'7','username':'ann'},'id':'" + LTRIM$(STR$(i)) + "','channel_id':'" + LTRIM$(STR$(ch)) + "','content':'")
                        IF i = 200 THEN m = m + "!stop" ELSE m = m + "\" + CHR$(34) + "id\" + CHR$(34) + ":7 [{"
                        m = m + J("','n':[")
                        IF i = 141 THEN m = m + Zeros(40000) ELSE IF i > 100 AND i < 200 THEN m = m + Zeros(2000)
                        IF a <> "" THEN a = "," + a
                        a = m + "]}" + a ' newest first
                    END IF
                NEXT
                IF ch = 3 AND looks = 1 THEN FsReply 200, J("<html>502 [{'id':'500'}]</html>") ELSE FsReply 200, "[" + a + "]"
            ELSE
                FsReply 200, J("{'id':'100','username':'netbot'}")
            END IF
        END IF
        IF TIMER - idle > 20 OR TIMER < idle THEN EXIT DO
        _DELAY 0.002
    LOOP
END SUB

' n zeros with commas between.
FUNCTION Zeros$ (n AS LONG)
    DIM t AS STRING, i AS LONG
    t = STRING$(n * 2 - 1, "0")
    FOR i = 2 TO n * 2 - 2 STEP 2: ASC(t, i) = 44: NEXT
    Zeros$ = t
END FUNCTION

' JSON text written with ' for ".
FUNCTION J$ (s AS STRING)
    DIM i AS LONG, r AS STRING
    r = s
    FOR i = 1 TO LEN(r)
        IF MID$(r, i, 1) = "'" THEN MID$(r, i, 1) = CHR$(34)
    NEXT
    J$ = r
END FUNCTION
'$INCLUDE:'fakeserver.bm'
