-- SPDX-License-Identifier: GPL-3.0-only
-- Paperino Mese, Disney Italia historical run. Conservative provider for
-- bibliographic evidence and separately labelled story titles, never a plot.
local M={}
local catalog="https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P"
local independent="https://www.losiarnaldo.com/arnaldo/fumetti/Disney/Paperino/Paperino_Mese.php"
local detailBase="https://www.collezionismofumetti.com/fumetti.php?idx="
local months={gennaio=1,febbraio=2,marzo=3,aprile=4,maggio=5,giugno=6,luglio=7,agosto=8,settembre=9,ottobre=10,novembre=11,dicembre=12}
local function strip(s) return (s:gsub("^%s+",""):gsub("%s+$","")) end
local function date(y,m)
    y,m=tonumber(y),tonumber(m)
    if y and y>=1900 and y<=2100 and m and m>=1 and m<=12 then return string.format("%04d-%02d",y,m) end
end
local function dateMatches(q,d)
    return d and tonumber(d:sub(1,4))>=1988 and tonumber(d:sub(1,4))<=1994 and (not q.year or d:sub(1,4)==q.year) and (not q.month or d:sub(6,7)==q.month)
end
function M.identify(P,title)
    -- Accept only exact aliases for the historical Disney Italia run. GCD
    -- series 2578 identifies #98–400, with Paperino title from #171 onwards.
    local clean=P.cleanComicTitle(title or "")
    local stem,n,sub=P.comicIssue(clean)
    local k=P.key(stem or "")
    if not n or n<98 or n>170 or (sub and sub~="") or
        (k~=" paperino mese " and k~=" super almanacco paperino ") then return end
    local y,m=title:match("%[(%d%d%d%d)%-(%d%d)%]")
    if not y then y=title:match("%[(%d%d%d%d)%]%s*$") end
    -- Unknown qualifiers cannot be silently ignored: only the date and known
    -- publisher admitted by this route.
    for qualifier in title:gmatch("%(([^()]*)%)") do
        local v=P.key(qualifier)
        if v~=" disney " and v~=" disney italia " and v~=" walt disney company italia " then return end
    end
    for qualifier in title:gmatch("%[([^%[%]]*)%]") do
        if not qualifier:match("^%d%d%d%d$") and not qualifier:match("^%d%d%d%d%-%d%d$") then return end
    end
    return {number=n,year=y,month=m,title="Paperino Mese # "..n}
end
function M.inducksURL(n)
    -- INDUCKS publication it/PM, five-character issue field; candidate
    -- only, never proof of identity.
    return "https://inducks.org/issue.php?c=it%2FPM"..string.rep("+",5-#tostring(n))..n
end
function M.challenge(html)
    if type(html)~="string" then return end
    local h=html:lower()
    if h:find("making sure you're not a bot",1,true) or h:find("making sure you’re not a bot",1,true) or (h:find("anubis",1,true) and h:find("not a bot",1,true)) then return "verifica anti-bot (Anubis)" end
    if h:find("cf-chl-",1,true) or h:find("challenge-platform",1,true) then return "verifica anti-bot" end
end
local function rejected(html)
    return type(html)~="string" or M.challenge(html)
end
local function structural(html)
    return html:gsub("<!%-%-.-%-%->"," "):gsub("<[sS][cC][rR][iI][pP][tT][^>]*>.-</[sS][cC][rR][iI][pP][tT]>"," "):gsub("<[sS][tT][yY][lL][eE][^>]*>.-</[sS][tT][yY][lL][eE]>"," ")
end
local function headings(html)
    local t={}
    for s in html:gmatch("<[hH][1-6][^>]*>(.-)</[hH][1-6]>") do t[#t+1]=s end
    local title=html:match("<[tT][iI][tT][lL][eE][^>]*>(.-)</[tT][iI][tT][lL][eE]>")
    if title then t[#t+1]=title end
    return t
end
function M.collezionismo(P,html,q)
    if rejected(html) then return nil,"risposta non utilizzabile" end
    html=structural(html)
    local series=false
    for _,h in ipairs(headings(html)) do
        local key=P.key(h)
        if key==" super almanacco paperino paperino mese " then series=true;break end
    end
    if not series then return nil,"intestazione della collana non riconosciuta" end
    -- The documented catalogue layout repeats NUMERO, DATA, PREZZO,
    -- DIMENSIONI and PAGINE for each issue. Isolate that numbered block;
    -- never take the following issue's month or pages.
    local body=P.clean(html)
    local cursor,found=1,nil
    while true do
        local a,b,num=body:find("%f[%a][Nn][Uu][Mm][Ee][Rr][Oo]%s*(%d+)%f[%D]",cursor)
        if not a then break end
        local nexta=body:find("%f[%a][Nn][Uu][Mm][Ee][Rr][Oo]%s*%d+%f[%D]",b+1)
        if tonumber(num)==q.number then
            if found then return nil,"numero presente in più schede" end
            found=body:sub(b+1,math.min((nexta or (#body+1))-1,b+550))
        end
        cursor=b+1
    end
    if not found then return nil,"numero non presente nel catalogo" end
    local month,y=found:match("%f[%a][Dd][Aa][Tt][Aa]%s*:?%s*(%a+)%s+(%d%d%d%d)%f[%D]")
    local d=month and date(y,months[month:lower()])
    if not dateMatches(q,d) then return nil,"data dell'albo assente o non corrispondente" end
    local pages=tonumber(found:match("%f[%a][Pp][Aa][Gg][Ii][Nn][Ee]%s*:?%s*(%d+)%f[%D]"))
    if pages and (pages<1 or pages>2000) then pages=nil end
    -- A breadcrumb is not an explicit publisher field.
    return {date=d,pages=pages}
end
-- Real catalogue layout observed on 2026-12-22: the series page
-- contains numeric issue anchors; the issue page has explicit labelled
-- rows and a breadcrumb back to the exact historical series group.
local function href(P,tag)
    local v=tag:match('[hH][rR][eE][fF]%s*=%s*"([^"]+)"') or tag:match("[hH][rR][eE][fF]%s*=%s*'([^']+)'")
    return v and P.unescape(v) or ""
end
local function collezID(u)
    return u:match("^/fumetti%.php%?idx=(%d+)$") or u:match("^https://www%.collezionismofumetti%.com/fumetti%.php%?idx=(%d+)$")
end
local function groupHeading(P,html)
    for _,h in ipairs(headings(html)) do
        if P.key(h)==" super almanacco paperino paperino mese " then return true end
    end
end
local function issueLinks(P,html,q)
    local ids={}
    for tag,label in html:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
        local text=P.clean(label)
        if text:match("^%d+$") and tonumber(text)==q.number then
            local id=collezID(href(P,tag))
            if id and id~="26055" then ids[id]=true end
        end
    end
    return ids
end
function M.collezionismoLink(P,html,q)
    if rejected(html) then return nil,M.challenge(html) or "risposta non utilizzabile" end
    html=structural(html)
    if not groupHeading(P,html) then return nil,"intestazione della collana non riconosciuta" end
    local id
    for v in pairs(issueLinks(P,html,q)) do
        if id then return nil,"più link distinti per il numero richiesto" end
        id=v
    end
    if not id then return nil,"link numerico dell'albo non trovato" end
    return detailBase..id
end
local function fields(P,html)
    -- Only adjacent columns in the documented storia_row layout.
    local out={}
    for label,value in html:gmatch([=[<[dD][iI][vV][^>]*>%s*([A-Z][A-Z ]*)%s*</[dD][iI][vV]>%s*<[dD][iI][vV][^>]*class%s*=%s*["'][^"']*storia_cell[^"']*["'][^>]*>(.-)</[dD][iI][vV]>]=]) do
        label=strip(label)
        if out[label] and P.clean(out[label])~=P.clean(value) then return nil end
        out[label]=value
    end
    return out
end
function M.collezionismoIssue(P,html,q)
    if rejected(html) then return nil,M.challenge(html) or "risposta non utilizzabile" end
    html=structural(html)
    local expected=" super almanacco paperino n "..q.number.." "
    local found=false
    for _,h in ipairs(headings(html)) do
        local k=P.key(h)
        if k==expected then found=true
        elseif k:match("^ super almanacco paperino n %d+ $") then return nil,"numero discordante nelle intestazioni" end
    end
    if not found then return nil,"titolo/numero della scheda non corrispondenti" end
    local f=fields(P,html)
    if not f then return nil,"campi editoriali discordanti" end
    local group=false
    for tag,label in (f.PERCORSO or ""):gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
        if P.key(label)==" paperino mese " and collezID(href(P,tag))=="26055" then group=true end
    end
    if not group then return nil,"collana della scheda non verificata nel percorso" end
    local month,y=P.clean(f.DATA or ""):lower():match("^(%a+)%s+(%d%d%d%d)$")
    local d=month and date(y,months[month])
    if not dateMatches(q,d) then return nil,"data dell'albo assente o non corrispondente" end
    local pub=P.clean(f.EDITORE or "")
    local k=P.key(pub)
    if pub~="" and k~=" walt disney company italia " and k~=" disney italia " and k~=" disney " then return nil,"editore della scheda non corrispondente" end
    local pageText=P.clean(f.PAGINE or "")
    local pages=pageText:match("^%d+$") and tonumber(pageText) or nil
    if pages and (pages<1 or pages>2000) then pages=nil end
    return {date=d,publisher=pub~="" and pub or nil,pages=pages,issue_number=q.number}
end
function M.losi(P,html,q)
    if rejected(html) then return nil,M.challenge(html) or "risposta non utilizzabile" end
    local d
    local body=P.clean(structural(html)):lower()
    -- This archive explicitly labels issues with number and Italian month/year.
    -- Do not infer the publisher, page count or story titles from a cover gallery.
    for n,m,y in body:gmatch("paperino mese%s+n%.?%s*(%d+)%s*%-%s*(%a+)%s+(%d%d%d%d)%f[%D]") do
        if tonumber(n)==q.number then
            local found=date(y,months[m])
            if not dateMatches(q,found) or (d and d~=found) then return nil,"date della scheda non corrispondenti o discordanti" end
            d=found
        end
    end
    if not d then return nil,"didascalia esatta numero/data non trovata" end
    return {date=d,issue_number=q.number}
end
local function receivedTitle(P,html)
    if M.challenge(html) then return nil end
    local hs=headings(structural(html))
    for _,h in ipairs(hs) do
        local t=P.clean(h)
        if P.key(t):find(" paperino ",1,true) then return P.short(t,160) end
    end
    return hs[1] and P.short(P.clean(hs[1]),160) or nil
end
local function cleanKey(P,s)
    return strip(P.key(s))
end
local function storyTitles(P,html)
    -- Experimental INDUCKS parser: only an explicit title column in a
    -- structured table, and only rows linked to a story entry. Refuse unknown
    -- layout instead of gathering arbitrary links or inferring titles.
    local out,seen={},{}
    local titleColumns={titolo=true,title=true,["titolo della storia"]=true,["story title"]=true}
    for tab in html:gmatch("<[tT][aA][bB][lL][eE][^>]*>(.-)</[tT][aA][bB][lL][eE]>") do
        local column
        for row in tab:gmatch("<[tT][rR][^>]*>(.-)</[tT][rR]>") do
            local headers={}
            for cell in row:gmatch("<[tT][hH][^>]*>(.-)</[tT][hH]>") do headers[#headers+1]=cleanKey(P,cell) end
            if #headers>0 then
                column=nil
                for i,k in ipairs(headers) do if titleColumns[k] then column=i end end
            elseif column and (row:find("story.php?c=",1,true) or row:find("entry.php?c=",1,true)) then
                local cells={}
                for cell in row:gmatch("<[tT][dD][^>]*>(.-)</[tT][dD]>") do cells[#cells+1]=cell end
                local t=cells[column] and P.clean(cells[column])
                local k=t and cleanKey(P,t)
                if t and #t>=3 and #t<=200 and not seen[k] and k~="copertina" and k~="cover" and k~="senza titolo" and k~="untitled" and k~="unknown" and not t:match("^%d+$") then
                    seen[k]=true;out[#out+1]=t
                    if #out>=80 then return out end
                end
            end
        end
    end
    return out
end
function M.inducks(P,html,q)
    if rejected(html) then return nil,M.challenge(html) or "risposta non utilizzabile" end
    html=structural(html)
    local match=false
    local n=tostring(q.number)
    for _,h in ipairs(headings(html)) do
        local k=cleanKey(P,h)
        k=k:gsub("^i n d u c k s ",""):gsub("^inducks ",""):gsub("^italia ",""):gsub("^italy ","")
        -- Allow the historical issue title, not a generic Paperino page,
        -- series index, search result, adjacent issue or reprint.
        if k=="paperino mese "..n or k=="super almanacco paperino "..n or k=="paperino mese n "..n or k=="super almanacco paperino n "..n or (q.year and k=="paperino mese "..n.." "..q.year) then match=true;break end
    end
    if not match then return nil,"titolo/numero della scheda non corrispondenti" end
    -- Require an explicit publication date before the story list. The
    -- Italian or ISO date must agree with the filename's editorial hints.
    local body=P.clean(html)
    local pre=body:sub(1,2200)
    local lower=pre:lower()
    local y,mo=lower:match("data di pubblicazione%s*:?%s*(%d%d%d%d)%-(%d%d)")
    if not y then y,mo=lower:match("publication date%s*:?%s*(%d%d%d%d)%-(%d%d)") end
    if not y then
        local m
        m,y=lower:match("data di pubblicazione%s*:?%s*(%a+)%s+(%d%d%d%d)")
        mo=m and months[m]
    end
    local d=date(y,mo)
    if not dateMatches(q,d) then return nil,"data di pubblicazione assente o non corrispondente" end
    local stories=storyTitles(P,html)
    return {date=d},stories
end
function M.lookup(P,q,book,r,get)
    r.anthology=true
    local function request(label,u,parse)
        local html,err=get(u)
        if not html then r.notes[#r.notes+1]=label..": "..u.." · "..tostring(err or "risposta assente");return end
        local edition,index=parse(P,html,q)
        local info=edition and "numero e data verificati" or tostring(index or "scheda non riconosciuta")
        local heading=receivedTitle(P,html)
        if heading and heading~="" then info=info.." · intestazione ricevuta: "..heading end
        r.notes[#r.notes+1]=label..": "..u.." · "..info
        return edition,index
    end
    local u=M.inducksURL(q.number)
    local ed,stories=request("INDUCKS (beta)",u,M.inducks)
    local c,cu
    local group,err=get(catalog)
    if group then
        local issueURL,why=M.collezionismoLink(P,group,q)
        local heading=receivedTitle(P,group)
        r.notes[#r.notes+1]="Collezionismo Fumetti (collana): "..catalog.." · "..(issueURL and "link numerico univoco individuato" or why or "link non trovato")..(heading and " · intestazione ricevuta: "..heading or "")
        if issueURL then
            c=request("Collezionismo Fumetti (albo)",issueURL,M.collezionismoIssue)
            if c then cu=issueURL end
        elseif why=="link numerico dell'albo non trovato" then
            -- Compatibility with catalogues that directly expose labelled issue blocks.
            c=M.collezionismo(P,group,q)
            if c then cu=catalog end
        end
    else
        r.notes[#r.notes+1]="Collezionismo Fumetti (collana): "..catalog.." · "..tostring(err or "risposta assente")
    end
    if ed and c and ed.date~=c.date then
        r.notes[#r.notes+1]="Cataloghi in conflitto: nessuna identità o indice salvati."
        return r
    end
    local alternative
    if not c and not ed then alternative=request("Archivio Losi Arnaldo",independent,M.losi) end
    if c or ed or alternative then
        r.display_title=q.title
        r.anthology_edition=c or ed or alternative
        r.anthology_identity_url=c and cu or ed and u or independent
        r.anthology_source=c and "Collezionismo Fumetti" or ed and "INDUCKS" or "Archivio Losi Arnaldo"
        if ed and stories and #stories>0 then r.anthology_index=stories;r.anthology_index_url=u end
    end
    if book.anime_url or book.manual_rating_url then r.notes[#r.notes+1]="Link manuale trama/voto non applicato: albo antologico." end
    r.notes[#r.notes+1]="Antologia Disney: nessuna trama o valutazione dedotta dalle singole storie; indice separato, dati editoriali in sola lettura."
    if not r.anthology_index then r.notes[#r.notes+1]="Indice INDUCKS: titoli non verificati o non disponibili." end
    return r
end
return M
