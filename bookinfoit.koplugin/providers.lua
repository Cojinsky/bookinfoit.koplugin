-- SPDX-License-Identifier: GPL-3.0-only
-- Pure parsing + provider orchestration; fetch and JSON decoder are injected.
local M = {}
local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
local entities = { amp="&", quot='"', apos="'", lt="<", gt=">", nbsp=" ", rsquo="’", lsquo="‘", ldquo="“", rdquo="”", egrave="è", eacute="é", agrave="à", igrave="ì", ograve="ò", ugrave="ù", hellip="…", ndash="–", mdash="—" }
local function uchar(n)
    if not n or n < 32 or n > 0x10ffff or (n >= 0xd800 and n <= 0xdfff) then return " " end
    if n < 128 then return string.char(n) end
    if n < 2048 then return string.char(192+math.floor(n/64),128+n%64) end
    if n < 65536 then return string.char(224+math.floor(n/4096),128+math.floor(n/64)%64,128+n%64) end
    return string.char(240+math.floor(n/262144),128+math.floor(n/4096)%64,128+math.floor(n/64)%64,128+n%64)
end
function M.unescape(s)
    return (s:gsub("&(#?[%w]+);", function(k)
        if k:sub(1,2):lower()=="#x" then return uchar(tonumber(k:sub(3),16)) end
        if k:sub(1,1)=="#" then return uchar(tonumber(k:sub(2))) end
        return entities[k] or "&"..k..";"
    end))
end
function M.clean(s)
    if type(s)~="string" then return "" end
    s=s:gsub("<!%-%-.-%-%->", " "):gsub("<[sS][cC][rR][iI][pP][tT][^>]*>.-</[sS][cC][rR][iI][pP][tT]>"," "):gsub("<[sS][tT][yY][lL][eE][^>]*>.-</[sS][tT][yY][lL][eE]>"," "):gsub("<[^>]*>"," ")
    return trim(M.unescape(s):gsub("\194\160"," "):gsub("%s+"," "))
end
function M.short(s,n)
    if #s<=n then return s end
    local i=n+1
    while i>1 and s:byte(i)>=128 and s:byte(i)<192 do i=i-1 end
    return trim(s:sub(1,i-1):gsub("%s+%S*$","")).."…"
end
function M.encode(s) return (s:gsub("([^%w%-%._~])",function(c) return string.format("%%%02X",c:byte()) end)) end
local function decode(s) return (s:gsub("%%(%x%x)",function(h) return string.char(tonumber(h,16)) end)) end
local accents={ ["à"]="a",["á"]="a",["è"]="e",["é"]="e",["ì"]="i",["ò"]="o",["ù"]="u",["À"]="a",["È"]="e",["É"]="e",["Ì"]="i",["Ò"]="o",["Ù"]="u" }
local function norm(s)
    s=M.clean(s):lower():gsub("×","x"):gsub("’", " "):gsub("‘", " "):gsub("–", " "):gsub("—", " "); for a,b in pairs(accents) do s=s:gsub(a,b) end; s=s:gsub("ū","u"):gsub("ō","o"):gsub("Ū","u"):gsub("Ō","o")
    return " "..s:gsub("[^%w\128-\255]+"," "):gsub("%s+"," "):gsub("^ ",""):gsub(" $","").." "
end
M.key=norm
local aliases={
    [" maoyu il re dei demoni "]=" maoyuu il re dei demoni e l eroe ",
    [" maoyuu il re dei demoni "]=" maoyuu il re dei demoni e l eroe ",
    [" maoyu il re dei demoni e l eroe "]=" maoyuu il re dei demoni e l eroe ",
    [" maoyuu maou yuusha kono watashi no mono tonare yuusha yo kotowaru "]=" maoyuu il re dei demoni e l eroe ",
    [" maoyu archenemy and hero become mine hero i refuse "]=" maoyuu il re dei demoni e l eroe ",
}
function M.seriesKey(s) local k=norm(s);return aliases[k] or k end
local function titleEqual(a,b)
    if M.seriesKey(a)==M.seriesKey(b) then return true end
    -- Only explicit slash-separated alternate titles, not arbitrary prefixes.
    for x in tostring(a):gmatch('[^/]+') do if M.seriesKey(x)==M.seriesKey(b) then return true end end
    return false
end
M.titleEqual=titleEqual
local function has(hay,needle) return hay:find(needle,1,true)~=nil end
function M.matches(text,title,author)
    local h,t,a=norm(text),norm(title),norm(author or "")
    if t=="  " or not has(h,t) then return false end
    -- Preserve volume numbers; reject explicit different volume immediately after title.
    if a~="  " then
        local last=trim(a):match("(%S+)$")
        if last and not has(h," "..last.." ") then return false end
    end
    return true
end
local function attrs(tag)
    local a={}; for k,q,v in tag:gmatch("([%w_:%-]+)%s*=%s*(['\"])(.-)%2") do a[k:lower()]=M.unescape(v) end; for k,v in tag:gmatch("([%w_:%-]+)%s*=%s*([^%s>]+)") do if not a[k:lower()] and not v:match("^['\"]") then a[k:lower()]=M.unescape(v) end end; return a
end
local function host(u) if type(u)~="string" then return nil end; return u:match("^https://([%w%.%-]+)[/%?#]") or u:match("^https://([%w%.%-]+)$") end
local function allowed(u,domain)
    local h=host(u); return h and (h==domain or h=="www."..domain)
end
function M.links(html,domain,title,author)
    local out,seen={},{}
    for tag,label in html:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
        local href=attrs(tag).href or ""
        local u=href:match("[?&]uddg=([^&]+)")
        if u then href=decode(u) end
        href=href:gsub("^//","https://"):gsub("^http://","https://"):gsub("#.*$","")
        if allowed(href,domain) and not seen[href] and not href:find("/forum/",1,true) and not href:find("/tag/",1,true) and M.matches(label.." "..decode(href),title,"") then
            seen[href]=true; out[#out+1]=href; if #out>=4 then break end
        end
    end
    return out
end
local function number(s) return tonumber((tostring(s or ""):gsub(",","."))) end
local function rating(v,c,b,w)
    v,c,b,w=number(v),number(c),number(b) or 5,number(w) or 0
    if v and c and c>=1 and c==math.floor(c) and b>0 and w>=0 and v>=w and v<=b and b>=5 and b<=100 then return v*5/b,c end
end
local function walk(node,fn,depth)
    if type(node)~="table" or depth>12 then return end
    fn(node); for _,v in pairs(node) do if type(v)=="table" then walk(v,fn,depth+1) end end
end
local function name(v)
    if type(v)=="string" then return v end
    if type(v)=="table" then
        if type(v.name)=="string" then return v.name end
        local a={}; for _,x in ipairs(v) do a[#a+1]=name(x) end; return table.concat(a," ")
    end
    return ""
end
-- Only synopsis-like text; never promote the SEO tagline or user reviews.
local function synopsis(s)
    local d=M.clean(s)
    local n=norm(d)
    if #d<70 or #d>12000 or has(n," la trama e le recensioni di ")
        or has(n," recensione utenti ") or has(n," aggiungi la tua opinione ")
        or has(n," opinioni inserite ") or has(n," aggiungi ai preferiti ")
        or has(n," leggi le recensioni ") then return nil end
    return d
end
local function qlibriSynopsis(html)
    -- Anchor to editorial field and stop BEFORE user reviews. Prefer paragraphs,
    -- but support the site's unwrapped text / <br> layout as well.
    local lower=html:lower()
    local marker=lower:find("casa%s+editrice")
    if not marker then return nil end
    local stop=lower:find("recensione%s+utenti",marker)
    if not stop then return nil end
    local section=html:sub(marker,stop-1)
    -- The publisher value is normally a link. Use only its own text boundary.
    local tag,inside,after=section:match("(<[aA]%s[^>]*>)(.-)</[aA]%s*>()")
    if not tag or #M.clean(inside)==0 or #M.clean(inside)>100 or after>4000 then return nil end
    local tail=section:sub(after)
    local chunks={}
    for paragraph in tail:gmatch("<[pP][^>]*>(.-)</[pP]%s*>") do
        local d=M.clean(paragraph)
        if #d>0 then chunks[#chunks+1]=d end
    end
    local d=synopsis(table.concat(chunks," "))
    if d then return d end
    return synopsis(tail)
end
local function publisherURL(u)
    if type(u)~="string" then return nil end
    if allowed(u,"bompiani.it") and u:match("/catalogo/[%w%%%-_]+/?$") then return "Bompiani" end
    if allowed(u,"baopublishing.it") and u:match("/prodotti/[%w%%%-_]+/?$") then return "BAO Publishing" end
    if allowed(u,"giunti.it") and u:match("/products/[%w%%%-_]+/?$") then return "Giunti Editore" end
end
M.publisherURL=publisherURL
local function publisherSynopsis(html,source,title,author,json)
    local heading,after_heading
    for h,pos in html:gmatch("<[hH]1[^>]*>(.-)</[hH]1%s*>()") do
        if M.matches(M.clean(h),title,"") then heading,after_heading=M.clean(h),pos; break end
    end
    if not heading then return nil end
    -- Bompiani's author heading is followed by the editorial synopsis, before bibliographic data.
    if source=="Bompiani" then
        local after=html:sub(after_heading)
        local a,idx=after:match("<[hH]2[^>]*>(.-)</[hH]2%s*>()")
        if a and M.matches(heading.." "..M.clean(a),title,author) then
            local body=after:sub(idx)
            local stop=body:lower():find("titolo%s+originale") or body:lower():find("formato")
            if stop then local d=synopsis(body:sub(1,stop-1)); if d then return {description=d} end end
        end
    end
    if source=="BAO Publishing" and norm(heading)==norm(title) and trim(author or "")~="" then
        local after=html:sub(after_heading);local plain=M.clean(after)
        local author_area=plain:match("Autori%s*:%s*(.-)%s+Genere") or plain:match("Autori%s*:%s*(.-)%s+Colore") or plain:sub(1,1800)
        if has(norm(author_area),norm(author)) then
            for tag,pos in after:gmatch("(<[dD][iI][vV][^>]*>)()") do
                local a=attrs(tag)
                if a.id=="tab-description" or (a.class or ""):find("woocommerce%-Tabs%-panel%-%-description") then
                    local depth,cursor,stop=1,pos,nil
                    while depth>0 do local x,y,slash=after:find("<(/?)[dD][iI][vV][%s>]",cursor);if not x then break end;if slash=="/" then depth=depth-1 else depth=depth+1 end;if depth==0 then stop=x;break end;cursor=y+1 end
                    local body=stop and after:sub(pos,stop-1) or "";local desc={}
                    for para in body:gmatch("<[pP][^>]*>(.-)</[pP]>") do local d=synopsis(para);if d then desc[#desc+1]=d;break end end
                    if #desc>0 then return {description=desc[1]} end
                end
            end
        end
    end
    -- Structured Book data only; never generic Product/SEO text as a synopsis.
    for tag,body in html:gmatch("(<[sS][cC][rR][iI][pP][tT]%s[^>]*>)(.-)</[sS][cC][rR][iI][pP][tT]>") do
        if (attrs(tag).type or ""):lower()=="application/ld+json" then
            local ok,data=pcall(json,body); local d
            if ok then walk(data,function(n)
                local typ=name(n["@type"])
                if has(typ,"Book") and M.matches(name(n.name).." "..name(n.author),title,author) then d=d or synopsis(n.description) end
            end,0) end
            if d then return {description=d} end
        end
    end
end
M.publisherPage=publisherSynopsis
function M.page(html,source,title,author,json)
    local page_title=M.clean(html:match("<[tT][iI][tT][lL][eE][^>]*>(.-)</[tT][iI][tT][lL][eE]>") or "")
    local h1=M.clean(html:match("<[hH]1[^>]*>(.-)</[hH]1>") or "")
    local desc, v,c,identity,found_author
    for tag,body in html:gmatch("(<[sS][cC][rR][iI][pP][tT][^>]*>)(.-)</[sS][cC][rR][iI][pP][tT]>") do
        if (attrs(tag).type or ""):lower()=="application/ld+json" then
            local ok,data=pcall(json,body)
            if ok then walk(data,function(n)
                local typ=name(n["@type"])
                if type(n["@type"])=="table" then typ=table.concat(n["@type"]," ") end
                if (has(typ,"Book") or has(typ,"Product")) and M.matches(name(n.name).." "..name(n.author),title,author) then
                    identity=true
                    if has(typ,"Book") and name(n.author)~="" then found_author=name(n.author) end
                    if type(n.aggregateRating)=="table" and not v then local a=n.aggregateRating; v,c=rating(a.ratingValue,a.ratingCount or a.reviewCount,a.bestRating,a.worstRating) end
                    if has(typ,"Book") and type(n.description)=="string" then desc=synopsis(n.description) or desc end
                end
            end,0) end
        end
    end
    local plain=M.clean(html)
    if not identity and not M.matches(page_title.." "..h1,title,author) then
        local author_line=plain:match("Autore%s*:%s*([^|]+)") or plain:match("Autore%s+([^|]+)") or ""
        if source=="QLibri" then
            local before=plain:match("^(.-)Recensione Utenti") or plain:sub(1,6000)
            author_line=before:match("Autore%s*:?%s*(.-)%s+Casa editrice") or before:match("Autore%s*:?%s*(.-)%s+Editore") or author_line
        end
        if not M.matches(page_title.." "..h1,title,"") or not M.matches(h1.." "..author_line:sub(1,180),title,author) then return nil end
    end
    -- QLibri's public summary is explicitly labelled Valutazione Utenti.
    if not v and source=="QLibri" then
        local x,y=plain:match("Valutazione Utenti%s+([%d%.,]+)%s*%((%d+)%)")
        if not x then x=plain:match("Voto medio%s+([%d%.,]+)"); y=plain:match("Opinioni inserite:%s*(%d+)") end
        v,c=rating(x,y)
    end
    -- Microdata fallback only inside an aggregateRating scope, not individual review stars.
    if not v then
        local p=html:find("aggregateRating",1,true)
        if p then
            local block=html:sub(p,p+2500); local val,count,best
            for tag in block:gmatch("<[^>]+>") do
                local a=attrs(tag); local k=a.itemprop
                local x=a.content or a.value
                if k=="ratingValue" then val=val or x elseif k=="ratingCount" or k=="reviewCount" then count=count or x elseif k=="bestRating" then best=best or x end
            end
            v,c=rating(val,count,best)
        end
    end
    -- Meta description can be an editorial excerpt, not a confirmed synopsis.
    if not desc and source=="QLibri" then
        for start,tag,after in html:gmatch("()(<[dD][iI][vV]%s[^>]*>)()") do
            local a=attrs(tag)
            if a.itemprop=="description" or (a.class or ""):find("jrListingDescription",1,true) then
                local depth,pos,stop=1,after,nil
                while depth>0 do
                    local x,y,slash=html:find("<(/?)[dD][iI][vV][%s>]",pos)
                    if not x then break end
                    if slash=="/" then depth=depth-1 else depth=depth+1 end
                    if depth==0 then stop=x; break end
                    pos=y+1
                end
                local d=stop and M.clean(html:sub(after,stop-1)) or ""
                if synopsis(d) then desc=d; break end
            end
        end
    end
    if not desc and source=="QLibri" then desc=qlibriSynopsis(html) end
    local excerpt
    for tag in html:gmatch("<[mM][eE][tT][aA]%s[^>]*>") do
        local a=attrs(tag); if (a.name=="description" or a.property=="og:description") and #M.clean(a.content)>65 then excerpt=M.clean(a.content); break end
    end
    if not found_author and source=="QLibri" then
        local before=plain:match("^(.-)Recensione Utenti") or plain:sub(1,6000)
        local a=before:match("Autore%s*:?%s*(.-)%s+Casa editrice") or before:match("Autore%s*:?%s*(.-)%s+Editore")
        if a and #a>=3 and #a<=100 and not a:match("%d") then found_author=a end
    end
    return {rating=v,count=c,description=desc,excerpt=excerpt,author=found_author}
end
function M.google(body,title,author,isbn,json)
    local ok,data=pcall(json,body); if not ok or type(data)~="table" then return nil end
    local best
    for _,item in ipairs(data.items or {}) do
        local b=item.volumeInfo or {}; local a=name(b.authors); local exact=false
        for _,id in ipairs(b.industryIdentifiers or {}) do if isbn and isbn~="" and id.identifier==isbn then exact=true end end
        if b.language=="it" and (exact or M.matches((b.title or "").." "..a,title,author)) then
            local d=M.clean(b.description); local v,c=rating(b.averageRating,b.ratingsCount)
            if #d>45 or v then
                local candidate={author=a,description=#d>45 and d or nil,rating=v,count=c,url=type(item.id)=="string" and "https://books.google.com/books?id="..M.encode(item.id) or "https://books.google.com/"}
                if candidate.description then return candidate end
                best=best or candidate
            end
        end
    end
    return best
end

-- AnimeClick: only canonical manga series pages, never anime/news/reviews.
function M.animeURL(u)
    if type(u)~="string" then return nil end
    u=trim(u):gsub("[?#].*$","")
    local h,path=u:match("^https://([%w%.%-]+)(/manga/%d+/[%w%-_]+)/*$")
    if not h then
        h,path=u:match("^https://([%w%.%-]+)(/manga/%d+)/*$")
        if h then path=path.."/_" end
    end
    if h and (h=="animeclick.it" or h=="www.animeclick.it") then
        return "https://www.animeclick.it"..path
    end
end
function M.isComic(file)
    file=(file or ""):lower()
    for _,folder in ipairs({"/fumetti/","/graphic novel/","/graphic novels/","/comics/","/comics usa/"}) do
        if file:find(folder,1,true) then return true end
    end
    return false
end
function M.isAmericanComic(file)
    file=(file or ""):lower()
    return file:find("/comics/",1,true)~=nil or file:find("/comics usa/",1,true)~=nil
end
function M.isManga(file)
    file=(file or ""):lower()
    if file:find("/manga/",1,true) then return true end
    if M.isComic(file) then return false end
    return file:match("%.cb[rz]$")~=nil
end
-- Explicitly known spelling variant, not a generic fuzzy publisher match.
local function comicPublisher(name)
    if norm(name)==norm("ACMEComics") then return "Acme Comics" end
    if ({[" disney "]=true,[" disney italia "]=true,[" walt disney company italia "]=true})[norm(name)] then return "Disney Italia" end
    return name
end
local months={"gennaio","febbraio","marzo","aprile","maggio","giugno","luglio","agosto","settembre","ottobre","novembre","dicembre"}
-- A terminal, explicit publication-date qualifier is only a hint, never a
-- title component or a verified date. Require a numbered issue with an
-- explicit episode separator; do not strip years from ordinary book titles.
local function dateSuffix(t)
    local base,value=t:match("^(.-)%s+%(([^()]*)%)%s*$")
    if not base then base,value=t:match("^(.-)%s+%[([^%[%]]*)%]%s*$") end
    if not base then return end
    value=trim(value:lower():gsub("%s+"," "))
    local year,month=value:match("^(%d%d%d%d)%-(%d%d)$")
    if not year then month,year=value:match("^(%d%d?)/(%d%d%d%d)$") end
    if not year then
        local word,y=value:match("^(%a+)%s+(%d%d%d%d)$")
        if word then
            for i,m in ipairs(months) do if word==m then year,month=y,tostring(i);break end end
        end
    end
    if not year then year=value:match("^(%d%d%d%d)$") end
    if not year or tonumber(year)<1900 or tonumber(year)>2100 then return end
    if month then
        month=tonumber(month)
        if month<1 or month>12 then return end
        month=string.format("%02d",month)
    end
    return trim(base),year,month
end
local function numberedEpisode(base)
    local series,issue,episode=M.comicIssue(base)
    if not series or not issue or not episode or #episode<3 then return false end
    return not not (base:match("%s+%d+%s+[%-%|:]%s*%S") or base:match("%s+#%s*%d+%s*[%-%|:]%s*%S") or base:match("%s+[Nn]%.%s*%d+%s*[%-%|:]%s*%S"))
end
function M.issueDate(title)
    local base,year,month=dateSuffix(trim(title or ""))
    -- Do not discard qualifiers appended to an already dated title.
    if not base or dateSuffix(base) or not numberedEpisode(base) then return end
    return base,year,month
end
function M.repeatedIssueDates(title)
    local base,count=trim(title or ""),0
    while true do
        local before=dateSuffix(base)
        if not before then break end
        count=count+1;base=before
    end
    return count>1 and numberedEpisode(base)
end
function M.cleanComicTitle(title)
    local t=trim(title or "")
    if M.repeatedIssueDates(t) then return t end
    t=M.issueDate(t) or t
    local technical=false
    t=t:gsub("%s*%[[Aa]%d+%]%s*$", "")
    t=t:gsub("%s*%[([^%[%]]*)%]",function(x)
        local v=trim(x:lower())
        local y,m=v:match("^(%d%d%d%d)%-(%d%d)$")
        if (y and tonumber(y)>=1900 and tonumber(y)<=2100 and tonumber(m)>=1 and tonumber(m)<=12) or v=="ita" or v=="eng" or v=="c2c" or v=="digital" or v=="scan" or v=="retail" then technical=true; return " " end
        if technical and not v:match("%d") then return " " end
        return " ["..x.."]"
    end)
    t=t:gsub("%s*%(([^()]*)%)", function(x)
        local a=comicPublisher(x):lower()
        if a=="disney italia" then return " " end
        for _,marker in ipairs({"publishing","panini comics","bonelli","star comics","image comics","marvel comics","dc comics","acme comics","bao","edizioni"}) do
            if a:find(marker,1,true) then return " " end
        end
        return " ("..x..")"
    end)
    -- A year retained by the structured filename normalizer is an edition hint,
    -- not part of the title or the issue number. Keep it in book.title for validation.
    if t:match("%s+#%s*%d+") then t=t:gsub("%s*%[%d%d%d%d%]%s*$", "") end
    return trim(t:gsub("%s+"," "))
end
-- Only explicit technical filename patterns are cleaned, never arbitrary words.
-- Edition data is kept separately from the searchable title in the query.
function M.comicFilename(title)
    local t=trim((title or ""):gsub("_"," "):gsub("%s+"," "))
    -- Only strip an anchored archive signature on a numbered episode.
    local base=t:gsub("%s+[Cc]2[Cc]$","")
    local core,yr,mo,day=base:match("^(.-)%s+[Rr][Cc][Ss]%s+(%d%d%d%d)%s+(%d%d)%s+(%d%d)$")
    if core then
        yr,mo,day=tonumber(yr),tonumber(mo),tonumber(day)
        local leap=yr%4==0 and (yr%100~=0 or yr%400==0)
        local maxday=({31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31})[mo]
        if yr<1900 or yr>2100 or not maxday or day<1 or day>maxday then return title end
    else
        core=t:gsub("%s+%[[Aa]%d+%]$",""):gsub("%s+[Cc]2[Cc]$","")
    end
    if core~=t then
        local series,number,episode=M.comicIssue(core)
        if series and number and (number<1900 or number>2100) and #episode>2 then
            return series.." # "..number.." | "..episode,
                "Identità fumetto: suffisso tecnico escluso dalla ricerca, numero e titolo da verificare."
        end
    end
    -- Recognize underscore-delimited archive names only with a complete,
    -- known technical suffix. The archive date is not verified editorial data.
    local front,n,episode,y,m,d,marker,credit=(title or ""):match(
        "^(.-)_(%d+)_(.-)_[Ss][Bb][Ee]_(%d%d%d%d)_(%d%d)_(%d%d)_([^_]+)_?(.*)$")
    if front and #trim(front)>1 and not front:match("%d")
        and #trim(episode)>2 and tonumber(n)>0 and tonumber(n)<=9999
        and not (tonumber(n)>=1900 and tonumber(n)<=2100)
        and tonumber(y)>=1900 and tonumber(y)<=2100 and tonumber(m)>=1 and tonumber(m)<=12
        and tonumber(d)>=1
        and ({c2c=true,scan=true,digital=true,retail=true})[marker:lower()]
        and (credit=="" or credit:match("^[Aa]%d+$")) then
        local yr,mo=tonumber(y),tonumber(m)
        local leap=yr%4==0 and (yr%100~=0 or yr%400==0)
        local days=({31,leap and 29 or 28,31,30,31,30,31,31,30,31,30,31})[mo]
        if tonumber(d)<=days then
            return trim(front:gsub("_"," ")).." # "..tonumber(n).." | "..trim(episode:gsub("_"," ")).." (Sergio Bonelli Editore)",
                "Identità fumetto: collana, numero, sottotitolo ed editore dal nome file; data tecnica esclusa, scheda da verificare."
        end
    end
    local stem,num,pub,year,month,tag=t:match("^(.-)%s+(%d+)%s+(.-)%s+(%d%d%d%d)%s+(%d%d)%s+(.+)$")
    local publishers={acme="Acme Comics",["acme comics"]="Acme Comics",bonelli="Sergio Bonelli Editore",["sergio bonelli editore"]="Sergio Bonelli Editore",["panini comics"]="Panini Comics",["bao publishing"]="BAO Publishing",["disney italia"]="Disney Italia"}
    local ed=pub and publishers[comicPublisher(pub):lower()]
    local kind=tag and tag:lower():match("^(%S+)")
    if ed and stem~="" and tonumber(num)>0 and tonumber(num)<=9999 and tonumber(year)>=1900 and tonumber(year)<=2100 and tonumber(month)>=1 and tonumber(month)<=12 and ({c2c=true,scan=true,digital=true,retail=true})[kind] then
        -- Local, publisher-qualified alias to a verified catalogue series.
        if norm(stem)==norm("Lupo Alberto") and ed=="Acme Comics" then stem="Lupo Alberto (Mensile)" end
        if norm(stem)==norm("Paperino Mese") and ed=="Disney Italia" then stem="Paperino Mese" end
        return stem.." # "..tonumber(num).." ("..ed..") ["..year.."-"..month.."]",
            "Identità fumetto: numero, editore e data ricavati dal nome del file; scheda da verificare."
    end
    -- A number followed by an explicit subtitle separator is not the year or
    -- a number in the episode title. Strip a scan-credit only in the narrowly
    -- identifiable terminal "(YYYY) By ..." filename pattern. Never use it as author.
    local front,n,sub=t:match("^(.-)%s+(%d+)%s+%-%s+(.+)$")
    if front and #trim(front)>1 and tonumber(n)>0 and tonumber(n)<=9999
        and not (tonumber(n)>=1900 and tonumber(n)<=2100) then
        local episode,y,tag=sub:match("^(.-)%s+%((%d%d%d%d)%)%s+[Bb][Yy]%s+([%w_%.%- ]+)$")
        if episode and #trim(episode)>2 and tonumber(y)>=1900 and tonumber(y)<=2100 then
            return trim(front).." # "..tonumber(n).." | "..trim(episode).." ["..y.."]",
                "Identità fumetto: collana, numero, sottotitolo e anno distinti dal nome del file; scheda da verificare."
        end
        local bare,year,month=M.issueDate(t)
        if bare then
            local series,issue,subtitle=M.comicIssue(bare)
            return series.." # "..issue.." | "..subtitle.." ["..year..(month and "-"..month or "").."]",
                "Identità fumetto: collana, numero, sottotitolo e data distinti dal nome del file; scheda da verificare."
        end
        -- Without the year/scan-credit signature, only a clearly padded issue is
        -- normalized. A genuine book title such as "1984 - Romanzo" stays unchanged.
        if n:match("^0%d+") and #trim(sub)>2 and not sub:match("%s+[Bb][Yy]%s+") then
            return trim(front).." # "..tonumber(n).." | "..trim(sub),
                "Identità fumetto: collana, numero e sottotitolo distinti dal nome del file; scheda da verificare."
        end
    end
    local bare,year,month=M.issueDate(t)
    if bare then
        local series,issue,subtitle=M.comicIssue(bare)
        return series.." # "..issue.." | "..subtitle.." ["..year..(month and "-"..month or "").."]",
            "Identità fumetto: collana, numero, sottotitolo e data distinti dal nome del file; scheda da verificare."
    end
    return title
end

-- Extract the issue without dropping an episode subtitle. For a bare number
-- accept only a single standalone numeric token; titles containing ambiguous
-- numbers must use # or n. (or the existing V2 convention).
function M.comicIssue(title)
    local stem,vol,num,tail=title:match("^(.-)%s+[Vv](%d+)%s+(%d+)%f[%D](.*)$")
    if not stem then stem,vol,num=title:match("^(.-)%s+[Vv](%d+)%s+(%d+)$") end
    local function subtitle(s)
        return trim((s or ""):gsub("^%s*[|:%-]%s*", ""))
    end
    if stem then
        local roman=({["1"]="I",["2"]="II",["3"]="III",["4"]="IV"})[vol]
        if roman and tonumber(num)>0 and tonumber(num)<=9999 then return stem.." ("..roman..")",tonumber(num),subtitle(tail) end
        return nil
    end
    stem,num,tail=title:match("^(.-)%s+#%s*(%d+)(.*)$")
    if not stem then stem,num,tail=title:match("^(.-)%s+[Nn]%.%s*(%d+)(.*)$") end
    if not stem then
        local front,n,rest=title:match("^(.-)%s+(%d+)%s+%-%s+(.+)$")
        if not front then front,n,rest=title:match("^(.-)%s+(%d+)%s+|%s+(.+)$") end
        if front and not front:match("%d") and not (tonumber(n)>=1900 and tonumber(n)<=2100) then stem,num,tail=front,n,rest end
    end
    if not stem then
        local front,n,rest=title:match("^(.-)%s+(%d+)%s+(.+)$")
        if not front then front,n=title:match("^(.-)%s+(%d+)$");rest="" end
        if front and not front:match("%d") and not rest:match("%d") then stem,num,tail=front,n,rest end
    end
    if stem and trim(stem)~="" and tonumber(num)>0 and tonumber(num)<=9999 then return trim(stem),tonumber(num),subtitle(tail) end
end
function M.seriesTitle(title)
    local t=trim(title or "")
    local before=t:match("^(.-)%s*[%-%–:]?%s+[Vv][Oo][Ll][Uu]?[Mm]?[Ee]?%.?%s*%d+%s*$")
        or t:match("^(.-)%s+[Tt][Oo][Mm][Oo]%s*%d+%s*$")
        or t:match("^(.-)%s+[Nn]%.%s*%d+%s*$")
    if not before then before=t:match("^(.-)%s+0%d+$") end
    if before and trim(before)~="" then return trim(before) end
    return t
end
function M.animeLinks(html,title,relaxed)
    local out,seen,secondary={}, {},{}
    for tag,label in html:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
        local href=attrs(tag).href or ""
        local u=href:match("[?&]uddg=([^&]+)")
        if u then href=decode(u) end
        href=href:gsub("^//","https://"):gsub("^http://","https://"):gsub("[?#].*$","")
        if href:match("^/manga/") then href="https://www.animeclick.it"..href end
        href=M.animeURL(href)
        if href and not seen[href] then
            local labeltext=M.clean(label);local slug=href:match("/([^/]+)$") or ""
            if titleEqual(labeltext,title) or titleEqual(slug,title) then
                seen[href]=true; out[#out+1]=href; if #out>=3 then break end
            elseif relaxed and #secondary<3 and (M.matches(labeltext,title,"") or M.matches(slug,title,"")) then
                seen[href]=true;secondary[#secondary+1]=href
            end
        end
    end
    -- Allow bounded candidates returned by the site's submitted search only;
    -- the series page still has to pass strict title/author verification.
    if #out==0 and relaxed then return secondary end
    return out
end
-- Verified canonical URLs; general discovery uses public GET form, not CAPTCHA bypass.
local seed={[' monster ']='https://www.animeclick.it/manga/9605/monster',[' monster collection ']='https://www.animeclick.it/manga/10387/monster-collection',[' pluto ']='https://www.animeclick.it/manga/9723/pluto'}
seed[' 20th century boys ']='https://www.animeclick.it/manga/9544/20th-century-boys'
seed[' 3x3 occhi ']='https://www.animeclick.it/manga/10129/3x3-occhi'
seed[' trinetra ']=seed[' 3x3 occhi ']
seed[' 3x3 eyes ']=seed[' 3x3 occhi ']
seed[' sazan eyes ']=seed[' 3x3 occhi ']
seed[' vinland saga ']='https://www.animeclick.it/manga/9855/vinland-saga'
seed[' maoyuu il re dei demoni e l eroe ']='https://www.animeclick.it/manga/14773/maoyuu-maou-yuusha-kono-watashi-no-mono-tonare-yuusha-yo-kotowaru'
seed[' macross 7 trash ']='https://www.animeclick.it/manga/10730/macross-trash'
function M.seriesQueries(title)
    local k=M.seriesKey(title)
    if k==' maoyuu il re dei demoni e l eroe ' then
        return {title,'Maoyuu Maou Yuusha',"Maoyuu - Il Re dei demoni e l'Eroe"}
    end
    return {title}
end
function M.animeCatalog(title,get,post)
    local u=seed[M.seriesKey(title)]
    if u then return {u},'indice locale verificato' end
    local attempts=0
    for _,base in ipairs({'https://www.animeclick.it/ricerca/manga','https://www.animeclick.it/cerca'}) do
        local html,err=get(base);if not html then return {},err end
        local direct=M.animeLinks(html,title);if #direct>0 then return direct,'catalogo' end
        for tag,body in html:gmatch('(<[fF][oO][rR][mM][^>]*>)(.-)</[fF][oO][rR][mM]>') do
            local a=attrs(tag);local method=(a.method or 'get'):lower();local action=a.action or base
            if action=='' then action=base elseif action:match('^/[^/]') then action='https://www.animeclick.it'..action elseif (action=='manga' or action=='./manga') and base:match('/ricerca/manga$') then action=base elseif action=='ricerca/manga' or action=='./ricerca/manga' then action='https://www.animeclick.it/ricerca/manga' elseif action=='cerca' or action=='./cerca' then action='https://www.animeclick.it/cerca' end
            local path=action:match('^https://[%w%.%-]+([^?#]*)') or ''
            if (method=='get' or (method=='post' and post)) and allowed(action,'animeclick.it') and (path=='/ricerca/manga' or path=='/ricerca/manga/' or path=='/cerca' or path=='/cerca/') and not action:find('#',1,true) then
                local field;local params={};local protected=false
                for input in body:gmatch('<[iI][nN][pP][uU][tT][^>]*>') do
                    local x=attrs(input);local n=x.name or '';local typ=(x.type or 'text'):lower();local lower=n:lower()
                    if typ=='password' or lower:find('captcha',1,true) then protected=true end
                    if n:match('^[%w_%-]+$') then
                        if typ=='hidden' and (lower:find('token',1,true) or lower:find('csrf',1,true) or lower:find('captcha',1,true) or lower:find('nonce',1,true)) then protected=true
                        elseif typ=='hidden' and x.value then params[#params+1]=M.encode(n)..'='..M.encode(x.value)
                        elseif (typ=='text' or typ=='search') and (lower:find('titol',1,true) or lower:find('title',1,true) or lower=='q' or lower=='search' or lower=='query' or lower=='term' or lower=='text' or lower=='keyword' or lower=='nome' or lower=='search_term') then field=n end
                    end
                end
                -- Include explicit selected options from public forms, not unchecked controls.
                for select_tag,select_body in body:gmatch('(<[sS][eE][lL][eE][cC][tT][^>]*>)(.-)</[sS][eE][lL][eE][cC][tT]>') do
                    local x=attrs(select_tag);local n=x.name or ''
                    if n:match('^[%w_%-]+$') then
                        for option in select_body:gmatch('<[oO][pP][tT][iI][oO][nN][^>]*>') do
                            local y=attrs(option)
                            if y.value and option:lower():match('%sselected[%s=>]') then params[#params+1]=M.encode(n)..'='..M.encode(y.value) end
                        end
                    end
                end
                if field and not protected and attempts<2 then
                    attempts=attempts+1;params[#params+1]=M.encode(field)..'='..M.encode(title)
                    local page,e;if method=='post' then page,e=post(action,table.concat(params,'&')) else page,e=get(action..(action:find('?',1,true) and '&' or '?')..table.concat(params,'&')) end
                    if not page then return {},e end
                    local links=M.animeLinks(page,title,true);if #links>0 then return links,'catalogo '..method:upper() end
                end
            end
        end
    end
    return {},attempts>0 and 'catalogo pubblico: nessuna corrispondenza esatta' or 'modulo pubblico del catalogo non riconosciuto (GET/POST); possibile JavaScript o protezione'
end
function M.animePage(html,title,author)
    local h1=M.clean(html:match("<[hH]1[^>]*>(.-)</[hH]1>") or "")
    local _,heading_end=html:find("<[hH]1[^>]*>.-</[hH]1>")
    local plain=h1.." "..M.clean(heading_end and html:sub(heading_end+1) or html)
    -- Author must occur in the bibliographic area, not in a comment.
    local pos=plain:find("Trama%s*:")
    local header=pos and plain:sub(1,pos-1) or plain:sub(1,6000)
    if not titleEqual(h1,title) then
        local accepted=false
        -- A title in a labelled bibliographic field may be an alternate title.
        for _,marker in ipairs({'Titolo originale','Titolo inglese','Titolo breve','Titolo Kanji'}) do
            local start=header:find(marker,1,true)
            if start then
                local tail=header:sub(start+#marker):gsub('^%s*:?%s*','');local stop
                for _,boundary in ipairs({'Titolo originale','Titolo inglese','Titolo breve','Titolo Kanji','Nazionalità','Casa Editrice','Storia','Disegni','Categoria','Genere','Anno','Valutazione'}) do local n=tail:find(boundary,1,true);if n and (not stop or n<stop) then stop=n end end
                if stop and titleEqual(trim(tail:sub(1,stop-1)),title) then accepted=true end
            end
        end
        if not accepted then return nil,"titolo della scheda non compatibile ("..M.short(h1,120)..")" end
    end
    if author and trim(author)~="" then
        for a in author:gmatch("[^,;]+") do
            local x,y=trim(a):match("^(%S+)%s+(%S+)$")
            if not has(norm(header),norm(a)) and not (x and has(norm(header),norm(y.." "..x))) then
                return nil,"autore non compatibile nella scheda"
            end
        end
    end
    local v,c
    local hstart=header:find(h1,1,true)
    local rating_header=hstart and header:sub(hstart) or header
    for start in rating_header:gmatch("()Valutazione") do
        local block=rating_header:sub(start,start+350)
        local val,count=block:match("^Valutazione%s*[cC]?%s*[cC]?%s*([%d]+%s*[%,%.]%s*%d+)%s*%([^)]-%)%s*%(%s*([%d%.]+)%s+valutazion")
        if not val then val,count=block:match("^Valutazione%s*[cC]?[cC]?%s*([%d]+%s*[%,%.]%s*%d+)%s*%(%s*([%d%.]+)%s+valutazion") end
        if not val then
            val=block:match("^Valutazione%s*[cC]?%s*[cC]?%s*(%d+%s*[%,%.]%s*%d+)")
            count=block:match("%(%s*([%d%.]+)%s+valutazion")
        end
        if val and count then v,c=rating(val:gsub("%s+",""),count:gsub("%.",""),10); if v then break end end
    end
    local desc
    if pos then
        local tail=plain:sub(pos):gsub("^Trama%s*:%s*", "",1)
        local stop
        for _,marker in ipairs({"Trama tratta", "Trama dell'editore", "Trama dell’editore", "Trama a cura", "Per favore spendete", "Le recensioni sono moderate", "Recensione (almeno", "Ultima uscita", "Immagini riprodotte", "Nelle liste come", "Nella tua lista"}) do
            local n=tail:find(marker,1,true)
            if n and (not stop or n<stop) then stop=n end
        end
        -- Require a known boundary; never save navigation/reviews as synopsis.
        if stop then
            local d=trim(tail:sub(1,stop-1))
            if #d>45 and #d<=12000 then desc=d end
        end
    end
    local names,ordered={},{}
    local rawheader=heading_end and html:sub(heading_end+1) or html
    local boundary=rawheader:find("Valutazione",1,true) or rawheader:find("Trama",1,true) or math.min(#rawheader,16000)
    rawheader=rawheader:sub(1,boundary-1)
    local previous_end=1
    for start,tag,label,finish in rawheader:gmatch("()(<[aA]%s[^>]*>)(.-)</[aA]>()") do
        local role=M.clean(rawheader:sub(previous_end,start-1)):lower();previous_end=finish
        local href=attrs(tag).href or ""
        if href:match("/autore/%d+/") then
            local n=M.clean(label); local k=norm(n)
            local publisher=k:find(' shoten ',1,true) or k:find(' publishing ',1,true) or k:find(' editore ',1,true) or k:find(' edizioni ',1,true) or k==' kodansha ' or k==' shueisha ' or k==' shogakukan ' or k==' kadokawa '
            local role_ok=role:match('storia%s*:?%s*$') or role:match('disegni%s*:?%s*$') or role:match('sceneggiatura%s*:?%s*$') or role:match('autore%s*:?%s*$') or role:match('soggetto%s*:?%s*$') or role:match('testi%s*:?%s*$')
            if #n>=3 and #n<=80 and role_ok and not publisher and not names[n] and has(norm(header),k) then names[n]=true;ordered[#ordered+1]=n end
        end
    end
    return {rating=v,count=c,description=desc,author=(#ordered>=1 and #ordered<=4) and table.concat(ordered,", ") or nil}
end


-- Comic matching preserves issue numbers and accepts common volume/issue labels.
local function comicNorm(t)
    t=norm(t)
    t=t:gsub(" v2 "," ii "):gsub(" v1 "," i "):gsub(" v3 "," iii ")
    t=t:gsub(" volume "," vol "):gsub(" numero "," "):gsub(" issue "," "):gsub(" n "," "):gsub(" nr "," ")
    t=t:gsub(" vol (%d+) "," %1 "):gsub(" 0+(%d+)"," %1")
    return t:gsub("%s+"," ")
end
local function digits(s)
    local a={}; for n in s:gmatch("%d+") do a[#a+1]=tonumber(n) end; return a
end
local function comicMatch(h,t)
    h,t=comicNorm(h),comicNorm(t)
    if t=="  " or h:sub(1,#t)~=t then return false end
    local a,b=digits(h),digits(t)
    -- Explicit numbers must agree; don't confuse a collection/issue with a different one.
    if #a~=#b then return false end
    for i=1,#a do if a[i]~=b[i] then return false end end
    return true
end
-- ComicsBox separates the issue identity and its episode/collection title with
-- a pipe. Compare the exact numbered series on the left, and only compare
-- an episode subtitle when the query gives one. Numbers on the right are NOT
-- extra issue numbers. A provided subtitle must still agree word-for-word
-- (or be a complete contiguous part of the heading, e.g. abbreviated filenames).
local function comicsBoxMatch(h,t)
    local left,right=h:match("^(.-)%s*|%s*(.+)$")
    local series,issue,episode=M.comicIssue(t)
    if left and series and issue then
        local found,n,rest=M.comicIssue(trim(left))
        if not found or n~=issue or (rest and rest~="") or norm(found)~=norm(series) then return false,false end
        if episode and episode~="" and not has(norm(right),norm(episode)) then return false,false end
        return true,true
    end
    return comicMatch(h,t),false
end
function M.comicsURL(u)
    if type(u)~="string" then return nil end
    local h,path=trim(u):match("^https://([%w%.%-]+)(/albo/[%w_%-]+)/?$")
    if h and (h=="comicsbox.it" or h=="www.comicsbox.it") then return "https://www.comicsbox.it"..path end
end
function M.goodreadsURL(u)
    if type(u)~="string" then return nil end
    local h,path=trim(u):match("^https://([%w%.%-]+)(/book/show/%d+[%w%.%-_]*)/?$")
    if not h then h,path=trim(u):match("^https://([%w%.%-]+)(/it/book/show/%d+[%w%.%-_]*)/?$") end
    if h and (h=="goodreads.com" or h=="www.goodreads.com") then return "https://www.goodreads.com"..path end
end
function M.roundupURL(u)
    if type(u)~="string" then return nil end
    local h,path=trim(u):match("^https://([%w%.%-]+)(/comic%-books/reviews/[%w%%_%-]+/[%w%%_%-]+/[%w%.%%_%-]+)/?$")
    if h and (h=="comicbookroundup.com" or h=="www.comicbookroundup.com") then return "https://comicbookroundup.com"..path end
end
local function specializedLinks(html,validator,base,limit)
    local out,seen={},{}
    for tag in html:gmatch("(<[aA]%s[^>]*>)") do
        local href=attrs(tag).href or ""
        local u=href:match("[?&]uddg=([^&]+)"); if u then href=decode(u) end
        if base and href:match("^/[^/]") then href=base..href end
        href=validator(href:gsub("^//","https://"):gsub("^http://","https://"):gsub("[?#].*$",""))
        if href and not seen[href] then seen[href]=true; out[#out+1]=href; if #out>=(limit or 5) then break end end
    end
    return out
end
local function heading(html) return M.clean(html:match("<[hH]1[^>]*>(.-)</[hH]1>") or "") end
local function afterHeading(html)
    local _,e=html:find("<[hH]1[^>]*>.-</[hH]1>")
    return e and M.clean(html:sub(e+1)) or ""
end
local function comicHints(title)
    local ed
    local _,year,month=M.issueDate(title)
    if not year then year,month=(title or ""):match("%[(%d%d%d%d)%-(%d%d)%]") end
    if not year then year=(title or ""):match("%[(%d%d%d%d)%]%s*$") end
    for x in (title or ""):gmatch("%(([^()]*)%)") do
        local l=x:lower(); if l:find("publishing",1,true) or l:find("editore",1,true) or l:find("edizioni",1,true) or l:find("comics",1,true) or l=="bao" or comicPublisher(x)=="Disney Italia" then ed=comicPublisher(x) end
    end
    return ed,year,month
end
-- Some anthologies have a real editorial synopsis directly after publisher
-- and issue date, but no linked (script) credits. Only accept that layout if
-- series + issue have already been independently verified and the synopsis
-- is bounded by the site footer. Never infer a rating or use the cover artist.
local function italianSynopsis(desc)
    local words=norm(desc);local count=0
    for _,word in ipairs({" il "," la "," le "," gli "," un "," una "," che "," di "," del "," della "," nel "," per "," con "," dei "}) do if has(words,word) then count=count+1 end end
    return count>=2
end
local function validPerson(s)
    local n=0
    for part in s:gmatch("%S+") do
        if not part:match("^[A-Z][A-Za-z%.%-']+$") then return false end
        n=n+1
    end
    return n>=2 and n<=4 and #s<=90
end
local function collectionAuthors(desc)
    -- Explicit attribution of the collected strips in the editorial text;
    -- two named people only. No fallback to generic name spotting, hyperlinks,
    -- release credits, or the cover illustrator.
    local a,b=desc:match("[Ff]irmate da ([A-Z][A-Za-z .%-']-) e ([A-Z][A-Za-z .%-']-),")
    if a and b then
        a,b=trim(a),trim(b)
        if validPerson(a) and validPerson(b) and norm(a)~=norm(b) then return a..", "..b,a,b end
    end
end
local function collectionSynopsis(tail,author,hints)
    local stop=tail:find("Database italiano di fumetti",1,true)
    if not stop then return nil,"limite della sinossi editoriale non trovato" end
    local body=trim(tail:sub(1,stop-1))
    local publisher,month,year,desc=body:match("^(.-)%s+(%S+)%s+(%d%d%d%d)%s+(.+)$")
    if not publisher or #publisher<2 or #publisher>100 or publisher:match("%d") then return nil,"dati editoriali non riconosciuti" end
    local validMonth
    for i,m in ipairs(months) do if month:lower()==m then validMonth=i end end
    if not validMonth or tonumber(year)<1900 or tonumber(year)>2100 then return nil,"data editoriale non riconosciuta" end
    local ed,y,mo=comicHints(hints)
    if ed and norm(publisher)~=norm(ed) then return nil,"editore non corrispondente" end
    if y and y~=year then return nil,"anno non corrispondente" end
    if mo and months[tonumber(mo)]~=month:lower() then return nil,"mese non corrispondente" end
    desc=trim(desc)
    if #desc<70 or #desc>3000 or not italianSynopsis(desc) then return nil,"sinossi editoriale non verificata" end
    local words=norm(desc)
    for _,bad in ipairs({" prima pubblicazione "," ristampa "," database italiano "," login "," password "," recensioni utenti "," lista completa "," copertina di "," script "," pagine "}) do
        if has(words,bad) then return nil,"contenuto editoriale ambiguo" end
    end
    local names,a,b=collectionAuthors(desc)
    if author and trim(author)~="" then
        local key=norm(author)
        if not names or (key~=norm(names) and key~=norm(a) and key~=norm(b) and key~=norm(b..", "..a)) then return nil,"autore non corrispondente o non verificabile" end
    end
    return {description=desc,author=names,collection=true,edition={publisher=publisher,date=year.."-"..string.format("%02d",validMonth)}}
end
function M.comicsPage(html,title,author,hints)
    local h=heading(html);local matched,structured=comicsBoxMatch(h,title)
    if not matched then return nil,"titolo non corrispondente" end
    local tail=afterHeading(html)
    local first,last=tail:find("%(script%)")
    if not first then
        local editorial,reason
        if structured then
            editorial,reason=collectionSynopsis(tail,author,hints)
            if editorial then editorial.display_title=h; return editorial end
        end
        local _,issue=M.comicIssue(title)
        local ed,year,month=comicHints(hints)
        local bibliog=norm(tail:sub(1,240))
        -- Without explicit writing credits, only accept a numbered issue with
        -- matching publisher and date. Never promote the cover artist to writer.
        if issue and ed and year and month and months[tonumber(month)]
            and (not author or trim(author)=="")
            and has(bibliog,norm(ed)) and has(bibliog," "..year.." ")
            and has(bibliog," "..months[tonumber(month)].." ") then
            return {display_title=h,identity_only=true,edition={publisher=ed,date=year.."-"..month}},"identità verificata; sinossi e sceneggiatura non disponibili"
        end
        return nil,reason or "crediti non trovati"
    end
    local nextcredit=tail:find("%(script%)",last+1)
    local endpage=tail:find("%d+%s+pagine",last+1)
    if not endpage then return nil,"limite della prima storia non trovato" end
    -- Accept only adjacent slash-separated script credits, never intervening
    -- prose, art roles, or a subsequent story with missing pagination.
    local coauthors={}
    while nextcredit and nextcredit<endpage do
        local name=tail:sub(last+1,nextcredit-1):match("^%s*/%s*([^/()%d<>]+)$")
        name=trim(name or "")
        if #name<3 or #name>100 or #coauthors>=11 or name:find("[!?:;]") then
            return nil,"limite della prima storia non trovato"
        end
        coauthors[#coauthors+1]=name
        last=nextcredit+#"(script)"-1
        nextcredit=tail:find("%(script%)",last+1)
    end
    local credit_end=last
    for _,role in ipairs({"art","inks","colors","letters","pencils","color","lettering","cover","colours"}) do
        local cursor=last+1
        while cursor<endpage do
            local _,e=tail:find("%("..role.."%)",cursor)
            if not e or e>=endpage then break end
            if e>credit_end then credit_end=e end
            cursor=e+1
        end
    end
    local edition
    local prefix=tail:sub(1,first-1)
    local ed,year,month=comicHints(hints)
    local bibliog=norm(prefix)
    if ed and not has(bibliog,norm(ed)) then return nil,"editore non corrispondente" end
    if year and not has(bibliog," "..year.." ") then return nil,"anno non corrispondente" end
    if month and months[tonumber(month)] and not has(bibliog," "..months[tonumber(month)].." ") then return nil,"mese non corrispondente" end
    -- A verified issue may have the publisher and month at the start of its
    -- heading's content, even when the local filename has no editorial hints.
    -- Accept only recognizable publisher names, followed immediately by month/year.
    local pub,m,y=prefix:match("^%s*(.-)%s+(%S+)%s+(%d%d%d%d)%s")
    local month_index
    if m then for i,v in ipairs(months) do if m:lower()==v then month_index=i end end end
    local publisher_key=pub and trim(norm(pub)) or ""
    local _,hint_year,hint_month=M.issueDate(hints)
    local known={["sergio bonelli editore"]=true,["panini comics"]=true,["bao publishing"]=true,["acme comics"]=true,["star comics"]=true}
    if hint_year then
        local publisher_label=known[publisher_key] or (ed and norm(comicPublisher(pub or ""))==norm(ed))
        for _,marker in ipairs({"editore","edizioni","comics","publishing","disney"}) do
            if has(" "..publisher_key.." "," "..marker.." ") then publisher_label=true end
        end
        if not pub or not month_index or #pub>100 or pub:match("%d") or not y
            or not publisher_label then return nil,"data editoriale non verificabile" end
        if y~=hint_year then return nil,"anno non corrispondente" end
        if hint_month and string.format("%02d",month_index)~=hint_month then return nil,"mese non corrispondente" end
    end
    if pub and month_index and tonumber(y)>=1900 and tonumber(y)<=2100
        and #pub<=100 and not pub:match("%d")
        and (known[publisher_key] or (ed and norm(comicPublisher(pub))==norm(ed))) then
        if ed and norm(comicPublisher(pub))~=norm(ed) then return nil,"editore non corrispondente" end
        if year and y~=year then return nil,"anno non corrispondente" end
        if month and string.format("%02d",month_index)~=month then return nil,"mese non corrispondente" end
        edition={publisher=pub,date=y.."-"..string.format("%02d",month_index)}
    elseif hint_year then
        edition={date=y.."-"..string.format("%02d",month_index)}
    elseif ed or year then
        edition={publisher=ed,date=year and (year..((month and months[tonumber(month)]) and "-"..month or ""))}
    end
    local credits=tail:sub(1,credit_end)
    if author and trim(author)~="" then
        local a=trim(norm(author)):match("(%S+)$")
        if not a or not has(norm(credits)," "..a.." ") then return nil,"autore non corrispondente" end
    end
    local desc=trim(tail:sub(credit_end+1,endpage-1))
    if #desc<46 or #desc>12000 or desc:find("Prima pubblicazione",1,true) or desc:find("Ristampa:",1,true) or desc:find("Database italiano",1,true) then return nil,"sinossi iniziale assente" end
    local words=norm(desc); local italian=0
    for _,word in ipairs({" il "," la "," le "," gli "," un "," una "," che "," di "," del "," della "," nel "," per "," con "," dei "}) do if has(words,word) then italian=italian+1 end end
    if italian<2 then return nil,"lingua della sinossi non verificata" end
    if nextcredit then
        -- Only first story, never concatenate later chapters (spoilers).
        desc="Inizio della raccolta (prima storia): "..M.short(desc,700)
    end
    local writer
    local _,hend=html:find("<[hH]1[^>]*>.-</[hH]1>")
    local raw=hend and html:sub(hend+1) or ""
    -- Explicit credit anchor followed by the script role, not a title or a cover artist.
    for tag,label,following in raw:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>()") do
        local after=raw:sub(following,following+120):gsub("^%s+","")
        if (after:match("^%(script%)") or M.clean(after):match("^%(script%)")) and M.clean(raw:sub(1,following-1)):find("(script)",1,true)==nil then
            local n=M.clean(label)
            if #n>=3 and #n<=100 and not n:match("%d") then writer=n;break end
        end
    end
    if #coauthors>0 then
        -- Verify all names against distinct linked credits in source order.
        local ix=0
        for label,pos in raw:gmatch("<[aA]%s[^>]*>(.-)</[aA]>()") do
            if M.clean(raw:sub(pos,pos+120)):match("^%(script%)") then
                local expected=ix==0 and writer or coauthors[ix]
                if not expected or M.clean(label)~=expected then return nil,"crediti discordanti" end
                ix=ix+1
                if ix>#coauthors then break end
            end
        end
        if ix<=#coauthors then return nil,"coautori non verificabili" end
        if not writer then return nil,"primo sceneggiatore non verificabile" end
        local names,seen={writer},{[norm(writer)]=true}
        for _,n in ipairs(coauthors) do
            if not seen[norm(n)] then names[#names+1]=n;seen[norm(n)]=true end
        end
        writer=table.concat(names,", ")
    end
    return {description=desc, opening=nextcredit~=nil, display_title=h, author=writer,edition=edition}
end
local function readerCount(s) return (s or ""):gsub("[^%d]","") end
function M.goodreadsPage(html,title,author,json)
    local h=heading(html); if not comicMatch(h,title) then return nil end
    local tail=afterHeading(html):sub(1,1200)
    if author and trim(author)~="" then local a=trim(norm(author)):match("(%S+)$"); if not a or not has(norm(tail)," "..a.." ") then return nil end end
    -- Prefer explicit aggregate schema; fall back to the heading's rating summary.
    local v,c
    for tag,body in html:gmatch("(<[sS][cC][rR][iI][pP][tT][^>]*>)(.-)</[sS][cC][rR][iI][pP][tT]>") do
        if (attrs(tag).type or ""):lower()=="application/ld+json" then
            local ok,data=pcall(json,body)
            if ok then walk(data,function(n)
                if name(n["@type"])=="Book" and comicMatch(name(n.name),title) and type(n.aggregateRating)=="table" and not v then
                    local a=n.aggregateRating; v,c=rating(a.ratingValue,a.ratingCount,a.bestRating)
                end
            end,0) end
        end
    end
    if not v then
        local x,y=tail:match("([%d]+[%.%,]%d+)%s+([%d,%.]+)%s*ratings")
        if not x then x,y=tail:match("([%d]+[%.%,]%d+)%s+([%d,%.]+)%s*valutazioni") end
        v,c=rating(x,readerCount(y),5)
    end
    if v then return {rating=v,count=c} end
end
function M.roundupPage(html,title,author)
    local h=heading(html); if not comicMatch(h,title) then return nil end
    local tail=afterHeading(html):sub(1,2000)
    if author and trim(author)~="" then local a=trim(norm(author)):match("(%S+)$"); if not a or not has(norm(tail)," "..a.." ") then return nil end end
    local x,y=tail:match("([%d]+[%.%,]?%d*)%s+User Rating%s+([%d,%.]+)%s+Reviews")
    if not x then x,y=tail:match("User Rating%s+([%d]+[%.%,]?%d*)%s+([%d,%.]+)%s+Reviews") end
    local v,c=rating(x,readerCount(y),10)
    if v then return {rating=v,count=c} end
end

-- Experimental native rating discovery. Only exact title/author matches are
-- eligible; search result text or critic averages are never ratings.
local function nativeTitle(a,b)
    return comicNorm(a)==comicNorm(b) and comicNorm(b)~="  "
end
local function authorNames(value)
    local names={}
    for part in tostring(value or ""):gmatch("[^,;]+") do
        part=trim(part)
        if part~="" and part:find("%s") then names[#names+1]=norm(part) else return {} end
    end
    return names
end
local function namesMatch(found,expected)
    if #expected==0 then return false end
    for _,n in ipairs(expected) do if not found[n] then return false end end
    return true
end
local function http202(err)
    return tostring(err or ""):find("HTTP 202",1,true)~=nil
end
local function ratingBlocked(body,err)
    local e=tostring(err or "")
    if http202(e) or e:match("403") or e:match("429") or e:match("503") or e:lower():find("anti-bot",1,true) then return true end
    if type(body)~="string" then return false end
    local low=body:lower()
    return low:find("cf-chl-",1,true) or low:find("/cdn-cgi/challenge-platform",1,true)
        or low:find("g-recaptcha",1,true) or low:find("hcaptcha.com/1/api.js",1,true)
        or low:find("<title>just a moment",1,true) or low:find("<title>access denied",1,true)
end
M.ratingBlocked=ratingBlocked
function M.ratingLimitReason(body,err)
    if http202(err) then return "HTTP 202: risposta non utilizzabile; richieste sospese" end
    return "richiesta limitata (403/429/503 o verifica anti-bot)"
end
local function nativePage(label,html,title,author,json)
    if not nativeTitle(heading(html),title) then return nil,"titolo non esatto" end
    local expected=authorNames(author)
    if #expected==0 then return nil,"autore completo necessario" end
    if label=="Goodreads" then
        local compatible={}
        for tag,body in html:gmatch("(<[sS][cC][rR][iI][pP][tT][^>]*>)(.-)</[sS][cC][rR][iI][pP][tT]>") do
            if (attrs(tag).type or ""):lower()=="application/ld+json" then
                local ok,data=pcall(json,body)
                if ok then walk(data,function(n)
                    if name(n["@type"])=="Book" and nativeTitle(name(n.name),title) then
                        local found={}
                        local authors=n.author
                        if type(authors)=="table" and authors[1] then
                            for _,a in ipairs(authors) do found[norm(name(a))]=true end
                        else found[norm(name(authors))]=true end
                        if namesMatch(found,expected) then
                            local v,c
                            if type(n.aggregateRating)=="table" then
                                local a=n.aggregateRating
                                if not a.bestRating or number(a.bestRating)==5 then v,c=rating(a.ratingValue,a.ratingCount,5) end
                            end
                            compatible[#compatible+1]={rating=v,count=c}
                        end
                    end
                end,0) end
            end
        end
        if #compatible==1 then return compatible[1] end
        if #compatible>1 then return nil,"più record Book nella stessa scheda" end
        return nil,"autore o dati strutturati non verificabili"

    else
        local tail=norm(afterHeading(html):sub(1,1500))
        -- Require the full writer credit, not a reviewer or a surname.
        for _,n in ipairs(expected) do
            if not has(tail," writer"..n) and not has(tail," writers"..n) then return nil,"sceneggiatura non verificata" end
        end
        return M.roundupPage(html,title,author) or {}
    end
end
function M.nativeRating(label,title,author,get,json)
    if #authorNames(author)==0 then return nil,nil,"serve autore completo; usare un URL manuale se noto" end
    local base,search,validator
    if label=="Goodreads" then
        base="https://www.goodreads.com";search=base.."/search?q=";validator=M.goodreadsURL
    elseif label=="Comic Book RoundUp" then
        base="https://comicbookroundup.com";search=base.."/search_results.php?f_search=";validator=M.roundupURL
    else return nil,nil,"fonte non supportata" end
    local body,err=get(search..M.encode(title.." "..author))
    if http202(err) then return nil,nil,M.ratingLimitReason(body,err) end
    if ratingBlocked(body,err) then return nil,nil,"accesso limitato; "..M.ratingLimitReason(body,err).."; nessun ulteriore tentativo" end
    if not body then return nil,nil,tostring(err or "ricerca diretta non disponibile") end
    local candidates,seen={},{}
    for tag,label_text in body:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
        local href=attrs(tag).href or ""
        if href:match("^/[^/]") then href=base..href end
        local u=validator(href:gsub("^//","https://"):gsub("[?#].*$",""))
        if u and nativeTitle(M.clean(label_text),title) then
            local k=(label=="Goodreads" and u:match("/book/show/(%d+)")) or u
            if not seen[k] then
                seen[k]=true;candidates[#candidates+1]=u
                if #candidates>3 then return nil,nil,"più di 3 schede con lo stesso titolo; specificare URL manuale" end
            end
        end
    end
    local found,details={},{}
    local uncertain=false
    for _,u in ipairs(candidates) do
        local html,e=get(u)
        if http202(e) then return nil,nil,M.ratingLimitReason(html,e) end
        if ratingBlocked(html,e) then return nil,nil,"accesso limitato durante verifica; "..M.ratingLimitReason(html,e).."; nessun ulteriore tentativo" end
        if not html then return nil,nil,"verifica incompleta delle schede candidate: "..tostring(e or "rete") end
        local p,why=nativePage(label,html,title,author,json)
        if p then found[#found+1]={p=p,u=u}
        else
            details[#details+1]=u.." ("..(why or "identità non verificata")..")"
            if why~="titolo non esatto" then uncertain=true end
        end
    end
    if #found==1 then
        if uncertain then return nil,nil,"altra scheda non verificabile; usare URL manuale: "..table.concat(details," · ") end
        local x=found[1]
        if x.p.rating and x.p.count then return x.p,x.u,"scheda esatta verificata senza DuckDuckGo" end
        return nil,nil,"identità verificata; voto pubblico non disponibile: "..x.u
    end
    if #found>1 then
        local urls={};for _,x in ipairs(found) do urls[#urls+1]=x.u end
        return nil,nil,"più schede compatibili; scegliere URL manuale: "..table.concat(urls," · ")
    end
    return nil,nil,"nessuna scheda esatta ("..#candidates.." candidate)"..(#details>0 and ": "..table.concat(details," · ") or "")
end

M.sources={{"QLibri","qlibri.it"},{"SoloLibri","sololibri.net"},{"Il Club del Libro","ilclubdellibro.it"}}
function M.validPlotURL(u)
    if type(u)~="string" or u=="" then return false end
    if M.animeURL(u) or M.comicsURL(u) or publisherURL(u) then return true end
    return allowed(u,"qlibri.it") and (u:match("/narrativa%-straniera/[%w%-]+/[%w%%%-_]+/?$") or u:match("/narrativa%-italiana/[%w%-]+/[%w%%%-_]+/?$"))~=nil
end
function M.lookup(book,fetch,json)
    local result={title=book.title,author=book.author,at=os.time(),notes={}}
    if book.comic and M.repeatedIssueDates(book.title) then
        result.notes[1]="Albo con più date nel titolo: specificare una sola data in Modifica ricerca."
        return result
    end
    local search_title=book.comic and M.cleanComicTitle(book.title) or book.title
    local query=search_title.." "..(book.author or "")
    local ddg_blocked=book.skip_ddg or false
    local ddg_reason=book.ddg_limited_reason or "pausa dopo limite di accesso o verifica anti-bot"
    local comics_blocked=false
    local rating_blocked={}
    local function get(url)
        local ddg=url:find("duckduckgo.com/",1,true)~=nil
        local comics=allowed(url,"comicsbox.it")
        local rating_site=allowed(url,"goodreads.com") and "Goodreads" or allowed(url,"comicbookroundup.com") and "Comic Book RoundUp"
        if rating_site and rating_blocked[rating_site] then return nil,rating_site..": pausa ("..rating_blocked[rating_site]..")" end
        if comics and comics_blocked then return nil,"ComicsBox: richieste sospese dopo limite di accesso" end
        if ddg and ddg_blocked then return nil,"DuckDuckGo: "..ddg_reason.." (altre richieste sospese)" end
        local s,e=fetch(url)
        if rating_site and ratingBlocked(s,e) then
            rating_blocked[rating_site]=M.ratingLimitReason(s,e)
            return nil,rating_site..": "..rating_blocked[rating_site]
        end
        local function comicTrace(u,body,err)
            if comics then result.notes[#result.notes+1]="ComicsBox: richiesta "..u.." · "..(body and "risposta ricevuta" or tostring(err or "risposta assente")) end
        end
        comicTrace(url,s,e)
        if ddg then
            local reason
            if http202(e) then reason="HTTP 202: risposta non utilizzabile"
            elseif s and (s:find("anomaly-modal",1,true) or s:find("anomaly.js",1,true)) then reason="verifica anti-bot richiesta"
            elseif not s and (tostring(e):find("429",1,true) or tostring(e):find("403",1,true)) then reason="limite di accesso ("..tostring(e)..")" end
            if reason then
                ddg_blocked=true;ddg_reason=reason;result.ddg_limited_at=os.time();result.ddg_limited_reason=reason
                return nil,"DuckDuckGo: "..reason
            end
        end
        local function comicsLimited(body,err)
            return comics and (tostring(err):match("429") or tostring(err):match("403") or tostring(err):match("202") or tostring(err):find("verifica anti-bot",1,true) or tostring(err):find("ComicsBox: pausa",1,true) or (type(body)=="string" and (body:find("cf%-chl%-") or body:find("/cdn%-cgi/challenge%-platform"))))
        end
        if comicsLimited(s,e) then comics_blocked=true;return nil,"ComicsBox: richiesta limitata (202/429/403 o verifica anti-bot)" end
        if s and s:find("Connessione MySQL fallita",1,true) then s,e=nil,"errore database ComicsBox" end
        if not s and url:match("^https://www%.comicsbox%.it/") then
            local alternate=(url:gsub("^https://www%.","https://"))
            s,e=fetch(alternate);comicTrace(alternate,s,e)
            if comicsLimited(s,e) then comics_blocked=true;return nil,"ComicsBox: richiesta limitata (202/429/403 o verifica anti-bot)" end
            if s and s:find("Connessione MySQL fallita",1,true) then s,e=nil,"errore database ComicsBox" end
        end
        if not s then return nil,e end; return s
    end
    local fallback,excerpt
    local manual_comic=M.comicsURL(book.anime_url)
    local manual_qlibri
    local manual_publisher=publisherURL(book.anime_url)
    if book.anime_url and allowed(book.anime_url,"qlibri.it") then
        local path=book.anime_url:match("^https://[%w%.%-]+(/[^?#]+)$")
        if path and (path:match("^/narrativa%-straniera/[%w%-]+/[%w%%%-_]+/?$") or path:match("^/narrativa%-italiana/[%w%-]+/[%w%%%-_]+/?$")) then manual_qlibri=book.anime_url end
    end
    if book.anime_url and not manual_comic and not manual_qlibri and not manual_publisher and not M.animeURL(book.anime_url) then
        result.notes[#result.notes+1]="Link trama non valido: serve AnimeClick /manga/, ComicsBox /albo/ o scheda narrativa QLibri, Bompiani o Giunti."
        return result
    end
    local manual_good=M.goodreadsURL(book.manual_rating_url)
    local manual_round=M.roundupURL(book.manual_rating_url)
    if book.manual_rating_url and not manual_good and not manual_round then
        result.notes[#result.notes+1]="Link voto non valido: serve una scheda Goodreads o Comic Book RoundUp."
        return result
    end
    if book.comic then
        local source=debug.getinfo(1,"S").source
        local dir=source:match("^@(.*[/\\])") or ""
        local anthology=dofile(dir.."anthology.lua")
        local issue=anthology.identify(M,book.title)
        if issue then return anthology.lookup(M,issue,book,result,get) end
    end
    if manual_publisher then
        local html,err=get(book.anime_url)
        local parsed=html and publisherSynopsis(html,manual_publisher,search_title,book.author,json)
        if parsed then result.description,result.description_source,result.description_url=parsed.description,manual_publisher,book.anime_url end
        result.notes[#result.notes+1]=manual_publisher..": "..(parsed and "trama editoriale verificata" or tostring(err or "trama non riconosciuta"))
    end
    local function seriesURL(u)
        local h,path=u:match("^https://([%w%.%-]+)(/serie/[%w_%-]+)/?$")
        if h and (h=="comicsbox.it" or h=="www.comicsbox.it") then return "https://www.comicsbox.it"..path end
    end
    local function catalogSeries()
        local stem,num=M.comicIssue(search_title)
        stem=stem or search_title
        local initial=stem:match("^%s*([A-Za-z])")
        if not initial then return {},"iniziale non supportata" end
        local ed,year=comicHints(book.title)
        -- Verified index entries (series URLs, not pre-filled issue data).
        -- These still require live heading/issue/edition verification.
        local verified={
            [norm("Dylan Dog")]="https://www.comicsbox.it/serie/DYLANDOG",
            [norm("Martin Mystère")]="https://www.comicsbox.it/serie/MARTMYST",
            [norm("Il mondo di Andy Capp")]="https://www.comicsbox.it/serie/ANDYCAP",
            [norm("Nathan Never")]="https://www.comicsbox.it/serie/NATHNEVER",
            [norm("Lupo Alberto (Mensile)")]="https://www.comicsbox.it/serie/LUPOALBMEN",
        }
        local selected,method={}, "indice alfabetico"
        if num and verified[norm(stem)] then
            selected={verified[norm(stem)]};method="indice locale verificato"
        else
            local html,err=get("https://www.comicsbox.it/serieitaliane?l="..initial:upper())
            if not html then return {},err end
            local exact,partial,seen={},{},{}
            for row in html:gmatch("<[tT][rR][^>]*>(.-)</[tT][rR]>") do
                local text=norm(row)
                for tag,label in row:gmatch("(<[aA]%s[^>]*>)(.-)</[aA]>") do
                    local href=attrs(tag).href or ""
                    if href:match("^/[^/]") then href="https://www.comicsbox.it"..href end
                    href=seriesURL(href:gsub("^//","https://"):gsub("^http://","https://"))
                    local n,target=norm(label),norm(stem)
                    -- An issue's publication date and publisher are not
                    -- necessarily those of its parent series. Check them on
                    -- the issue itself, not the series' first publication.
                    if href and not seen[href] and (num or ((not ed or has(text,norm(ed))) and (not year or has(text," "..year.." ")))) then
                        if n==target then exact[#exact+1]=href;seen[href]=true
                        elseif not num and ed and year and n:sub(1,#target)==target then partial[#partial+1]=href;seen[href]=true end
                    end
                end
            end
            selected=#exact>0 and exact or partial
        end
        if #selected~=1 then return {},method..": "..#selected.." serie compatibili (richiesta corrispondenza univoca)" end
        local page,e=get(selected[1]); if not page then return {},e end
        local links=specializedLinks(page,M.comicsURL,"https://www.comicsbox.it",300)
        local out={}
        if num then
            local code=selected[1]:match("/serie/([%w_%-]+)$")
            local width
            for _,u in ipairs(links) do
                local base,d=u:match("/albo/(.-)_(%d+)$")
                if base==code and d then
                    if #d<=5 then width=math.max(width or 0,#d) end
                    if tonumber(d)==num then out[#out+1]=u end
                end
            end
            -- For long series only the first 50 issues are listed on page 1.
            -- Derive ONE candidate from the series code and observed link
            -- format. It must pass the same actual page verification.
            if #out==0 and code and width and width>0 then
                out[1]="https://www.comicsbox.it/albo/"..code.."_"..string.format("%0"..width.."d",num)
                return out,method..": candidato per numero fuori pagina (da verificare)"
            end
        elseif #links==1 then out=links end
        return out,method..": "..#out.." albi candidati"
    end
    local function specialized(label,domain,validator,parse,manual)
        local urls,err,seen={},nil,{}
        local tried=0
        local function attempt(u)
            if seen[u] or tried>=8 then return end
            seen[u]=true; tried=tried+1
            local html,e=get(u); if not html then err=e; return end
            local parsed,reason
            if label=="ComicsBox" then parsed,reason=parse(html,search_title,book.author,book.title)
            else parsed,reason=parse(html,search_title,book.author,json) end
            if reason then
                err=reason
                if label=="ComicsBox" and not parsed then result.notes[#result.notes+1]="ComicsBox: scheda rifiutata "..u.." · "..reason end
            end
            if parsed and (parsed.description or parsed.rating or parsed.identity_only) then
                result.notes[#result.notes+1]=label..": "..(parsed.identity_only and "identità albo verificata; trama e autore non disponibili." or "scheda verificata.")
                return parsed,u
            end
        end
        local function search(q)
            local html,e=get("https://html.duckduckgo.com/html/?q="..M.encode(q).."&kl=it-it")
            if html and (html:find("anomaly-modal",1,true) or html:find("anomaly.js",1,true)) then return nil,"DuckDuckGo: verifica anti-bot richiesta" end
            return html,e
        end
        if manual then
            local pp,uu=attempt(manual); if pp then return pp,uu end
        else
            local cached
            if label=="ComicsBox" then
                cached=M.comicsURL(book.cached_comic_identity_url) or M.comicsURL(book.cached_description_url)
            else
                cached=book.cached_rating_url
            end
            local valid=validator(cached)
            if valid then local pp,uu=attempt(valid);if pp then return pp,uu end end
            if book.native_rating_search and label~="ComicsBox" then
                local author=(result.author and trim(result.author)~="" and result.author) or book.author
                local ed,yr,mo=comicHints(book.title)
                local _,issue=M.comicIssue(search_title)
                if rating_blocked[label] then
                    result.notes[#result.notes+1]=label..": "..rating_blocked[label].."; ricerca diretta sospesa."
                elseif issue and (ed or yr or mo) then
                    result.notes[#result.notes+1]=label..": edizione numerata con dati editoriali; usare URL manuale per evitare edizioni diverse."
                elseif label=="Comic Book RoundUp" and not book.american then
                    result.notes[#result.notes+1]=label..": ricerca diretta riservata ai comics americani."
                else
                    local p,u,why=M.nativeRating(label,result.display_title or search_title,author,get,json)
                    result.notes[#result.notes+1]=label..": ricerca diretta (beta): "..why
                    if p then return p,u end
                end
                -- No fallback through a search engine for these two automatic
                -- rating routes. Verified cached/manual URLs remain supported.
                return
            end
            if label=="ComicsBox" then
                local candidates,why=catalogSeries()
                if why then result.notes[#result.notes+1]="ComicsBox: "..why end
                for _,u in ipairs(candidates) do local pp,uu=attempt(u); if pp then return pp,uu end end
            end
            local q=query
            if label=="ComicsBox" then
                local ed,year=comicHints(book.title)
                q=search_title:gsub("%s+[Vv]2%s+"," II "):gsub("%s+[Vv]1%s+"," I "):gsub("%s+0+(%d+)"," %1").." "..(book.author or "").." "..(ed or "").." "..(year or "")
            end
            local search_html; search_html,err=search("site:"..domain.." "..q)
            if search_html then
                urls=specializedLinks(search_html,validator,nil,label=="ComicsBox" and 3 or 5)
                for _,u in ipairs(urls) do local pp,uu=attempt(u); if pp then return pp,uu end end
            end
            if label=="ComicsBox" then
                local s,e=search("site:comicsbox.it "..q); if not s then err=e end
                if s then
                    for _,u in ipairs(specializedLinks(s,validator,nil,2)) do local pp,uu=attempt(u); if pp then return pp,uu end end
                    for _,u in ipairs(specializedLinks(s,seriesURL,nil,3)) do
                        local page,pe=get(u)
                        if page then
                            local candidates=specializedLinks(page,validator,"https://www.comicsbox.it",80)
                            -- Prioritize issue number when available; the actual heading is still verified.
                            local issue=search_title:match("%s[Vv]%d+%s+(%d+)") or search_title:match("%s+#?(%d+)%s") or search_title:match("%s+#?(%d+)$")
                            if issue then
                                local filtered={}
                                for _,c in ipairs(candidates) do if tonumber(c:match("_(%d+)$"))==tonumber(issue) then filtered[#filtered+1]=c end end
                                if #filtered>0 then candidates=filtered end
                            end
                            for _,c in ipairs(candidates) do local pp,uu=attempt(c); if pp then return pp,uu end; if tried>=8 then break end end
                        else err=pe end
                        if tried>=8 then break end
                    end
                end
            end
        end
        result.notes[#result.notes+1]=label..": "..(err and tostring(err) or "nessun dato verificato").." ("..tried.." schede controllate)."
    end
    if (book.manga and not manual_comic and not manual_qlibri and not manual_publisher) or M.animeURL(book.anime_url) then
        local series=M.seriesTitle(book.title)
        local urls,err={}
        local manual=M.animeURL(book.anime_url)
        local cached=M.animeURL(book.cached_description_url) or M.animeURL(book.cached_rating_url)
        if book.anime_url and not manual then
            result.notes[#result.notes+1]="AnimeClick: link non valido (serve una scheda /manga/)."
            return result
        elseif manual then urls={manual}
        elseif cached then urls={cached}
        else
            if book.direct_search then
                local why;urls,why=M.animeCatalog(series,get,book.catalog_post)
                result.notes[#result.notes+1]="AnimeClick: "..tostring(why or "catalogo").." ("..#urls.." link)."
                if #urls==0 and book.wiki_lookup and not tostring(why):match('429') and not tostring(why):match('403') and not tostring(why):lower():match('anti%-bot') then
                    local w;urls,w=book.wiki_lookup(series);result.notes[#result.notes+1]="Wikidata: "..tostring(w or 'nessun ID').." ("..#urls.." link)."
                end
            end
            local search
            if #urls==0 and not book.no_manga_ddg then search,err=get("https://html.duckduckgo.com/html/?q="..M.encode("site:animeclick.it/manga/ "..series.." "..(book.author or "")).."&kl=it-it") end
            if search and (search:find("anomaly-modal",1,true) or search:find("anomaly.js",1,true)) then search,err=nil,"DuckDuckGo: verifica anti-bot richiesta" end
            if search then urls=M.animeLinks(search,series) end
            result.notes[#result.notes+1]="AnimeClick: "..#urls.." link candidati."
        end
        local found=false;local candidates={}
        for _,u in ipairs(urls) do
            local html,e=get(u)
            if not html then err=e end
            local p,reason
            if html then p,reason=M.animePage(html,series,book.author) end
            if html and not p and book.series_aliases then for _,alias in ipairs(book.series_aliases) do p=M.animePage(html,alias,book.author);if p then break end end end
            result.notes[#result.notes+1]="AnimeClick: "..(manual and "URL manuale " or "URL candidato ")..u
            if not html then result.notes[#result.notes+1]="Recupero non riuscito: "..tostring(e or "risposta assente")
            elseif not p then result.notes[#result.notes+1]="Scheda rifiutata: "..tostring(reason or "identità non verificata")
            elseif not p.description and not p.rating then result.notes[#result.notes+1]="Scheda compatibile, ma voto e trama non riconosciuti"
            else candidates[#candidates+1]={p=p,u=u} end
        end
        if #candidates==1 then
            local p,u=candidates[1].p,candidates[1].u;found=true
            if p.author and ((result.author or "")=="" or book.author_from_source) then result.author=p.author;result.author_source="AnimeClick (staff)" end
            if p.rating then result.rating,result.count,result.rating_source,result.rating_url=p.rating,p.count,"AnimeClick (serie)",u end
            if p.description then result.description,result.description_source,result.description_url=p.description,"AnimeClick (serie)",u end
            result.notes[#result.notes+1]="AnimeClick: scheda della serie, non del singolo volume."
            if not p.rating then result.notes[#result.notes+1]="AnimeClick: voto o conteggio non riconosciuti nella scheda." end
        elseif #candidates>1 then err="più schede compatibili; indicare autore o URL" end
        if not found then result.notes[#result.notes+1]="AnimeClick: "..(err and tostring(err) or "nessuna scheda verificata")..". Puoi inserire il link in Modifica ricerca." end
        if (result.description or manual or book.manga_api_first) and not book.manual_rating_url then return result end
    end
    if (book.comic and not manual_publisher) or manual_comic or book.manual_rating_url then
        if not result.description and (book.comic or manual_comic) and not M.animeURL(book.anime_url) then
            local p,u=specialized("ComicsBox","comicsbox.it/albo/",M.comicsURL,M.comicsPage,manual_comic)
            if p then
                result.comic_identity_url=u;result.display_title=p.display_title;result.comic_edition=p.edition
                if p.description then result.description,result.description_source,result.description_url=p.description,p.opening and "ComicsBox (prima storia)" or "ComicsBox (albo)",u end
                if (result.author or "")=="" and p.author then result.author=p.author;result.author_source=p.collection and "ComicsBox (autori indicati nella sinossi)" or p.opening and "ComicsBox (sceneggiatura prima storia)" or "ComicsBox (sceneggiatura)" end
            end
        end
        if not result.rating or book.manual_rating_url then
            local p,u,label
            -- Goodreads has stronger coverage for Italian editions and collected volumes.
            local function good()
                p,u=specialized("Goodreads","goodreads.com/book/show/",M.goodreadsURL,M.goodreadsPage,manual_good); label="Goodreads (lettori)"
            end
            local function round()
                p,u=specialized("Comic Book RoundUp","comicbookroundup.com/comic-books/reviews/",M.roundupURL,M.roundupPage,manual_round); label="Comic Book RoundUp (lettori)"
            end
            if manual_good then good()
            elseif manual_round then round()
            elseif book.american then round(); if not p then good() end
            else good(); if not p then round() end end
            if p then result.rating,result.count,result.rating_source,result.rating_url=p.rating,p.count,label,u end
        end
        if book.direct_search and not book.anime_url and result.comic_identity_url and publisherURL(book.cached_description_url) then
            local source=publisherURL(book.cached_description_url)
            local u=book.cached_description_url
            local html,err=get(u)
            local p=html and publisherSynopsis(html,source,result.display_title or search_title,result.author or book.author,json)
            if p then
                result.description,result.description_source,result.description_url=p.description,source..(source=="BAO Publishing" and " (raccolta)" or ""),u
            end
            result.notes[#result.notes+1]=source..": URL editoriale già verificato, "..(p and "sinossi riconfermata" or tostring(err or "sinossi non riconosciuta"))
        end
        if book.direct_search and result.description_source=="ComicsBox (prima storia)" and norm(result.display_title or search_title)==norm("Bone - L'integrale") and has(norm(result.author or ""),norm("Jeff Smith")) then
            local u="https://baopublishing.it/prodotti/bone-lintegrale/"
            local html,err=get(u);local p=html and publisherSynopsis(html,"BAO Publishing",result.display_title or search_title,"Jeff Smith",json)
            if p then result.description,result.description_source,result.description_url=p.description,"BAO Publishing (raccolta)",u end
            result.notes[#result.notes+1]="BAO Publishing: "..(p and "sinossi della raccolta" or tostring(err or "sinossi non riconosciuta; conservata prima storia"))
        end
        if result.description and result.rating then return result end
        if manual_comic or book.manual_rating_url or (result.comic_identity_url and M.comicIssue(search_title)) then return result end
        if book.comic and M.issueDate(book.title) and not book.anime_url then
            result.notes[#result.notes+1]="Albo con data nel titolo: edizione non verificata; fonti generiche sospese per evitare corrispondenze con altre edizioni."
            return result
        end
    end
    for _,source in ipairs(M.sources) do
        if not manual_qlibri or source[1]=="QLibri" then
            local urls,err,seen={},nil,{}
            local found=false
            local function attempt(u,exact_heading)
                if seen[u] then return end
                seen[u]=true; urls[#urls+1]=u
                local html,e=get(u); if not html then err=e end
                local parsed=html and (not exact_heading or norm(heading(html))==norm(search_title)) and M.page(html,source[1],search_title,book.author,json)
                if parsed then
                    found=true
                    if (result.author or "")=="" and parsed.author then result.author=parsed.author;result.author_source=source[1] end
                    if parsed.rating and not result.rating then result.rating,result.count,result.rating_source,result.rating_url=parsed.rating,parsed.count,source[1],u end
                    if parsed.description and not fallback then fallback={parsed.description,source[1],u} end
                    if parsed.excerpt and not excerpt then excerpt={parsed.excerpt,source[1],u} end
                end
            end
            if manual_qlibri then attempt(manual_qlibri)
            else
                -- Previously verified pages are faster than a search-engine query.
                -- Re-run the normal identity parser: a cached URL is not proof.
                local function cachedPage(u)
                    if type(u)~="string" or not allowed(u,source[2]) then return end
                    if source[1]=="QLibri" and not u:match("/narrativa%-[%w%-]+/[%w%-]+/[%w%%%-_]+/?$") then return end
                    if u:find("/forum/",1,true) or u:find("/tag/",1,true) then return end
                    return u
                end
                local cached=cachedPage(book.cached_qlibri_url) or cachedPage(book.cached_rating_url) or cachedPage(book.cached_description_url)
                if cached then attempt(cached) end
                if source[1]=="QLibri" and book.direct_search and not cached and not book.comic and not book.manga and (book.author or "")~="" then
                    local slug=trim(norm(search_title)):gsub("[^%w%s%-]",""):gsub("%s+","-")
                    if slug~="" and #slug<100 then
                        for _,kind in ipairs({"straniera","italiana"}) do
                            attempt("https://www.qlibri.it/narrativa-"..kind.."/romanzi/"..slug.."/",true)
                            if result.rating and (result.description or fallback) then break end
                        end
                    end
                end
                local second=cachedPage(book.cached_description_url)
                if second and not (result.rating and (result.description or fallback)) then attempt(second) end
                if not (result.rating and (result.description or fallback)) then
                    local search
                    search,err=get("https://html.duckduckgo.com/html/?q="..M.encode("site:"..source[2].." "..query).."&kl=it-it")
                    if search then
                        for _,u in ipairs(M.links(search,source[2],search_title,book.author)) do
                            attempt(u)
                            if result.rating and (result.description or fallback) then break end
                        end
                    end
                end
            end
            result.notes[#result.notes+1]=source[1]..": "..(found and "pagina trovata" or (err and tostring(err) or "nessuna corrispondenza")).." ("..#urls.." schede controllate)."
            if result.rating and (result.description or fallback) then break end
        end
    end
    if not manual_qlibri and not manual_publisher and not book.comic and not book.manga
        and not (result.description or fallback) and publisherURL(book.cached_description_url) then
        local u=book.cached_description_url
        local label=publisherURL(u)
        local html,err=get(u)
        local p=html and publisherSynopsis(html,label,search_title,book.author,json)
        if p then fallback={p.description,label,u} end
        result.notes[#result.notes+1]=label..": URL editoriale già verificato, "..(p and "sinossi riconfermata" or tostring(err or "scheda non riconosciuta"))
    end
    -- Direct publisher catalogue candidate by ISBN (Bompiani's documented URL format).
    -- A guessed slug is never trusted without title/author verification on the page.
    if not manual_qlibri and not manual_publisher and not book.comic and not (result.description or fallback) then
        local isbn=book.isbn or ""
        if #isbn==13 and (isbn:match("^97888301") or isbn:match("^97888452")) then
            local slug=trim(norm(search_title)):gsub("[^%w%s%-]",""):gsub("%s+","-")
            if slug~="" then
                local u="https://www.bompiani.it/catalogo/"..slug.."-"..isbn
                local html,err=get(u)
                local p=html and publisherSynopsis(html,"Bompiani",search_title,book.author,json)
                if p then fallback={p.description,"Bompiani",u} end
                result.notes[#result.notes+1]="Bompiani: "..(p and "trama editoriale verificata" or tostring(err or "scheda non riconosciuta"))
            end
        end
    end
    if not manual_qlibri and (not result.rating or not (result.description or fallback)) and not book.skip_google then
        local gq=(book.isbn and book.isbn~="") and "isbn:"..book.isbn or "intitle:"..search_title..((book.author or "")~="" and " inauthor:"..book.author or "")
        local body,err=get("https://www.googleapis.com/books/v1/volumes?q="..M.encode(gq).."&langRestrict=it&maxResults=8")
        local g=body and M.google(body,search_title,book.author,book.isbn,json)
        if g then
            if (result.author or "")=="" and g.author and g.author~="" then result.author=g.author;result.author_source="Google Libri" end
            if g.description and not result.description and not fallback then result.description,result.description_source,result.description_url=g.description,"Google Libri",g.url end
            if not result.rating and g.rating then result.rating,result.count,result.rating_source,result.rating_url=g.rating,g.count,"Google Libri",g.url end
        else
            if tostring(err):find("429",1,true) then result.google_limited_at=os.time() end
            result.notes[#result.notes+1]="Google Libri: "..(body and "nessuna corrispondenza italiana" or tostring(err))
        end
    end
    if book.skip_google and not manual_qlibri and (not result.rating or not (result.description or fallback)) then result.notes[#result.notes+1]="Google Libri: pausa dopo errore 429 (15 minuti nella sessione)." end
    if not result.description and fallback then result.description,result.description_source,result.description_url=fallback[1],fallback[2],fallback[3] end
    if not result.description and excerpt then result.excerpt,result.excerpt_source,result.excerpt_url=excerpt[1],excerpt[2],excerpt[3] end
    if result.description then result.description=M.short(result.description,12000) end
    return result
end
return M
