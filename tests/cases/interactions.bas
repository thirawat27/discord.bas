' Interactions: later answers, follow-ups, menus, forms, suggestions, context
' menus, subcommands, and an answer the program sends by itself.
'$IMPORT:'discord'
$CONSOLE:ONLY
DiscordRecord
DiscordToken "TEST.TOKEN"
DiscordFakeSlash "slow"
DiscordFakeSlash "hidden"
DiscordFakeSlash "menu"
DiscordFakePress "colour", "red blue"
DiscordFakePress "again"
DiscordFakePress "nothing"
DiscordFakeSlash "form"
DiscordFakeModal "about", "{'name':'สมชาย','why':'say \'hi\''}"
DiscordFakeModal "ignored", "{'name':'x'}"
DiscordFakeSuggest "find", "fruit", "ma"
DiscordFakeSuggest "find", "other", ""
DiscordFakeSlash "role", "[{'name':'colour','type':2,'options':[{'name':'set','type':1,'options':[{'name':'level','type':4,'value':0},{'name':'who','type':6,'value':'77'}]}]}]"
DiscordFakeGateway "@INTERACTION_CREATE {'id':'9','token':'t9','type':2,'data':{'type':3,'name':'Report it','target_id':'88','resolved':{'messages':{'88':{'content':'bad words'}}}}}"
DiscordFakeSlash "self"
DO WHILE DiscordPoll
    start = DiscordRecorded
    PRINT "== "; DiscordKind; " "; DiscordField("type"); " "; DiscordField("data.name"); DiscordField("data.custom_id")
    IF DiscordSlash("slow") THEN
        DiscordFollowUp "too early": PRINT DiscordOk; DiscordError
        DiscordDefer
        DiscordDefer: PRINT DiscordOk; DiscordError
        DiscordReply "here it is": PRINT DiscordOk; DiscordSentId
        DiscordRespond "again": PRINT DiscordOk; DiscordError
        DiscordAddFileData "a.txt", "A"
        DiscordFollowUp "more", -1: PRINT DiscordOk; LEN(DiscordSentId)
        DiscordEditAnswer "changed", DiscordSentId
        DiscordDeleteAnswer
    ELSEIF DiscordSlash("hidden") THEN
        DiscordDefer -1
        DiscordReplyLong STRING$(1500, "a") + " " + STRING$(1500, "b"), -1
        PRINT DiscordOk
    ELSEIF DiscordSlash("menu") THEN
        DiscordAddSelect "colour", "Pick", "text", 0, 5
        DiscordSelectOption "Red", "red", "warm", "🟥", -1
        DiscordSelectOption "Blue"
        DiscordAddSelect "who", "", "user"
        DiscordAddButton "Go", "go", "success", "<a:run:12>", -1
        DiscordRespond "choose"
    ELSEIF DiscordSelected("colour") THEN
        PRINT DiscordChoices; DiscordChoice; " "; DiscordChoice(2); "["; DiscordChoice(3); "]"; DiscordChoice(-1)
        DiscordDeferUpdate
        DiscordNoButtons
        DiscordUpdate "you chose"
    ELSEIF DiscordPressed("again") THEN
        PRINT "selected:"; DiscordSelected("again"); DiscordChoices
        DiscordDeferUpdate
        DiscordRespond "a new message", -1
    ELSEIF DiscordSlash("form") THEN
        DiscordModalText "name", "ชื่อ", "short", -1, "", "your name", 2, 40
        DiscordModalText "why", "Why", "long", 0, "because"
        DiscordModal "about", "About you"
    ELSEIF DiscordModalSent("about") THEN
        PRINT DiscordInput("name"); "|"; DiscordInput("why"); "|"; DiscordInput("nothing"); "|"
        DiscordModalText "x", "x": DiscordModal "about", "again": PRINT DiscordOk; DiscordError
        DiscordReply "thanks"
    ELSEIF DiscordSuggesting("fruit") THEN
        PRINT "typed: "; DiscordTyped; DiscordSuggesting("x"); DiscordSuggesting("")
        DiscordSuggest "mango"
        DiscordSuggest "มะม่วง", "mango2"
    ELSEIF DiscordSlash("role") THEN
        PRINT DiscordSubcommandName; ": "; DiscordOption("level"); " "; DiscordOption("who"); DiscordHasOption("level"); DiscordHasOption("set"); "["; DiscordOption("colour"); "]"
        DiscordReply "ok"
    ELSEIF DiscordMenu("report it") THEN
        PRINT DiscordTarget; " "; DiscordResolved(DiscordTarget, "content"); DiscordMenu("other"); "["; DiscordResolved("1.2", "x"); "]"
        DiscordReply "ok"
    ELSEIF DiscordSlash("self") THEN
        r$ = DiscordCall("POST", "/interactions/" + DiscordField("id") + "/" + DiscordField("token") + "/callback", "{'type':4,'data':{'content':'mine'}}")
        DiscordReply "second": PRINT DiscordOk; DiscordError
    END IF
LOOP
FOR i = 1 TO DiscordRecorded
    u$ = DiscordRecordedUrl(i)
    IF LEFT$(u$, 4) = "http" THEN
        PRINT DiscordRecordedMethod(i); " "; MID$(u$, 28); " "; INSTR(DiscordRecordedHeaders(i), "Authorization") > 0
        b$ = DiscordRecordedBody(i)
        IF LEN(b$) > 700 THEN PRINT LEN(b$); " "; RIGHT$(b$, 80) ELSE IF LEFT$(b$, 2) = "--" THEN PRINT "multipart"; INSTR(b$, "flags") > 0 ELSE PRINT b$
    END IF
NEXT
PRINT "-- a bot without a turn"
DiscordDefer: PRINT DiscordOk; DiscordError
DiscordModal "a", "b": PRINT DiscordOk; DiscordError
DiscordEditAnswer "x": PRINT DiscordOk; DiscordError
PRINT "-- bad menus and forms"
DiscordAddSelect "a", "", "planet": DiscordSend "1", "x": PRINT DiscordOk; DiscordError
DiscordAddSelect "a": DiscordSend "1", "x": PRINT DiscordOk; DiscordError
DiscordAddSelect "a": FOR i = 1 TO 26: DiscordSelectOption "o" + STR$(i): NEXT: DiscordSend "1", "x": PRINT DiscordOk; DiscordError
FOR i = 1 TO 6: DiscordAddSelect "a", "", "role": NEXT: DiscordSend "1", "x": PRINT DiscordOk; DiscordError
DiscordAddButton STRING$(81, "x"), "a": DiscordSend "1", "x": PRINT DiscordOk; DiscordError
DiscordModalText "a", STRING$(46, "x"): DiscordModal "a", "b": PRINT DiscordOk; DiscordError
SYSTEM
