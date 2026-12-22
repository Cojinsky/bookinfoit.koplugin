-- SPDX-License-Identifier: GPL-3.0-only
-- Paperino Mese, Disney Italia historical run. Conservative provider for
-- bibliographic evidence and separately labelled story titles, never a plot.
local M={}
local catalog="https://www.collezionismofumetti.com/fumetti.php?idx=26055&l=P"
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
local function rejected(html)
    return type(html)~="string" or html:find("cf-chl-",1,true) or html:find("challenge-platform",1,true)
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
    local publisher
    if P.key(body):find(" fumetti italiani dopoguerra disney super almanacco paperino ",1,true) then publisher="Disney" end
    return {date=d,publisher=publisher,pages=pages}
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
    if rejected(html) then return nil,"risposta non utilizzabile" end
    html=structural(html)
    local match=false
    local n=tostring(q.number)
    for _,h in ipairs(headings(html)) do
        local k=cleanKey(P,h)
        k=k:gsub("^i n d u c k s ",""):gsub("^inducks ",""):gsub("^italia ",""):gsub("^italy ","")
        -- Allow the historical issue title, not a generic Paperino page,
        -- series index, search result, adjacent issue or reprint.
        if k=="paperino mese "..n or k=="super almanacco paperino "..n or k=="paperino mese "..n.." "..(q.year or "") then match=true;break end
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
        r.notes[#r.notes+1]=label..": "..u.." · "..(edition and "numero e data verificati" or tostring(index or "scheda non riconosciuta"))
        return edition,index
    end
    local u=M.inducksURL(q.number)
    local ed,stories=request("INDUCKS (beta)",u,M.inducks)
    local c=request("Collezionismo Fumetti",catalog,M.collezionismo)
    if ed and c and ed.date~=c.date then
        r.notes[#r.notes+1]="Cataloghi in conflitto: nessuna identità o indice salvati."
        return r
    end
    if c or ed then
        r.display_title=q.title
        r.anthology_edition=c or ed
        r.anthology_identity_url=c and catalog or u
        r.anthology_source=c and "Collezionismo Fumetti" or "INDUCKS"
        if ed and stories and #stories>0 then r.anthology_index=stories;r.anthology_index_url=u end
    end
    if book.anime_url or book.manual_rating_url then r.notes[#r.notes+1]="Link manuale trama/voto non applicato: albo antologico." end
    r.notes[#r.notes+1]="Antologia Disney: nessuna trama o valutazione dedotta dalle singole storie; indice separato, dati editoriali in sola lettura."
    if not r.anthology_index then r.notes[#r.notes+1]="Indice INDUCKS: titoli non verificati o non disponibili." end
    return r
end
return M
